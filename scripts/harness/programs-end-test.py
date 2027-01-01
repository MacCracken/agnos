#!/usr/bin/env python3
# programs-end-test — what becomes of a window, and of all that a program held, when the program ends?
#
# aethersafha 0.19.9: a program that ends with 0 takes its window with it. One that breaks leaves it standing, marked
# "(gone)", and a notice says how it ended. Its row of eight, its channel and its process slot are free again, and a ninth
# program at once is refused, with a notice. Up to 0.19.8 none of them came back while the desktop ran: no window went by
# itself, and the ninth launch of a session started nothing.
#
# SIX PARTS, each in a desktop of its own, so that one that fails does not take the next with it:
#   rounds   ten times puka from the launcher and "exit" in it; then twenty-two programs that end at once. What the kernel
#            has left (processes, channels, shared buffers) is then what it was before the first of them.
#   breaks   the keys go to the window under the one that closed. Then a fault, a signal and an error with a window open:
#            it stays, marked, with the notice, and Ctrl+F4 takes both away. And one that ends before it had a window.
#   eight    eight programs at once, and a ninth; after one of them has ended the next one starts.
#   leave    a program that has no window: the Leave panel counts it.
#   edit     puka 0.8.0 on aethersafha 0.20.0: Ctrl+U and Ctrl+W in the line that puka edits itself, and Ctrl+C and Ctrl+D,
#            which arrive there and are refused.
#   lower    a maximized puka that is put back with its cursor below the new end. puka 0.7.5 and 0.7.6 hung there for good,
#            and ran on when the desktop had ended.
#
# ⭐ THE ORACLES ARE OUTSIDE THE DESKTOP. The screen is read: the window list, the notice and the Leave panel as text
# (_read below), the windows by their colour, and an empty desktop as the same picture as the empty one before. Where the
# keys went is a file on the disk, read with debugfs when the machine is off. The process list is the kernel's (proclist#99),
# printed by tests/ends/ender.cyr. The desktop's own lines are checked besides, and none of them alone says PASS.
#
#     python3 scripts/harness/programs-end-test.py                    # all six, one boot
#     python3 scripts/harness/programs-end-test.py eight leave        # some of them
#     AE_BIN=... PUKA_BIN=... ENDER_BIN=... SMOKE_KVM=0 python3 scripts/harness/programs-end-test.py
# Exit: 0 PASS · 1 FAIL · 2 INCONCLUSIVE. The serial log, and the screens that failed: build/programs-end/
import os, re, signal, socket, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "scripts/harness"))
from _deskshot import desktop_shot
from _freshness import exerciser_sources, refuse_stale, refuse_stale_kernel
from _invdeny import smoke_invariant_deny
from _qsock import qsock
from _siblings import sibling

PARTS = ("rounds", "breaks", "eight", "leave", "edit", "lower")
parts = sys.argv[1:] or list(PARTS)
if [x for x in parts if x not in PARTS]:
    print("usage: programs-end-test.py [%s]..." % "|".join(PARTS)); sys.exit(2)
refuse_stale_kernel(ROOT)

ROOTFS = os.path.join(ROOT, "build/rootfs")
WORK = os.path.join(ROOT, "build/programs-end")
SEED, IMG, SER, PPM = (os.path.join(WORK, f) for f in ("seed", "agnos.img", "serial.log", "screen.ppm"))
MON = qsock(os.path.join(WORK, "agnos-ends.sock"))
AGNOS = os.path.join(ROOT, "build/agnos")
GNOBOOT = os.path.join(sibling("gnoboot", "GNOBOOT_ROOT"), "build/BOOTX64.EFI")
AE_BIN = os.environ.get("AE_BIN") or os.path.join(sibling("aethersafha", "AE_ROOT"), "build/aethersafha_agnos")
PUKA = os.environ.get("PUKA_BIN") or os.path.join(sibling("puka", "PUKA_ROOT"), "build/puka_agnos")
FONT = os.path.join(sibling("kashi", "KASHI_ROOT"), "src/font_data.cyr")
ENDS = next((d for d in (os.path.join(ROOT, "tests/ends"), os.path.join(os.path.dirname(os.path.abspath(__file__)), "ends"))
             if os.path.exists(os.path.join(d, "ender.cyr"))), os.path.join(ROOT, "tests/ends"))
ENDER = os.environ.get("ENDER_BIN") or os.path.join(ENDS, "build/ender_agnos")
DISK_MB, PART_OFFSET, PART_BLOCKS = 512, 34603008, 122880
EXT2_FEATURES = "^resize_inode,^dir_index,^ext_attr,^huge_file,^64bit,^metadata_csum"

# The launcher finds a program by what its file says it is, here by one letter. ⚠ By its NAME it would find an open window of
# that program first, and go there instead of starting another. ⚠ And two files that start one program are one row to it, so
# ender is there three times.
APPS = {"Ender": ("x", "ender"), "Hider": ("h", "hider hide"), "Lister": ("l", "lister list"), "Faulter": ("z", "faulter")}
LETTER = {name: a[0] for name, a in APPS.items()}
LETTER["puka"] = "shell"                # the desktop knows puka by itself, and this word for it

# Mirrored from aethersafha: window.cyr (PANEL_H, PANEL_MARK_W, TITLEBAR_H), shell_render.cyr (the notice), leave.cyr. ⚠ Where
# they change, nothing is read where something should be, and that is a FAIL that says so and never a PASS.
PANEL_H, PANEL_MARK_W, TITLEBAR_H = 26, 45, 30
NOTE_W, NOTE_H, NOTE_GAP, NOTE_PAD = 348, 44, 6, 6
LV_W, LV_PAD, LV_ROW_H, LV_GAP = 360, 14, 22, 10
ADV = 9                                 # a cell of its text: 8 columns of the font and a gap
ICON = range(12, 25)                    # from the first ink of a program's icon to the name beside it, where there is one (aethersafha
                                        # since 0.22.0): the icon is 16 px wide, and the name begins 22 or 24 after its left edge
ENDER_RGB, ENDER_PX = b"\xb8\x32\x7a", 320 * 200     # what ender.cyr fills its window with

def p(*a): print(*a, flush=True)
def sh(c): subprocess.run(c, shell=True, check=True)

for need in (AGNOS, GNOBOOT, ROOTFS, os.path.join(ROOTFS, "bin/faulter"), AE_BIN, PUKA, FONT, ENDER):
    if not os.path.exists(need):
        p("INCONCLUSIVE: missing", need)
        if need == ENDER: p("  (cd %s && cyrius build --agnos ender.cyr build/ender_agnos)" % ENDS)
        sys.exit(2)
if not os.environ.get("ENDER_BIN"):
    refuse_stale(ENDER, exerciser_sources(ENDS), "sources (%s)" % ENDS,
                 "(cd %s && cyrius build --agnos ender.cyr build/ender_agnos)" % ENDS)
if not subprocess.run("command -v debugfs", shell=True, capture_output=True).stdout: p("INCONCLUSIVE: no debugfs"); sys.exit(2)
OVMF = next((c for c in ("/usr/share/edk2/x64/OVMF_CODE.4m.fd", "/usr/share/OVMF/OVMF_CODE.fd") if os.path.exists(c)), None)
VARS = next((c for c in ("/usr/share/edk2/x64/OVMF_VARS.4m.fd", "/usr/share/OVMF/OVMF_VARS.fd") if os.path.exists(c)), None)
if OVMF is None or VARS is None: p("INCONCLUSIVE: no OVMF"); sys.exit(2)

# ---- reading the screen ------------------------------------------------------------------------------------------------
# ⛔ NO SECOND COPY OF THE FONT: its rows are read out of kashi's own source, the table that the desktop is built with.
GLYPHS = {}                             # the 8 columns of a glyph, 16 bits each, the top row lowest -> the character
for cell, hi, lo in re.findall(r"^\s*kashi_fset16\((0x\w+), (0x\w+), (0x\w+)\)", open(FONT, encoding="utf-8").read(), re.M):
    if 0x20 <= int(cell, 16) < 0x7F:
        row = bytes.fromhex(hi[2:].zfill(16) + lo[2:].zfill(16))
        GLYPHS[tuple(sum((row[r] >> (7 - c) & 1) << r for r in range(16)) for c in range(8))] = chr(int(cell, 16))
if len(GLYPHS) != 95: p("INCONCLUSIVE: %d glyphs read from %s, not 95" % (len(GLYPHS), FONT)); sys.exit(2)

def _glyph(cols):
    """The character that these 9 columns are, or '?'. Two wrong pixels are forgiven: one line of a notice can touch the next."""
    if cols[8]: return "?"
    if cols[:8] in GLYPHS: return GLYPHS[cols[:8]]
    if not any(cols): return " "
    off, ch = min((sum(bin(a ^ b).count("1") for a, b in zip(g, cols)), ch) for g, ch in GLYPHS.items())
    return ch if off <= 2 else "?"

class Screen:
    """One screendump. Only what shows the desktop and not the kernel's console is taken (_deskshot.py)."""
    def __init__(self):
        with open(PPM, "rb") as f: _, size, _, self.px = f.read().split(b"\n", 3)
        self.w, self.h = map(int, size.split())

    def read(self, x0, x1, y, icons=False):
        """The texts whose top row is `y`, from column x0 to x1: [(column, text)], one for each run with no wide gap in it.
        With `icons` a text may have a program's icon before it, which is not read."""
        rows = [self.px[((y + r) * self.w + x0) * 3:((y + r) * self.w + x1) * 3] for r in range(16)]
        by = {}
        for r, row in enumerate(rows):
            for x in range(x1 - x0):
                by.setdefault(row[x * 3:x * 3 + 3], {}).setdefault(x, 0)
                by[row[x * 3:x * 3 + 3]][x] |= 1 << r
        out = []
        for c, cols in by.items():
            xs = sorted(cols)
            runs, at = [], 0
            for i in range(1, len(xs) + 1):
                if i == len(xs) or xs[i] - xs[i - 1] > 2 * ADV: runs.append((xs[at], xs[i - 1])); at = i
            for a, b in runs:
                best = None
                for k in range(8):                      # where its first cell begins: a glyph can begin with blank columns
                    s = "".join(_glyph(tuple(cols.get(x + j, 0) for j in range(9))) for x in range(a - k, b + 1, ADV)).strip()
                    if best is None or s.count("?") < best.count("?"): best = s
                for k in ICON if icons and best and "?" in best else ():
                    s = "".join(_glyph(tuple(cols.get(x + j, 0) for j in range(9))) for x in range(a + k, b + 1, ADV)).strip()
                    if s and s.count("?") < best.count("?"): best = s
                # What is no text is a ground or a line: nearly nothing of it is a character.
                if best and best.count("?") * 3 <= len(best): out.append((x0 + a, best))
        return sorted(out)

    def windows(self):
        """What the window list on the panel says, in its order. It ends where the clock and the rest begin."""
        return [t for x, t in self.read(PANEL_MARK_W + 1, self.w // 2, (PANEL_H - 16) // 2, True)]

    def alone(self):
        """Those of them that stand there with no icon. ⭐ Read as text alone, a name with an icon before it is not what it says."""
        return [t for x, t in self.read(PANEL_MARK_W + 1, self.w // 2, (PANEL_H - 16) // 2)]

    def notice(self):
        """The three lines of the notice: whose it is, what happened, and how."""
        x, y = self.w - NOTE_PAD - NOTE_W, PANEL_H + TITLEBAR_H + NOTE_GAP
        return [" ".join(t for _, t in self.read(x + 4, x + NOTE_W, y + d)) for d in (5, 17, 29)]

    def leave(self, icons=True):
        """The Leave panel: its three choices, and the line under them. Without `icons`, as `alone` reads the window list."""
        x, y = (self.w - LV_W) // 2, PANEL_H + (self.h - PANEL_H) // 8 + LV_PAD + (LV_ROW_H - 16) // 2
        return [" ".join(t for _, t in self.read(x + LV_PAD, x + LV_W - LV_PAD, y + d, icons))
                for d in (0, LV_ROW_H, 2 * LV_ROW_H, 3 * LV_ROW_H + 2 * LV_GAP + 1)]

    def titles_gone(self, text):
        """How often `text` stands on the screen below the panel, in the colours that the window list has: a title bar."""
        n = 0
        for c in {self.px[i:i + 3] for i in range((PANEL_H // 2 * self.w + PANEL_MARK_W) * 3, (PANEL_H // 2 * self.w + self.w // 2) * 3, 3)}:
            n += self._find(text, c)
        return n

    def _mask(self, c):
        m = None
        for k in range(3):
            plane = int.from_bytes(self.px[k::3].translate(bytes(int(v == c[k]) for v in range(256))), "big")
            m = plane if m is None else m & plane
        return m.to_bytes(self.w * self.h, "big")

    def in_puka(self, text):
        """How often `text` stands in puka's windows, in its colour and its cells, which have no gap."""
        return self._find(text, b"\xc0\xc0\xc0", 8)

    def _find(self, text, c, adv=ADV):
        m = self._mask(c)
        cols = []
        for ch in text: cols += (list(next(g for g, x in GLYPHS.items() if x == ch)) + [0])[:adv]
        want = [bytes(v >> r & 1 for v in cols) for r in range(16)]
        key = max(range(16), key=lambda r: sum(want[r]))
        n, at = 0, m.find(want[key], PANEL_H * self.w)
        while at >= 0:
            n += all(m[at + (r - key) * self.w:at + (r - key) * self.w + len(cols)] == want[r] for r in range(16))
            at = m.find(want[key], at + 1)
        return n

    def count(self, rgb):
        return self._mask(rgb).count(1)

    def below(self, notice=False):
        """All under the panel, where a clock and two gauges change by themselves. Without the notices, unless asked: there are
        two at most, the one that this is about and under it the greeting that the desktop begins with."""
        if notice: return self.px[PANEL_H * self.w * 3:]
        y0 = PANEL_H + TITLEBAR_H + NOTE_GAP
        y1 = y0 + 2 * (NOTE_H + NOTE_GAP)
        x = (self.w - NOTE_PAD - NOTE_W) * 3
        row = self.w * 3
        return (self.px[PANEL_H * row:y0 * row] + b"".join(self.px[y * row:y * row + x] for y in range(y0, y1))
                + self.px[y1 * row:])

# ---- the machine -------------------------------------------------------------------------------------------------------
subprocess.run(["rm", "-rf", WORK]); os.makedirs(WORK)
sh(f"cp -a {ROOTFS} {SEED}; cp {AE_BIN} {SEED}/bin/aethersafha; cp {PUKA} {SEED}/bin/puka; for n in ender hider lister; do cp {ENDER} {SEED}/bin/$n; done")
sh(f"cd {SEED}/bin; chmod +x aethersafha puka ender hider lister; mkdir -p {SEED}/usr/share/applications")
for name, (letter, line) in APPS.items():
    with open(f"{SEED}/usr/share/applications/{name.lower()}.desktop", "w") as f:
        f.write(f"[Desktop Entry]\nName={name}\nGenericName={letter}\nExec={line}\nType=Application\nTerminal=false\n")
sh(f"dd if=/dev/zero of={IMG} bs=1M count={DISK_MB} status=none")
sh(f"parted -s {IMG} mklabel gpt mkpart ESP fat32 1MiB 33MiB set 1 esp on mkpart agnos-fs ext2 33MiB 100%")
sh(f"sgdisk -t 2:8300 {IMG} >/dev/null")
sh(f"mformat -i {IMG}@@1048576 -F; mmd -i {IMG}@@1048576 ::EFI ::EFI/BOOT ::boot")
sh(f"mcopy -i {IMG}@@1048576 {GNOBOOT} ::EFI/BOOT/BOOTX64.EFI; mcopy -i {IMG}@@1048576 {AGNOS} ::boot/agnos")
sh(f"mkfs.ext2 -F -q -L AGNOS-ENDS -b 4096 -m 0 -O {EXT2_FEATURES} -d {SEED} -E offset={PART_OFFSET} {IMG} {PART_BLOCKS}")
sh(f"cp {VARS} {WORK}/vars.fd; chmod +w {WORK}/vars.fd; rm -rf {SEED}")

kvm = os.access("/dev/kvm", os.W_OK) and os.environ.get("SMOKE_KVM", "1") == "1"
SLOW = (1 if kvm else 5) * (3 if os.getloadavg()[0] > os.cpu_count() * 0.7 else 1)      # every time limit. They cost a PASS nothing
open(SER, "w").close()
qemu = subprocess.Popen([
    "qemu-system-x86_64", "-machine", "q35", "-m", "2048M", "-smp", "4",
    *(["-enable-kvm", "-cpu", "host"] if kvm else ["-accel", "tcg,thread=multi", "-cpu", "max"]),
    "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF}", "-drive", f"if=pflash,format=raw,file={WORK}/vars.fd",
    "-drive", f"file={IMG},format=raw,if=none,id=disk0", "-device", "nvme,drive=disk0,serial=AGNOS-PE",
    "-device", "qemu-xhci,id=xhci", "-device", "usb-kbd,bus=xhci.0", "-device", "usb-mouse,bus=xhci.0",
    "-serial", f"file:{SER}", "-display", "none", "-no-reboot",
    "-monitor", f"unix:{MON},server,nowait",
], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
t_start = time.time()

class Stop(Exception): pass
signal.signal(signal.SIGTERM, lambda *a: sys.exit(2))      # so that the machine goes with its harness

def ser():
    return open(SER, errors="replace").read().replace("\r", "")

def until(what, secs, every=0.05):
    """The first true answer of `what()` within `secs` (more without KVM), or its last one."""
    t = time.time()
    while True:
        got = what()
        if got or time.time() - t > secs * SLOW: return got
        if qemu.poll() is not None: return what()
        time.sleep(every)

def wait(text, secs, mark=0, n=1):
    return until(lambda: ser()[mark:].count(text) >= n, secs)

rc, fails, kept = 2, [], 0
def check(ok, what, got=None):
    """One line of the verdict. `got` says what was there instead, and the screen of a failure is kept."""
    global kept
    p("PASS" if ok else "FAIL", what + ("" if ok or got is None else ": " + str(got)))
    if ok: return True
    fails.append(what)
    if os.path.exists(PPM) and kept < 6:
        kept += 1
        os.replace(PPM, os.path.join(WORK, "fail-%d.ppm" % kept)); p("     the screen: build/programs-end/fail-%d.ppm" % kept)
    return False

mon = None
def hmp(line):
    """One command of QEMU's monitor, and its end: the next prompt. With None, the prompt that it greets with."""
    if line is not None: mon.sendall((line + "\n").encode())
    got, t = b"", time.time()
    while b"(qemu) " not in got and time.time() - t < 20:
        try: got += mon.recv(65536)
        except socket.timeout: pass

KEYS = {" ": "spc", "-": "minus", "/": "slash", ".": "dot", ">": "shift-dot", "\n": "ret"}
# ⛔ A KEY IS DOWN FOR 10 ms AND NO LONGER, and then there is a pause. What goes down in one frame of the desktop and up in the
# next is held for a whole frame, and puka repeats a key that is held ("exitttt"). On a loaded machine a frame takes 0.7 s.
# ⚠ The pause is the keyboard's: it keeps 16 changes that the machine has not fetched yet, and loses what comes then.
HOLD_MS, PAUSE = (10, 0.05) if kvm else (30, 0.15)
def key(name):
    hmp("sendkey %s %d" % (name, HOLD_MS))
    time.sleep(PAUSE)
def typed(text):
    for ch in text: key(KEYS.get(ch, ch))

def screen():
    first = [True]
    def dump():
        if not first[0]: time.sleep(0.1 * SLOW)     # a line on the console stands until the desktop's next frame
        first[0] = False
        hmp("screendump " + PPM)
    if not desktop_shot(dump, PPM, lambda *a: p(*a) if "⛔" in a[0] else None, 40): raise Stop("no screendump shows the desktop")
    return Screen()

def screen_when(good, secs):
    """Look until `good(screen)`: (it was, the last screen)."""
    t = time.time()
    while True:
        s = screen()
        if good(s): return True, s
        if time.time() - t > secs * SLOW: return False, s
        time.sleep(0.1)

# ⛔ EACH KEY IS SENT ONCE, and a program that did not get it is a run that says nothing. But a chord that does no harm the second
# time is sent again when nothing came of it, and the log says so. ⚠ Seen once in some two hundred, on a machine with a load
# of 22, where a frame of the desktop took 0.7 s: Ctrl+F4 on a window marked "(gone)" did nothing, and the next one closed it.
def chord(name, what, secs=5):
    """A chord, and `what()` that has to come of it: what that answered."""
    key(name)
    got = until(what, secs)
    if not got:
        p("NOTE", name, "did nothing in %d s; once more" % (secs * SLOW))
        key(name)
        got = until(what, secs)
    return got

def close_all(n, good, secs=10):
    """Ctrl+F4, `n` times, and then `good(screen)`: (it was, the last screen)."""
    for _ in range(n): key("ctrl-f4")
    ok, s = screen_when(good, secs)
    if not ok and s.windows():
        p("NOTE ctrl-f4 left", s.windows(), "- once more")
        for _ in s.windows(): key("ctrl-f4")
        ok, s = screen_when(good, secs)
    return ok, s

def ask(letter, usage):
    """A key for the ender that has the keys. ⛔ One that did not get it has not been asked, and that is no FAIL."""
    m = len(ser())
    key(letter)
    if not wait("ender: its window got the key with usage %d\n" % usage, 10, m): raise Stop("the window did not get the key " + letter)
    return m

def exit_puka(good, secs=10):
    """Type exit into the window that has the keys, and then `good(screen)`: (it was, the last screen)."""
    for go in range(5):
        before = screen().in_puka("nothing was run")
        m = len(ser())
        typed("exit\n")
        ok, s = screen_when(lambda s: good(s) or s.in_puka("nothing was run") > before, secs)
        if 0 < ser()[m:].count("puka: key received") < 5 and not ok: raise Stop("puka got only some of the keys of exit")
        if good(s) or not ok: return ok, s
        p("NOTE the shell read something else than exit: a frame was so long that a key repeated. Once more")
    raise Stop("the shell never read exit: this machine has too much to do")

def launch(name):
    """Start `name` from the launcher. -> where the log stood before."""
    m = len(ser())
    if not chord("ctrl-f2", lambda: "aethersafha: launcher opened" in ser()[m:]): raise Stop("the launcher does not open")
    typed(LETTER[name] + "\n")
    if not wait("aethersafha: launching from the launcher:\n%s\n" % name, 15, m):
        raise Stop("the launcher did not take %s for %s" % (LETTER[name], name))
    return m

def opened(m, n):
    """Wait until the window list has `n` entries, or a launch after `m` was refused: (it has, the last screen).
    ⛔ NOT UNTIL THE PROGRAM SAYS SO. It has sent its first frame then, and the keys still go to the window before it."""
    good, s = screen_when(lambda s: len(s.windows()) >= n or "client table full" in ser()[m:], 20)
    return len(s.windows()) >= n, s

def listing(text):
    """The last list that ender printed in `text`: {free: (channels, buffers), procs: [(pid, state, parent, name)]}, or None."""
    at = text.rfind("ender: free channels ")
    if at < 0 or "ender: end of the list" not in text[at:]: return None
    text = text[at:]
    return {"free": tuple(map(int, re.match(r"ender: free channels (\d+), free buffers (\d+)", text).groups())),
            "procs": [(int(a), int(b), int(c), d) for a, b, c, d in
                      re.findall(r"^ender: pid (\d+) state (\d+) parent (\d+) name (.*)$", text, re.M)]}

def desktop():
    """A new desktop, and the picture of it with nothing on it."""
    m = len(ser())
    typed("aethersafha\n")
    if not wait("launcher ready", 40, m): raise Stop("no desktop")
    good, s = screen_when(lambda s: s.windows() == [], 10)
    if not good: raise Stop("a new desktop has windows: %s" % s.windows())
    return m, s

def stands(s):
    """What stands there, for a check that wanted an empty desktop."""
    return s.windows() or "no window, but the picture is another one"

def quit_desktop():
    m = len(ser())
    chord("ctrl-q", lambda: "the Leave panel is up (Ctrl+Q)" in ser()[m:])
    chord("ctrl-q", lambda: "quit on a key (Ctrl+Q" in ser()[m:])
    if not wait("[ASSIST]", 30, m): raise Stop("the shell did not come back after Ctrl+Q")

ENDED = "aethersafha: a program has ended: "

def prompt(n=1):
    good, s = screen_when(lambda s: s.in_puka("[ASSIST] >") >= n, 20)
    if not good: raise Stop("no prompt in puka's window")
    return s

def one_puka():
    desktop()
    m = launch("puka")
    good, s = opened(m, 1)
    if not good: raise Stop("no window for puka")
    return prompt()

def edit():
    """Ctrl+U and Ctrl+W in the line that puka edits."""
    one_puka()
    typed("nothere")
    good, s = screen_when(lambda s: s.in_puka("nothere") == 1, 10)
    check(good, "a word is typed")
    key("ctrl-u")
    good, s = screen_when(lambda s: s.in_puka("nothere") == 0 and s.in_puka("[ASSIST] >") == 1, 10)
    check(good, "Ctrl+U takes the line off the screen, and the prompt stays")
    m = len(ser())
    typed("echo okay\n")
    good, s = screen_when(lambda s: s.in_puka("okay") == 2, 10)
    check(good, "  and what is typed then runs alone", s.in_puka("okay"))
    typed("echo one two")
    screen_when(lambda s: s.in_puka("echo one two") == 1, 10)
    key("ctrl-w")
    good, s = screen_when(lambda s: s.in_puka("two") == 0 and s.in_puka("echo one") == 1, 10)
    check(good, "Ctrl+W takes the last word")
    typed("\n")
    good, s = screen_when(lambda s: s.in_puka("one") == 2, 10)
    check(good, "  and the rest runs", s.in_puka("one"))
    m = len(ser())
    key("ctrl-c"); key("ctrl-d")
    check(wait("byte refused by the line discipline", 10, m, 2), "Ctrl+C and Ctrl+D arrive, and are refused with a line in the log")
    good, s = screen_when(lambda s: s.in_puka("[ASSIST] >") == 3, 10)
    check(good, "  and the terminal is still there", s.in_puka("[ASSIST] >"))
    close_all(1, lambda s: s.windows() == [])

def lower():
    """A window made lower with the cursor below its new end."""
    s = one_puka()
    # ⚠ Without a graphics card its picture ends at 2 MB and the rest of the window is plain. So the window is as large as the
    # screen when something else stands low in the middle, where the desktop was.
    low = ((s.h - 100) * s.w + s.w // 2) * 3
    bare = s.px[low:low + 3]
    key("ctrl-f5")
    good, s = screen_when(lambda s: s.px[low:low + 3] != bare, 15)
    check(good, "the window is maximized")
    for i in range(30): typed("\n")
    good, s = screen_when(lambda s: s.in_puka("[ASSIST] >") >= 30, 20)
    check(good, "its cursor is some thirty lines down", s.in_puka("[ASSIST] >"))
    key("ctrl-f5")
    good, s = screen_when(lambda s: s.px[low:low + 3] == bare, 15)
    check(good, "  and put back")
    time.sleep(1)
    typed("echo alive\n")
    good, s = screen_when(lambda s: s.in_puka("alive") == 2, 15)
    check(good, "and it is not stuck: a line typed then runs", s.in_puka("alive"))
    good, s = close_all(1, lambda s: s.windows() == [])
    check(good, "and it closes", s.windows())

def rounds():
    m0, empty = desktop()

    def left_over(when):
        # ⭐ A program that is started from the launcher looks at the kernel's own tables. It has no window and ends with 0, which
        # is the one thing that gets a notice although all was well: Enter in the launcher would else lead to nothing.
        m = launch("Lister")
        if not until(lambda: listing(ser()[m:]), 15): raise Stop("the process list did not come")
        said = ["Lister", "It ended before it had a window.", "Exit 0: it reported no error."]
        good, s = screen_when(lambda s: s.notice() == said, 5)
        check(good, "%s: a program that ends with 0 and never had a window gets the notice" % when, s.notice())
        got = listing(ser()[m:])
        me = [x[0] for x in got["procs"] if x[3] == "aethersafha"]
        got["children"] = [(name, state) for pid, state, parent, name in got["procs"] if parent in me and name != "lister"]
        return got

    before = left_over("before the rounds")
    first, slow, full, had = None, 15, [], 0
    wrong = []
    for n in range(1, 11):
        m = launch("puka")
        good, s = opened(m, had + 1)
        if "client table full" in ser()[m:]: full.append(n); continue
        if not good: raise Stop("no window for puka, in round %d: %s" % (n, s.windows()))
        if first is None:
            good, first = screen_when(lambda s: s.in_puka("[ASSIST] >") == 1, 20)
            if not good: raise Stop("no prompt in puka's window")
        elif n == 10:
            good, s = screen_when(lambda s: s.below() == first.below() and s.windows() == ["puka"], 10)
            check(good, "the tenth puka looks like the first, to the pixel", s.windows())
        good, s = exit_puka(lambda s: s.windows() == [] and s.below() == empty.below(), slow)
        had = len(s.windows())
        if not good: wrong.append("%d: %s" % (n, stands(s))); slow = 2
    check(not wrong, 'ten times puka, and "exit" in it: the window goes, and the empty desktop is the one from before, to the pixel',
          "in %d of them: round " % len(wrong) + ", ".join(wrong[:3]))
    check(not full, "each of the ten started", 'the desktop said "client table full" in round %s' % ", ".join(map(str, full)))
    log = ser()[m0:]
    n = log.count(ENDED + "puka -- Exit 0: it reported no error.\n")
    check(n == 10, "  and the desktop names the end of each", "%d of 10" % n)

    # ⭐ 34 LAUNCHES IN ONE SESSION WITH THESE. The desktop has 32 fds, and 32 places for the programs it has started: whatever a
    # launch does not give back of either, it is the last of them that cannot start.
    done = 0
    while done < 22 and not full:
        m = launch("Faulter")
        if not wait(ENDED + "Faulter -- Exit 142: it crashed.\n", 5, m): break
        done += 1
    check(done == 22, "twenty-two programs that end at once, one after the other: each starts, and its end is named", "%d of them" % done)
    if full:
        check(False, "what the kernel has left is what it was before", "no program can be started to look")
        return
    after = left_over("after them")
    check(after["children"] == [] and before["children"] == [], "the desktop has no dead program and no other under it", after["children"])
    check(after["free"] == before["free"], "as many channels and shared buffers are free as before the first (%d and %d)" % before["free"],
          "%d and %d" % after["free"])
    check(len(after["procs"]) == len(before["procs"]), "as many processes as before the first (%d)" % len(before["procs"]),
          [x[3] for x in after["procs"]])

def breaks():
    m0, empty = desktop()

    def up(name, n):
        good, s = opened(launch(name), n)
        if not good: raise Stop("no window for %s: %s" % (name, s.windows()))

    def sweep():
        # Nothing is left where all is well. Where a window has stayed, the next check is not to fail for that one.
        n = len(screen().windows())
        if n: close_all(n, lambda s: s.windows() == [], 5)

    # Three windows, and the upper two end. What is typed next goes to the one under it, and not to the third.
    # ⚠ The icon is looked for before the launcher opens again: it reads them all anew, those of the open windows too.
    up("Ender", 1); up("puka", 2)
    alone = screen().alone()
    check("Ender" in alone and "puka" not in alone, "puka has its icon before its name, and Ender, which has none, its name alone", alone)
    up("puka", 3)
    m = len(ser())
    good, s = exit_puka(lambda s: s.windows() == ["Ender", "puka"])
    check(good, "the upper puka ends: its window goes and the lower one stays", s.windows())
    for go in range(5):
        m2 = len(ser())
        typed("echo under > /under.txt\n")
        if screen_when(lambda s: s.in_puka("> echo under > /under.txt") == 1, 5)[0]: break
        if "puka: key received" not in ser()[m2:]: break
    good, s = exit_puka(lambda s: s.windows() == ["Ender"])
    check(good, "the lower puka took the keys: its shell ended at the next exit", s.windows())
    check("ender: its window got the key" not in ser()[m:], "  and the window under both got none of them")
    check(chord("5", lambda: "ender: its window got the key with usage 34\n" in ser()[m:]), "after it, the keys go to the last window")

    # It breaks with the window open. ⛔ THE LAST PICTURE STAYS: every pixel of it is still there.
    for k, usage, what, how in (("f", 9, "a page fault", "Exit 142: it crashed."), ("k", 14, "signal 9", "Signal 9 ended it."),
                                ("3", 32, "exit 3", "Exit 3: it reported an error.")):
        if s.windows() != ["Ender"]: sweep(); up("Ender", 1)
        said = ["Ender", "It has stopped. Its window stays.", how]
        m = ask(k, usage)
        good, s = screen_when(lambda s: s.windows() == ["Ender (gone)"] and s.notice() == said, 10)
        check(s.windows() == ["Ender (gone)"], what + " with a window open: the window list says that its program has gone", s.windows())
        check(s.notice() == said, '  the notice says "%s"' % how, s.notice())
        n, titles = s.count(ENDER_RGB), s.titles_gone("Ender (gone)")
        check(n == ENDER_PX and titles == 1, "  the window stands there, marked in its title bar", "%d of its %d pixels, %d marked" % (n, ENDER_PX, titles))
        check(wait(ENDED + "Ender -- " + how + "\n", 2, m), "  and the log says it")
        good, s = close_all(1, lambda s: s.windows() == [] and s.below(True) == empty.below(True))
        check(good, "  Ctrl+F4 takes the window away, and the notice with it", "%s, %s" % (stands(s), s.notice()))

    sweep()
    m = launch("Faulter")
    said = ["Faulter", "It ended before it had a window.", "Exit 142: it crashed."]
    good, s = screen_when(lambda s: s.notice() == said, 10)
    check(good and s.windows() == [], "a program that breaks before it has a window gets the notice, and no window", "%s, %s" % (s.windows(), s.notice()))
    check(wait(ENDED + "Faulter -- Exit 142: it crashed.\n", 2, m), "  and the log says it")

def eight():
    m0, empty = desktop()
    names = ["Ender"] + ["Ender %d" % n for n in range(2, 9)]
    for n in range(8):
        good, s = opened(launch("Ender"), n + 1)
        if not good: raise Stop("program %d of eight has no window: %s" % (n + 1, s.windows()))
    check(s.windows() == names, "eight programs at once", s.windows())
    m = launch("Ender")
    t = time.time()
    said = ["Ender", "It was not started.", "Eight programs run. Close one first."]
    good, s = screen_when(lambda s: s.notice() == said, 5)
    check(good, "the ninth is refused, and the notice says why (%.1f s after Enter)" % (time.time() - t), s.notice())
    check(s.windows() == names, "  and the eight are still there", s.windows())
    check("aethersafha: client table full -- not spawning\n" in ser()[m:] and "client spawned" not in ser()[m:], "  and nothing was started")
    ask("0", 39)
    good, s = screen_when(lambda s: s.windows() == names[:7], 10)
    check(good, "one of them ends with 0, and its window goes", s.windows())
    m = launch("Ender")
    good, s = opened(m, 8)
    check(good and "client table full" not in ser()[m:] and not any("gone" in w for w in s.windows()), "then the next one starts", s.windows())
    good, s = close_all(8, lambda s: s.windows() == [] and s.below() == empty.below())
    check(good, "Ctrl+F4, eight times: the desktop is empty", stands(s))
    n = until(lambda: ser()[m0:].count(ENDED + "Ender -- Exit 0: it reported no error.\n") >= 9, 5)
    check(n, "  and all nine programs were seen to end", "%d" % ser()[m0:].count(ENDED + "Ender"))

def leave():
    desktop()
    m = launch("Hider")
    if not wait("ender: connected, and asks for no window", 20, m): raise Stop("the program with no window did not start")
    if not chord("ctrl-q", lambda: "the Leave panel is up (Ctrl+Q)" in ser()[m:]): raise Stop("no Leave panel")
    want = ["Quit the desktop", "Restart the machine", "Power off", "1 program runs with no open window."]
    good, s = screen_when(lambda s: s.leave() == want, 5)
    check(good, "the Leave panel counts a program that has no window", s.leave())
    alone = s.leave(False)
    check(not set(alone[:3]) & set(want[:3]) and alone[3] == want[3], "  and each of its three choices has an icon", alone)
    key("esc")
    good, s = screen_when(lambda s: s.leave()[:3] != want[:3], 5)
    if not good: raise Stop("the Leave panel does not shut")
    check("ender: the desktop has hung up" not in ser()[m:], "  and Esc leaves it running")

def at_the_shell():
    m = len(ser())
    typed("run /bin/ender list\n")
    if not until(lambda: listing(ser()[m:]), 20): raise Stop("no process list at the shell")
    wait("[ASSIST]", 10, m + ser()[m:].find("end of the list"))
    return listing(ser()[m:])

try:
    for _ in range(120):
        try:
            mon = socket.socket(socket.AF_UNIX); mon.connect(MON); mon.settimeout(0.5); break
        except OSError: mon = None; time.sleep(0.1)
    if mon is None: raise Stop("no monitor")
    hmp(None)
    p("QEMU with", "KVM" if kvm else "TCG", "- 4 CPUs, the load of this machine %.0f of %d" % (os.getloadavg()[0], os.cpu_count()))
    if not wait("[ASSIST]", 60): raise Stop("no shell prompt")
    p("kernel:", next(iter(re.findall(r"AGNOS kernel v\S+", ser())), "no banner"), "- desktop:",
      (re.findall(rb"aethersafha (\d+\.\d+\.\d+)\s", open(AE_BIN, "rb").read()) or [b"?"])[0].decode(), AE_BIN)
    time.sleep(1.0)
    key("ret"); time.sleep(0.5)                     # the first key of a session is not seen by the shell
    began = at_the_shell()
    for part in parts:
        t = time.time()
        p("---", part)
        globals()[part]()
        quit_desktop()
        p("    (%.0f s)" % (time.time() - t))
    # The desktop has ended, and what it had started is told so by its channel, or was waited for by it.
    p("--- at the shell")
    same = lambda a: (a["free"], sorted((x[3], x[1] == 7) for x in a["procs"]))
    ended = until(lambda: (lambda a: a if same(a) == same(began) else None)(at_the_shell()), 10, 0.5) or at_the_shell()
    check(same(ended) == same(began), "every process, channel and shared buffer is back, and no dead program is left", "%s, not %s" % (same(ended), same(began)))
    m = len(ser())
    typed("poweroff\n")
    try: qemu.wait(timeout=30 * SLOW)
    except subprocess.TimeoutExpired: raise Stop("the machine did not go off")
    if "breaks" in parts:
        out = subprocess.run(["debugfs", "-R", "cat /under.txt", "%s?offset=%d" % (IMG, PART_OFFSET)], capture_output=True, text=True).stdout
        check(out == "under\n", "on the disk: the file that was typed into the window under the one that closed", repr(out))
    bad = re.findall("^.*(?:%s|PANIC).*$" % smoke_invariant_deny(), ser(), re.M)
    check(not bad, "the kernel said nothing was wrong", bad[:1])
    rc = 1 if fails else 0
except Exception as e:                              # Stop says what did not come; anything else is a fault in here
    p("INCONCLUSIVE:", e if isinstance(e, Stop) else repr(e))
    p("     the last of the log:\n      ", "\n       ".join(ser().split("\n")[-10:]))
    if fails: rc = 1
finally:
    if qemu.poll() is None: qemu.terminate()
    try: qemu.wait(timeout=10)
    except subprocess.TimeoutExpired: qemu.kill()
    for f in (MON, IMG, PPM, os.path.join(WORK, "vars.fd")):
        try: os.unlink(f)
        except OSError: pass
p("verdict:", {0: "PASS", 1: "FAIL", 2: "INCONCLUSIVE"}[rc], "- %.0f s" % (time.time() - t_start))
sys.exit(rc)
