#!/bin/bash
# NTP/SNTP parse smoke test for the AGNOS kernel (1.35.x).
#
# Boots the agnos kernel under qemu-system-x86_64 + OVMF + gnoboot with the
# NTP_SELFTEST=1 boot-hook, then asserts the serial log.
#
# Gate (hermetic — no network required):
#   "ntp: parse PASS"  — a synthetic SNTP response's Transmit Timestamp
#                        (NTP 3913056000) converts to Unix 1704067200
#                        (2024-01-01 00:00:00 UTC), and a +3661 s value breaks
#                        down to 01:01:01 UTC. Validates the 1900→1970 epoch
#                        delta + the civil-time math. LOAD-BEARING.
#   "ntp: reply PASS"  — 1.58.0: a reply counts only from server:123, with our nonce as its Originate Timestamp, a
#                        synchronised clock and stratum 1-15 (ntp_reply_ok).
#
# The live path (a real SNTP sync) is exercised via the `ntp <server>` shell
# verb — SLIRP has no NTP server, so it's a manual / iron check, not gated here.
#
# Requires: qemu-system-x86_64, OVMF firmware, mtools, parted, gnoboot built.
# Exit 0 if every gate passes; 1 otherwise; 2 = VOID (the firmware never handed off in QEMU_TRIES attempts —
# the kernel never ran; 1.57.7 HAR).

set -u

# ⚠ TWO levels up: this script lives in scripts/<group>/ since the 1.56.22 split.
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"     # qemu_dwell_kernel, qemu_assert_booted, SMOKE_INVARIANT_DENY
GNOBOOT_ROOT="${GNOBOOT_ROOT:-${SIBLINGS_ROOT:-$ROOT/..}/gnoboot}"

OVMF_CODE_CANDIDATES="
    /usr/share/edk2/x64/OVMF_CODE.4m.fd
    /usr/share/edk2/x64/OVMF_CODE.fd
    /usr/share/OVMF/OVMF_CODE.fd
    /usr/share/OVMF/OVMF_CODE_4M.fd
    /usr/share/qemu/OVMF_CODE.fd
"
OVMF_VARS_CANDIDATES="
    /usr/share/edk2/x64/OVMF_VARS.4m.fd
    /usr/share/edk2/x64/OVMF_VARS.fd
    /usr/share/OVMF/OVMF_VARS.fd
    /usr/share/OVMF/OVMF_VARS_4M.fd
    /usr/share/qemu/OVMF_VARS.fd
"
OVMF_CODE=""
for c in $OVMF_CODE_CANDIDATES; do [ -f "$c" ] && { OVMF_CODE="$c"; break; }; done
OVMF_VARS_SRC=""
for c in $OVMF_VARS_CANDIDATES; do [ -f "$c" ] && { OVMF_VARS_SRC="$c"; break; }; done
if [ -z "$OVMF_CODE" ] || [ -z "$OVMF_VARS_SRC" ]; then
    echo "ERROR: OVMF firmware not found. Install edk2-ovmf (Arch) or ovmf (Debian/Ubuntu)." >&2
    exit 1
fi

for tool in qemu-system-x86_64 mformat mmd mcopy parted; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "ERROR: required tool '$tool' not on PATH" >&2
        exit 1
    fi
done

GNOBOOT="$GNOBOOT_ROOT/build/BOOTX64.EFI"
AGNOS="$ROOT/build/agnos"
[ -f "$GNOBOOT" ] || { echo "ERROR: gnoboot not built at $GNOBOOT" >&2; exit 1; }
[ -f "$AGNOS" ]   || { echo "ERROR: agnos kernel not built at $AGNOS" >&2; exit 1; }

if ! strings "$AGNOS" | grep -qa "ntp: parse PASS"; then
    echo "ERROR: kernel was not built with NTP_SELFTEST=1" >&2
    echo "       rebuild: NTP_SELFTEST=1 sh scripts/build.sh" >&2
    exit 1
fi

WORK="$ROOT/build/ntp-smoke"
LOGS="$ROOT/build/ntp-smoke-logs"
rm -rf "$WORK" "$LOGS"
mkdir -p "$WORK" "$LOGS"

ESP="$WORK/esp.img"
# ⛔⛔ 1.56.51 — THIS SMOKE'S ESP RECIPE COULD NOT BOOT, AND THE FAILURE LOOKED LIKE THE KERNEL.
# Isolated by a 2x2 over {ESP geometry} x {block device}, one QEMU run per cell: ONLY
# {1MiB..33MiB on a 128 MB disk} x {nvme} hands off. The old `mkpart ESP fat32 1MiB 100%` on a 64 MB
# disk yields a 63 MiB FAT32 at 1 sector/cluster (129024 clusters) that OVMF's FAT driver will not
# boot, and virtio-blk does not boot on this box under EITHER geometry. Both had to change.
# ⚠ The visible symptom was NOT "no boot" — it was the smoke's own assertions grepping an empty log
# and reporting a wall of red naming real regression guards. 25 smokes shared this copy-pasted
# recipe, four of them gates in sweep.sh. See scripts/smoke/edge-abi-smoke.sh for the measurement.
dd if=/dev/zero of="$ESP" bs=1M count=128 status=none
parted -s "$ESP" mklabel gpt mkpart ESP fat32 1MiB 33MiB set 1 esp on
mformat -i "$ESP"@@1048576 -F
mmd -i "$ESP"@@1048576 ::EFI
mmd -i "$ESP"@@1048576 ::EFI/BOOT
mcopy -i "$ESP"@@1048576 "$GNOBOOT" ::EFI/BOOT/BOOTX64.EFI
mmd -i "$ESP"@@1048576 ::boot
mcopy -i "$ESP"@@1048576 "$AGNOS" ::boot/agnos

echo "=== AGNOS NTP/SNTP parse smoke ==="
echo "  agnos:     $AGNOS ($(stat -c %s "$AGNOS") B)"
echo "  OVMF code: $OVMF_CODE"
echo "  log dir:   $LOGS"
echo ""

QEMU_TIMEOUT="${QEMU_TIMEOUT:-90}"
LOG="$LOGS/ntp.log"
cp "$OVMF_VARS_SRC" "$WORK/vars.fd"
chmod +w "$WORK/vars.fd"

# 1.57.7 (HAR): banner-gated retry (qemu_dwell_kernel) — a firmware hand-off that never happened is retried
# and, if it never happens, scored VOID (exit 2) instead of a wall of FAILs against an empty log. The dwell ends
# on `ntp: parse ` (the selftest's last line), so the budget below is a ceiling, not a wait.
qemu_dwell_kernel "$LOG" "ntp: parse " "$QEMU_TIMEOUT" "$WORK/vars.fd" "$OVMF_VARS_SRC" \
    qemu-system-x86_64 \
    -machine q35 -m 512M -cpu max \
    -drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE" \
    -drive "if=pflash,format=raw,file=$WORK/vars.fd" \
    -drive "file=$ESP,format=raw,if=none,id=esp0" \
    -device "nvme,drive=esp0,serial=AGNOS-SMOKE" \
    -netdev "user,id=u1" \
    -device "virtio-net-pci,netdev=u1" \
    -serial stdio -display none -no-reboot
if ! qemu_assert_booted "$LOG"; then
    echo ""
    echo "=== ntp-smoke: VOID (the kernel never executed) ==="
    exit 2
fi

echo "--- serial log (NTP lines) ---"
grep -aE "ntp:" "$LOG" || echo "(no ntp lines captured)"
echo "------------------------------"

pass=0
fail=0
if grep -qa "ntp: parse PASS" "$LOG"; then
    echo "PASS: hermetic SNTP parse (NTP→Unix epoch + UTC breakdown)"; pass=$((pass + 1))
else
    echo "FAIL: 'ntp: parse PASS' not found — SNTP parse/epoch regression"; fail=$((fail + 1))
fi
if grep -qa "ntp: reply PASS" "$LOG"; then
    echo "PASS: only the asked server's reply to this request sets the clock (1.58.0: source, nonce, LI, stratum)"; pass=$((pass + 1))
else
    echo "FAIL: 'ntp: reply PASS' not found — a reply nobody asked for would set the clock"; fail=$((fail + 1))
fi
# 1.57.7 (HAR): the shared latched-invariant deny (qemu-dwell.sh SMOKE_INVARIANT_DENY).
if grep -qaE "$SMOKE_INVARIANT_DENY" "$LOG"; then
    echo "FAIL: a latched kernel invariant fired:"; grep -aE "$SMOKE_INVARIANT_DENY" "$LOG" | head -3 | sed 's/^/        /'
    fail=$((fail + 1))
else
    echo "PASS: no latched kernel invariant"; pass=$((pass + 1))
fi
echo ""
echo "=== ntp-smoke: $pass passed, $fail failed ==="
[ "$fail" -eq 0 ] && exit 0
exit 1
