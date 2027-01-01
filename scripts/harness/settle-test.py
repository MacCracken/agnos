#!/usr/bin/env python3
# settle-test — the settings app on agnos: found in the launcher by what it is, and what is chosen in it is what the desktop
# shows and what is on the disk.
#
# "settings" and Enter in the launcher open settle. Right chooses the next theme, Tab and Right the other pointer, Tab and Down go to
# a picture and Enter takes it, Tab and Enter put the clock an hour back. Then the Leave panel turns the machine off.
#
# ⚠ THE POINTER CAME WITH settle 0.2.0: before it one Tab went from the themes to the pictures. A desktop before aethersafha 0.21.0 calls
# its line wrong and says so in a notice, but takes the others, so that this passes there as well.
#
# ⭐ JUDGED BY THE DESKTOP'S LOG, BY A PICTURE AND BY THE DISK: the desktop says which theme it read, the wallpaper's colours
# are on the screen where no window is, and debugfs reads the file off the ext2 image after the machine has stopped.
#
#     python3 scripts/harness/settle-test.py
#     AE_BIN=... SETTLE_BIN=... python3 scripts/harness/settle-test.py
# Exit: 0 PASS · 1 FAIL · 2 INCONCLUSIVE. Screenshots and the serial log: build/settle/
import os, re, socket, subprocess, sys, time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _deskshot import desktop_shot
from _qsock import qsock
from _siblings import sibling
from _freshness import refuse_stale_kernel
refuse_stale_kernel(ROOT)

ROOTFS = os.path.join(ROOT, "build/rootfs")
WORK = os.path.join(ROOT, "build/settle")
SEED, IMG, SER = (os.path.join(WORK, f) for f in ("seed", "agnos.img", "serial.log"))
MON = qsock(os.path.join(WORK, "agnos-settle.sock"))
AGNOS = os.path.join(ROOT, "build/agnos")
GNOBOOT = os.path.join(sibling("gnoboot", "GNOBOOT_ROOT"), "build/BOOTX64.EFI")
AE_BIN = os.environ.get("AE_BIN") or os.path.join(sibling("aethersafha", "AE_ROOT"), "build/aethersafha_agnos")
SETTLE = os.environ.get("SETTLE_BIN") or os.path.join(sibling("settle", "SETTLE_ROOT"), "build/settle-agnos")
PICTURE = "/verify-2560x1440.png"
DISK_MB, PART_OFFSET, PART_BLOCKS = 512, 34603008, 122880
EXT2_FEATURES = "^resize_inode,^dir_index,^ext_attr,^huge_file,^64bit,^metadata_csum"
SETTINGS = '# mine\ntheme = "mudra-dark"   # best\n'

def p(*a): print(*a, flush=True)
def sh(c): subprocess.run(c, shell=True, check=True)

for need in (AGNOS, GNOBOOT, ROOTFS + PICTURE, SETTLE, AE_BIN):
    if not os.path.exists(need):
        p("INCONCLUSIVE: missing", need); sys.exit(2)
OVMF = next((c for c in ("/usr/share/edk2/x64/OVMF_CODE.4m.fd", "/usr/share/OVMF/OVMF_CODE.fd") if os.path.exists(c)), None)
VARS = next((c for c in ("/usr/share/edk2/x64/OVMF_VARS.4m.fd", "/usr/share/OVMF/OVMF_VARS.fd") if os.path.exists(c)), None)
if OVMF is None or VARS is None: p("INCONCLUSIVE: no OVMF"); sys.exit(2)

subprocess.run(["rm", "-rf", WORK]); os.makedirs(WORK)
sh(f"cp -a {ROOTFS} {SEED}; cp {SETTLE} {SEED}/bin/settle; mkdir -p {SEED}/Pictures; mv {SEED}{PICTURE} {SEED}/Pictures/verify.png; cp {AE_BIN} {SEED}/bin/aethersafha; chmod +x {SEED}/bin/settle {SEED}/bin/aethersafha")
os.makedirs(SEED + "/.aethersafha", exist_ok=True)
open(SEED + "/.aethersafha/config.cyml", "w").write(SETTINGS)
sh(f"dd if=/dev/zero of={IMG} bs=1M count={DISK_MB} status=none")
sh(f"parted -s {IMG} mklabel gpt mkpart ESP fat32 1MiB 33MiB set 1 esp on mkpart agnos-fs ext2 33MiB 100%")
sh(f"sgdisk -t 2:8300 {IMG} >/dev/null")
sh(f"mformat -i {IMG}@@1048576 -F; mmd -i {IMG}@@1048576 ::EFI ::EFI/BOOT ::boot")
sh(f"mcopy -i {IMG}@@1048576 {GNOBOOT} ::EFI/BOOT/BOOTX64.EFI; mcopy -i {IMG}@@1048576 {AGNOS} ::boot/agnos")
sh(f"mkfs.ext2 -F -q -L AGNOS-SET -b 4096 -m 0 -O {EXT2_FEATURES} -d {SEED} -E offset={PART_OFFSET} {IMG} {PART_BLOCKS}")
sh(f"cp {VARS} {WORK}/vars.fd; chmod +w {WORK}/vars.fd; rm -rf {SEED}")

open(SER, "w").close()
def boot():
    return subprocess.Popen([
        "qemu-system-x86_64", "-machine", "q35", "-m", "2048M", "-cpu", "max", "-smp", "4",
        "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF}", "-drive", f"if=pflash,format=raw,file={WORK}/vars.fd",
        "-drive", f"file={IMG},format=raw,if=none,id=disk0", "-device", "nvme,drive=disk0,serial=AGNOS-ST",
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
    for ch in "aethersafha": hmp("sendkey " + ch, 0.1)
    key("ret", 0.5)
    if not wait("launcher ready", 60, 0): raise Stop("no desktop")
    time.sleep(2.0)
    for _ in range(5):
        m = len(ser())
        key("ctrl-f2")
        if "launcher opened" in ser()[m:]: break
    m = len(ser())
    for ch in "settings": key(ch, 0.7)
    key("ret")
    if not wait("setu client presented surface", 40, m): raise Stop("settle never presented")
    check("launching from the launcher:\nsettle\n" in ser()[m:], "\"settings\" and Enter in the launcher open settle")
    time.sleep(3.0)
    first = shot("1-settle")
    m = len(ser())
    key("right", 1.0)
    check(wait("the settings were read, the theme:\nshanta-dark", 20, m), "Right: the desktop is in the next theme")
    time.sleep(2.5)
    themed = shot("2-theme")
    for name in ("tab", "right"): key(name, 1.0)
    time.sleep(2.5)
    shot("3-pointer")
    # No picture, the way up, verify.png
    for name in ("tab", "down", "down"): key(name, 1.0)
    key("ret", 6.0)
    hung = shot("4-picture")
    w, h = first[0], first[1]
    far = [set(q[k:k + 3] for k in range(0, len(q), 3)) for q in (rows(i, w - 700, h - 300, 600, 200) for i in (first, themed, hung))]
    check(len(far[0]) == len(far[1]) == 1 and far[0] != far[1], "  its ground is another one, and nothing is on it")
    check(len(far[2]) > 8, "Enter on a picture: it is the wallpaper")
    key("tab", 1.0)
    key("ret", 4.0)
    shot("5-clock")
    off()

    part = WORK + "/part.ext2"
    sh(f"dd if={IMG} of={part} bs=4096 skip={PART_OFFSET // 4096} count={PART_BLOCKS} status=none")
    conf = subprocess.run(["debugfs", "-R", "cat /.aethersafha/config.cyml", part], capture_output=True, text=True).stdout
    want = SETTINGS.replace("mudra-dark", "shanta-dark") + 'pointer = "mark"\nwallpaper = "/Pictures/verify.png"\nutc-offset = "-01:00"\n'
    check(conf == want, "the file on the disk has all four, and the rest as it was: %r" % conf)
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
