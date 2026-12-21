#!/usr/bin/env python3
"""esp-trial.py — the body of scripts/smoke/esp-trial-smoke.sh: a new kernel is installed from agnos, tried once by
gnoboot, confirmed or forgotten, and no cut in between leaves a machine that cannot boot.

usage: esp-trial.py <kernel> <bootk binary> <gnoboot BOOTX64.EFI> <work dir> [case ...]
The contract is gnoboot docs/standards/handoff-protocol.md section 9; agnos's half is kernel/core/esp.cyr. Every boot is
real: OVMF, gnoboot, the kernel under test, tests/bootk as its first program. What the host then reads, it reads from the
medium with its own FAT reader (class Esp), which shares no code with agnos, gnoboot or mtools.
Exit 0 = all passed; 1 = a FAIL; 2 = a boot never reached any kernel it should have (VOID) and nothing failed.
"""
import hashlib
import os
import re
import shutil
import struct
import subprocess
import sys
import time

MB = 1048576
KERNEL, BOOTK, EFI, WORK = sys.argv[1:5]
ONLY = sys.argv[5:]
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
LIMIT = int(os.environ.get("QEMU_TIMEOUT", "60" if KVM else "240"))
passed = failed = void = 0


def ok(what):
    global passed
    passed += 1
    print("  PASS: " + what)


def bad(what, *detail):
    global failed
    failed += 1
    print("  FAIL: " + what)
    for d in detail:
        print("        " + str(d)[:300])


def want(cond, what, *detail):
    ok(what) if cond else bad(what, *detail)
    return cond


def run(*a, **k):
    r = subprocess.run(a, capture_output=True, **k)
    if r.returncode != 0 and not k.get("check") is False:
        raise SystemExit("  ERROR: %s: %s" % (" ".join(a), r.stderr.decode("utf-8", "replace")[-300:]))
    return r


# --- the kernels --------------------------------------------------------------------------------------------------------
A = open(KERNEL, "rb").read()
VER = re.search(rb"AGNOS kernel v(\d+\.\d+\.\d+)", A)
if not VER:
    raise SystemExit("  ERROR: no version banner in " + KERNEL)
VER = VER.group(1)


def version(digit):
    """The same kernel under another version of the same length: it boots, and its banner says which one it is. Only the last digit
    changes. Two characters were replaced until 1.58.0, whose patch number is one digit long: `1.5877` is no version."""
    v = VER[:-1] + digit
    return A.replace(VER, v), v.decode()


_d = [d for d in (b"7", b"8", b"9") if d != VER[-1:]]
B, VB = version(_d[0])
C, VC = version(_d[1])
VA = VER.decode()
_e = struct.unpack_from("<Q", A, 24)[0] - 0x100000
HANG = A[:_e] + b"\xeb\xfe" + A[_e + 2:]                    # passes every check, and loops at its first instruction
NAME = {hashlib.sha256(k).digest(): n for k, n in ((A, "A"), (B, "B"), (C, "C"), (HANG, "HANG"))}


# --- a FAT reader ---------------------------------------------------------------------------------------------------------
class Esp:
    def __init__(self, data):
        self.d = data
        u16, u32 = lambda o: struct.unpack_from("<H", data, o)[0], lambda o: struct.unpack_from("<I", data, o)[0]
        self.spc, res, nf, rootn = data[13], u16(14), data[16], u16(17)
        self.bits = 16 if u16(22) else 32
        spf = u16(22) or u32(36)
        self.tab, self.spf = res * 512, spf * 512
        self.root = (res + nf * spf) * 512
        self.data = self.root + rootn * 32
        self.rootcl = u32(44) if self.bits == 32 else 0
        raw = data[self.tab:self.tab + self.spf]
        self.fat = struct.unpack("<%d%s" % (len(raw) // (self.bits // 8), "H" if self.bits == 16 else "I"), raw)
        if self.bits == 32:
            self.fat = [x & 0x0FFFFFFF for x in self.fat]
        self.eoc = 0xFFF8 if self.bits == 16 else 0x0FFFFFF8
        self.copies_differ = nf == 2 and raw != data[self.tab + self.spf:self.tab + 2 * self.spf]
        self.notes = []
        self.files = {}
        boot = [e for e in self.entries(self.rootcl) if e[0] == b"BOOT       "]
        self.bootcl = boot[0][2] if boot else 0
        for n, long, c, size, attr in self.entries(self.bootcl) if boot else []:
            if n[:1] != b"." and not attr & 0x10:
                self.files[n] = (c, size, long)

    def chain(self, c):
        out = []
        while 2 <= c < self.eoc:
            if len(out) > len(self.fat) or self.fat[c] == 0:
                self.notes.append("a chain runs into a free cluster or a loop")
                break
            out.append(c)
            c = self.fat[c]
        return out

    def bytes_of(self, chain):
        s = self.spc * 512
        return b"".join(self.d[self.data + (c - 2) * s:self.data + (c - 1) * s] for c in chain)

    def entries(self, c):
        raw = self.bytes_of(self.chain(c)) if c else self.d[self.root:self.data]
        lfn, out = [], []
        for o in range(0, len(raw), 32):
            e = raw[o:o + 32]
            if e[0] == 0:
                break
            if e[0] == 0xE5:
                if lfn:
                    self.notes.append("a long name without its file")
                lfn = []
            elif e[11] & 0x3F == 0x0F:
                lfn.append(e)
            elif not e[11] & 8:
                long = b"".join(x[1:11] + x[14:26] + x[28:32] for x in reversed(lfn)).decode("utf-16-le").split("\0")[0]
                if lfn:
                    k = 0
                    for b in e[:11]:
                        k = ((k & 1) << 7 | k >> 1) + b & 0xFF
                    if any(x[13] != k for x in lfn):
                        self.notes.append("a long name that belongs to another file")
                out.append((e[:11], long, struct.unpack_from("<H", e, 26)[0] | struct.unpack_from("<H", e, 20)[0] << 16
                            & (0xFFFFFFFF if self.bits == 32 else 0xFFFF), struct.unpack_from("<I", e, 28)[0], e[11]))
                lfn = []
        if lfn:
            self.notes.append("a long name without its file")
        return out

    def content(self, name):
        if name not in self.files:
            return None
        c, size, _ = self.files[name]
        return self.bytes_of(self.chain(c))[:size]

    def kernels(self):
        """{'agnos': 'A', ...}: what each of gnoboot's names holds ('?': something else)."""
        return {n: NAME.get(hashlib.sha256(self.content(k)).digest(), "?") for n, k in NAMES.items() if k in self.files}

    def crossed(self):
        seen = {}
        for n, (c, _, _) in self.files.items():
            for x in self.chain(c):
                if x in seen:
                    return "%r and %r share cluster %d" % (seen[x], n, x)
                seen[x] = n
        return None


NAMES = {"agnos": b"AGNOS      ", "agnos.new": b"AGNOS   NEW", "agnos.try": b"AGNOS   TRY", "agnos.old": b"AGNOS   OLD",
         "agnos.tmp": b"AGNOS   TMP"}


# --- disks and boots ---------------------------------------------------------------------------------------------------------
class Disk:
    """One machine: a GPT disk with an ESP and an ext4 root whose first program is tests/bootk."""

    def __init__(self, case, kernels, new=None, esp_mb=40, bits=32, data_fat=False, fill=0, efi=True, secure_name=False):
        self.case, self.dir = case, os.path.join(WORK, case)
        shutil.rmtree(self.dir, ignore_errors=True)
        os.makedirs(self.dir + "/seed/bin")
        self.img, self.esp_mb = self.dir + "/disk.img", esp_mb
        self.efi = EFI
        esp = self.dir + "/esp.img"
        with open(esp, "wb") as f:
            f.truncate(esp_mb * MB)
        run("mkfs.fat", "-F", str(bits), esp)
        run("mmd", "-i", esp, "::EFI", "::EFI/BOOT", "::boot")
        if efi:
            run("mcopy", "-i", esp, EFI, "::EFI/BOOT/BOOTX64.EFI")
        for name, data in kernels.items():
            self.put_in(esp, name, data)
        if fill:                                            # leave `fill` bytes free
            free = int(re.search(r"([\d ]+) bytes free", run("mdir", "-i", esp, "::").stdout.decode()).group(1).replace(" ", ""))
            self.put_in(esp, "ballast", bytes(free - fill))
        parts = ["mklabel", "gpt", "mkpart", "ESP", "fat32", "1MiB", "%dMiB" % (1 + esp_mb), "set", "1", "esp", "on"]
        at, n = 1 + esp_mb, 2
        if data_fat:
            parts += ["mkpart", "data", "fat32", "%dMiB" % at, "%dMiB" % (at + 40)]
            dat, at, n = at, at + 40, 3
        self.root_mb = at
        parts += ["mkpart", "agnos-fs", "ext2", "%dMiB" % at, "%dMiB" % (at + 60)]
        with open(self.img, "wb") as f:
            f.truncate((at + 61) * MB)
        run("parted", "-s", self.img, *parts)
        run("sgdisk", "-t", "%d:8300" % n, self.img)
        self.poke(1, open(esp, "rb").read())
        if data_fat:
            run("sgdisk", "-t", "2:0700", self.img)
            with open(self.dir + "/data.img", "wb") as f:
                f.truncate(40 * MB)
            run("mkfs.fat", "-F", "32", "-n", "DATA", self.dir + "/data.img")
            self.poke(dat, open(self.dir + "/data.img", "rb").read())
        os.unlink(esp)
        shutil.copy(BOOTK, self.dir + "/seed/bin/agnsh")
        open(self.dir + "/seed/notes", "w").write("some notes, and no kernel among them\n" * 200)
        if new is not None:
            open(self.dir + "/seed/new", "wb").write(new)
        run("mkfs.ext4", "-F", "-q", "-b", "4096", "-m", "0", "-E", "lazy_itable_init=0,lazy_journal_init=0,offset=%d" % (at * MB),
            "-d", self.dir + "/seed", self.img, str(60 * MB // 4096))
        self.n = 0

    def put_in(self, esp, name, data):
        p = self.dir + "/f"
        open(p, "wb").write(data)
        run("mcopy", "-o", "-i", esp, p, "::boot/" + name)
        os.unlink(p)

    def poke(self, mb, data):
        with open(self.img, "r+b") as f:
            f.seek(mb * MB)
            f.write(data)

    def esp(self):
        with open(self.img, "rb") as f:
            f.seek(MB)
            return Esp(f.read(self.esp_mb * MB))

    def on_root(self, path, data):
        """(Re)place a file of the root file system, as a user of the machine would."""
        p = self.dir + "/f"
        open(p, "wb").write(data)
        subprocess.run(["debugfs", "-w", "-f", "-", "%s?offset=%d" % (self.img, self.root_mb * MB)],
                       input=("rm %s\nwrite %s %s\n" % (path, p, path)).encode(), capture_output=True)
        os.unlink(p)

    def on_esp(self, name, data):
        """What a tool on another system does: write a file into \\boot (None: delete it)."""
        e = "%s@@%d" % (self.img, MB)
        if data is None:
            run("mdel", "-i", e, "::boot/" + name)
        else:
            self.put_in(e, name, data)

    def boot(self, do, until="power: stopped", log_writes=False, limit=None, more=()):
        """Boot with the letters `do` for tests/bootk; run until the marker, or the limit. Returns a Boot."""
        global void
        self.on_root("/do", do.encode())
        self.n += 1
        log = "%s/boot%d.log" % (self.dir, self.n)
        drive = ["-drive", "file=%s,format=raw,if=none,id=d0" % self.img]
        if log_writes:
            self.wlog = self.dir + "/writes"
            self.base = self.dir + "/base.img"
            shutil.copyfile(self.img, self.base)
            drive = ["-blockdev", "node-name=d0,driver=blklogwrites,file.driver=file,file.filename=%s,log.driver=file,"
                     "log.filename=%s,log-append=off" % (self.img, self.wlog)]
        text = ""
        # A boot that never hands off is no result and is tried again from the same disk: gnoboot may have recorded a trial
        # by then. `gnoboot: fail @ EBS` is a FAIL unless the disk carries the old loader: gnoboot 0.9.0 and older gave up when
        # the firmware changed its memory map, and 0.10.0 asks again.
        pre = self.dir + "/pre.img"
        run("cp", "--sparse=always", self.img, pre)
        for attempt in range(6):
            if attempt:
                run("cp", "--sparse=always", pre, self.img)
            if log_writes:
                with open(self.wlog, "wb") as f:
                    f.truncate(1 << 30)
            shutil.copy(OVMF[1], self.dir + "/vars.fd")
            with open(log, "wb") as lf:
                q = subprocess.Popen(
                    ["qemu-system-x86_64", "-machine", "q35", "-m", "512M", *ACCEL, "-drive",
                     "if=pflash,format=raw,readonly=on,file=" + OVMF[0], "-drive", "if=pflash,format=raw,file=" + self.dir + "/vars.fd",
                     *drive, "-device", "nvme,drive=d0,serial=ESP-D0", *more, "-serial", "stdio", "-display", "none", "-no-reboot"],
                    stdout=lf, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
                end = time.time() + (limit or LIMIT)
                while time.time() < end and q.poll() is None:
                    text = open(log, "rb").read().decode("latin1")
                    if until in text or "fail @ EBS" in text or "Please select boot device" in text or "BootManagerMenuApp" in text:
                        break
                    time.sleep(0.2)
                time.sleep(0.3)
                q.kill()
                q.wait()
            text = open(log, "rb").read().decode("latin1")
            if "fail @ EBS" in text and self.efi != os.environ.get("ESP_OLD_EFI"):
                bad("[%s] boot %d: gnoboot stopped at ExitBootServices" % (self.case, self.n))
            if "handing off to kernel" in text and "fail @ EBS" not in text:
                break
        else:
            void += 1
            print("  VOID: [%s] boot %d never handed off" % (self.case, self.n))
        os.unlink(pre)
        return Boot(text)


class Boot:
    def __init__(self, text):
        self.text = text
        v = re.search(r"AGNOS kernel v(\d+\.\d+\.\d+)", text)
        self.ver = v.group(1) if v else None
        self.said = re.findall(r"BOOTK (\S+) (-?\d+)", text)

    def got(self, what):
        return [int(v) for k, v in self.said if k == what]

    def states(self):
        """op 0's words without bit 16 (this gnoboot does trials), which case_loader checks."""
        return [v & ~16 for v in self.got("state")]

    def line(self, s):
        return s in self.text


def holds(d, what, **names):
    """The ESP holds exactly these kernels under gnoboot's names (agnos="A", new="B", ...), and is whole."""
    e = d.esp()
    w = {("agnos" if k == "agnos" else "agnos." + k.rstrip("_")): v for k, v in names.items()}
    k = e.kernels()
    want(k == w, "[%s] %s: %s" % (d.case, what, ", ".join("%s=%s" % x for x in sorted(w.items()))), "found %s" % k)
    trouble = list(e.notes) + [x for x in [e.crossed(), "the two tables differ" if e.copies_differ else None] if x]
    esp = d.dir + "/esp.chk"
    open(esp, "wb").write(e.d)
    r = subprocess.run(["fsck.fat", "-n", esp], capture_output=True, text=True)
    os.unlink(esp)
    said = [x for x in r.stdout.splitlines()[1:] if x and "files," not in x and "Free cluster summary uninitialized" not in x
            and "Dirty bit" not in x and "unmounted" not in x and "Automatically removing" not in x]
    want(not trouble and not said, "[%s] %s: fsck.fat finds nothing" % (d.case, what), *(trouble + said))


TRIAL = "boot: this is a new kernel on its one trial"
CONFIRMED = "boot: this kernel came up and is the default now; the previous one is agnos.old"


# --- the cases -----------------------------------------------------------------------------------------------------------------
def case_cycle():
    """The ordinary life of two new kernels, and everything ring 3 must be refused."""
    d = Disk("cycle", {"agnos": A}, new=B)
    b = d.boot("wrni")
    want(b.ver == VA and b.states()[:1] == [0], "[cycle] an ordinary boot says state 0", b.said)
    want(b.got("esp-open-write") == [-1] and b.got("esp-unlink") == [-1] and b.got("esp-rename") == [-1],
         "[cycle] /mnt/fat is the boot partition: open for writing, unlink and rename are all -1", b.said)
    want([b.got(x) for x in ("bad-op", "bad-fd", "huge-fd", "console-fd", "dir-fd")] == [[-1]] * 5,
         "[cycle] a bad operation and four bad fds are -1", b.said)
    want(b.got("install-notes") == [-2], "[cycle] a file that is no kernel is -2", b.said)
    want(b.got("install") == [0] and b.states()[-1:] == [8] and not b.got("position"),
         "[cycle] the new kernel is installed: 0, state 8, the fd's position kept", b.said)
    holds(d, "after the install", agnos="A", new="B")
    b = d.boot("i")
    want(b.ver == VB and b.line(TRIAL) and b.states()[:1] == [1], "[cycle] the next boot is the new kernel, on trial: state 1", b.ver, b.said)
    want(b.got("install") == [-4], "[cycle] a trial that is not confirmed may not install: -4", b.said)
    want(b.line(CONFIRMED), "[cycle] its first program ended well, and the kernel confirmed itself")
    holds(d, "after the confirm", agnos="B", old="A")
    d.on_root("/new", C)
    b = d.boot("i")
    want(b.ver == VB and b.states()[:1] == [0] and not b.line(TRIAL), "[cycle] the boot after that is ordinary, on the new kernel", b.ver, b.said)
    want(b.got("install") == [0], "[cycle] which installs a third", b.said)
    holds(d, "with three", agnos="B", old="A", new="C")
    b = d.boot("pi")
    want(b.ver == VC and b.states()[:2] == [1, 4] and b.line(CONFIRMED),
         "[cycle] waiting for input confirms too: state 1, then 4", b.ver, b.said)
    want(b.got("install") == [0], "[cycle] and once confirmed it may install in the same boot", b.said)
    holds(d, "after the second confirm", agnos="C", old="B", new="C")


def case_hang():
    """A kernel that never gets anywhere is started once."""
    d = Disk("hang", {"agnos": A}, new=HANG)
    want(d.boot("i").got("install") == [0], "[hang] a kernel that will hang passes the checks and is installed")
    b = d.boot("", limit=15, until="AGNOS kernel v")
    want(b.ver is None and b.line("agnos.try, the new kernel, for its one trial"), "[hang] it is started, and says nothing", b.ver)
    holds(d, "the power is pulled", agnos="A", try_="HANG")
    d.on_root("/new", B)
    b = d.boot("i")
    want(b.ver == VA and b.states()[:1] == [0] and not b.line(CONFIRMED), "[hang] the old kernel comes back, and does not take the trial for its own", b.ver, b.said)
    want(b.got("install") == [0], "[hang] it installs another", b.said)
    holds(d, "the failed one is gone", agnos="A", new="B")
    b = d.boot("")
    want(b.ver == VB and b.line(CONFIRMED), "[hang] which is tried and confirmed", b.ver)
    holds(d, "afterwards", agnos="B", old="A")


def case_unconfirmed():
    """Up, but not far enough: the power goes before the confirm, or the first program fails."""
    for do, until, why in (("h", "BOOTK-HANG", "the power is pulled while its first program runs"),
                           ("x", "emergency shell", "its first program fails")):
        d = Disk("unconfirmed-" + do, {"agnos": A, "agnos.new": B})
        b = d.boot(do, until=until)
        want(b.ver == VB and b.states() == [1] and not b.line(CONFIRMED), "[unconfirmed] a trial: " + why, b.ver, b.said)
        holds(d, why, agnos="A", try_="B")
        b = d.boot("")
        want(b.ver == VA and b.states() == [0], "[unconfirmed] the next boot is the old kernel", b.ver, b.said)


def case_fallback():
    """\\boot\\agnos is damaged: agnos.old runs, is put back by the next install, and is never thrown away by a confirm."""
    d = Disk("fallback", {"agnos": A[:300000], "agnos.old": A}, new=B)
    b = d.boot("i")
    want(b.ver == VA and b.states()[:1] == [2] and b.line("boot: the default kernel was missing or damaged"),
         "[fallback] the kernel before it runs, and says so: state 2", b.ver, b.said)
    want(b.got("install") == [0] and b.states()[-1:] == [8], "[fallback] it installs: state 8", b.said)
    holds(d, "it is agnos again", agnos="A", new="B")
    b = d.boot("")
    want(b.ver == VB and b.line(CONFIRMED), "[fallback] the new one is tried and confirmed", b.ver)
    holds(d, "afterwards", agnos="B", old="A")
    d = Disk("fallback-trial", {"agnos": A[:300000], "agnos.old": A, "agnos.new": B})
    b = d.boot("")
    want(b.ver == VB and b.states() == [1] and b.line(CONFIRMED), "[fallback] a trial while agnos is damaged confirms", b.ver, b.said)
    holds(d, "agnos.old was the only good kernel, and is still there", agnos="B", old="A")


def case_layouts():
    """Other boot partitions: not the mounted FAT, FAT16, with long names, full, and another disk's."""
    d = Disk("data-fat", {"agnos": A}, new=B, data_fat=True)
    b = d.boot("i")
    want(b.got("install") == [0], "[layouts] a FAT data partition is mounted instead: the install still finds the boot partition", b.said)
    holds(d, "with a data partition", agnos="A", new="B")
    want(d.boot("").line(CONFIRMED), "[layouts] ... and so does the confirm")
    d = Disk("fat16", {"agnos": A}, new=B, bits=16, esp_mb=64)
    want(d.boot("i").got("install") == [0] and d.boot("").line(CONFIRMED), "[layouts] FAT16: installed and confirmed")
    holds(d, "on FAT16", agnos="B", old="A")

    d = Disk("long-names", {"agnos": A, "agnos.old": C}, new=B)
    long_names(d, {b"AGNOS      ": "agnos", b"AGNOS   OLD": "agnos.old"})
    want(all(f[2] for n, f in d.esp().files.items()), "[layouts] agnos and agnos.old have long names, as Linux writes them")
    want(d.boot("i").got("install") == [0] and d.boot("").line(CONFIRMED), "[layouts] long names: installed and confirmed")
    holds(d, "no long name is left behind", agnos="B", old="A")

    d = Disk("full", {"agnos": A}, new=B, fill=MB)
    before = d.esp()
    b = d.boot("i")
    want(b.got("install") == [-5], "[layouts] no room on the boot partition: -5", b.said)
    want(d.esp().d == before.d, "[layouts] ... and not one byte of it changed")

    d = Disk("nearly-full", {"agnos": A}, new=B, fill=len(B) // 512 * 512 + 4 * 512)
    before = d.esp()
    b = d.boot("i")
    want(b.got("install") == [-5] and d.esp().d == before.d, "[layouts] room for the kernel and 4 clusters: -5 too, the firmware's rename needs some", b.said)

    d = Disk("other-disk", {"agnos": C}, new=B, efi=False)
    stick = Disk("other-stick", {"agnos": A})
    b = d.boot("i", more=("-drive", "file=%s,format=raw,if=none,id=d1" % stick.img, "-device", "qemu-xhci", "-device",
                          "usb-storage,drive=d1,bootindex=0"))
    want(b.ver == VA and b.got("install") == [-3], "[layouts] started from a stick, the disk's own boot partition is left alone: -3", b.ver, b.said)
    holds(d, "the disk's own kernel", agnos="C")


def long_names(d, names):
    """Give files of \\boot the long-name entries Linux's vfat driver writes (it has no NT case bits)."""
    e = d.esp()
    out = b""
    for o in range(0, 4096, 32):
        x = e.bytes_of(e.chain(e.bootcl))[o:o + 32]
        if not x or x[0] == 0:
            break
        if x[:11] in names:
            k = 0
            for b in x[:11]:
                k = ((k & 1) << 7 | k >> 1) + b & 0xFF
            u = (names[x[:11]] + "\0").encode("utf-16-le").ljust(26, b"\xff")
            out += bytes([0x41]) + u[:10] + b"\x0f\0" + bytes([k]) + u[10:22] + b"\0\0" + u[22:26]
        out += x
    first = e.data + (e.chain(e.bootcl)[0] - 2) * e.spc * 512
    assert len(out) <= e.spc * 512, "the test directory does not fit its first cluster"
    with open(d.img, "r+b") as f:
        f.seek(MB + first)
        f.write(out.ljust(e.spc * 512, b"\0"))


def case_loader():
    """The gnoboot that started the machine: one that does trials, and one that does not (ESP_OLD_EFI)."""
    global EFI
    d = Disk("loader-new", {"agnos": A})
    b = d.boot("")
    want(b.got("state") == [16], "[loader] a gnoboot with trials says so: state 16", b.said)
    old = os.environ.get("ESP_OLD_EFI")
    if not old:
        print("  SKIP: [loader] no ESP_OLD_EFI=<a gnoboot without trials, 0.9.0 or older>: its refusal was NOT checked")
        return
    new, EFI = EFI, old
    d = Disk("loader-old", {"agnos": A}, new=B)
    EFI = new
    b = d.boot("i")
    want(b.got("state") == [0, 0] and b.got("install") == [-8] and b.line("this gnoboot tries no new kernels"),
         "[loader] under an older gnoboot the install is refused, and the log says why: -8", b.said)
    holds(d, "and nothing was written", agnos="A")


def case_cuts():
    """Every write an install and a confirm make, as the last one before the power goes."""
    plans = [("install", {"agnos": A, "agnos.old": C, "agnos.try": HANG}, "i", {"A"}),
             ("confirm", {"agnos": A, "agnos.old": C, "agnos.new": B}, "", {"A", "B"}),
             ("install-fallback", {"agnos": A[:300000], "agnos.old": A}, "i", {"A"}),
             ("confirm-fallback", {"agnos": A[:300000], "agnos.old": A, "agnos.new": B}, "", {"A", "B"})]
    for what, files, do, good in plans:
        d = Disk("cut-" + what, files, new=B)
        b = d.boot(do, log_writes=True)
        done = b.got("install") == [0] if do else b.line(CONFIRMED)
        if not want(done, "[cuts] %s: the whole of it works" % what, b.said):
            continue
        img = bytearray(open(d.base, "rb").read())
        lo, hi = MB, MB + d.esp_mb * MB
        f = open(d.wlog, "rb")
        _, _, n, ss = struct.unpack("<QQQI", f.read(28))
        at, cuts, worst, states, real = ss, 0, [], set(), []
        for _ in range(n):
            f.seek(at)
            sec, nr, fl, _ = struct.unpack("<QQQQ", f.read(32))
            at += ss
            if fl & 4 or nr == 0:
                continue
            data = f.read(nr * ss) if f.seek(at) or True else b""
            at += nr * ss
            o = sec * ss
            img[o:o + len(data)] = data
            if o + len(data) <= lo or o >= hi:
                continue
            e = None
            cuts += 1
            e = Esp(bytes(img[lo:hi]))
            k = e.kernels()
            start = k.get("agnos") if k.get("agnos", "?") != "?" else k.get("agnos.old")     # gnoboot's rule 1
            state = tuple(sorted(k.items()))
            if state not in states:
                states.add(state)
                real.append((state, bytes(img)))
            why = None
            if start not in good:
                why = "gnoboot would fall back to %s" % start
            elif k.get("agnos.new", "B") != "B":
                why = "agnos.new is there and is not the whole new kernel"
            elif e.notes:
                why = e.notes[0]
            elif e.crossed() and "agnos.try" not in k:
                why = e.crossed()
            if why:
                worst.append("write %d: %s (%s)" % (cuts, why, k))
        want(cuts > 10 and not worst, "[cuts] %s: after each of its %d writes to the boot partition a known good kernel starts, "
             "no name holds a broken file" % (what, cuts), *worst[:4])
        # and the machine agrees: one real boot from each different state of the four names
        agree, n_real = [], 0
        for state, image in real:
            k = dict(state)
            t = Disk.__new__(Disk)
            t.__dict__.update(d.__dict__)
            t.case, t.dir, t.n = d.case + "-real", d.dir + "/real", 0
            os.makedirs(t.dir, exist_ok=True)
            t.img = t.dir + "/disk.img"
            open(t.img, "wb").write(image)
            subprocess.run(["e2fsck", "-fy", "%s?offset=%d" % (t.img, t.root_mb * MB)], capture_output=True)
            b = t.boot("h", until="BOOTK-HANG")
            expect = {"A": VA, "B": VB, "C": VC}
            trial = "agnos.try" not in k and k.get("agnos.new") in expect
            w = expect[k["agnos.new"]] if trial else expect.get(k.get("agnos")) or expect.get(k.get("agnos.old"))
            n_real += 1
            if b.ver != w:
                agree.append("%s started %s, want %s" % (k, b.ver, w))
            os.unlink(t.img)
        want(not agree, "[cuts] %s: booted from each of the %d different states it passes through, each time the right kernel" % (what, n_real), *agree)
        for x in (d.wlog, d.base):
            os.unlink(x)


CASES = {"cycle": case_cycle, "hang": case_hang, "unconfirmed": case_unconfirmed, "fallback": case_fallback,
         "layouts": case_layouts, "loader": case_loader, "cuts": case_cuts}
if "agnos.try".encode("utf-16-le") not in open(EFI, "rb").read():
    print("  ERROR: %s knows no agnos.try: a gnoboot with trial boots is needed (0.10.0 or newer) — this gate measured NOTHING" % EFI)
    sys.exit(1)
print("  kernel %s; %s; %s" % (VA, "KVM" if KVM else "TCG", EFI))
for name in ONLY or CASES:
    print("\nCase %s: %s" % (name, CASES[name].__doc__.strip().splitlines()[0]))
    CASES[name]()
print("\n=== esp-trial-smoke: %d passed, %d failed, %d void ===" % (passed, failed, void))
if not failed:
    for c in os.listdir(WORK):
        p = os.path.join(WORK, c, "disk.img")
        if os.path.exists(p):
            os.unlink(p)
sys.exit(1 if failed else 2 if void else 0)
