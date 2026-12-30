#!/usr/bin/env python3
# leave-panel-test — aethersafha's Leave panel on agnos: does "Restart the machine" restart it, and "Power off" turn it off?
#
# The desktop comes up, crab is started from the launcher, Ctrl+Q opens the panel, Down and Enter choose. crab is told to
# close and is waited for, then the desktop asks the kernel (reboot#13).
#
# ⭐ THE ORACLES ARE OUTSIDE THE DESKTOP. QEMU says over QMP why the machine stopped: `guest-reset` for a restart and
# `guest-shutdown` for a soft-off; a kernel that only halted stops nothing, and this fails. Afterwards the ext2 superblock on
# the disk must say that it was put away cleanly.
#
#     python3 scripts/harness/leave-panel-test.py              # both, at the same time
#     AE_BIN=... CRAB_BIN=... python3 scripts/harness/leave-panel-test.py restart
# Exit: 0 PASS · 1 FAIL · 2 INCONCLUSIVE. Screenshots and the serial log: build/leave-panel-<which>/
import json, os, re, socket, subprocess, sys, time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _qsock import qsock
from _siblings import sibling
from _freshness import refuse_stale_kernel

WHICH = {"restart": (1, "Restart the machine", "guest-reset", "power: resetting"),
         "off": (2, "Power off", "guest-shutdown", "power: devices quiesced")}
which = sys.argv[1] if len(sys.argv) > 1 else None
if which is None:
    refuse_stale_kernel(ROOT)
    runs = [subprocess.Popen([sys.executable, os.path.abspath(__file__), w], stdout=subprocess.PIPE, text=True) for w in WHICH]
    outs = [r.communicate()[0] for r in runs]
    print("\n".join(outs))
    sys.exit(max(r.returncode for r in runs))
if which not in WHICH:
    print("usage: leave-panel-test.py [restart|off]"); sys.exit(2)
DOWNS, ROW, REASON, SAID = WHICH[which]

ROOTFS = os.path.join(ROOT, "build/rootfs")
WORK = os.path.join(ROOT, "build/leave-panel-" + which)
SEED, IMG, SER = (os.path.join(WORK, f) for f in ("seed", "agnos.img", "serial.log"))
MON = qsock(os.path.join(WORK, "agnos-leave-%s.sock" % which))
QMP = qsock(os.path.join(WORK, "agnos-leave-%s-qmp.sock" % which))
AGNOS = os.path.join(ROOT, "build/agnos")
GNOBOOT = os.path.join(sibling("gnoboot", "GNOBOOT_ROOT"), "build/BOOTX64.EFI")
AE_BIN = os.environ.get("AE_BIN") or os.path.join(sibling("aethersafha", "AE_ROOT"), "build/aethersafha_agnos")
CRAB = os.environ.get("CRAB_BIN") or os.path.join(sibling("crab", "CRAB_ROOT"), "build/crab-agnos")
DISK_MB, PART_OFFSET, PART_BLOCKS = 512, 34603008, 122880
EXT2_FEATURES = "^resize_inode,^dir_index,^ext_attr,^huge_file,^64bit,^metadata_csum"

def p(*a): print("[%s]" % which, *a, flush=True)
def sh(c): subprocess.run(c, shell=True, check=True)

for need in (AGNOS, GNOBOOT, ROOTFS, CRAB, AE_BIN):
    if not os.path.exists(need):
        p("INCONCLUSIVE: missing", need); sys.exit(2)
OVMF = next((c for c in ("/usr/share/edk2/x64/OVMF_CODE.4m.fd", "/usr/share/OVMF/OVMF_CODE.fd") if os.path.exists(c)), None)
VARS = next((c for c in ("/usr/share/edk2/x64/OVMF_VARS.4m.fd", "/usr/share/OVMF/OVMF_VARS.fd") if os.path.exists(c)), None)
if OVMF is None or VARS is None: p("INCONCLUSIVE: no OVMF"); sys.exit(2)

subprocess.run(["rm", "-rf", WORK]); os.makedirs(WORK)
sh(f"cp -a {ROOTFS} {SEED}; cp {CRAB} {SEED}/bin/crab; cp {AE_BIN} {SEED}/bin/aethersafha; chmod +x {SEED}/bin/crab {SEED}/bin/aethersafha")
sh(f"dd if=/dev/zero of={IMG} bs=1M count={DISK_MB} status=none")
sh(f"parted -s {IMG} mklabel gpt mkpart ESP fat32 1MiB 33MiB set 1 esp on mkpart agnos-fs ext2 33MiB 100%")
sh(f"sgdisk -t 2:8300 {IMG} >/dev/null")
sh(f"mformat -i {IMG}@@1048576 -F; mmd -i {IMG}@@1048576 ::EFI ::EFI/BOOT ::boot")
sh(f"mcopy -i {IMG}@@1048576 {GNOBOOT} ::EFI/BOOT/BOOTX64.EFI; mcopy -i {IMG}@@1048576 {AGNOS} ::boot/agnos")
sh(f"mkfs.ext2 -F -q -L AGNOS-LEAVE -b 4096 -m 0 -O {EXT2_FEATURES} -d {SEED} -E offset={PART_OFFSET} {IMG} {PART_BLOCKS}")
sh(f"cp {VARS} {WORK}/vars.fd; chmod +w {WORK}/vars.fd; rm -rf {SEED}")

def fs_state():
    # The ext2 superblock: its magic, and s_state (1 = unmounted cleanly).
    with open(IMG, "rb") as f:
        f.seek(PART_OFFSET + 1024 + 56)
        b = f.read(4)
    if b[:2] != b"\x53\xef": return "unreadable"
    return "clean" if b[2:4] == b"\x01\x00" else "in use"

open(SER, "w").close()
qemu = subprocess.Popen([
    "qemu-system-x86_64", "-machine", "q35", "-m", "2048M", "-cpu", "max", "-smp", "4",
    "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF}", "-drive", f"if=pflash,format=raw,file={WORK}/vars.fd",
    "-drive", f"file={IMG},format=raw,if=none,id=disk0", "-device", "nvme,drive=disk0,serial=AGNOS-LV",
    "-device", "qemu-xhci,id=xhci", "-device", "usb-kbd,bus=xhci.0", "-device", "usb-mouse,bus=xhci.0",
    "-serial", f"file:{SER}", "-display", "none", "-no-reboot",
    "-monitor", f"unix:{MON},server,nowait", "-qmp", f"unix:{QMP},server,nowait",
], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def ser():
    return open(SER, errors="replace").read().replace("\r", "")

def connect(path):
    for _ in range(120):
        try:
            c = socket.socket(socket.AF_UNIX); c.connect(path); return c
        except OSError: time.sleep(0.25)
    return None

def wait(text, secs, mark=0):
    t = time.time()
    while time.time() - t < secs:
        if text in ser()[mark:]: return True
        if qemu.poll() is not None: return text in ser()[mark:]
        time.sleep(0.2)
    return False

rc, fails = 2, []
def check(ok, what):
    p("PASS" if ok else "FAIL", what)
    if not ok: fails.append(what)

try:
    mon, qmp = connect(MON), connect(QMP)
    if mon is None or qmp is None: p("INCONCLUSIVE: no monitor"); sys.exit(2)
    mon.settimeout(0.3)
    qmp.sendall(b'{"execute":"qmp_capabilities"}\n')
    def hmp(line, settle):
        mon.sendall((line + "\n").encode()); time.sleep(settle)
        try:
            while mon.recv(65536): pass
        except OSError: pass
    # ⛔ A hold on every key: a press and its release between two frames leave only the release to be seen.
    def key(name, settle=0.9): hmp("sendkey %s 200" % name, settle)
    def typ(text):
        for ch in text: hmp("sendkey " + {"\n": "ret", " ": "spc", "-": "minus", "/": "slash", ":": "shift-semicolon"}.get(ch, ch), 0.1)
    def shot(name): hmp("screendump %s/%s.ppm" % (WORK, name), 1.2)

    if not wait("[ASSIST]", 120): p("INCONCLUSIVE: no shell prompt"); sys.exit(2)
    time.sleep(2.0)
    key("ret", 1.0)
    typ("aethersafha --utc-offset -08:00\n")
    if not wait("launcher ready", 60): p("INCONCLUSIVE: no desktop"); sys.exit(2)
    time.sleep(2.0)
    for _ in range(5):
        mark = len(ser())
        key("ctrl-f2")
        if "launcher opened" in ser()[mark:]: break
    key("down"); key("ret")
    if not wait("setu client presented surface", 40): p("INCONCLUSIVE: crab never presented"); sys.exit(2)
    time.sleep(2.0)
    shot("1-desktop")
    before = fs_state()
    mark = len(ser())
    key("ctrl-q", 2.0)
    check("the Leave panel is up (Ctrl+Q)" in ser()[mark:] and qemu.poll() is None, "Ctrl+Q asks, and the desktop runs on")
    shot("2-asked")
    for _ in range(DOWNS): key("down")
    shot("3-chosen")
    key("ret", 0)
    t0, reason, buf = time.time(), None, b""
    qmp.settimeout(1.0)
    while time.time() - t0 < 40 and reason is None:
        try: got = qmp.recv(65536)
        except socket.timeout: continue
        except OSError: break
        if not got: break
        buf += got
        for line in buf.split(b"\n"):
            try: ev = json.loads(line)
            except ValueError: continue
            if ev.get("event") == "SHUTDOWN": reason = ev["data"].get("reason")
    took = time.time() - t0
    log = ser()[mark:]
    check(re.search(r"told to close, before the machine stops:\n(?:.*\n)*?1\n", log) is not None, "crab was told to close")
    check("stopping the machine:" in log and ROW in log.split("stopping the machine:")[-1], "the desktop asked for: " + ROW)
    check(SAID in log and "did not stop" not in log, "the kernel did it (%s)" % SAID)
    check(reason == REASON, "QEMU: the machine stopped with %s, %.1f s after Enter" % (reason, took))
    check(took < 9.0, "  without waiting its ten seconds out: crab closed by itself")
    try: qemu.wait(timeout=10)
    except subprocess.TimeoutExpired: pass
    check(fs_state() == "clean", "the filesystem on the disk: %s while the desktop ran, %s now" % (before, fs_state()))
    rc = 1 if fails else 0
finally:
    if qemu.poll() is None: qemu.terminate()
    for f in (MON, QMP):
        try: os.unlink(f)
        except OSError: pass
p("verdict:", {0: "PASS", 1: "FAIL", 2: "INCONCLUSIVE"}[rc])
sys.exit(rc)
