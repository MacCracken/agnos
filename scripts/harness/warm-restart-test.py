#!/usr/bin/env python3
# warm-restart-test — does agnos come back up after a warm restart?
#
# Boot to the shell, type `reboot`, and require the SECOND boot, in the same QEMU, to reach the shell too and to answer a
# typed command. A restart keeps the RAM: every page the kernel takes for zero at entry holds what the last boot left there.
# Then `reboot` once more, with the page tables made worse than any boot leaves them (THE PLANT), and the same again.
#
# ⛔ NO `-no-reboot` HERE. Nothing else here restarts the machine: with that option QEMU ends at the reset, and a panic on every
# second boot stayed unseen until 2026-12-29 (issues/archived/2026-12-29-a-warm-restart-panics-in-xhci-on-stale-page-tables.md).
#
# THE ORACLES:
#   - QMP says the machine was reset, once per `reboot`, and by the guest. One more is a restart loop, and fails.
#   - The next boot is read from the serial log AFTER the last one's end: its banner, then `[ASSIST]`.
#   - No line of SMOKE_INVARIANT_DENY (the kernel's panics and broken invariants) in any boot.
#   - A command typed at the new prompt is answered: the keyboard is on the xHCI controller, whose registers were mapped
#     through the tables this is about.
#   - THE PLANT: while the machine is paused right after the second reset, every entry 1..511 of the PML4 (0x1000) and the PDPT
#     (0x2000) is made to point at one marked page of free RAM. The kernel must not follow any of them: after the third boot the
#     page still holds its mark. This is what sees a remap that runs BEFORE pt_init has cleared the tables (the framebuffer's,
#     main.cyr): it writes into the last boot's page directory, and nothing visible comes of it.
# ⚠ THE CONDITION: the panic was in PML4[1] and up, so it needs a controller at 512 GB or higher. OVMF puts `qemu-xhci` there
# today. If a run finds it lower, the run proves nothing about that, and it says INCONCLUSIVE, not PASS.
#
#     sh scripts/build.sh && python3 scripts/harness/warm-restart-test.py
# Env: WR_SMP (default "1 4") · SMOKE_KVM (0 = TCG; KVM when /dev/kvm is writable) · GNOBOOT_ROOT / SIBLINGS_ROOT
# Exit: 0 PASS · 1 FAIL · 2 INCONCLUSIVE. Serial logs: build/warm-restart/serial-smp<N>.log
import json, mmap, os, re, socket, struct, subprocess, sys, time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _qsock import qsock
from _siblings import sibling
from _freshness import refuse_stale_kernel
from _invdeny import smoke_invariant_deny

WORK = os.path.join(ROOT, "build/warm-restart")
ROOTFS = os.path.join(ROOT, "build/rootfs")
AGNOS = os.path.join(ROOT, "build/agnos")
GNOBOOT = os.path.join(sibling("gnoboot", "GNOBOOT_ROOT"), "build/BOOTX64.EFI")
DISK_MB, PART_OFFSET, PART_BLOCKS = 256, 34603008, 49152
EXT2_FEATURES = "^resize_inode,^dir_index,^ext_attr,^huge_file,^64bit,^metadata_csum"
HIGH_BAR = 512 << 30                            # PML4[1] starts here
BOOT_SECS = 180
RAM = 2048 << 20
PLANT = 0x50000000                              # 1.25 GB: above what a boot to the shell takes, below what OVMF uses
MARK = struct.pack("<Q", 0x5AFE5AFE5AFE5AFE) * 512   # bit 0 clear: read as a table, it is empty, and gets written
DENY = re.compile(smoke_invariant_deny())

def p(*a): print(*a, flush=True)
def sh(c): subprocess.run(c, shell=True, check=True)

refuse_stale_kernel(ROOT)
for need in (AGNOS, GNOBOOT, ROOTFS):
    if not os.path.exists(need):
        p("INCONCLUSIVE: missing", need); sys.exit(2)
OVMF = next((c for c in ("/usr/share/edk2/x64/OVMF_CODE.4m.fd", "/usr/share/OVMF/OVMF_CODE.fd") if os.path.exists(c)), None)
VARS = next((c for c in ("/usr/share/edk2/x64/OVMF_VARS.4m.fd", "/usr/share/OVMF/OVMF_VARS.fd") if os.path.exists(c)), None)
if OVMF is None or VARS is None: p("INCONCLUSIVE: no OVMF"); sys.exit(2)

subprocess.run(["rm", "-rf", WORK]); os.makedirs(WORK)

def run(smp):
    img, ser_log = os.path.join(WORK, "agnos-smp%s.img" % smp), os.path.join(WORK, "serial-smp%s.log" % smp)
    mon_path = qsock(os.path.join(WORK, "agnos-wr-%s.sock" % smp))
    qmp_path = qsock(os.path.join(WORK, "agnos-wr-%s-qmp.sock" % smp))
    sh(f"dd if=/dev/zero of={img} bs=1M count={DISK_MB} status=none")
    sh(f"parted -s {img} mklabel gpt mkpart ESP fat32 1MiB 33MiB set 1 esp on mkpart agnos-fs ext2 33MiB 100%")
    sh(f"sgdisk -t 2:8300 {img} >/dev/null")
    sh(f"mformat -i {img}@@1048576 -F; mmd -i {img}@@1048576 ::EFI ::EFI/BOOT ::boot")
    sh(f"mcopy -i {img}@@1048576 {GNOBOOT} ::EFI/BOOT/BOOTX64.EFI; mcopy -i {img}@@1048576 {AGNOS} ::boot/agnos")
    sh(f"mkfs.ext2 -F -q -L AGNOS-WARM -b 4096 -m 0 -O {EXT2_FEATURES} -d {ROOTFS} -E offset={PART_OFFSET} {img} {PART_BLOCKS}")
    sh(f"cp {VARS} {WORK}/vars-smp{smp}.fd; chmod +w {WORK}/vars-smp{smp}.fd")
    open(ser_log, "w").close()
    kvm = os.access("/dev/kvm", os.W_OK) and (os.environ.get("SMOKE_KVM") or "1") == "1"
    cpu = ["-enable-kvm", "-cpu", "host"] if kvm else ["-cpu", "max"]
    qemu = subprocess.Popen(["qemu-system-x86_64", *cpu, "-machine", "q35,memory-backend=ram0", "-m", "2048M", "-smp", smp,
        "-object", f"memory-backend-memfd,id=ram0,size={RAM},share=on",
        "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF}", "-drive", f"if=pflash,format=raw,file={WORK}/vars-smp{smp}.fd",
        "-drive", f"file={img},format=raw,if=none,id=disk0", "-device", "nvme,drive=disk0,serial=AGNOS-WR",
        "-device", "qemu-xhci,id=xhci", "-device", "usb-kbd,bus=xhci.0",
        "-serial", f"file:{ser_log}", "-display", "none",
        "-monitor", f"unix:{mon_path},server,nowait", "-qmp", f"unix:{qmp_path},server,nowait",
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def ser(): return open(ser_log, errors="replace").read().replace("\r", "")
    def connect(path):
        for _ in range(120):
            try:
                c = socket.socket(socket.AF_UNIX); c.connect(path); return c
            except OSError: time.sleep(0.25)
        return None
    def wait(text, secs, mark=0):
        # True when `text` came; a panic ends the wait at once, and the deny check below names it.
        t = time.time()
        while time.time() - t < secs:
            log = ser()[mark:]
            if text in log: return True
            if "PANIC:" in log or qemu.poll() is not None: return False
            time.sleep(0.2)
        return False
    fails = []
    def check(ok, what):
        p("  PASS:" if ok else "  FAIL:", what)
        if not ok: fails.append(what)
    def void(why):
        p("  INCONCLUSIVE:", why); return 2

    def guest_ram():
        # The guest's RAM as this process sees it: QEMU's memfd. Under 2 GB on q35 the offset is the physical address.
        for n in os.listdir("/proc/%d/fd" % qemu.pid):
            path = "/proc/%d/fd/%s" % (qemu.pid, n)
            try:
                if "memory-backend-memfd" not in os.readlink(path): continue
                with open(path, "r+b") as f: return mmap.mmap(f.fileno(), RAM)
            except OSError: continue
        return None

    p(f"--- -smp {smp} ({'KVM' if kvm else 'TCG'}) ---")
    try:
        mon, qmp = connect(mon_path), connect(qmp_path)
        if mon is None or qmp is None: return void("no QEMU monitor")
        mon.settimeout(0.05); qmp.settimeout(0.2)
        qmp.sendall(b'{"execute":"qmp_capabilities"}\n')
        buf = b""
        def resets():
            # Every RESET event so far, as its reason (QEMU: `guest-reset` for one the machine asked for itself).
            nonlocal buf
            try:
                while True:
                    got = qmp.recv(65536)
                    if not got: break
                    buf += got
            except OSError: pass
            out = []
            for line in buf.split(b"\n"):
                try: ev = json.loads(line)
                except ValueError: continue
                if ev.get("event") == "RESET": out.append(ev["data"].get("reason"))
            return out
        def typ(text):
            for ch in text:
                mon.sendall(("sendkey %s 100\n" % {"\n": "ret", " ": "spc"}.get(ch, ch)).encode()); time.sleep(0.2)
                try:
                    while mon.recv(65536): pass
                except OSError: pass
        def bar(log):
            m = re.search(r"xhci: found at (\d+)", log)
            return int(m.group(1)) if m else 0

        if not wait("[ASSIST]", BOOT_SECS):
            if "PANIC:" in ser(): check(False, "the first boot reaches the shell"); return 1
            return void("the first boot never reached the shell")
        time.sleep(1.5)
        typ("\n")                               # the first key of a session is swallowed (README.md)
        time.sleep(0.5)
        if bar(ser()) < HIGH_BAR:
            return void("the xHCI controller is at 0x%x, under 512 GB: PML4[1] is not used, and this would prove nothing" % bar(ser()))
        early = len(resets())                   # OVMF may reset the machine itself before it boots anything
        ram = guest_ram()
        if ram is None: return void("QEMU's memfd was not found: nothing can be planted")

        def restart(which, nth, plant):
            # `reboot`, then the next boot up to a typed command. True when all of it came.
            at = len(ser())
            typ("reboot\n")
            t0 = time.time()
            while time.time() - t0 < 30 and len(resets()) < early + nth: time.sleep(0.05)
            if plant and len(resets()) >= early + nth:
                qmp.sendall(b'{"execute":"stop"}\n'); time.sleep(0.5)      # OVMF has seconds of work left before it loads anything
                ram[PLANT:PLANT + 4096] = MARK
                for table in (0x1000, 0x2000): ram[table + 8:table + 4096] = struct.pack("<Q", PLANT | 3) * 511
                qmp.sendall(b'{"execute":"cont"}\n')
            got = resets()[early + nth - 1:]
            check(got == ["guest-reset"], "`reboot` restarts the machine (QEMU: %s)" % (got or "no reset"))
            if not got: return False
            # The boot starts at its own banner: what the one before still had to say comes first.
            came = wait("AGNOS kernel v", BOOT_SECS, at)
            check(came, "the kernel starts again")
            if not came: return False
            mark = ser().index("AGNOS kernel v", at)
            up = wait("[ASSIST]", BOOT_SECS, mark)
            check(up, "the %s boot reaches the shell" % which)
            if not up: return False
            check(bar(ser()[mark:]) >= HIGH_BAR, "  with the xHCI controller at 512 GB or higher again (0x%x)" % bar(ser()[mark:]))
            time.sleep(1.5)
            typ("\n"); time.sleep(0.5)
            at = len(ser())
            typ("version\n")
            up = wait("agnoshi ", 20, at)
            check(up, "  and answers a command typed at it")
            return up

        if restart("second", 1, False) and restart("third", 2, True):
            now = ram[PLANT:PLANT + 4096]
            hit = [i // 8 for i in range(0, 4096, 8) if now[i:i + 8] != MARK[:8]]
            check(not hit, "it followed none of the entries planted in the PML4 and the PDPT" + (
                ": it wrote %d words into the page they name, the first 0x%x at +0x%x" % (
                    len(hit), struct.unpack("<Q", now[hit[0] * 8:hit[0] * 8 + 8])[0], hit[0] * 8) if hit else ""))
            check(len(resets()) == early + 2, "two restarts, not a loop (%d)" % (len(resets()) - early))
        denied = [ln for ln in ser().split("\n") if DENY.search(ln)]
        check(not denied, "no panic and no broken invariant in any boot" + "".join("\n        " + ln.strip() for ln in denied[:4]))
        return 1 if fails else 0
    finally:
        if qemu.poll() is None:
            qemu.terminate()
            try: qemu.wait(timeout=10)
            except subprocess.TimeoutExpired: qemu.kill()
        for f in (mon_path, qmp_path, img):
            try: os.unlink(f)
            except OSError: pass

rcs = [run(s) for s in (os.environ.get("WR_SMP") or "1 4").split()]
rc = 1 if 1 in rcs else max(rcs)
p("warm-restart-test:", {0: "PASS", 1: "FAIL", 2: "INCONCLUSIVE"}[rc])
sys.exit(rc)
