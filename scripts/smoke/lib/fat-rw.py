#!/usr/bin/env python3
"""fat-rw.py — the body of scripts/smoke/fat-rw-smoke.sh: FAT and exFAT files written in place (kernel/core/secfile.cyr).

usage: fat-rw.py <kernel> <fatrw binary> <gnoboot BOOTX64.EFI> <work dir> [lane ...]
Lanes, two booted at a time:
  fat32  -smp 1   FAT32 with 512-byte clusters, exFAT with 4 KiB ones, 96 MiB each
  fat16  -smp 4   FAT16 with 4 KiB clusters, exFAT with 32 KiB ones
  cuts   -smp 1   a list of operations on small volumes with every disk write logged. The host then replays the log write by
                  write and looks at the volume after EACH: no file names a free cluster, no two share one, no byte that was
                  never written shows in a file, a file nobody touched is whole, and fsck repairs what is left to a clean volume.
Every free byte of every volume is 0xEE before the boot. The host reads the volumes with its own FAT and exFAT readers.
Exit 0 = all passed; 1 = a FAIL; 2 = a boot never reached the kernel (VOID) and nothing failed.
"""
import concurrent.futures
import importlib.util
import os
import re
import shutil
import struct
import subprocess
import sys
import threading
import time

MB = 1048576
KERNEL, PROG, EFI, WORK = sys.argv[1:5]
ONLY = sys.argv[5:]
HERE = os.path.dirname(os.path.abspath(__file__))
_s = importlib.util.spec_from_file_location("exfat_seed", HERE + "/exfat-seed.py")
xs = importlib.util.module_from_spec(_s)
_s.loader.exec_module(xs)
OVMF = next(((c, v) for c, v in [
    ("/usr/share/edk2/x64/OVMF_CODE.4m.fd", "/usr/share/edk2/x64/OVMF_VARS.4m.fd"),
    ("/usr/share/edk2-ovmf/x64/OVMF_CODE.4m.fd", "/usr/share/edk2-ovmf/x64/OVMF_VARS.4m.fd"),
    ("/usr/share/OVMF/OVMF_CODE.fd", "/usr/share/OVMF/OVMF_VARS.fd"),
    ("/usr/share/OVMF/OVMF_CODE_4M.fd", "/usr/share/OVMF/OVMF_VARS_4M.fd")] if os.path.exists(c) and os.path.exists(v)), None)
if not OVMF:
    print("  ERROR: OVMF not found — this gate measured NOTHING")
    sys.exit(1)
KVM = os.access("/dev/kvm", os.W_OK) and os.environ.get("SMOKE_KVM", "1") == "1"
ACCEL = ["-enable-kvm", "-cpu", "host"] if KVM else ["-cpu", "max"]
LIMIT = int(os.environ.get("QEMU_TIMEOUT", "600" if KVM else "1400"))
DENY = os.environ.get("SMOKE_INVARIANT_DENY", "PANIC")
MARKS = ("TABLE-RDWR TABLE-WRONLY TABLE-WRITE TABLE-SEEK TOUCH MODES TRUNC UNLINKED RENAMED INHERIT APPEND GAP PAST FRAG REUSE BIG "
         "MIDDLE SMALL EDGE FULL FULL-TAIL FULL-STRANGER STALE FULL-BACK FULL-GAP GAP-SHARED").split()
lock = threading.Lock()
passed = failed = void = 0


def say(line):
    with lock:
        print(line, flush=True)


def want(cond, what, *detail):
    global passed, failed
    with lock:
        if cond:
            passed += 1
            print("  PASS: " + what, flush=True)
        else:
            failed += 1
            print("  FAIL: " + what, flush=True)
            for d in detail:
                print("        " + str(d)[:400], flush=True)
    return bool(cond)


def run(*a, check=True):
    r = subprocess.run(a, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if check and r.returncode != 0:
        raise SystemExit("  ERROR: %s: %s" % (" ".join(a), r.stdout.decode("utf-8", "replace")[-300:]))
    return r


# --- the two readers -------------------------------------------------------------------------------------------------------
class Fat:
    """The root directory of a FAT16 / FAT32 volume in `d`."""
    tool = ("fsck.vfat", "-a")

    def __init__(self, d):
        self.d = d
        u16, u32 = lambda o: struct.unpack_from("<H", d, o)[0], lambda o: struct.unpack_from("<I", d, o)[0]
        res, nf, rootn = u16(14), d[16], u16(17)
        self.bpc, self.bits = d[13] * 512, 16 if u16(22) else 32
        spf = u16(22) or u32(36)
        rootat = (res + nf * spf) * 512
        self.data = rootat + rootn * 32
        self.count = ((u16(19) or u32(32)) * 512 - self.data) // self.bpc
        n = self.count + 2
        self.fat = [x & 0x0FFFFFFF for x in struct.unpack_from("<%dI" % n, d, res * 512)] if self.bits == 32 else \
            list(struct.unpack_from("<%dH" % n, d, res * 512))
        self.sys = self.chain(u32(44)) if self.bits == 32 else []
        raw = b"".join(bytes(d[self.at(c):self.at(c) + self.bpc]) for c in self.sys) or bytes(d[rootat:self.data])
        self.files = {}
        for o in range(0, len(raw), 32):
            e = raw[o:o + 32]
            if e[0] == 0:
                break
            if e[0] != 0xE5 and not e[11] & 8:
                name = e[:8].decode("latin1").rstrip() + "." + e[8:11].decode("latin1").rstrip()
                first = struct.unpack_from("<H", e, 26)[0] | (struct.unpack_from("<H", e, 20)[0] << 16 if self.bits == 32 else 0)
                self.files[name] = (self.chain(first) if first else [], struct.unpack_from("<I", e, 28)[0])

    def at(self, c):
        return self.data + (c - 2) * self.bpc

    def used(self, c):
        return self.fat[c] != 0

    def chain(self, c):
        out = []
        while 2 <= c < self.count + 2:
            out.append(c)
            if len(out) > self.count:
                raise ValueError("a chain that loops")
            c = self.fat[c]
            if c < 2:
                raise ValueError("a chain runs into a free cluster after %d" % out[-1])
        return out


class Exfat:
    """The root directory of an exFAT volume in `d`."""
    tool = ("fsck.exfat", "-y")

    def __init__(self, d):
        self.d = d
        self.f, _, heap, self.count, root = struct.unpack_from("<IIIII", d, 80)
        self.bpc, self.heap = 512 << d[109], heap * 512
        self.sys = self.chain(root, None, 0)
        raw = b"".join(bytes(d[self.at(c):self.at(c) + self.bpc]) for c in self.sys)
        self.files, i, self.torn = {}, 0, []
        while i + 32 <= len(raw) and raw[i]:
            t = raw[i]
            if t in (0x81, 0x82):
                first, length = struct.unpack_from("<IQ", raw, i + 20)
                ch = self.chain(first, length, 0)
                self.sys = self.sys + ch
                if t == 0x81:
                    self.bm = b"".join(bytes(d[self.at(c):self.at(c) + self.bpc]) for c in ch)
            if t == 0x85:
                n = raw[i + 1]
                s = raw[i:i + 32 * (n + 1)]
                st = s[32:64]
                name = b"".join(s[64 + 32 * k + 2:96 + 32 * k] for k in range(n - 1)).decode("utf-16le")[:st[3]]
                if xs.csum(s) != struct.unpack_from("<H", s, 2)[0]:
                    self.torn.append(name)
                else:
                    first, length = struct.unpack_from("<IQ", st, 20)
                    if struct.unpack_from("<Q", st, 8)[0] != length:
                        raise ValueError("%s: ValidDataLength is not DataLength" % name)
                    self.files[name] = (self.chain(first, length, (st[1] >> 1) & 1) if first else [], length)
                i += 32 * n
            i += 32

    def at(self, c):
        return self.heap + (c - 2) * self.bpc

    def used(self, c):
        return self.bm[(c - 2) // 8] >> ((c - 2) % 8) & 1

    def chain(self, c, length, nfc):
        out = []
        need = None if length is None else (length + self.bpc - 1) // self.bpc
        while (need is None or len(out) < need) and 2 <= c < self.count + 2:
            out.append(c)
            if len(out) > self.count:
                raise ValueError("a chain that loops")
            c = c + 1 if nfc else struct.unpack_from("<I", self.d, self.f * 512 + c * 4)[0]
        if need is not None and len(out) < need:
            raise ValueError("a chain of %d clusters for %d" % (len(out), need))
        return out


def content(v, name):
    ch, size = v.files[name]
    if len(ch) * v.bpc < size:
        raise ValueError("%s: %d clusters for %d bytes" % (name, len(ch), size))
    return b"".join(bytes(v.d[v.at(c):v.at(c) + v.bpc]) for c in ch)[:size]


def wrong(v):
    """What no cut may leave, or None."""
    owner = {c: "the root" for c in v.sys}
    for name, (ch, size) in v.files.items():
        for c in ch:
            if c in owner:
                return "%s and %s share cluster %d" % (owner[c], name, c)
            if not v.used(c):
                return "%s names the free cluster %d" % (name, c)
            owner[c] = name
        if b"\xee" in content(v, name):
            return "%s shows bytes nobody wrote, at %d of %d" % (name, content(v, name).index(b"\xee"), size)
    return None


# --- the volumes -----------------------------------------------------------------------------------------------------------
def fill_free(path, cls):
    """0xEE in every free cluster, and after the last byte of every file."""
    d = bytearray(open(path, "rb").read())
    v = cls(d)
    ee = b"\xee" * v.bpc
    mine = set(v.sys)
    for c in range(2, v.count + 2):
        if not v.used(c) and c not in mine:
            d[v.at(c):v.at(c) + v.bpc] = ee
    for ch, size in v.files.values():
        if ch and size % v.bpc:
            o = v.at(ch[-1])
            d[o + size % v.bpc:o + v.bpc] = ee[size % v.bpc:]
    open(path, "wb").write(d)


def make_fat(path, mib, bits, spc, files):
    with open(path, "wb") as f:
        f.truncate(mib * MB)
    run("mkfs.vfat", "-F", str(bits), "-s", str(spc), "-n", "FRWFAT", path)
    for name, data in files:
        open(path + ".tmp", "wb").write(data)
        run("mcopy", "-i", path, path + ".tmp", "::" + name)
    fill_free(path, Fat)


def make_exfat(path, mib, cluster, files):
    with open(path, "wb") as f:
        f.truncate(mib * MB)
    run("mkfs.exfat", "-c", str(cluster), "-L", "FRWEX", path)
    v = xs.Vol(path, "r+b")
    root = v.rd(v.at(v.root), v.bpc)
    end = next(i for i in range(0, len(root), 32) if root[i] == 0)
    bm = next(i for i in range(0, end, 32) if root[i] == 0x81)
    v.bitmap = struct.unpack_from("<I", root, bm + 20)[0]
    at = {}
    c = max(v.root, v.bitmap) + 8
    for name, data in reversed(files):                       # the first file is the last on the disk, with room behind it
        n = (len(data) + v.bpc - 1) // v.bpc
        v.wr(v.at(c), data)
        v.take(c, n)
        at[name] = c
        c += n
    v.wr(v.at(v.root) + end, b"".join(xs.mkset(name, at[name], len(data), 0x20, 3) for name, data in files))
    v.f.close()
    fill_free(path, Exfat)


FATAT = 100


def disk(d, fat_mib, ex_mib, cuts):
    """The boot disk: ESP, ext2 root, the two volumes. Returns its path."""
    seed = d + "/seed"
    os.makedirs(seed + "/bin", exist_ok=True)
    shutil.copy(PROG, seed + "/bin/agnsh")
    os.chmod(seed + "/bin/agnsh", 0o755)
    if cuts:
        open(seed + "/cuts", "w").write("x")
    img = d + "/disk.img"
    end = FATAT + fat_mib + ex_mib
    with open(img, "wb") as f:
        f.truncate((end + 1) * MB)
    run("parted", "-s", img, "mklabel", "gpt", "mkpart", "ESP", "fat32", "1MiB", "33MiB", "set", "1", "esp", "on",
        "mkpart", "agnos-fs", "ext2", "33MiB", "100MiB", "mkpart", "fatdata", "100MiB", "%dMiB" % (FATAT + fat_mib),
        "mkpart", "exdata", "%dMiB" % (FATAT + fat_mib), "%dMiB" % end)
    run("sgdisk", "-t", "2:8300", "-t", "3:0700", "-t", "4:0700", img)
    esp = img + "@@%d" % MB
    run("mformat", "-i", esp, "-F")
    run("mmd", "-i", esp, "::EFI", "::EFI/BOOT", "::boot")
    run("mcopy", "-i", esp, EFI, "::EFI/BOOT/BOOTX64.EFI")
    run("mcopy", "-i", esp, KERNEL, "::boot/agnos")
    run("mkfs.ext2", "-F", "-q", "-L", "AGNOS-FRW", "-b", "4096", "-m", "0", "-O", "^resize_inode,^dir_index,^metadata_csum,^64bit,^uninit_bg",
        "-d", seed, "-E", "offset=%d" % (33 * MB), img, str(67 * MB // 4096))
    for part, at in (("fat", FATAT), ("exfat", FATAT + fat_mib)):
        run("dd", "if=%s/%s.img" % (d, part), "of=" + img, "bs=1M", "seek=%d" % at, "conv=notrunc", "status=none")
    return img


def boot(d, img, smp, wlog=None):
    """Boot until the program is done. The text, or None when the kernel never started."""
    global void
    pre = d + "/pre.img"
    shutil.copyfile(img, pre)
    text = ""
    for attempt in range(6):
        if attempt:
            shutil.copyfile(pre, img)
        drive = ["-drive", "file=%s,format=raw,if=none,id=d0" % img]
        if wlog:
            with open(wlog, "wb") as f:
                f.truncate(1 << 30)
            drive = ["-blockdev", "node-name=d0,driver=blklogwrites,file.driver=file,file.filename=%s,log.driver=file,"
                     "log.filename=%s,log-append=off" % (img, wlog)]
        shutil.copy(OVMF[1], d + "/vars.fd")
        with open(d + "/serial.log", "wb") as lf:
            q = subprocess.Popen(
                ["qemu-system-x86_64", "-machine", "q35", "-m", "1024M", *ACCEL, "-smp", str(smp),
                 "-drive", "if=pflash,format=raw,readonly=on,file=" + OVMF[0], "-drive", "if=pflash,format=raw,file=%s/vars.fd" % d,
                 *drive, "-device", "nvme,drive=d0,serial=FAT-RW", "-serial", "stdio", "-display", "none", "-no-reboot"],
                stdout=lf, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
            end = time.time() + LIMIT
            while time.time() < end and q.poll() is None:
                text = open(d + "/serial.log", "rb").read().decode("latin1")
                if re.search(r"FRW-DONE.*\n|fail @ EBS|Please select boot device|BootManagerMenuApp|PANIC", text):
                    break
                time.sleep(0.2)
            time.sleep(0.3)
            q.kill()
            q.wait()
        text = open(d + "/serial.log", "rb").read().decode("latin1")
        if "handing off to kernel" in text and "fail @ EBS" not in text:
            os.unlink(pre)
            return text
    os.unlink(pre)
    with lock:
        void += 1
        print("  VOID: the kernel never started (%s)" % d)
    return None


def fsck(cls, path):
    """(repaired and clean, what the first pass said)"""
    r = run(cls.tool[0], cls.tool[1], path, check=False)
    n = run(cls.tool[0], "-n", path, check=False)
    return r.returncode in (0, 1) and n.returncode == 0, r.stdout.decode("latin1")


# --- the lanes -------------------------------------------------------------------------------------------------------------
UNIT = bytes((i * 7 + i // 256) & 255 for i in range(65536)) * 2


def pat(n, ph):
    ph &= 0xFFFF
    return (UNIT[ph:ph + 65536] * (n // 65536 + 1))[:n]


SIZE = 96                                    # MiB, each of the two volumes


def lane_whole(name, bits, spc, smp, cluster):
    d = WORK + "/" + name
    os.makedirs(d, exist_ok=True)
    make_fat(d + "/fat.img", SIZE, bits, spc, [])
    make_exfat(d + "/exfat.img", SIZE, cluster, [])
    img = disk(d, SIZE, SIZE, False)
    os.unlink(d + "/fat.img")
    os.unlink(d + "/exfat.img")
    text = boot(d, img, smp)
    if text is None:
        return
    for l in re.findall(r"FRW-(?:TIME|FAIL).*", text):
        say("    [%s] %s" % (name, l.strip()))
    ctl = re.search(r"FRW-TIME EXT2 write4m_ms=(\d+) read4m_ms=(\d+) v=0", text)
    want(ctl, "[%s] the yardstick: 4 MiB on the ext2 root of the same disk" % name)
    for fs in ("FAT", "EXFAT"):
        for m in MARKS:
            want("FRW-%s-%s-OK" % (fs, m) in text, "[%s] %s %s" % (name, fs, m))
        # A search or a walk that starts over every time costs the square of the size: 64 MiB took minutes. Beside ext2 on the
        # same disk at the same moment the host's load drops out. (Measured: a fifth of ext2's time a MiB, reads under half.)
        t = re.search(r"FRW-TIME %s write64m_ms=(\d+) read64m_ms=(\d+)" % fs, text)
        want(ctl and t and int(t.group(1)) < 16 * int(ctl.group(1)) and int(t.group(2)) < 32 * int(ctl.group(2)),
             "[%s] %s: 64 MiB at no more than ext2's time a MiB (reads: twice)" % (name, fs), t and t.group(0), ctl and ctl.group(0))
    want("FRW-DONE pass=%d fail=0" % (2 * len(MARKS)) in text, "[%s] the program finished, %d checks" % (name, 2 * len(MARKS)))
    bad = re.search(DENY, text)
    want(not bad, "[%s] no kernel invariant broke" % name, bad and bad.group(0))
    for fs, cls, at in (("FAT", Fat, FATAT), ("exFAT", Exfat, FATAT + SIZE)):
        part = "%s/%s.part" % (d, fs)
        run("dd", "if=" + img, "of=" + part, "bs=1M", "skip=%d" % at, "count=%d" % SIZE, "status=none")
        r = run(cls.tool[0], "-n", part, check=False)
        want(r.returncode == 0, "[%s] %s -n: clean" % (name, cls.tool[0]), r.stdout.decode("latin1")[-600:])
        try:
            v = cls(bytes(open(part, "rb").read()))
            why = None
            n = min(v.bpc + 100, 40000)
            exp = {"EDGE0.BIN": pat(v.bpc - 1, 11), "EDGE1.BIN": pat(v.bpc, 12), "EDGE2.BIN": pat(v.bpc + 1, 13), "FRAGA.BIN": pat(40 * n, 21),
                   "FRAGC.BIN": pat(100 * n, 23), "GAP.BIN": b"0123456789" + bytes(3145728 + 7) + b"END", "TAB.TXT": b"XYcdef"}
            for f, data in exp.items():
                if f not in v.files or content(v, f) != data:
                    why = why or "%s is not what was written" % f
            extra = set(v.files) - set(exp)
            chained = sum(1 for ch, _ in v.files.values() if ch != list(range(ch[0], ch[0] + len(ch)))) if v.files else 0
        except ValueError as e:
            why, extra, chained = str(e), (), 1
        want(not why and not extra, "[%s] %s on disk: %d files, byte for byte" % (name, fs, 7), why, extra)
        want(chained > 0, "[%s] %s on disk: a file is in pieces (or this lane proved nothing about them)" % (name, fs))
        os.unlink(part)
    os.unlink(img)


def low(n, ph):
    return bytes(97 + ((ph + i) & 0xFFFF) % 26 for i in range(n))


def tear(path, names):
    """Each of these sets must lie across two directory sectors; the last one gets the SetChecksum of another size."""
    v = xs.Vol(path, "r+b")
    base = v.at(v.root)
    root = v.rd(base, v.bpc)
    for name in names:
        at = root.index(name.encode("utf-16le").ljust(30, b"\0")) - 2 - 64
        if root[at] != 0x85 or at // 512 == (at + 64) // 512:
            raise SystemExit("  ERROR: %s's entry set does not lie across two sectors" % name)
    v.wr(base + at + 2, bytes([root[at + 2] ^ 0x5A]))
    v.f.close()


def lane_cuts():
    d = WORK + "/cuts"
    os.makedirs(d, exist_ok=True)
    files = {}
    for fs, bpc in (("fat", 512), ("exfat", 4096)):
        files[fs] = [("A.BIN", b"A" * (5 * bpc + 100)), ("B.BIN", b"B" * (3 * bpc + 1)), ("K2.BIN", b"K2 is renamed " * 60), ("GAP.BIN", b"0123456789"),
                     ("KEEP.BIN", b"KEEP is never touched " * (bpc // 10)), *[("F%d.BIN" % i, b"f%d" % i) for i in range(1, 5)],
                     ("X.BIN", b"X" * (bpc + 9)), *[("F%d.BIN" % i, b"f%d" % i) for i in range(5, 9)], ("T.BIN", b"T was torn")]
    make_fat(d + "/fat.img", 40, 32, 1, files["fat"])
    make_exfat(d + "/exfat.img", 16, 4096, files["exfat"])
    tear(d + "/exfat.img", ("X.BIN", "T.BIN"))
    img = disk(d, 40, 16, True)
    base = d + "/base.img"
    shutil.copyfile(img, base)
    text = boot(d, img, 1, d + "/writes")
    if text is None:
        return
    for fs, cls, bpc, at, mib in (("fat", Fat, 512, FATAT, 40), ("exfat", Exfat, 4096, FATAT + 40, 16)):
        say("    [cuts] " + " ".join(re.findall(r"FRW-CUTS %s .*" % fs.upper(), text)).strip())
        want("FRW-CUTS %s r=%d bpc=%d" % (fs.upper(), 12 * bpc + 143, bpc) in text, "[cuts] %s: every operation did what it said" % cls.tool[0][5:])
        lo, hi = at * MB, (at + mib) * MB
        with open(base, "rb") as f:
            f.seek(lo)
            vol = bytearray(f.read(hi - lo))
        keep = dict(files[fs])
        cuts, worst, torn, jobs, healed = 0, [], set(), [], False
        with open(d + "/writes", "rb") as f, concurrent.futures.ThreadPoolExecutor(4) as pool:
            _, _, n, ss = struct.unpack("<QQQI", f.read(28))
            pos = ss
            for _ in range(n):
                f.seek(pos)
                sec, nr, fl, _ = struct.unpack("<QQQQ", f.read(32))
                pos += ss
                if fl & 4 or nr == 0:
                    continue
                f.seek(pos)
                data = f.read(nr * ss)
                pos += nr * ss
                o = sec * ss - lo
                if o < 0 or o >= hi - lo:
                    continue
                vol[o:o + len(data)] = data
                cuts += 1
                try:
                    v = cls(vol)
                    why = wrong(v)
                    torn |= set(getattr(v, "torn", ()))
                    healed = "T.BIN" in v.files
                    for name in ("KEEP.BIN",) if not why else ():
                        if name not in v.files or content(v, name) != keep[name]:
                            why = "%s is not whole" % name
                    a = content(v, "A.BIN") if not why and "A.BIN" in v.files else None
                    if a is not None and (a[:bpc - 9] != keep["A.BIN"][:bpc - 9] or len(a) < 5 * bpc + 100):
                        why = "A.BIN lost what it had"
                    x = content(v, "X.BIN") if not why and "X.BIN" in v.files else keep["X.BIN"]
                    if x[:len(keep["X.BIN"])] != keep["X.BIN"]:
                        why = "X.BIN lost what it had"
                    if not why and not ("K2.BIN" in v.files or "K3.BIN" in v.files or getattr(v, "torn", ())):
                        why = "K2.BIN has neither name"
                except ValueError as e:
                    why = str(e)
                if why:
                    worst.append("write %d: %s" % (cuts, why))
                snap = "%s/%s-%d.cut" % (d, fs, cuts)
                open(snap, "wb").write(vol)

                # (fsck.exfat deletes a file whose set has a wrong checksum: T.BIN, until agnos has written it)
                def judge(path=snap, k=cuts, names=("KEEP.BIN", "A.BIN", "B.BIN", "GAP.BIN", "X.BIN", "F1.BIN") + (("T.BIN",) if healed else ())):
                    clean, said = fsck(cls, path)
                    w = None
                    if not clean:
                        w = "write %d: fsck does not end clean: %s" % (k, said[-300:])
                    else:
                        after = cls(open(path, "rb").read()).files
                        lost = [f for f in names if f not in after]
                        if lost or after["KEEP.BIN"][1] != len(keep["KEEP.BIN"]):
                            w = "write %d: fsck cost %s" % (k, lost or "KEEP.BIN")
                    os.unlink(path)
                    return w
                jobs.append(pool.submit(judge))
            fs_bad = [j.result() for j in jobs if j.result()]
        want(cuts > 30 and not worst, "[cuts] %s: after each of its %d writes no file names a free cluster, shares one, or shows a byte nobody wrote"
             % (cls.tool[0][5:], cuts), *worst[:5])
        want(cuts > 30 and not fs_bad, "[cuts] %s: fsck repairs every one of them, and costs no file" % cls.tool[0][5:], *fs_bad[:4])
        if fs == "exfat":
            want(torn == {"T.BIN"}, "[cuts] exfat: no entry set is ever half written, X.BIN's across two sectors included (T.BIN's was, before the boot)", torn)
            want(healed, "[cuts] exfat: a file whose set a cut had left half written is written to, and is whole again")
        try:
            v = cls(vol)
            a = bytearray(keep["A.BIN"] + low(3 * bpc + 7, 1))
            a[bpc - 9:3 * bpc - 9] = low(2 * bpc, 2)
            exp = {"A.BIN": bytes(a) + low(2 * bpc, 4) + low(100, 5), "B.BIN": low(bpc + 10, 6), "K3.BIN": keep["K2.BIN"], "KEEP.BIN": keep["KEEP.BIN"],
                   "X.BIN": keep["X.BIN"] + low(2 * bpc + 5, 8), "T.BIN": keep["T.BIN"] + low(10, 9), **{"F%d.BIN" % i: b"f%d" % i for i in range(1, 9)},
                   "GAP.BIN": b"0123456789" + bytes(3 * bpc - 10) + low(10, 7)}
            diff = [k for k in set(exp) | set(v.files) if k not in v.files or k not in exp or content(v, k) != exp[k]]
        except ValueError as e:
            diff = [str(e)]
        want(not diff, "[cuts] %s: the last state is exactly what the operations ask for" % cls.tool[0][5:], diff)
    for x in (img, base, d + "/writes", d + "/fat.img", d + "/exfat.img"):
        os.unlink(x)


LANES = {"fat32": lambda: lane_whole("fat32", 32, 1, 1, 4096), "fat16": lambda: lane_whole("fat16", 16, 8, 4, 32768), "cuts": lane_cuts}
print("  kernel %s; %s" % (KERNEL, "KVM" if KVM else "TCG"), flush=True)
with concurrent.futures.ThreadPoolExecutor(2) as ex:
    for fut in [ex.submit(LANES[n]) for n in ONLY or LANES]:
        fut.result()
print("\n=== fat-rw-smoke: %d passed, %d failed, %d void ===" % (passed, failed, void))
sys.exit(1 if failed else 2 if void else 0)
