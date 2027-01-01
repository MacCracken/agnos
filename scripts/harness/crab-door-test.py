#!/usr/bin/env python3
# crab-door-test — CAN A POINTER REVEAL THE MENU ROW, AND CLOSE IT AGAIN?
#
# ⭐⭐ WHAT THIS EXISTS TO PROVE. crab 0.9.1 put a mark in the status line — three filled boxes, and
# the crab itself since 0.15.0 — that reveals the menu bar. Until now `F10` was the ONLY door, and between 0.8.0 and
# aethersafha 0.16.25 it was no door at all, because the compositor claimed that key: the bar crab
# shipped was reachable by nobody. crab's suite gates the DECISION exhaustively (the z-order slot,
# the fit rule, the hit-test, the stale-pointer discipline). What it cannot reach is a real press on
# a real compositor.
#
# ⛔⛆ AND THE TOGGLE IS THE INTERESTING HALF, because it is not a state bit. The door sits BELOW the
# bar branch in `crab_pointer_action`, so a press on it while the bar is already shown never reaches
# the door's own arm — the bar branch sees a press that is not on a bar cell and answers DISMISS.
# Open when closed, close when open, from one hit test. A harness that only proved "it opens" would
# miss the half that comes for free and could silently stop being free.
#
# ⚠ ARMS 1 AND 2 WERE **UNMEASURED** UNTIL crab 0.14.0. Seven runs went into aiming a press at the door, and the
# blame went to the relative pointer. It was the harness: crab says where its door is in its own pixels, the window
# is 30 px from the left edge of the screen, and the presses went to the left of it. Where the window is stands in
# _crabaim.py now, and the press lands.
#
# Oracles:
#     `crab: menu bar by pointer`   the door was pressed and the bar was revealed
#     `crab: popup dismissed by pointer` / the absence of a second open   the same press closed it
#
# ⚠ WHERE THE DOOR IS, crab SAYS: `crab: door <x> <y> <w> <h>`, once, after its first frame. The harness presses the
# middle of that, whatever size the window has.
#
#     CRAB_BIN=/path/to/crab_agnos AE_BIN=/path/to/aethersafha_agnos python3 scripts/harness/crab-door-test.py
# Exit: 0 PASS · 1 FAIL (a measured arm gave the wrong answer) · 2 INCONCLUSIVE (delivery failed)
import os, re, socket, subprocess, sys, time

ROOT   = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _qsock import qsock
from _siblings import sibling
import _crabaim as crabaim
ROOTFS = os.path.join(ROOT, "build/rootfs")
WORK   = os.path.join(ROOT, "build/crab-door")
SEED   = os.path.join(WORK, "seed")
IMG    = os.path.join(WORK, "agnos-crabdoor.img")
SER    = os.path.join(WORK, "serial.log")
MON    = qsock(os.path.join(WORK, "agnos-crabdoor.sock"))  # 1.57.14: short + per-tree (_qsock.py)
QMP    = qsock(os.path.join(WORK, "agnos-crabdoor-qmp.sock"))  # 1.57.14: short + per-tree (_qsock.py)
AGNOS  = os.path.join(ROOT, "build/agnos")

from _freshness import refuse_stale_kernel
refuse_stale_kernel(ROOT)
GNOBOOT= os.path.join(sibling("gnoboot", "GNOBOOT_ROOT"), "build/BOOTX64.EFI")
CRAB   = os.environ.get("CRAB_BIN") or os.path.join(sibling("crab", "CRAB_ROOT"), "build/crab_agnos")
AE_BIN = os.environ.get("AE_BIN") or os.path.join(sibling("aethersafha", "AE_ROOT"), "build/aethersafha_agnos")
DISK_MB, PART_OFFSET, PART_BLOCKS = 512, 34603008, 122880
EXT2_FEATURES = "^resize_inode,^dir_index,^ext_attr,^huge_file,^64bit,^metadata_csum"

def p(*a): print(*a, flush=True)
def sh(c): subprocess.run(c, shell=True, check=True)

for need in (AGNOS, GNOBOOT, ROOTFS, CRAB, AE_BIN):
    if not os.path.exists(need):
        p(f"FAIL: missing {need}"); sys.exit(1)

OVMF = None
for c in ("/usr/share/edk2/x64/OVMF_CODE.4m.fd", "/usr/share/OVMF/OVMF_CODE.fd"):
    if os.path.exists(c): OVMF = c; break
if OVMF is None: p("SKIP: no OVMF"); sys.exit(2)
OVMF_VARS = None
for c in ("/usr/share/edk2/x64/OVMF_VARS.4m.fd", "/usr/share/OVMF/OVMF_VARS.fd"):
    if os.path.exists(c): OVMF_VARS = c; break

subprocess.run(["rm", "-rf", WORK]); os.makedirs(WORK, exist_ok=True)
subprocess.run(["cp", "-a", ROOTFS, SEED])
subprocess.run(["cp", CRAB, os.path.join(SEED, "bin", "crab")])
subprocess.run(["chmod", "+x", os.path.join(SEED, "bin", "crab")])
p("seed: /bin/crab <-", CRAB, f"({os.path.getsize(CRAB)} bytes)")
subprocess.run(["cp", AE_BIN, os.path.join(SEED, "bin", "aethersafha")])
subprocess.run(["chmod", "+x", os.path.join(SEED, "bin", "aethersafha")])
p("seed: /bin/aethersafha <-", AE_BIN, f"({os.path.getsize(AE_BIN)} bytes)")

sh(f"dd if=/dev/zero of={IMG} bs=1M count={DISK_MB} status=none")
sh(f"parted -s {IMG} mklabel gpt mkpart ESP fat32 1MiB 33MiB set 1 esp on mkpart agnos-fs ext2 33MiB 100%")
sh(f"sgdisk -t 2:8300 {IMG} >/dev/null")
sh(f"mformat -i {IMG}@@1048576 -F")
sh(f"mmd -i {IMG}@@1048576 ::EFI ::EFI/BOOT ::boot")
sh(f"mcopy -i {IMG}@@1048576 {GNOBOOT} ::EFI/BOOT/BOOTX64.EFI")
sh(f"mcopy -i {IMG}@@1048576 {AGNOS} ::boot/agnos")
sh(f"mkfs.ext2 -F -q -L AGNOS-CRABDOR -b 4096 -m 0 -O {EXT2_FEATURES} -d {SEED} -E offset={PART_OFFSET} {IMG} {PART_BLOCKS}")
if OVMF_VARS:
    subprocess.run(["cp", OVMF_VARS, os.path.join(WORK, "vars.fd")])
    subprocess.run(["chmod", "+w", os.path.join(WORK, "vars.fd")])
open(SER, "w").close()
for _sk in (MON, QMP):
    try: os.unlink(_sk)
    except FileNotFoundError: pass

qemu = subprocess.Popen([
    "qemu-system-x86_64", "-machine", "q35", "-m", "2048M", "-cpu", "max", "-smp", "4",
    "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF}",
    "-drive", f"if=pflash,format=raw,file={WORK}/vars.fd",
    "-drive", f"file={IMG},format=raw,if=none,id=disk0",
    "-device", "nvme,drive=disk0,serial=AGNOS-CRB",
    "-device", "qemu-xhci,id=xhci", "-device", "usb-kbd,bus=xhci.0", "-device", "usb-mouse,bus=xhci.0",
    "-serial", f"file:{SER}", "-display", "none", "-no-reboot",
    "-monitor", f"unix:{MON},server,nowait",
    "-qmp", f"unix:{QMP},server,nowait",
], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def ser():
    try: return open(SER, "r", errors="replace").read()
    except FileNotFoundError: return ""

COMMIT = re.compile(r"crab: edit commit (.*?) -> ")

def commits(text):
    """Every name crab committed, in order. The capture is non-greedy to the ` -> ` so a name
    containing spaces survives; an EMPTY field yields '' and is reported as such rather than lost."""
    return COMMIT.findall(text)

rc = 2
fails = []
unmeasured = []
try:
    s = None
    for _ in range(120):
        try: s = socket.socket(socket.AF_UNIX); s.connect(MON); break
        except OSError: time.sleep(0.25)
    if s is None: p("FAIL: no monitor"); sys.exit(2)
    s.settimeout(1.0)
    def drain():
        try:
            while True:
                if not s.recv(65536): break
        except Exception: pass
    # ⛔ `sendkey <key> <hold_ms>`, ALWAYS — a press and its release landing between two of the
    # compositor's per-frame drains leave only the release to be seen. Four QEMU runs taught the
    # pointer harness this; it is not rediscovered here.
    def key(name, wait=0.7):
        s.sendall(("sendkey " + name + "\n").encode()); time.sleep(wait); drain()
    km = {"\n": "ret", " ": "spc", "-": "minus", "/": "slash", ".": "dot"}
    def typ(t, settle=0.10):
        for ch in t:
            s.sendall(("sendkey " + km.get(ch, ch) + "\n").encode()); time.sleep(settle); drain()

    for _ in range(240):
        if "[ASSIST]" in ser(): break
        time.sleep(0.5)
    booted = "[ASSIST]" in ser()
    p("booted to agnsh:", booted)
    if not booted:
        p("INCONCLUSIVE: no shell prompt"); qemu.terminate(); sys.exit(2)
    time.sleep(2.0)
    key("ret", 1.0)
    typ("aethersafha\n")
    time.sleep(18.0)
    p("compositor up:", "aethersafha:" in ser())

    themed = 0
    for probe in range(4):
        kmark = len(ser())
        for _ in range(10):
            key("ctrl-f3", 0.5)
        time.sleep(2.0)
        themed = ser()[kmark:].count("theme switched")
        p(f"key-delivery probe {probe+1}: Ctrl+F3 x10 ->", themed, "theme switches")
        if themed > 0: break
    if themed == 0:
        p("INCONCLUSIVE: no key reached the compositor in 4 probes")
        try: s.sendall(b"quit\n")
        except Exception: pass
        qemu.terminate(); sys.exit(2)

    launched = False
    probes = 0
    for attempt in range(10):
        lmark = len(ser())
        for _ in range(6):
            key("ctrl-f2 400", 0.8)
            if "launcher opened" in ser()[lmark:]: break
        if "launcher opened" not in ser()[lmark:]:
            p(f"  launch attempt {attempt+1}: Ctrl+F2 never opened the launcher — retrying"); continue
        dmark = len(ser())
        key("down 400", 0.8)
        key("ret 400", 0.8)
        got = None
        for _w in range(20):
            seg = ser()[dmark:]
            # ⛔ BOTH LINES: crab's when it has sent its frame, the desktop's when the window is up. A key in between goes to
            # no window, and its release then to crab, so every later one was a step off.
            if ("crab: dual-pane file-manager UI presented over setu" in seg
                    and "setu client presented surface" in seg): got = "crab"; break
            if "present_probe: surface established" in seg: got = "probe"; break
            time.sleep(0.5)
        if got == "crab":
            launched = True; break
        if got == "probe":
            probes += 1
            p(f"  launch attempt {attempt+1}: the DOWN was lost — the probe launched instead; retrying")
        else:
            p(f"  launch attempt {attempt+1}: nothing presented — retrying")
    p("crab launched and presented:", launched, "| stray probe windows:", probes)
    if not launched:
        p("INCONCLUSIVE: crab never presented")
        try: s.sendall(b"quit\n")
        except Exception: pass
        qemu.terminate(); sys.exit(2)

    def mon(cmd, wait=0.25):
        s.sendall((cmd + "\n").encode()); time.sleep(wait); drain()

    # ============================================================================================
    # ARM 1 — A PRESS ON THE DOOR REVEALS THE MENU ROW
    # ============================================================================================
    # ⛔⛆ DELIVERY IS PROVED FIRST, AND THAT IS NOT CEREMONY. The first run of this harness pressed along the status line,
    # got NOTHING — not even a pane line — and the honest reading of "no oracle" was ambiguous between "the door is broken"
    # and "no press reached crab at all". A left click on a row of a pane says which it is.
    got = crabaim.click_a_pane(mon, ser)
    p("ARM 1: pointer delivery proved on a row of the left pane:", got)
    if not got:
        p("INCONCLUSIVE: no press reached crab — the door is unmeasured, not broken.",
          crabaim.misplaced(ser()) or "Its window is where it should be.")
        try: s.sendall(b"quit\n")
        except Exception: pass
        qemu.terminate(); sys.exit(2)

    dr = crabaim.door(ser())
    opened = False
    if dr is None:
        if "crab: door none" in ser():
            fails.append("ARM 1: crab reports NO door — the window was too narrow for it")
        else:
            unmeasured.append("ARM 1: crab printed no `crab: door` line — cannot aim")
    else:
        # ⛔ INTEGERS. `mouse_move 11.0 207.0` is taken by QEMU's monitor without a word and moves nothing.
        cx, cy = dr[0] + dr[2] // 2, dr[1] + dr[3] // 2
        p(f"ARM 1: crab has its door at x={dr[0]} y={dr[1]} w={dr[2]} h={dr[3]}; pressing ({cx}, {cy}) of its window")
        dmark = len(ser())
        for attempt in range(4):
            crabaim.goto(mon, cx, cy)
            crabaim.press(mon)
            time.sleep(0.6)
            if "crab: menu bar by pointer" in ser()[dmark:]:
                opened = True
                break
        seg = ser()[dmark:]
        p("ARM 1: the door opened the menu row:", opened, "| in", attempt + 1, "press(es)")
        if not opened:
            p("  DIAG: crab lines during the presses:", [l for l in seg.split("\n") if l.startswith("crab:")][:12])
            # Presses do reach crab, on a row of a pane as just shown, and crab itself said where this one belongs.
            fails.append("ARM 1: four presses on the door did not open the menu row")

    # ============================================================================================
    # ARM 2 — THE SAME PRESS CLOSES IT, AND THAT IS THE Z-ORDER RATHER THAN A STATE BIT
    # ============================================================================================
    if not opened:
        unmeasured.append("ARM 2: the door never opened, so the toggle is unmeasured")
    else:
        cmark = len(ser())
        for attempt in range(4):
            crabaim.goto(mon, cx, cy)
            crabaim.press(mon)
            time.sleep(0.6)
            seg = ser()[cmark:]
            reopened = seg.count("crab: menu bar by pointer")
            dismissed = seg.count("crab: popup dismissed by pointer")
            if reopened or dismissed: break
        p("ARM 2: pressing the same spot again -> opens:", reopened, "| dismissals:", dismissed)
        # ⛔ With the bar shown the press is off a bar cell, so `crab_pointer_action` answers DISMISS before the door's arm
        # is ever reached. A second `menu bar by pointer` would mean the door had been placed ABOVE the bar branch — the
        # one arrangement in which it can never put the bar away.
        if reopened != 0:
            fails.append(f"ARM 2: the door opened the bar AGAIN ({reopened}) — it cannot close it, "
                         f"so its z-order slot is wrong")
        elif dismissed == 0:
            unmeasured.append("ARM 2: no press reached crab a second time, so whether the door closes the bar is not known")

    # ============================================================================================
    # ARM 3 — F10 STILL WORKS, because the door is an ADDITION
    # ============================================================================================
    fmark = len(ser())
    for _ in range(3):
        key("f10 400", 1.0)
    time.sleep(1.5)
    fbar = ser()[fmark:].count("crab: menu bar")
    p("ARM 3: F10 x3 -> `crab: menu bar` lines:", fbar)
    if fbar == 0:
        unmeasured.append("ARM 3: F10 produced nothing — the keyboard door is unmeasured here")

    # ============================================================================================
    # ARM 4 — NO FAULTS
    # ============================================================================================
    log = ser()
    faulted = ("PAGE FAULT" in log) or ("GENERAL PROTECTION" in log) or ("panic" in log.lower())
    p("ARM 4: faults:", faulted)
    if faulted: fails.append("ARM 4: the kernel faulted")

    p("")
    p("==== verdict ====")
    for f in fails: p("  FAIL:", f)
    for u in unmeasured: p("  UNMEASURED:", u)
    if fails: rc = 1
    elif unmeasured: rc = 2
    else: rc = 0
    p({0: "PASS", 1: "FAIL", 2: "INCONCLUSIVE"}[rc])
    try: s.sendall(b"quit\n")
    except Exception: pass
finally:
    try: qemu.terminate(); qemu.wait(timeout=10)
    except Exception:
        try: qemu.kill()
        except Exception: pass
sys.exit(rc)
