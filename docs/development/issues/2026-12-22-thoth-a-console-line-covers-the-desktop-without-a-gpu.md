# 2026-12-22 — Without a GPU, one line a program prints covers the whole desktop until the next frame

**Status:** open. Reported by thoth.
**Checked against:** agnos 1.58.2 under QEMU (2048x2048), aethersafha 0.18.3.
**Severity:** low. Nothing is lost, but the desktop flashes to the log and back.

## What happens

aethersafha prints its frame times to stdout every 120 frames, about every 23 s here. Each time, the whole screen shows the kernel's console, black with
the log's text, for 0.2 to 0.3 s, until the desktop has drawn its next frame.

On a machine whose display agnos drives this is repaired: `gpu_pan_commit()` leaves the scanout alone while `gpu_scanout_pid >= 0`, so the console paints a
buffer nobody sees. Without that path `gpu_scanout_pid` stays -1, and `blit`#39 falls back to `fb_draw_base()`, the buffer the console paints too. A line that
scrolls then redraws all of it over the windows.

## How to see it

Start the desktop in QEMU, wait 30 s, and take a `screendump` every 0.1 s. Two or three in a row are the console. Seen in all of four stretches of 20 s and 40 s,
on two machines, with thoth's and puka's windows open. Any program on the desktop that prints a line does the same.

## The ask

While a live process has the screen through `blit`#39, let the console keep its text (serial, klug, its RAM shadow) and not draw it. Draw it when that process
ends, as `gpu_display_restore_console` does on the other path. A shell that runs `fbtest` and then prints must still be seen, so the ownership has to end with the process.

## What thoth does meanwhile

Nothing in thoth is wrong because of it. Its own test of the window (`agnos-run.sh --gui`) failed now and then on such a frame, and skips them from 0.63.2 on.
