#!/usr/bin/env python3
# super-key-test — does the Super key reach a program on agnos, and does the desktop answer it?
#
# The kernel gets Super as two bits of the boot report's modifier byte and sends it on in the raw key ring (kbscan#42) as
# E0 5B or E0 5C, and E0 DB or E0 DC when it is let go. bhumi makes the usages 227 and 231 of it. Up to agnos 1.59.1 the
# kernel had no code for the two bits, and nothing arrived.
#
# AT THE SHELL. Super is tapped in the middle of a command, which has to run as if it had not been. Then bhumi's input-demo
# prints what bhumi_input_poll gives it, and each press has to come out as exactly the events named below. The arrow and the
# letters are the control: they pass on a kernel without Super too, so a run that fails on Super alone means Super.
#
# ON THE DESKTOP. One tap opens the launcher, the next one shuts it, Super+Q asks in the Leave panel, and once more quits.
# ⚠ It needs an aethersafha that knows a tap of Super. An older one is named before the machine starts, and nothing of
# this part is run then. ⛔ EACH KEY IS SENT ONCE: a tap toggles, so one sent until it is seen opens the launcher and shuts it.
#
#     (cd ../bhumi && cyrius build --agnos programs/input-demo.cyr build/input-demo-agnos)
#     python3 scripts/harness/super-key-test.py              # both parts, one boot
#     python3 scripts/harness/super-key-test.py shell        # the first part alone
#     DEMO_BIN=... AE_BIN=... SMOKE_KVM=0 python3 scripts/harness/super-key-test.py
# Exit: 0 PASS · 1 FAIL · 2 INCONCLUSIVE, also when the desktop is too old. The serial log: build/super-key/
import glob, os, re, socket, subprocess, sys, time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _invdeny import smoke_invariant_deny
from _qsock import qsock
from _siblings import sibling
from _freshness import refuse_stale, refuse_stale_kernel

which = sys.argv[1] if len(sys.argv) > 1 else "both"
if which not in ("shell", "both"):
    print("usage: super-key-test.py [shell]"); sys.exit(2)
refuse_stale_kernel(ROOT)

ROOTFS = os.path.join(ROOT, "build/rootfs")
WORK = os.path.join(ROOT, "build/super-key")
SEED, IMG, SER = (os.path.join(WORK, f) for f in ("seed", "agnos.img", "serial.log"))
MON = qsock(os.path.join(WORK, "agnos-super.sock"))
AGNOS = os.path.join(ROOT, "build/agnos")
GNOBOOT = os.path.join(sibling("gnoboot", "GNOBOOT_ROOT"), "build/BOOTX64.EFI")
BHUMI = sibling("bhumi", "BHUMI_ROOT")
DEMO = os.environ.get("DEMO_BIN") or os.path.join(BHUMI, "build/input-demo-agnos")
AE_BIN = os.environ.get("AE_BIN") or os.path.join(sibling("aethersafha", "AE_ROOT"), "build/aethersafha_agnos")
DISK_MB, PART_OFFSET, PART_BLOCKS = 512, 34603008, 122880
EXT2_FEATURES = "^resize_inode,^dir_index,^ext_attr,^huge_file,^64bit,^metadata_csum"
SAID_SHUT = "launcher shut (a tap of Super)"      # aethersafha's own line; one without it knows no tap

def p(*a): print(*a, flush=True)
def sh(c): subprocess.run(c, shell=True, check=True)

for need in (AGNOS, GNOBOOT, ROOTFS, DEMO) + ((AE_BIN,) if which == "both" else ()):
    if not os.path.exists(need):
        p("INCONCLUSIVE: missing", need); sys.exit(2)
if not os.environ.get("DEMO_BIN"):
    # An input-demo from before bhumi knew Super prints nothing for it, and the kernel would be blamed.
    refuse_stale(DEMO, glob.glob(os.path.join(BHUMI, "src/*.cyr")) + [os.path.join(BHUMI, "programs/input-demo.cyr"),
                 os.path.join(BHUMI, "cyrius.cyml")], "sources (bhumi)",
                 "(cd ../bhumi && cyrius build --agnos programs/input-demo.cyr build/input-demo-agnos)")
OVMF = next((c for c in ("/usr/share/edk2/x64/OVMF_CODE.4m.fd", "/usr/share/OVMF/OVMF_CODE.fd") if os.path.exists(c)), None)
VARS = next((c for c in ("/usr/share/edk2/x64/OVMF_VARS.4m.fd", "/usr/share/OVMF/OVMF_VARS.fd") if os.path.exists(c)), None)
if OVMF is None or VARS is None: p("INCONCLUSIVE: no OVMF"); sys.exit(2)
too_old = which == "both" and SAID_SHUT.encode() not in open(AE_BIN, "rb").read()
if too_old:
    p("THE DESKTOP IS TOO OLD:", AE_BIN)
    p("  it knows no tap of Super (aethersafha 0.19.8 and older do not). The part on the desktop is not run, only the shell's.")

subprocess.run(["rm", "-rf", WORK]); os.makedirs(WORK)
sh(f"cp -a {ROOTFS} {SEED}; cp {DEMO} {SEED}/bin/input-demo; chmod +x {SEED}/bin/input-demo")
if which == "both" and not too_old: sh(f"cp {AE_BIN} {SEED}/bin/aethersafha; chmod +x {SEED}/bin/aethersafha")
sh(f"dd if=/dev/zero of={IMG} bs=1M count={DISK_MB} status=none")
sh(f"parted -s {IMG} mklabel gpt mkpart ESP fat32 1MiB 33MiB set 1 esp on mkpart agnos-fs ext2 33MiB 100%")
sh(f"sgdisk -t 2:8300 {IMG} >/dev/null")
sh(f"mformat -i {IMG}@@1048576 -F; mmd -i {IMG}@@1048576 ::EFI ::EFI/BOOT ::boot")
sh(f"mcopy -i {IMG}@@1048576 {GNOBOOT} ::EFI/BOOT/BOOTX64.EFI; mcopy -i {IMG}@@1048576 {AGNOS} ::boot/agnos")
sh(f"mkfs.ext2 -F -q -L AGNOS-SUPER -b 4096 -m 0 -O {EXT2_FEATURES} -d {SEED} -E offset={PART_OFFSET} {IMG} {PART_BLOCKS}")
sh(f"cp {VARS} {WORK}/vars.fd; chmod +w {WORK}/vars.fd; rm -rf {SEED}")

kvm = os.access("/dev/kvm", os.W_OK) and os.environ.get("SMOKE_KVM", "1") == "1"
open(SER, "w").close()
qemu = subprocess.Popen([
    "qemu-system-x86_64", "-machine", "q35", "-m", "2048M", "-smp", "4",
    *(["-enable-kvm", "-cpu", "host"] if kvm else ["-accel", "tcg,thread=multi", "-cpu", "max"]),
    "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF}", "-drive", f"if=pflash,format=raw,file={WORK}/vars.fd",
    "-drive", f"file={IMG},format=raw,if=none,id=disk0", "-device", "nvme,drive=disk0,serial=AGNOS-SK",
    "-device", "qemu-xhci,id=xhci", "-device", "usb-kbd,bus=xhci.0", "-device", "usb-mouse,bus=xhci.0",
    "-serial", f"file:{SER}", "-display", "none", "-no-reboot",
    "-monitor", f"unix:{MON},server,nowait",
], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def ser():
    return open(SER, errors="replace").read().replace("\r", "")

def wait(text, secs, mark=0):
    t = time.time()
    while time.time() - t < secs:
        if text in ser()[mark:]: return True
        if qemu.poll() is not None: return text in ser()[mark:]
        time.sleep(0.1)
    return False

rc, fails = 2, []
def check(ok, what):
    p("PASS" if ok else "FAIL", what)
    if not ok: fails.append(what)

class Stop(Exception): pass

def at_the_shell(key, line):
    # The console takes E0 5B and E0 5C for no letter, and no part of one stays behind for the next key.
    for ch in "echo sup": key(ch)
    key("meta_l"); key("meta_r")
    m = len(ser())
    line("er-ok")
    check(wait("\nsuper-ok\n", 20, m), "a command typed around two taps of Super runs as it was typed")
    wait("[ASSIST]", 10, m)
    time.sleep(0.5)

    m = len(ser())
    line("run /bin/input-demo")
    if not wait("input-demo: press keys", 30, m): raise Stop("input-demo did not start")
    time.sleep(0.5)
    def events(m): return [(a == "down", int(u)) for a, u in re.findall(r"^  (down|up) +usage (\d+)$", ser()[m:], re.M)]
    # Two ends of a chord are let go in the order that QEMU has, which is no matter here.
    for name, want, what in (
            ("a", [(1, 4), (0, 4)], "a letter"),
            ("up", [(1, 82), (0, 82)], "an arrow, which has the prefix as well"),
            ("meta_l", [(1, 227), (0, 227)], "the left Super key: down 227, up 227"),
            ("b", [(1, 5), (0, 5)], "the letter after it is a plain one"),
            ("meta_r", [(1, 231), (0, 231)], "the right Super key: down 231, up 231"),
            ("meta_l-c", [(1, 227), (1, 6), (0, 6), (0, 227)], "Super+C: Super is down before the letter and let go once"),
            ("ctrl-meta_l", [(1, 224), (1, 227), (0, 224), (0, 227)], "Ctrl and Super together")):
        m = len(ser())
        key(name, 0)
        t = time.time()
        while time.time() - t < 5 and len(events(m)) < len(want): time.sleep(0.1)
        time.sleep(0.4)
        got = events(m)
        n = sum(w[0] for w in want)
        ok = got[:n] == want[:n] and sorted(got[n:]) == sorted(want[n:])
        check(ok, what if ok else "%s: %s" % (what, " ".join(("down" if d else "up") + " %d" % u for d, u in got) or "nothing arrived"))
    m = len(ser())
    key("esc")
    check(wait("input-demo: bye", 10, m), "Esc ends input-demo")
    wait("[ASSIST]", 10, m)
    time.sleep(0.5)

def on_the_desktop(key, line):
    m = len(ser())
    line("aethersafha")
    if not wait("launcher ready", 60, m): raise Stop("no desktop")
    time.sleep(2.0)
    m = len(ser())
    def said(text): return ser()[m:].count(text)
    key("meta_l", 0)
    up = wait("aethersafha: launcher opened", 15, m)
    check("aethersafha: key usage seen:\n227\n" in ser()[m:], "the desktop sees usage 227 (an old bhumi in it does not)")
    check(up, "a tap of Super opens the launcher")
    time.sleep(1.5)
    key("meta_l", 0)
    check(wait("aethersafha: " + SAID_SHUT, 15, m), "a second tap shuts it")
    time.sleep(1.5)
    check(said("launcher opened") == 1 and said(SAID_SHUT) == 1, "  and each of the two did one thing")
    key("meta_l-q", 0)
    check(wait("the Leave panel is up (Ctrl+Q)", 15, m), "Super+Q asks in the Leave panel")
    time.sleep(1.5)
    check(said("launcher opened") == 1, "  and letting go of Super after it is no tap")
    key("meta_l-q", 0)
    check(wait("quit on a key (Ctrl+Q", 15, m), "Super+Q once more quits")
    check(wait("[ASSIST]", 30, m), "the shell is back")

try:
    mon = None
    for _ in range(120):
        try:
            mon = socket.socket(socket.AF_UNIX); mon.connect(MON); mon.settimeout(0.05); break
        except OSError: mon = None; time.sleep(0.25)
    if mon is None: raise Stop("no monitor")
    # ⛔ A hold on every key: a press and its release between two frames of the desktop are one batch, and a slow machine
    # would then never be seen to hold a key.
    def key(name, settle=0.3):
        mon.sendall(("sendkey %s 150\n" % name.replace(" ", "spc").replace("/", "slash")).encode())
        time.sleep(0.2 + settle)
        try:
            while mon.recv(65536): pass
        except OSError: pass
    def line(text):
        for ch in text: key({" ": "spc", "-": "minus", "/": "slash"}.get(ch, ch), 0)
        key("ret", 0)
    p("QEMU with", "KVM" if kvm else "TCG", "- 4 CPUs")
    if not wait("[ASSIST]", 120): raise Stop("no shell prompt")
    p("kernel:", next(iter(re.findall(r"AGNOS kernel v\S+", ser())), "no banner"))
    time.sleep(1.5)
    key("ret", 1.0)                                # the first key of a session is not seen by the shell
    at_the_shell(key, line)
    if which == "both" and not too_old: on_the_desktop(key, line)
    bad = re.findall("^.*(?:%s|PANIC).*$" % smoke_invariant_deny(), ser(), re.M)
    check(not bad, "the kernel said nothing was wrong" if not bad else "the kernel said: " + bad[0])
    rc = 1 if fails else 2 if too_old else 0
except Stop as e:
    p("INCONCLUSIVE:", e)
finally:
    if qemu.poll() is None: qemu.terminate()
    try: qemu.wait(timeout=10)
    except subprocess.TimeoutExpired: qemu.kill()
    for f in (MON, IMG):
        try: os.unlink(f)
        except OSError: pass
if rc == 2 and too_old and not fails: p("the part at the shell passed; the desktop is too old for the other one, see above")
p("verdict:", {0: "PASS", 1: "FAIL", 2: "INCONCLUSIVE"}[rc])
sys.exit(rc)
