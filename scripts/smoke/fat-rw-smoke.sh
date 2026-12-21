#!/bin/bash
# fat-rw-smoke.sh — FAT and exFAT files written in place (agnos 1.58.1, kernel/core/secfile.cyr).
#
# Issue 2026-12-21-fat-and-exfat-open-for-writing-empties-the-file: an open for writing emptied the file at the close, a
# read-write fd could not read or seek, and no file grew past 4096 bytes. tests/fatrw is the first program of a PLAIN kernel;
# scripts/smoke/lib/fat-rw.py builds the disks, boots three machines, and reads the volumes back with its own readers:
#   fat32, fat16   the program's 26 checks on FAT and on exFAT, fsck, and every file left on the disk byte for byte
#   cuts           every single disk write of a list of operations as the last one before the power goes
# Falsify with FRW_KERNEL=<a 1.58.0 kernel>: the table, 64 MiB and the cut lane's results fail.
# Env: FRW_KERNEL=<plain kernel> uses a prebuilt one; FRW_LANES="cuts ..."; QEMU_TIMEOUT; SMOKE_KVM=0; GNOBOOT_ROOT.
# Exit 0 = every check PASSED; 1 = any FAIL; 2 = a boot that never handed off (firmware VOID) and nothing failed.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
. "$ROOT/scripts/smoke/lib/ring3-seed.sh"
echo "=== FAT / exFAT in-place smoke (open keeps the file, read-write, seek, grow, power cuts) ==="
ring3_seed_init || exit 1
for t in python3 cyrius parted sgdisk mformat mcopy mkfs.vfat fsck.vfat mkfs.exfat fsck.exfat mkfs.ext2; do
    command -v "$t" >/dev/null 2>&1 || { echo "  ERROR: missing tool '$t' — this gate measured NOTHING"; exit 1; }
done
WORK="$ROOT/build/fat-rw-smoke"
rm -rf "$WORK"; mkdir -p "$WORK"
if [ -n "${FRW_KERNEL:-}" ]; then
    KERNEL="$FRW_KERNEL"; echo "  using the PREBUILT kernel $KERNEL"
else
    sh "$ROOT/scripts/build.sh" > "$WORK/build.log" 2>&1 || { echo "  ERROR: plain build failed (see $WORK/build.log)"; exit 1; }
    smoke_require_image "$ROOT/build/agnos" "" || exit 1
    KERNEL="$WORK/agnos-plain"
    cp "$ROOT/build/agnos" "$KERNEL"
fi
# ⛔ REBUILD THE TEST PROGRAM EVERY RUN (the stale-artifact lesson).
( cd "$ROOT/tests/fatrw" && rm -f build/fatrw && cyrius build --agnos fatrw.cyr build/fatrw ) > "$WORK/fatrw-build.log" 2>&1 \
    || { echo "  ERROR: fatrw build failed (see $WORK/fatrw-build.log)"; exit 1; }
export SMOKE_INVARIANT_DENY
# shellcheck disable=SC2086
exec python3 "$ROOT/scripts/smoke/lib/fat-rw.py" "$KERNEL" "$ROOT/tests/fatrw/build/fatrw" "$R3_GNOBOOT" "$WORK" ${FRW_LANES:-}
