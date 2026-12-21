#!/usr/bin/env python3
"""short-volume.py <ext2|fat|exfat|fatroot> <volume image> <MiB> — for fs-hostile-smoke.sh.

The volume was made longer than the <MiB> its partition will have. ext2 / fat / exfat: every block or cluster inside those MiB
is marked in use, so the first free one is past the partition's end, in whatever follows it. fatroot: the root directory's
first cluster is set past the end as well.
"""
import struct
import sys


def main():
    kind, img, mib = sys.argv[1], sys.argv[2], int(sys.argv[3])
    end = mib << 20
    with open(img, "r+b") as f:
        def rd(o, n):
            f.seek(o)
            return bytearray(f.read(n))

        def wr(o, b):
            f.seek(o)
            f.write(b)

        def bits(o, n):
            """bits 0 .. n - 1 of the bitmap at o"""
            wr(o, b"\xff" * (n // 8))
            if n % 8:
                wr(o + n // 8, bytes([rd(o + n // 8, 1)[0] | (1 << n % 8) - 1]))

        if kind == "ext2":
            bs = 1024 << struct.unpack_from("<I", rd(1024, 1024), 24)[0]
            assert bs == 4096
            bits(struct.unpack_from("<I", rd(bs, 32), 0)[0] * bs, end // bs)
            return
        b = rd(0, 512)
        if kind == "exfat":
            fat, _, heap, count, root = struct.unpack_from("<IIIII", b, 80)
            bpc = 512 << b[109]
            d = rd(heap * 512 + (root - 2) * bpc, bpc)
            bm = next(struct.unpack_from("<I", d, i + 20)[0] for i in range(0, bpc, 32) if d[i] == 0x81)
            bits(heap * 512 + (bm - 2) * bpc, (end - heap * 512) // bpc)
            return
        spc, res, nf = b[13], struct.unpack_from("<H", b, 14)[0], b[16]
        fsz, = struct.unpack_from("<I", b, 36)
        data = res + nf * fsz
        inside = (end // 512 - data) // spc
        if kind == "fatroot":
            struct.pack_into("<I", b, 44, inside + 2 + 100)
            wr(0, b)
            return
        for k in range(nf):
            o = (res + k * fsz) * 512
            t = rd(o, (inside + 2) * 4)
            for c in range(2, inside + 2):
                if t[c * 4:c * 4 + 4] == b"\0\0\0\0":
                    struct.pack_into("<I", t, c * 4, 0x0FFFFFFF)
            wr(o, t)


main()
