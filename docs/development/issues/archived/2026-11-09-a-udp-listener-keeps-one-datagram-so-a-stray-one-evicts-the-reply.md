# 2026-11-09 — A UDP listener keeps one datagram, so a stray one evicts the reply it was waiting for

**Status:** ✅ **RESOLVED in agnos 1.57.20** (2026-12-11, as asked). A listener queues up to 4 datagrams (`UDP_QDEPTH`,
`kernel/core/net.cyr`), read by `udp_recv`#53 oldest first, each with its own peer. When 4 wait, a new arrival is dropped.
The queue is the listener's boot-pool buffer, 4 KB instead of 1 KB, so bind, unbind and the release at death still never
touch the heap. A datagram with no payload is no longer queued: #53 could not report it, and it evicted the one before it.
The in-kernel DNS and NTP clients drop what an earlier exchange left queued before they send. Gate: `sock-owner-smoke.sh`
phase q (order and peers, the fifth dropped, the queue going round, #54 dropping it); 1.57.19 fails it. ⚠ For taar: its
canary `ag_udp_one_slot` goes red on 1.57.20, as it was meant to. Filed from taar (2026-11-09).
**Checked against:** agnos **aef48206** (1.57.19) and cyrius **6.7.18**. taar boots the agnos **1.57.19** release
(`agnos-x86_64`, sha256 `29c4daef…`) in its harness, `tests/agnos/run.sh`.
**Severity:** low. A stray or forged datagram can make a DNS resolve fail by timing it out. It cannot make taar
accept a wrong answer: taar drops anything that is not from the nameserver it asked.
**Affects:** every UDP exchange where a second datagram can reach the port before the first is read. That covers
taar's resolver (`taar_resolve_ipv4`), and with it whirl and any other consumer that resolves through taar.

## What happens

`net_handle_udp` (`kernel/core/net_ingress.cyr:77`) copies every datagram for a bound port into that listener's one
buffer, and overwrites its length, source ip and source port each time. It does not check whether the previous
datagram was read. `udp_recv#53`'s comment says so (`kernel/core/syscall.cyr:13168`: "The mailbox holds only the
most-recent datagram (one DNS query/response in flight)").

taar polls `udp_recv#53` every 5 ms and drops any datagram that is not from the nameserver it queried. It has to,
because the kernel delivers by destination port alone. If anything else lands on the port after the nameserver's
reply but before taar's next poll, the reply is overwritten. taar then drops the newcomer and waits out its 5 s
receive deadline, up to 8 times.

**Measured** in taar's AGNOS harness (`tests/agnos/selftest.cyr`, `ag_udp_one_slot`) on 1.57.19:

- A host peer answers one datagram with two, back to back (5 bytes, then 10 bytes).
- 200 ms later the listener holds only the second one: `udp_recv#53` returns 10, and the next call returns 0.

taar keeps that check as a canary, so it goes red the day agnos queues. The same harness had to space its forgery
test 50 ms apart. Two back-to-back forgeries collapse into one, and the first is never seen.

On Linux, a UDP socket queues datagrams up to its receive buffer (`SO_RCVBUF`, about 200 KB by default). When the
buffer is full, it drops the new arrival and keeps what is already queued.

## The ask

A small per-listener queue, read by `udp_recv#53` in arrival order. Each entry keeps the existing 1016-byte cap
and its own source ip and port, and `addr_out` reports the entry being read.

- **When the queue is full, drop the new arrival.** That matches Linux, and it keeps a reply that has already been
  queued.
- **Size:** even a depth of 4 closes the window taar hits.
- **Allocation:** the listener buffers are a boot pool, 8 × 1024 B allocated once by `udp_pool_init`
  (`kernel/core/net.cyr:458`), so that bind, unbind and the death release never touch the heap. A queue can keep
  that property by sizing the pool at boot: 8 listeners × 4 entries × 1 KB is 32 KB.

There is **no ABI change**: `#53`'s arguments and return values stay as they are. Only the number of unread
datagrams a listener holds changes.

`udp_unbind#54` already drops the pending datagram, so it would drop the whole queue. The legacy `net_udp_buf` path
(`net_recv_udp`) is single-consumer by design and can stay as it is.

## What taar does meanwhile

taar polls every 5 ms to keep the window narrow, and documents the limit in `src/socket.cyr`'s AGNOS header
(note 5). An eviction costs a slow or failed resolve, never a wrong answer. taar's roadmap carries the item and
points here.
