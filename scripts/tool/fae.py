#!/usr/bin/env python3
"""fae.py — pack an agnos ELF program as FAE, and check a FAE file (1.59.0).

FAE is AGNOS's own executable format; docs/development/proposals/2026-12-28-fae-executable-format.md is its design.
This is the host's independent copy of the rules in kernel/core/fae.cyr. It has no part in a build: the smoke packs its
programs with it, and it checks a file that cyrius or anything else has written.

    fae.py pack ELF FAE --name NAME --release VERSION [--dust FILE]
    fae.py check FAE [ELF]        exit 0 and a summary, or 1 and the rule that refused it; with ELF, the memory
                                  images must also be equal
"""
import argparse
import hashlib
import struct
import sys

BASE, PAGE, BIG, TOP, CAP, PART = 0x400000, 4096, 0x200000, 0x10000000, 0x1000000, 0x2000000
HEAD = '<4s11I'  # magic version head_len machine kind flags entry code data zero data_addr dust


def up(v, a):
    return (v + a - 1) // a * a


def sha(b):
    return hashlib.sha256(b).digest()


def segments(elf):
    entry, ph = struct.unpack_from('<QQ', elf, 24)
    n = struct.unpack_from('<H', elf, 56)[0]
    segs = [struct.unpack_from('<IIQQQQQQ', elf, ph + i * 56) for i in range(n)]
    segs = [s for s in segs if s[0] == 1]
    if elf[:4] != b'\x7fELF' or len(segs) != 2 or segs[0][1] != 5 or segs[1][1] != 6 or segs[0][3] != BASE:
        raise SystemExit('fae.py: not a two-segment agnos ELF (code at 0x400000, then data)')
    return entry, segs[0], segs[1]


def elf_image(elf):
    entry, c, d = segments(elf)
    return entry, elf[c[2]:c[2] + c[5]], d[3], elf[d[2]:d[2] + d[5]] + bytes(d[6] - d[5])


def build(code, data, zero, daddr, entry, name, release, machine=1, dust=b''):
    """A FAE file from its parts. `entry` is an offset into the code."""
    if len(name.encode()) > 31 or len(release.encode()) > 15:
        raise SystemExit('fae.py: a name has up to 31 bytes and a version up to 15')
    h = bytearray(PAGE)
    struct.pack_into(HEAD, h, 0, b'FAE\0', 1, 512, machine, 1, 0, entry,
                     len(code), len(data), zero, daddr, len(dust))
    h[64:160] = sha(code) + sha(data) + (sha(dust) if dust else bytes(32))
    h[160:192], h[192:208] = name.encode().ljust(32, b'\0'), release.encode().ljust(16, b'\0')
    f = bytes(h) + code
    f = f.ljust(up(len(f), PAGE), b'\0') + data
    return f.ljust(up(len(f), PAGE), b'\0') + dust if dust else f


def pack(elf, name, release, dust=b''):
    entry, c, d = segments(elf)
    code, data = elf[c[2]:c[2] + c[5]], elf[d[2]:d[2] + d[5]]
    return build(code, data, d[6] - d[5], d[3], entry - BASE, name, release, dust=dust)


def load(f, machine=1):
    """The memory image, or the name of the rule that refused the file."""
    if len(f) < PAGE:
        return 'short'
    magic, ver, hlen, mach, kind, flags, entry, cs, ds, zs, da, du = struct.unpack_from(HEAD, f, 0)
    if magic != b'FAE\0' or ver != 1 or hlen != 512:
        return 'format'
    if mach != machine or kind != 1:
        return 'machine'
    if flags or any(f[48:64]) or any(f[208:512]):
        return 'reserved'
    for text in (f[160:192], f[192:208]):
        if text[-1] or any(text[text.index(0):]):
            return 'text'
    if (du == 0) != (f[128:160] == bytes(32)):
        return 'dust'
    if entry >= cs:
        return 'entry'
    if da % BIG or da < BASE + cs or da + ds + zs > TOP:
        return 'address'
    at = up(PAGE + cs, PAGE)
    if at + ds > len(f):
        return 'short'
    if at + ds > CAP or ds + zs > PART:
        return 'large'
    code, data = f[PAGE:PAGE + cs], f[at:at + ds]
    if sha(code) != f[64:96]:
        return 'code hash'
    if sha(data) != f[96:128]:
        return 'data hash'
    return BASE + entry, code, da, data + bytes(zs)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest='cmd', required=True)
    p = sub.add_parser('pack')
    p.add_argument('elf')
    p.add_argument('fae')
    p.add_argument('--name', required=True)
    p.add_argument('--release', required=True)
    p.add_argument('--dust')
    c = sub.add_parser('check')
    c.add_argument('fae')
    c.add_argument('elf', nargs='?')
    a = ap.parse_args()
    if a.cmd == 'pack':
        elf = open(a.elf, 'rb').read()
        f = pack(elf, a.name, a.release, dust=open(a.dust, 'rb').read() if a.dust else b'')
        if load(f) != elf_image(elf):
            raise SystemExit('fae.py: the packed file does not load to the ELF image: ' + str(load(f))[:40])
        open(a.fae, 'wb').write(f)
        return 0
    f = open(a.fae, 'rb').read()
    r = load(f)
    if isinstance(r, str):
        print(f'{a.fae}: refused ({r})')
        return 1
    if a.elf and r != elf_image(open(a.elf, 'rb').read()):
        print(f'{a.fae}: loads, but not to the image of {a.elf}')
        return 1
    name = f[160:192].split(b'\0')[0].decode('ascii', 'replace')
    rel = f[192:208].split(b'\0')[0].decode('ascii', 'replace')
    signed = struct.unpack_from('<I', f, 512)[0]
    print(f'{a.fae}: {name} {rel}, code {len(r[1])}, data+zero {len(r[3])}, entry {r[0]:#x}, signatures {signed}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
