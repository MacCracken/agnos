#!/usr/bin/env python3
# desktop-packages-test — a desktop program is a package: installed on agnos with ark, it is in the desktop's launcher, and starts.
#
# The disk has none of them. At the shell `ark install /p/<name>.ark` puts each into /usr/bin with its .desktop file, then the desktop
# starts, and a word and Enter in its launcher have to open each one. A package for Linux has to be refused, and leave nothing.
#
# ⛔ THE SAME PROGRAM ONCE. Until aethersafha 0.19.7 the launcher listed /bin/crab whether it was there or not, and "files" and Enter
# took that row, which starts nothing.
#
# ARKS is the folder that takumi builds in (default: arks/ in this test's own folder under build/), with the packages for both
# systems, made from zugot's recipes:
#     takumi build <recipes> -x --system agnos      -> $ARKS/out-agnos
#     takumi build <recipes> -x                     -> $ARKS/out
# WAD is DOOM's data, DOOM1.WAD (default: cyrius-doom's wad/). Without it DOOM is installed and not started.
#
#     ARKS=/tmp/takumi-build ARK_BIN=... AE_BIN=... python3 scripts/harness/desktop-packages-test.py
# Exit: 0 PASS · 1 FAIL · 2 INCONCLUSIVE. Screenshots and the serial log: build/desktop-packages/
import glob, os, re, socket, subprocess, sys, time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _deskshot import desktop_shot
from _qsock import qsock
from _siblings import sibling
from _freshness import refuse_stale_kernel
refuse_stale_kernel(ROOT)

ROOTFS = os.path.join(ROOT, "build/rootfs")
WORK = os.path.join(ROOT, "build/desktop-packages")
SEED, IMG, SER = (os.path.join(WORK, f) for f in ("seed", "agnos.img", "serial.log"))
MON = qsock(os.path.join(WORK, "agnos-pkgs.sock"))
AGNOS = os.path.join(ROOT, "build/agnos")
GNOBOOT = os.path.join(sibling("gnoboot", "GNOBOOT_ROOT"), "build/BOOTX64.EFI")
AE_BIN = os.environ.get("AE_BIN") or os.path.join(sibling("aethersafha", "AE_ROOT"), "build/aethersafha_agnos")
ARK = os.environ.get("ARK_BIN") or os.path.join(sibling("ark", "ARK_ROOT"), "build/ark_agnos")
ARKS = os.environ.get("ARKS") or os.path.join(WORK, "arks")
WAD = os.environ.get("WAD") or os.path.join(sibling("cyrius-doom", "DOOM_ROOT"), "wad/DOOM1.WAD")
# The package, its program, the word for it in the launcher, and its name there.
APPS = (("crab", "crab", "files", "Crab"), ("abacus", "abacus", "calc", "Abacus"), ("settle", "settle", "settings", "Settle"),
        ("puka", "puka", "terminal", "Puka"), ("jalwa", "jalwa", "media", "Jalwa"), ("thoth", "thoth", "agent", "Thoth"),
        ("cyrius-doom", "doom", "doom", "Cyrius DOOM"))
OTHER = "kii"                    # one for Linux, which must not install
def ark(out, name): return next(iter(sorted(glob.glob("%s/%s/%s-[0-9]*.ark" % (ARKS, out, name)))), "%s/%s/%s-*.ark" % (ARKS, out, name))
DISK_MB, PART_OFFSET, PART_BLOCKS = 512, 34603008, 122880
EXT2_FEATURES = "^resize_inode,^dir_index,^ext_attr,^huge_file,^64bit,^metadata_csum"

def p(*a): print(*a, flush=True)
def sh(c): subprocess.run(c, shell=True, check=True)

for need in (AGNOS, GNOBOOT, ARK, AE_BIN, ark("out", OTHER)) + tuple(ark("out-agnos", a[0]) for a in APPS):
    if not os.path.exists(need):
        p("INCONCLUSIVE: missing", need); sys.exit(2)
OVMF = next((c for c in ("/usr/share/edk2/x64/OVMF_CODE.4m.fd", "/usr/share/OVMF/OVMF_CODE.fd") if os.path.exists(c)), None)
VARS = next((c for c in ("/usr/share/edk2/x64/OVMF_VARS.4m.fd", "/usr/share/OVMF/OVMF_VARS.fd") if os.path.exists(c)), None)
if OVMF is None or VARS is None: p("INCONCLUSIVE: no OVMF"); sys.exit(2)

subprocess.run(["rm", "-rf", WORK]); os.makedirs(WORK)
sh(f"cp -a {ROOTFS} {SEED}; cp {ARK} {SEED}/bin/ark; mkdir -p {SEED}/p; cp {AE_BIN} {SEED}/bin/aethersafha; chmod +x {SEED}/bin/ark {SEED}/bin/aethersafha")
for a in APPS:
    sh(f"rm -f {SEED}/bin/{a[1]}; cp {ark('out-agnos', a[0])} {SEED}/p/{a[0]}.ark")
sh(f"rm -f {SEED}/bin/{OTHER}; cp {ark('out', OTHER)} {SEED}/p/other.ark")
if os.path.exists(WAD): sh(f"mkdir -p {SEED}/usr/share/games/doom; cp {WAD} {SEED}/usr/share/games/doom/doom1.wad")
sh(f"dd if=/dev/zero of={IMG} bs=1M count={DISK_MB} status=none")
sh(f"parted -s {IMG} mklabel gpt mkpart ESP fat32 1MiB 33MiB set 1 esp on mkpart agnos-fs ext2 33MiB 100%")
sh(f"sgdisk -t 2:8300 {IMG} >/dev/null")
sh(f"mformat -i {IMG}@@1048576 -F; mmd -i {IMG}@@1048576 ::EFI ::EFI/BOOT ::boot")
sh(f"mcopy -i {IMG}@@1048576 {GNOBOOT} ::EFI/BOOT/BOOTX64.EFI; mcopy -i {IMG}@@1048576 {AGNOS} ::boot/agnos")
sh(f"mkfs.ext2 -F -q -L AGNOS-PKG -b 4096 -m 0 -O {EXT2_FEATURES} -d {SEED} -E offset={PART_OFFSET} {IMG} {PART_BLOCKS}")
sh(f"cp {VARS} {WORK}/vars.fd; chmod +w {WORK}/vars.fd; rm -rf {SEED}")

open(SER, "w").close()
def boot():
    return subprocess.Popen([
        "qemu-system-x86_64", "-machine", "q35", "-m", "2048M", "-cpu", "max", "-smp", "4",
        "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF}", "-drive", f"if=pflash,format=raw,file={WORK}/vars.fd",
        "-drive", f"file={IMG},format=raw,if=none,id=disk0", "-device", "nvme,drive=disk0,serial=AGNOS-PK",
        "-device", "qemu-xhci,id=xhci", "-device", "usb-kbd,bus=xhci.0", "-device", "usb-mouse,bus=xhci.0",
        "-chardev", f"file,id=ser,path={SER},append=on", "-serial", "chardev:ser", "-display", "none",
        "-monitor", f"unix:{MON},server,nowait",
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

qemu, mon = boot(), None

def ser(): return open(SER, errors="replace").read().replace("\r", "")

def wait(text, secs, mark):
    t = time.time()
    while time.time() - t < secs:
        if text in ser()[mark:]: return True
        if qemu.poll() is not None: return text in ser()[mark:]
        time.sleep(0.2)
    return False

def ppm(name):
    b = open("%s/%s.ppm" % (WORK, name), "rb").read()
    q = b.split(b"\n", 3)
    w, h = map(int, q[1].split())
    return w, h, q[3]

def rows(img, x, y, w, h):
    return b"".join(img[2][3 * ((y + r) * img[0] + x):3 * ((y + r) * img[0] + x + w)] for r in range(h))

rc, fails = 2, []
def check(ok, what):
    p("PASS" if ok else "FAIL", what)
    if not ok: fails.append(what)

class Stop(Exception): pass

try:
    def connect():
        for _ in range(120):
            try:
                c = socket.socket(socket.AF_UNIX); c.connect(MON); c.settimeout(0.3); return c
            except OSError: time.sleep(0.25)
        raise Stop("no monitor")

    def off():
        # Out through the Leave panel: Up from its first choice is the last one, "Power off".
        key("ctrl-q", 1.5); key("up"); key("ret", 0)
        try: qemu.wait(timeout=30)
        except subprocess.TimeoutExpired: raise Stop("the machine did not turn off")

    mon = connect()
    def hmp(line, settle):
        mon.sendall((line + "\n").encode()); time.sleep(settle)
        try:
            while mon.recv(65536): pass
        except OSError: pass
    def key(name, settle=0.9): hmp("sendkey %s 200" % name, settle)
    def shot(name):
        # ⚠ The kernel's console may cover the desktop at just that moment (_deskshot.py). No other reason takes another picture.
        # Twelve tries: on a busy host one frame of the whole screen takes seconds here, and the console stays up as long.
        path = "%s/%s.ppm" % (WORK, name)
        if not desktop_shot(lambda: hmp("screendump " + path, 1.5), path, p, 12): raise Stop("no picture of the desktop")
        return ppm(name)

    if not wait("[ASSIST]", 120, 0): raise Stop("no shell prompt")
    time.sleep(2.0)
    key("ret", 1.0)
    def line(text):
        for ch in text: hmp("sendkey " + {"/": "slash", ".": "dot", " ": "spc", "-": "minus"}.get(ch, ch), 0.1)
        key("ret", 0.5)
    m = len(ser())
    line("run /bin/ark install /p/other.ark")
    check(wait("%s is for linux, and this install is for agnos" % OTHER, 60, m), "ark refuses a package for Linux")
    wait("[ASSIST]", 10, m)
    time.sleep(0.5)
    for n in [a[0] for a in APPS]:
        m = len(ser())
        line("run /bin/ark install /p/%s.ark" % n)
        check(wait("Installed %s " % n, 60, m), "ark installs %s" % n)
        wait("[ASSIST]", 10, m)
        time.sleep(0.5)
    line("aethersafha")
    if not wait("launcher ready", 60, 0): raise Stop("no desktop")
    time.sleep(2.0)
    def launcher():
        for _ in range(5):
            m = len(ser())
            key("ctrl-f2")
            if "launcher opened" in ser()[m:]: return
        raise Stop("the launcher never opened")
    launcher()
    shot("1-launcher")
    for _, prog, word, name in APPS:
        if prog == "doom" and not os.path.exists(WAD): p("     no", WAD, "- DOOM is not started"); continue
        m = len(ser())
        for ch in word: key(ch, 0.7)
        key("ret")
        # A program of 9 MB (jalwa) needs a minute to start here when the host is busy.
        up = wait("setu client presented surface", 150, m)
        check(up and "launching from the launcher:\n%s\n" % name in ser()[m:], "\"%s\" and Enter open %s" % (word, name))
        time.sleep(2.0)
        launcher()
    key("esc")
    shot("2-all")
    off()

    part = WORK + "/part.ext2"
    sh(f"dd if={IMG} of={part} bs=4096 skip={PART_OFFSET // 4096} count={PART_BLOCKS} status=none")
    def stat(path): return subprocess.run(["debugfs", "-R", "stat " + path, part], capture_output=True, text=True).stdout
    for n in [a[1] for a in APPS]:
        check(re.search(r"Mode:\s+0755", stat("/usr/bin/" + n)) is not None, "/usr/bin/%s is on the disk, and may be run" % n)
    check("Inode:" not in stat("/usr/bin/" + OTHER), "nothing of the package for Linux is")
    fsck = subprocess.run(["e2fsck", "-fn", part], capture_output=True, text=True)
    check(fsck.returncode == 0, "e2fsck finds nothing wrong with the disk")
    rc = 1 if fails else 0
except Stop as e:
    p("INCONCLUSIVE:", e)
finally:
    if qemu.poll() is None: qemu.terminate()
    try: os.unlink(MON)
    except OSError: pass
p("verdict:", {0: "PASS", 1: "FAIL", 2: "INCONCLUSIVE"}[rc])
sys.exit(rc)
