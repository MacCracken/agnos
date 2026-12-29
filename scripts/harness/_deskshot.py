"""_deskshot.py — a screendump that shows the desktop, and not the kernel's console.

The console and the compositor draw into one framebuffer. A line printed while the desktop is up puts the whole console
on the screen, until the compositor's next frame. aethersafha prints its frame timing every 120 frames: about 340 ms
every 11 s in QEMU without KVM. A capture taken then shows text and no window, and a harness that counts a client's
pixels in it reports a client that drew nothing. puka-terminal-test.py and puka-child-stdout-test.py took their first
capture at just that moment, and failed for it every time.

THE TEST IS THE RIGHT EDGE OF THE SCREEN. The desktop's background and top bar reach it and are not black; the console
is black there. Measured, 140 captures in two boots: 135 with 0 black rows of 2048, 4 with 2048, and 1 with 1497, which
was the console with the new frame drawn over its top.

⛔ RETAKE FOR THAT REASON ONLY. A capture that shows the desktop is the evidence, whatever is missing in it. Taking
another because a count is low would try until the harness passes.
"""
import os


def console_rows(path):
    """How many rows of the capture show the console: 0 when all of it is the desktop. None when it is not whole."""
    try:
        with open(path, "rb") as f:
            magic, size, depth, px = f.read().split(b"\n", 3)
        w, h = map(int, size.split())
    except (OSError, ValueError):
        return None
    if magic != b"P6" or depth != b"255" or w < 1 or h < 1 or len(px) < w * h * 3:
        return None
    return sum(1 for end in range(w * 3, w * h * 3 + 1, w * 3) if px[end - 3:end] == b"\0\0\0")


def desktop_shot(dump, path, say, tries=4):
    """Capture into `path` until the desktop is what it shows. True when it is; False after `tries`, and `say` why.

    `dump` takes one screendump into `path` and returns when the file is written.
    """
    rows = None
    for n in range(1, tries + 1):
        try:
            os.unlink(path)                 # so that an old capture is never read for a new one
        except FileNotFoundError:
            pass
        dump()
        rows = console_rows(path)
        if rows == 0:
            if n > 1:
                say(f"  (capture {n} shows the desktop; the console covered it in the {n - 1} before)")
            return True
    say(f"  ⛔ NO CAPTURE SHOWS THE DESKTOP, in {tries} tries: "
        + ("the last one could not be read." if rows is None else f"the console holds {rows} rows of the last one."))
    say("     The compositor has ended or hangs, or something prints to the console all the time.")
    return False
