# 2026-12-21 — A closed connection goes on accepting its peer's data for 8 s, so a server does not learn that its client left

**Status:** ✅ FIXED in 1.58.0 (`kernel/core/net_tcp.cyr`: `tcp_close_locked`, the state-3 demux arm, `tcp_rx_free`).
Both asks as written, and one thing more: the FIN no longer advertises window 0, or a peer on the wire would only have
probed and still learned nothing for 8 s. Measured again with the table's method:

| | agnos 1.57.20 | agnos 1.58.0 | Linux 7.3 |
|---|---|---|---|
| Read everything (loopback) | 74 accepted, 8,136 ms | **1 accepted, 133 ms** (the second send) | 1, 121 ms |
| 5 bytes unread (loopback) | 74 accepted, 8,133 ms | **0 accepted, 20 ms** (the first send) | 0, 20 ms |
| Read everything (host peer, SLIRP) | 10.1 s | **0.2 s** | |
| 5 bytes unread (host peer, SLIRP) | 9.8 s | **0.1 s** | |

Gates: `sock-owner-smoke.sh` (`SOCK-CL-*`, ring 3), `tcp-rst-smoke.sh` cases R and U (from the host), `tcp-smoke.sh` arms
`closedata` / `closeunread`; `finboth`, `finfold`, `finretx` and `halfclose` unchanged. The epoll note stands for the
first row until the first send (a half-closed client looks the same, as on Linux); in the second the reset arrives with
the close, so epoll says EPOLLERR | EPOLLHUP at once.
*(Filed from thoth **0.56.4**. The roadmap already carries the kernel half, unslotted: "a held FIN slot discards and ACKs in-order data for up to 8 s, where
Linux would reset it". This gives it a consumer, a measurement and a second case.)*
**Checked against:** agnos **9973c772** (1.57.20), over loopback, under QEMU + KVM, `-smp 2`.
**Severity:** medium. No data is lost that anyone could have read. A server spends up to 8 s, and its upstream's work, on a client that has gone.

## What happens

After `sock_close`#50 the slot is a kernel-held FIN slot (state 3). Its demux arm (`kernel/core/net_tcp.cyr:1867`) consumes in-order data, discards it and ACKs it,
until `TCP_FINWAIT2_US` (8 s, `:99`) after the FIN is ACKed. Then the slot goes, and the next segment draws the reset that 1.57.17 added.

Measured: one end closes, the other then sends 100 bytes every 100 ms.

| | agnos: sends accepted | agnos: first refusal | Linux 7.3: sends accepted | Linux: first refusal |
|---|---|---|---|---|
| The closer had read everything | 74 (7,301 bytes) | 8,141 ms | 1 | 121 ms, the second send |
| The closer left 5 bytes unread | 74 (7,301 bytes) | 8,152 ms | 0 | 20 ms, the first send |

**The sender cannot tell from epoll either.** 20 ms after the close, `epoll_wait`#21 on its end answers `0x2005`: `EPOLLIN | EPOLLOUT | EPOLLRDHUP`. That is
also what a client that only finished sending looks like (`shutdown(SHUT_WR)`), and such a client still wants its reply.

RFC 9293 § 3.6.1 covers both rows: if CLOSE is called while received data is still pending, "or if new data is received after CLOSE is called, its TCP
implementation SHOULD send a RST to show that data was lost" (SHLD-3).

## What it costs

hoosh streams a model's reply to thoth. The operator presses Esc and thoth closes the connection. hoosh keeps relaying words into it, and keeps the
provider generating them, until a send fails. On agnos hoosh serves one request at a time
([ring 3 has no threads](2026-12-21-ring-3-has-no-threads-so-a-server-answers-one-client-at-a-time.md)), so thoth's next turn
waits: about 6 s after an Esc on a flowing reply, in five tries out of five.

## The ask

1. **In state 3, answer new data with a RST and release the slot.** New means the segment ends past RCV.NXT. A retransmit of bytes that were ACKed before the
   close still gets its ACK, and the peer's FIN keeps today's path. The shape is `tcp_rst_noconn`'s.
2. **In `tcp_close_locked` (`:1244`), if the receive ring still holds unread bytes, send the RST at once** in place of the FIN, and release the slot.

Linux does both (`tcp_rcv_state_process` in the FIN-WAIT states, and `tcp_close` with unread data).

**The known price:** a server that answers and closes while its client is still sending can have its reply cut off, because the reset overtakes it. Linux and the
BSDs accept that, and servers there read to the end first. It also frees a slot of the eight 8 s sooner.

## How to confirm it

The table's two rows: the second send, and the first, should fail. `tcp-rst-smoke.sh` has the shape for it. The both-sides close (M-FW2), a FIN folded
into a held segment (`finfold`) and a half-closed client that is still reading must stay as they are.
