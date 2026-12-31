#!/usr/bin/env python3
# remember-test — aethersafha on agnos remembers: is the desktop on the NEXT BOOT the one that was left?
#
# First start: the settings name a wallpaper and an offset. crab is opened and moved with Ctrl+F8 and Ctrl+F10, Ctrl+F3
# chooses a theme, and the Leave panel turns the machine off. Second start, from the same disk: crab is opened again.
#
# ⭐ JUDGED BY PICTURES AND BY THE DISK. crab's title bar has to be on the same pixels in the last picture before the machine
# went off and in the one after it, away from where a new window opens; and debugfs reads the two files off the ext2 image, after the
# machine has stopped.
#
#     python3 scripts/harness/remember-test.py
#     AE_BIN=... CRAB_BIN=... python3 scripts/harness/remember-test.py
# Exit: 0 PASS · 1 FAIL · 2 INCONCLUSIVE. Screenshots and the serial log: build/remember/
import os, re, socket, subprocess, sys, time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _deskshot import desktop_shot
from _qsock import qsock
from _siblings import sibling
from _freshness import refuse_stale_kernel
refuse_stale_kernel(ROOT)

ROOTFS = os.path.join(ROOT, "build/rootfs")
WORK = os.path.join(ROOT, "build/remember")
SEED, IMG, SER = (os.path.join(WORK, f) for f in ("seed", "agnos.img", "serial.log"))
MON = qsock(os.path.join(WORK, "agnos-remember.sock"))
AGNOS = os.path.join(ROOT, "build/agnos")
GNOBOOT = os.path.join(sibling("gnoboot", "GNOBOOT_ROOT"), "build/BOOTX64.EFI")
AE_BIN = os.environ.get("AE_BIN") or os.path.join(sibling("aethersafha", "AE_ROOT"), "build/aethersafha_agnos")
CRAB = os.environ.get("CRAB_BIN") or os.path.join(sibling("crab", "CRAB_ROOT"), "build/crab-agnos")
PICTURE = "/verify-2560x1440.png"
DISK_MB, PART_OFFSET, PART_BLOCKS = 512, 34603008, 122880
EXT2_FEATURES = "^resize_inode,^dir_index,^ext_attr,^huge_file,^64bit,^metadata_csum"
SETTINGS = '# mine\nwallpaper = "~%s"\nutc-offset = "-08:00"   # here\n' % PICTURE

def p(*a): print(*a, flush=True)
def sh(c): subprocess.run(c, shell=True, check=True)

for need in (AGNOS, GNOBOOT, ROOTFS + PICTURE, CRAB, AE_BIN):
    if not os.path.exists(need):
        p("INCONCLUSIVE: missing", need); sys.exit(2)
OVMF = next((c for c in ("/usr/share/edk2/x64/OVMF_CODE.4m.fd", "/usr/share/OVMF/OVMF_CODE.fd") if os.path.exists(c)), None)
VARS = next((c for c in ("/usr/share/edk2/x64/OVMF_VARS.4m.fd", "/usr/share/OVMF/OVMF_VARS.fd") if os.path.exists(c)), None)
if OVMF is None or VARS is None: p("INCONCLUSIVE: no OVMF"); sys.exit(2)

subprocess.run(["rm", "-rf", WORK]); os.makedirs(WORK)
sh(f"cp -a {ROOTFS} {SEED}; cp {CRAB} {SEED}/bin/crab; cp {AE_BIN} {SEED}/bin/aethersafha; chmod +x {SEED}/bin/crab {SEED}/bin/aethersafha")
os.makedirs(SEED + "/.aethersafha", exist_ok=True)
open(SEED + "/.aethersafha/config.cyml", "w").write(SETTINGS)
sh(f"dd if=/dev/zero of={IMG} bs=1M count={DISK_MB} status=none")
sh(f"parted -s {IMG} mklabel gpt mkpart ESP fat32 1MiB 33MiB set 1 esp on mkpart agnos-fs ext2 33MiB 100%")
sh(f"sgdisk -t 2:8300 {IMG} >/dev/null")
sh(f"mformat -i {IMG}@@1048576 -F; mmd -i {IMG}@@1048576 ::EFI ::EFI/BOOT ::boot")
sh(f"mcopy -i {IMG}@@1048576 {GNOBOOT} ::EFI/BOOT/BOOTX64.EFI; mcopy -i {IMG}@@1048576 {AGNOS} ::boot/agnos")
sh(f"mkfs.ext2 -F -q -L AGNOS-REM -b 4096 -m 0 -O {EXT2_FEATURES} -d {SEED} -E offset={PART_OFFSET} {IMG} {PART_BLOCKS}")
sh(f"cp {VARS} {WORK}/vars.fd; chmod +w {WORK}/vars.fd; rm -rf {SEED}")

open(SER, "w").close()
def boot():
    return subprocess.Popen([
        "qemu-system-x86_64", "-machine", "q35", "-m", "2048M", "-cpu", "max", "-smp", "4",
        "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF}", "-drive", f"if=pflash,format=raw,file={WORK}/vars.fd",
        "-drive", f"file={IMG},format=raw,if=none,id=disk0", "-device", "nvme,drive=disk0,serial=AGNOS-RM",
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

    def desktop(mark):
        # Boot to the shell, start the desktop, open crab from the launcher.
        if not wait("[ASSIST]", 120, mark): raise Stop("no shell prompt")
        time.sleep(2.0)
        key("ret", 1.0)
        for ch in "aethersafha": hmp("sendkey " + ch, 0.1)
        key("ret", 0.5)
        if not wait("launcher ready", 60, mark): raise Stop("no desktop")
        time.sleep(2.0)
        for _ in range(5):
            m = len(ser())
            key("ctrl-f2")
            if "launcher opened" in ser()[m:]: break
        key("down"); key("ret")
        if not wait("setu client presented surface", 40, mark): raise Stop("crab never presented")
        time.sleep(2.5)

    desktop(0)
    first = shot("1-first")
    check("the settings were read, the theme:\nmudra-dark" in ser(), "the desktop read its settings")
    for _ in range(4): key("ctrl-f8", 0.7)
    for _ in range(4): key("ctrl-f10", 0.7)
    key("ctrl-f3", 2.5)
    left = shot("2-left")
    mark = len(ser())
    off()
    qemu = boot()
    mon = connect()
    desktop(mark)
    again = shot("3-again")
    second = ser()[mark:]
    check("shanta-dark" in second, "after the next boot the theme is the one that was chosen")
    # crab: the first 380 px of its title bar, from (30, 50) on in the first picture and 160 px further right and down in the others.
    was, now = rows(left, 190, 210, 380, 30), rows(again, 190, 210, 380, 30)
    check(rows(first, 30, 50, 380, 30) != rows(left, 30, 50, 380, 30), "crab was moved away from where it opened")
    check(was == now, "crab opened again exactly where it was")
    check(rows(again, 30, 50, 380, 30) != rows(first, 30, 50, 380, 30), "  and not where a new window goes")
    w, h = again[0], again[1]
    far = [rows(i, w - 700, h - 300, 600, 200) for i in (first, left, again)]
    check(len(set(far[0][k:k + 3] for k in range(0, len(far[0]), 3))) > 8 and far[0] == far[1] == far[2], "the wallpaper is up each time")
    off()

    def cat(path):
        part = WORK + "/part.ext2"
        if not os.path.exists(part): sh(f"dd if={IMG} of={part} bs=4096 skip={PART_OFFSET // 4096} count={PART_BLOCKS} status=none")
        return subprocess.run(["debugfs", "-R", "cat " + path, part], capture_output=True, text=True).stdout
    conf, places = cat("/.aethersafha/config.cyml"), cat("/.aethersafha/places.cyml")
    check(conf == SETTINGS + 'theme = "shanta-dark"\n', "the settings file has the theme, and the rest as it was: %r" % conf)
    check('"crab" = [190, 210]\n' in places, "the places have crab where it was put: %r" % places)
    names = subprocess.run(["debugfs", "-R", "ls -p /.aethersafha", WORK + "/part.ext2"], capture_output=True, text=True).stdout
    check(sorted(l.split("/")[5] for l in names.splitlines() if l.count("/") > 5) == [".", "..", "config.cyml", "places.cyml"],
          "and no half-written file is beside them")
    fsck = subprocess.run(["e2fsck", "-fn", WORK + "/part.ext2"], capture_output=True, text=True)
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
