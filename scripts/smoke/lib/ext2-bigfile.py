#!/usr/bin/env python3
"""ext2-bigfile.py — the host half of scripts/smoke/ext2-bigfile-smoke.sh.

<fs> is a file system as e2fsprogs names it: a path, or `image?offset=BYTES`. debugfs is asked where a block is and the
block is read from the image here, so what is compared is what the medium holds.

  gen OUT N G                 the bytes of a file of generation G, N long (tests/bigfile's b_word)
  frag OUT BS COUNT G         COUNT data blocks, every second logical block, holes between: one extent each
  same FS PATH N G            PATH is N bytes and holds generation G, read with debugfs `cat`
  at FS PATH OFF N G          the same for N bytes at OFF, block by block through the block map (for a sparse file that
                              is larger than anyone wants to dump)
  depth FS PATH               the depth of PATH's extent tree (-1: not an extent file)
  deepen FS PATH              rebuild PATH (an extent file of at least 6 contiguous blocks) as a depth-5 tree, the most
                              the format allows: five of its blocks become the nodes and the sixth its one data block
  damage FS PATH              flip one byte of the first extent node below PATH's inode
Every command prints one line; exit 0 = yes, 1 = no, 2 = the check could not be made.
"""
import re
import struct
import subprocess
import sys

K = 0x9E3779B97F4A7C15
M64 = (1 << 64) - 1


def pattern(off, n, g):
    """n bytes of generation g at offset off (off a multiple of 8)."""
    first = off // 8
    words = (n + 7) // 8
    base = g * 0x0101010101010101
    return struct.pack("<%dQ" % words, *(((first + i + 1) * K + base) & M64 for i in range(words)))[:n]


def crc32c(crc, data):
    for b in data:
        crc = TABLE[(crc ^ b) & 0xFF] ^ (crc >> 8)
    return crc


TABLE = []
for _i in range(256):
    _c = _i
    for _k in range(8):
        _c = (_c >> 1) ^ 0x82F63B78 if _c & 1 else _c >> 1
    TABLE.append(_c)


def die(msg):
    print("CANNOT CHECK: " + msg)
    sys.exit(2)


def debugfs(fs, *cmds, write=False):
    args = ["debugfs"] + (["-w"] if write else []) + ["-f", "-", fs]
    r = subprocess.run(args, input="\n".join(cmds).encode() + b"\n", capture_output=True)
    return r.stdout.decode("utf-8", "replace")


class Fs:
    def __init__(self, fs):
        self.fs = fs
        m = re.match(r"(.*)\?offset=(\d+)$", fs)
        self.path, self.off = (m.group(1), int(m.group(2))) if m else (fs, 0)
        sb = self.raw(1024, 1024)
        if sb[56:58] != b"\x53\xef":
            die("no ext2 superblock in " + fs)
        self.bs = 1024 << struct.unpack_from("<I", sb, 24)[0]
        self.isz = struct.unpack_from("<H", sb, 88)[0]
        self.ipg = struct.unpack_from("<I", sb, 40)[0]
        ro, inc = struct.unpack_from("<I", sb, 100)[0], struct.unpack_from("<I", sb, 96)[0]
        self.csum = bool(ro & 0x400)
        self.seed = struct.unpack_from("<I", sb, 0x270)[0] if inc & 0x2000 else crc32c(0xFFFFFFFF, sb[0x68:0x78])

    def raw(self, at, n):
        with open(self.path, "rb") as f:
            f.seek(self.off + at)
            return f.read(n)

    def block(self, b):
        return self.raw(b * self.bs, self.bs)

    def put(self, b, data):
        assert len(data) == self.bs
        with open(self.path, "r+b") as f:
            f.seek(self.off + b * self.bs)
            f.write(data)

    def inode(self, path):
        out = debugfs(self.fs, "imap " + path, "stat " + path)
        m = re.search(r"located at block (\d+), offset 0x([0-9a-f]+)", out)
        i = re.search(r"Inode: (\d+)", out)
        if not m or not i:
            die(path + " is not there")
        at = int(m.group(1)) * self.bs + int(m.group(2), 16)
        return int(i.group(1)), self.raw(at, self.isz)

    def bmap(self, path, lblks):
        out = debugfs(self.fs, *["bmap %s %d" % (path, l) for l in lblks])
        got = [int(x) for x in re.findall(r"^(\d+)(?: \(uninit\))?$", out, re.M)]
        if len(got) != len(lblks):
            die("debugfs bmap answered %d of %d blocks of %s" % (len(got), len(lblks), path))
        return got

    def node_csum(self, ino, inode, node):
        tail = 12 + struct.unpack_from("<H", node, 4)[0] * 12
        c = crc32c(self.seed, struct.pack("<I", ino))
        c = crc32c(c, inode[100:104])
        return tail, crc32c(c, node[:tail])


def root_of(inode):
    if not struct.unpack_from("<I", inode, 32)[0] & 0x80000:
        return None
    return inode[40:100]


def cmd_gen(out, n, g):
    with open(out, "wb") as f:
        f.write(pattern(0, int(n), int(g)))
    return 0


def cmd_frag(out, bs, count, g):
    bs, count, g = int(bs), int(count), int(g)
    with open(out, "wb") as f:
        for i in range(count):
            f.seek(i * 2 * bs)
            f.write(pattern(i * 2 * bs, bs, g))
    return 0


def cmd_same(fs, path, n, g):
    n, g = int(n), int(g)
    r = subprocess.run(["debugfs", "-R", "cat " + path, fs], capture_output=True)
    want = pattern(0, n, g)
    if r.stdout == want:
        print("%s: %d bytes, generation %d" % (path, n, g))
        return 0
    bad = next((i for i, (a, b) in enumerate(zip(r.stdout, want)) if a != b), min(len(r.stdout), n))
    print("%s: %d bytes, want %d; first difference at %d" % (path, len(r.stdout), n, bad))
    return 1


def cmd_at(fs, path, off, n, g):
    off, n, g = int(off), int(n), int(g)
    f = Fs(fs)
    lblks = list(range(off // f.bs, (off + n - 1) // f.bs + 1))
    for l, p in zip(lblks, f.bmap(path, lblks)):
        lo, hi = max(off, l * f.bs), min(off + n, (l + 1) * f.bs)
        if p == 0:
            print("%s: block %d is a hole, want generation %d" % (path, l, g))
            return 1
        if f.block(p)[lo - l * f.bs:hi - l * f.bs] != pattern(lo, hi - lo, g):
            print("%s: logical block %d (on disk %d) is not generation %d" % (path, l, p, g))
            return 1
    print("%s: %d bytes at %d, generation %d, logical blocks %d-%d" % (path, n, off, g, lblks[0], lblks[-1]))
    return 0


def cmd_depth(fs, path):
    r = root_of(Fs(fs).inode(path)[1])
    print(-1 if r is None else struct.unpack_from("<H", r, 6)[0])
    return 0


def cmd_deepen(fs, path):
    f = Fs(fs)
    ino, inode = f.inode(path)
    if root_of(inode) is None:
        die(path + " is not an extent file")
    b = f.bmap(path, range(6))
    if b != list(range(b[0], b[0] + 6)):
        die(path + " does not start with 6 contiguous blocks")
    emax = (f.bs - 12) // 12
    f.put(b[5], f.block(b[0]))              # the file keeps its first block's contents
    for d in range(5):                      # b[0] is the node at depth 4, b[4] the leaf at depth 0
        node = bytearray(f.bs)
        struct.pack_into("<HHHHI", node, 0, 0xF30A, 1, emax, 4 - d, 0)
        if d < 4:
            struct.pack_into("<IIHH", node, 12, 0, b[d + 1], 0, 0)
        else:
            struct.pack_into("<IHHI", node, 12, 0, 1, 0, b[5])
        if f.csum:
            tail, c = f.node_csum(ino, inode, node)
            struct.pack_into("<I", node, tail, c)
        f.put(b[d], bytes(node))
    root = bytearray(60)
    struct.pack_into("<HHHHI", root, 0, 0xF30A, 1, 4, 5, 0)
    struct.pack_into("<IIHH", root, 12, 0, b[0], 0, 0)
    names = ["block[%s]" % (i if i < 12 else ("IND", "DIND", "TIND")[i - 12]) for i in range(15)]
    cmds = ["set_inode_field %s %s %d" % (path, n, w) for n, w in zip(names, struct.unpack("<15I", root))]
    debugfs(f.fs, *(cmds + ["set_inode_field %s size %d" % (path, f.bs)]), write=True)
    if bytes(root) != Fs(fs).inode(path)[1][40:100]:
        die("debugfs did not store the new root of " + path)
    print("%s: depth 5, nodes %d-%d, data block %d" % (path, b[0], b[4], b[5]))
    return 0


def cmd_damage(fs, path):
    f = Fs(fs)
    r = root_of(f.inode(path)[1])
    if r is None or struct.unpack_from("<H", r, 6)[0] == 0:
        die(path + " has no extent node below its inode")
    b = struct.unpack_from("<I", r, 16)[0]
    node = bytearray(f.block(b))
    node[20] ^= 0x10
    f.put(b, bytes(node))
    print("%s: extent node %d damaged" % (path, b))
    return 0


CMDS = {n[4:]: f for n, f in list(globals().items()) if n.startswith("cmd_")}
if len(sys.argv) < 2 or sys.argv[1] not in CMDS:
    print(__doc__)
    sys.exit(2)
sys.exit(CMDS[sys.argv[1]](*sys.argv[2:]))
