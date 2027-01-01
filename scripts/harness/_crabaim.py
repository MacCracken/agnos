"""_crabaim.py — where crab's window is on the screen, and how a pointer gets to a place in it.

crab opens at 940 by 520 since 0.14.0, with its toolbar and its sidebar there from the start. It opened at 380 by 220
before, with neither, and the harnesses that press on something in it looked for a pane by trying points of a window of
that size at (0, 0). Such a point is in the sidebar now, or beside what was meant.

⛔ THE DESKTOP DOES NOT PUT A WINDOW AT (0, 0). It has titlebars of 30 px, and the first window goes to (30, 50):
aethersafha, `plc_put` in src/places.cyr and `TITLEBAR_H` in src/window.cyr. So crab's own (0, 0) is (30, 80) on the
screen. It holds for one window of crab's, on a fresh image: a second one is a step further on, and a desktop that
remembers crab puts it where it was.

⛔ THE NUMBERS ARE CHECKED, NOT TRUSTED. crab prints where its door is, in its own pixels, after its first frame. When
that is not where it is in a window of this size, `misplaced` says so, and the harness ends as inconclusive with that for
a reason. When it changed at 0.14.0 nothing said a word: the search ended on the header of a pane, where no drag starts.

⛔ A MOVE TAKES TIME. QEMU's usb-mouse sends 127 px a report at most, so the way home from anywhere is some thirty
reports, and the desktop takes what has come once a frame. What is sent too early adds up with what is still on its way,
and the pointer is somewhere else: crab-pointer-test.py had a press on the titlebar that way twice, until it waited 0.8 s
after each move. So does this.
"""
import re

WINDOW = (30, 50)                 # of the first window, on the screen
TITLEBAR = 30
SIZE = (940, 520)                 # what crab asks for: CRAB_WIN_W and CRAB_WIN_H, its src/window.cyr

# In crab's own pixels. The sidebar ends at 216 or before, and the panes share the rest.
DOOR = (0, 496, 36, 22)           # x, y, width, height
PANE_A = (400, 200)               # the fifth row of the left pane
PANE_B = (760, 200)               # and of the right one


def screen(x, y):
    """The point (x, y) of crab's window on the screen."""
    return WINDOW[0] + x, WINDOW[1] + TITLEBAR + y


def door(text):
    """Where crab said its door is, as (x, y, width, height), or None when it said nothing."""
    m = re.search(r"crab: door (\d+) (\d+) (\d+) (\d+)", text)
    return tuple(int(n) for n in m.groups()) if m else None


def misplaced(text):
    """Why the numbers above are not those of the crab that runs, or None when they are."""
    at = door(text)
    if at == DOOR:
        return None
    if at is None:
        return "crab did not say where its door is, so its window's size is not known"
    return (f"crab has its door at {at} and not at {DOOR}: its window is not the {SIZE[0]} by {SIZE[1]} that "
            f"_crabaim.py is for")


def goto(mon, x, y):
    """The pointer to (x, y) of crab's window. `mon(command, seconds)` sends one line to QEMU's monitor and waits."""
    mon("mouse_move -4000 -4000", 0.8)
    sx, sy = screen(x, y)
    mon(f"mouse_move {sx} {sy}", 0.8)


def press(mon, mask=1, hold=0.20):
    """One press where the pointer is. `mask` is QEMU's: 1 left, 2 right, 4 middle."""
    mon(f"mouse_button {mask}", hold)
    mon("mouse_button 0", 0.8)


def click_a_pane(mon, ser, tries=4):
    """A left click on a row of the left pane, until crab says that it had one. -> whether it did."""
    for _ in range(tries):
        mark = len(ser())
        goto(mon, *PANE_A)
        press(mon)
        if "crab: click" in ser()[mark:]:
            return True
    return False
