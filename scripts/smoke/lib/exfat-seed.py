#!/usr/bin/env python3
"""exfat-seed.py — put on a fresh exFAT volume what only another OS's driver writes, and read it back by the format's rules.

  seed  <image> <BIG.BIN>   BIG.BIN; HOSTDIR, a CONTIGUOUS (NoFatChain) directory of three clusters holding F000.TXT .. F099.TXT,
                            its FAT entries left as they are (0), as Linux and Windows leave them; HUGE.BIN, 4 GiB + 100
                            bytes long, contiguous, at the end of the volume.
  check <image>             "OK ..." / "BAD ..." lines: HOSTDIR's 130 names, GROW's 15, HUGE2.BIN's length, KEEP.TXT.

append-smoke.sh runs both. Reads follow the published format: a directory is as long as its DataLength says, and its clusters
are the FAT's unless its stream entry says NoFatChain. (Sector size 512; ASCII names of up to 15 characters.)
"""
import struct
import sys

HUGE = (4 << 30) + 100


class Vol:
    def __init__(self, path, mode):
        self.f = open(path, mode)
        b = self.rd(0, 512)
        assert b[3:11] == b"EXFAT   " and b[108] == 9
        self.fat, _, self.heap, self.count, self.root = struct.unpack_from("<IIIII", b, 80)
        self.bpc = 512 << b[109]

    def rd(self, off, n):
        self.f.seek(off)
        return self.f.read(n)

    def wr(self, off, d):
        self.f.seek(off)
        self.f.write(d)

    def at(self, c):
        return self.heap * 512 + (c - 2) * self.bpc

    def next(self, c):
        return struct.unpack("<I", self.rd(self.fat * 512 + c * 4, 4))[0]

    def chain(self, first, length, nfc):
        n = (length + self.bpc - 1) // self.bpc
        out, c = [], first
        for i in range(n):
            if not 2 <= c < self.count + 2:
                raise ValueError("cluster %d of %d is %d" % (i, n, c))
            out.append(c)
            c = c + 1 if nfc else self.next(c)
        return out

    def rootchain(self):
        out, c = [], self.root
        while 2 <= c < self.count + 2:
            out.append(c)
            c = self.next(c)
        return out

    def entries(self, clusters):
        d = b"".join(self.rd(self.at(c), self.bpc) for c in clusters)
        out, i = {}, 0
        while i + 32 <= len(d):
            t = d[i]
            if t == 0:
                break
            if t == 0x85:
                n = d[i + 1]
                s = d[i:i + 32 * (n + 1)]
                if csum(s) != struct.unpack_from("<H", s, 2)[0]:
                    raise ValueError("set checksum")
                st = s[32:64]
                nm = b"".join(s[64 + 32 * k + 2:96 + 32 * k] for k in range(n - 1)).decode("utf-16le")[:st[3]]
                out[nm] = (struct.unpack_from("<I", st, 20)[0], struct.unpack_from("<Q", st, 24)[0], (st[1] >> 1) & 1,
                           struct.unpack_from("<Q", st, 8)[0])
                i += 32 * (n + 1)
                continue
            i += 32
        return out, i // 32

    def take(self, first, n):
        """bits first .. first + n - 1 of the allocation bitmap"""
        for c in range(first, first + n):
            o = self.at(self.bitmap) + (c - 2) // 8
            if (c - 2) % 8 == 0 and first + n - c >= 8:
                run = (first + n - c) // 8
                self.wr(o, b"\xff" * run)
                return self.take(c + run * 8, first + n - c - run * 8)
            self.wr(o, bytes([self.rd(o, 1)[0] | 1 << (c - 2) % 8]))


def csum(s):
    k = 0
    for i, b in enumerate(s):
        if i not in (2, 3):
            k = (((k << 15) | (k >> 1)) & 0xFFFF) + b & 0xFFFF
    return k


def mkset(name, first, length, attr, flags):
    u = name.upper().encode("utf-16le")
    h = 0
    for b in u:
        h = (((h << 15) | (h >> 1)) & 0xFFFF) + b & 0xFFFF
    p = bytearray(32)
    p[0], p[1] = 0x85, 2
    struct.pack_into("<H", p, 4, attr)
    for o in (8, 12, 16):
        struct.pack_into("<I", p, o, 0x5A21_0000)
    st = bytearray(32)
    st[0], st[1], st[3] = 0xC0, flags, len(name)
    struct.pack_into("<H", st, 4, h)
    struct.pack_into("<Q", st, 8, length)
    struct.pack_into("<IQ", st, 20, first, length)
    s = p + st + b"\xc1\x00" + name.encode("utf-16le").ljust(30, b"\0")
    struct.pack_into("<H", s, 2, csum(s))
    return bytes(s)


def seed(path, big):
    v = Vol(path, "r+b")
    root = v.rd(v.at(v.root), v.bpc)
    end = next(i for i in range(0, len(root), 32) if root[i] == 0)
    bm = next(i for i in range(0, end, 32) if root[i] == 0x81)
    v.bitmap = struct.unpack_from("<I", root, bm + 20)[0]
    free = max(v.root, v.bitmap, 2 + (v.count + 7) // 8 // v.bpc + 64) + 8
    data = open(big, "rb").read()
    nb = (len(data) + v.bpc - 1) // v.bpc
    v.wr(v.at(free), data)
    hd = free + nb
    d = b"".join(mkset("F%03d.TXT" % i, 0, 0, 0x20, 0) for i in range(100))
    v.wr(v.at(hd), d.ljust(3 * v.bpc, b"\0"))
    nh = (HUGE + v.bpc - 1) // v.bpc
    hg = v.count + 2 - nh
    v.take(free, nb + 3)
    v.take(hg, nh)
    v.wr(v.at(v.root) + end, mkset("BIG.BIN", free, len(data), 0x20, 3) + mkset("HOSTDIR", hd, 3 * v.bpc, 0x10, 3)
         + mkset("HUGE.BIN", hg, HUGE, 0x20, 3))
    # Linux leaves the FAT entries of a NoFatChain allocation alone; a stale chain there must not be believed
    v.wr(v.fat * 512 + hd * 4, struct.pack("<I", 0xFFFFFFFF))


def check(path):
    v = Vol(path, "rb")
    r, _ = v.entries(v.rootchain())

    def say(good, what, got):
        print("%s %s%s" % ("OK" if good else "BAD", what, "" if good else ": " + str(got)))

    try:
        h = r["HOSTDIR"]
        e, _ = v.entries(v.chain(h[0], h[1], h[2]))
        want = {"F%03d.TXT" % i for i in range(130)}
        say(set(e) == want, "HOSTDIR has its 130 files", (h, len(e)))
    except (KeyError, ValueError) as x:
        say(False, "HOSTDIR", repr(x))
    try:
        g = r["GROW"]
        e, _ = v.entries(v.chain(g[0], g[1], g[2]))
        say(set(e) == {"F%03d.TXT" % i for i in range(45, 60)}, "GROW has the 15 files left in it", (g, sorted(e)))
    except (KeyError, ValueError) as x:
        say(False, "GROW", repr(x))
    b = r.get("HUGE2.BIN")
    say(b is not None and b[1] == HUGE and b[3] == HUGE and "HUGE.BIN" not in r, "HUGE2.BIN is 4 GiB + 100 bytes long", b)
    k = r.get("KEEP.TXT")
    t = v.rd(v.at(k[0]), k[1]) if k and k[1] < 100 else None
    say(t == b"k1\nk2\n", "KEEP.TXT has both lines", t)


if __name__ == "__main__":
    if sys.argv[1] == "seed":
        seed(sys.argv[2], sys.argv[3])
    else:
        check(sys.argv[2])
