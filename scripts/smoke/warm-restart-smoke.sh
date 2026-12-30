#!/bin/sh
# warm-restart-smoke.sh — 1.59.1: sweep wrapper for scripts/harness/warm-restart-test.py (issue
# 2026-12-29-a-warm-restart-panics-in-xhci-on-stale-page-tables). THE ONE GATE THAT RESTARTS THE MACHINE: `reboot` at the
# shell, twice, in one QEMU without `-no-reboot`, and the next boot has to reach the shell each time and answer a command.
# Before the second one the harness makes every entry of the PML4 and the PDPT but the first point at a marked page, which
# the kernel must leave as it is. -smp 1, then -smp 4.
# It boots the PLAIN kernel in build/agnos as found and refuses any other (smoke_require_image).
# ⛔ The success line is the ONLY line carrying "smoke" and "PASS" together (sweep.sh's run_gate greps for it).
# MEASURED 2026-12-29, KVM and TCG: 1.59.0 fails in the second boot (PANIC: kernel page fault); with the clear in pt_init
# alone, the third boot writes 8 words into the marked page (main.cyr's framebuffer remap runs before pt_init).
# Env: WR_SMP (default "1 4"), SMOKE_KVM (0 = TCG).
# Exit: 0 all PASS · 1 any FAIL · 2 INCONCLUSIVE.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
echo "=== warm-restart smoke (reboot, and the next boot comes up; -smp 1 + 4) ==="
AGNOS="$ROOT/build/agnos"
[ -f "$AGNOS" ] || { echo "  ERROR: agnos not built — run sh scripts/build.sh"; exit 1; }
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
smoke_require_image "$AGNOS" ""
smoke_stage_rootfs "$ROOT" || true
LOGS="$ROOT/build/warm-restart-logs"; rm -rf "$LOGS"; mkdir -p "$LOGS"
python3 "$ROOT/scripts/harness/warm-restart-test.py"
rc=$?
cp "$ROOT"/build/warm-restart/serial-smp*.log "$LOGS/" 2>/dev/null || true
case "$rc" in
    0) echo "warm-restart-smoke: PASS"; exit 0 ;;
    2) echo "warm-restart-smoke: INCONCLUSIVE (nothing could be measured — not a kernel verdict)"; exit 2 ;;
    *) echo "warm-restart-smoke: FAILED (harness rc=$rc)"; exit 1 ;;
esac
