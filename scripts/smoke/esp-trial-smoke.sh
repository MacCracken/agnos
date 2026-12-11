#!/bin/bash
# esp-trial-smoke — agnos 1.57.20: a kernel installed on the boot partition from agnos itself is tried once, and the old
# one comes back unless the new one came up.
#
# Issue: 2026-12-10-the-boot-partition-is-read-only-so-ark-cannot-install-a-kernel. agnos's half is kernel/core/esp.cyr and
# boot_kernel#116; the other half is gnoboot's (its docs/standards/handoff-protocol.md section 9). This drives both, real
# boot after real boot, with tests/bootk as the first program. The cases are in scripts/smoke/lib/esp-trial.py:
#   cycle        install, trial, confirm, twice; and every refusal ring 3 can meet
#   hang         a kernel that hangs at its first instruction is started once
#   unconfirmed  the power goes before the confirm; the first program fails
#   fallback     \boot\agnos is damaged and agnos.old is the only good kernel
#   layouts      a FAT data partition beside the boot partition, FAT16, long names, a full one, another disk's
#   loader       a gnoboot without trials: the install is refused (needs ESP_OLD_EFI, else a named SKIP)
#   cuts         QEMU logs every write of an install and a confirm (blklogwrites); after EACH of them a known good kernel
#                must start and no name may hold a broken file; then one real boot from every state they pass through
# Env: ESP_KERNEL=<plain kernel> uses a prebuilt one; ESP_CASES="cycle hang ..."; QEMU_TIMEOUT; SMOKE_KVM=0;
#      GNOBOOT_ROOT; ESP_OLD_EFI=<BOOTX64.EFI of gnoboot 0.9.0 or older>. ⚠ Needs a gnoboot that has trial boots (0.10.0 or newer); an older one is a named ERROR, not a skip.
# sweep-row-timeout: 2400
# Exit 0 = every check PASSED; 1 = any FAIL; 2 = a boot that never handed off (firmware VOID) and nothing failed.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
. "$ROOT/scripts/smoke/lib/ring3-seed.sh"
echo "=== ESP trial smoke (boot_kernel#116: install, one trial, confirm) ==="
ring3_seed_init || exit 1
for t in python3 cyrius mkfs.fat fsck.fat mkfs.ext4 e2fsck debugfs mdel mdir; do
    command -v "$t" >/dev/null 2>&1 || { echo "  ERROR: missing tool '$t' — this gate measured NOTHING"; exit 1; }
done
WORK="$ROOT/build/esp-trial-smoke"
rm -rf "$WORK"; mkdir -p "$WORK"
if [ -n "${ESP_KERNEL:-}" ]; then
    KERNEL="$ESP_KERNEL"; echo "  using the PREBUILT kernel $KERNEL"
else
    sh "$ROOT/scripts/build.sh" > "$WORK/build.log" 2>&1 || { echo "  ERROR: plain build failed (see $WORK/build.log)"; exit 1; }
    KERNEL="$WORK/agnos-plain"
    cp "$ROOT/build/agnos" "$KERNEL"
fi
# ⛔ REBUILD THE TEST PROGRAM EVERY RUN (the stale-artifact lesson).
( cd "$ROOT/tests/bootk" && cyrius build --agnos bootk.cyr build/bootk ) > "$WORK/bootk-build.log" 2>&1 \
    || { echo "  ERROR: bootk build failed (see $WORK/bootk-build.log)"; exit 1; }
# shellcheck disable=SC2086
exec python3 "$ROOT/scripts/smoke/lib/esp-trial.py" "$KERNEL" "$ROOT/tests/bootk/build/bootk" "$R3_GNOBOOT" "$WORK" ${ESP_CASES:-}
