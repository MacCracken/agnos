#!/usr/bin/env python3
"""jbd2-seed.py <partition image> <file> <lane> — a dirty journal for fs-hostile-smoke.sh.

The image is one ext4 file system (mkfs.ext4, its journal clean); <file> is a one-block file in it. Every transaction written
is descriptor + one data block + commit, CSUM_V3 as Linux stamps it, and its data block is the file's own block, filled with a
text naming the transaction — so what the file holds after the mount says which transactions were replayed, and that
nothing older came after them. Prints the text it must hold.

  stale   one transaction, followed in the log by a whole older one (the ring has gone round: magic, checksums, all right, and
          a smaller sequence number)
  many    100 transactions
  wrap    two transactions, the first over the end of the log: descriptor and data in its last two blocks, commit in the first
"""
import struct
import subprocess
import sys

MAGIC = 0xC03B3998
TAB = []
for _i in range(256):
    _c = _i
    for _ in range(8):
        _c = (_c >> 1) ^ 0x82F63B78 if _c & 1 else _c >> 1
    TAB.append(_c)


def crc(data, c=0xFFFFFFFF):
    for b in data:
        c = TAB[(c ^ b) & 255] ^ (c >> 8)
    return c


def debugfs(img, req):
    return subprocess.run(["debugfs", "-R", req, img], capture_output=True, text=True, check=True).stdout.split()


def main():
    img, name, lane = sys.argv[1:4]
    log = [int(x) for x in debugfs(img, "blocks <8>")]
    target = int(debugfs(img, "blocks " + name)[0])
    with open(img, "r+b") as f:
        bs = 4096
        f.seek(log[0] * bs)
        jsb = bytearray(f.read(1024))
        assert struct.unpack_from(">I", jsb, 0)[0] == MAGIC and struct.unpack_from(">I", jsb, 12)[0] == bs
        size, first, seq = struct.unpack_from(">III", jsb, 16)
        struct.pack_into(">I", jsb, 40, struct.unpack_from(">I", jsb, 40)[0] | 0x12)       # 64BIT | CSUM_V3
        jsb[80] = 4
        seed = crc(jsb[0x30:0x40])

        def put(blk, s, text):
            """Transaction s from log block blk (wrapped); the log block after it."""
            data = (text + "\n").encode().ljust(bs, b".")
            desc = bytearray(bs)
            struct.pack_into(">IIIIIII", desc, 0, MAGIC, 1, s, target, 8, 0, crc(data, crc(struct.pack(">I", s), seed)))
            struct.pack_into(">I", desc, bs - 4, crc(desc, seed))
            com = bytearray(bs)
            struct.pack_into(">III", com, 0, MAGIC, 2, s)
            struct.pack_into(">I", com, 16, crc(com, seed))
            for b in (desc, data, com):
                f.seek(log[blk] * bs)
                f.write(b)
                blk = blk + 1 if blk + 1 < size else first
            return blk

        start = first
        if lane == "stale":
            seq += 500
            put(put(first, seq, "newest"), seq - 200, "stale")
            last = "newest"
        elif lane == "many":
            b = first
            for i in range(100):
                b = put(b, seq + i, "tx %d" % i)
            last = "tx 99"
        elif lane == "wrap":
            start = size - 2
            put(put(start, seq, "over the end"), seq + 1, "after it")
            last = "after it"
        else:
            sys.exit("lane?")
        struct.pack_into(">II", jsb, 24, seq, start)
        struct.pack_into(">I", jsb, 252, 0)
        struct.pack_into(">I", jsb, 252, crc(jsb))
        f.seek(log[0] * bs)
        f.write(jsb)
        # the file system needs recovery, as an unclean stop leaves it
        f.seek(1024)
        sb = bytearray(f.read(1024))
        struct.pack_into("<I", sb, 96, struct.unpack_from("<I", sb, 96)[0] | 4)
        if struct.unpack_from("<I", sb, 100)[0] & 0x400:
            struct.pack_into("<I", sb, 0x3FC, crc(sb[:0x3FC]))
        f.seek(1024)
        f.write(sb)
    print(last)


main()
