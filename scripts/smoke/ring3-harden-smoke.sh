#!/bin/bash
# ring3-harden-smoke — agnos 1.58.0: what a ring-3 program may hand the kernel without halting it (the P(-1) sweep).
# tests/harden/hardx.cyr seeded as /bin/agnsh on a PLAIN kernel. Phases:
#   WPROT  an output buffer in the program's own read-only text: -1 from read, stat, getrandom, sysinfo, pipe, proclist, getcwd.
#          On 1.57.20 `read(fd, &a_function, 8)` was a CPL0 #PF and the machine halted (CR0.WP is on; the check never asked).
#   ELF    #43 and #3 refuse a negative or non-canonical e_phoff, an entry point past the segments' ceiling and two segments
#          in one page. On 1.57.20 the first three halted the machine.
#   FAULTS a child per exception a ring-3 instruction can raise (#DE #UD #GP #PF #MF #XM #SS) dies with 128 + the vector and
#          nothing else does. On 1.57.20 #SS and #XM halted the machine and #MF never returned.
#   STACK  a new program's 2 MB stack page holds nothing of the program that had the page before: five in a row, through #43 and #3.
#          Through 1.59.0 the second one read all of the first one's (neither loader cleared it).
# Two boots, both GATED: -smp 1 and -smp 4.
# Exit 0 only when every phase of every boot passes; 2 when a boot never reached the kernel (firmware VOID).
# Env: HARD_SMP (default "1 4"), HARD_KERNEL (a prebuilt kernel: the falsification hook), QEMU_TIMEOUT (default 120).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
. "$ROOT/scripts/smoke/lib/ring3-seed.sh"

echo "=== ring-3 hardening smoke (output buffers in read-only pages, malformed executables) ==="
ring3_seed_init || exit 1
command -v cyrius >/dev/null 2>&1 || { echo "  ERROR: cyrius not found — this gate measured NOTHING"; exit 1; }
WORK="$ROOT/build/ring3-harden-smoke"; LOGS="$ROOT/build/ring3-harden-smoke-logs"
rm -rf "$WORK" "$LOGS"; mkdir -p "$WORK" "$LOGS"

if [ -n "${HARD_KERNEL:-}" ]; then
    KERNEL="$HARD_KERNEL"
    echo "Using the PREBUILT kernel $KERNEL (the falsification hook)."
else
    echo "Building the PLAIN kernel..."
    sh "$ROOT/scripts/build.sh" > "$LOGS/build-plain.log" 2>&1 || { echo "  ERROR: plain build failed (see $LOGS/build-plain.log)"; exit 1; }
    KERNEL="$WORK/agnos-plain"
    cp "$ROOT/build/agnos" "$KERNEL"
fi
echo "Building tests/harden/hardx (--agnos)..."
( cd "$ROOT/tests/harden" && cyrius build --agnos hardx.cyr "$WORK/hardx" ) > "$LOGS/hardx-build.log" 2>&1 \
    || { echo "  ERROR: hardx build failed (see $LOGS/hardx-build.log)"; exit 1; }
SEED="$WORK/seed"; mkdir -p "$SEED/bin"
cp "$WORK/hardx" "$SEED/bin/agnsh"
ring3_seed_image "$WORK/H.img" "$KERNEL" "$SEED" "AGNOS-HARDEN" || { echo "  ERROR: image"; exit 1; }

pass=0; fail=0; void=0
ok()  { echo "  PASS: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }
PHASES="WPROT ELF STACK FAULTS"
for SMP in ${HARD_SMP:-1 4}; do
    LOG="$LOGS/hard-smp$SMP.log"; : > "$LOG"
    R3_ACCEL="$(smoke_accel "$SMP")"; export R3_ACCEL
    echo ""
    echo "Boot -smp $SMP  accel: $R3_ACCEL"
    cp "$WORK/H.img" "$WORK/H-$SMP.img"
    ring3_seed_boot "$WORK/H-$SMP.img" "$LOG" "HARD-DONE" "${QEMU_TIMEOUT:-120}" "$WORK" -smp "$SMP"
    brc=$?
    if [ "$brc" -eq 2 ]; then echo "  VOID: -smp $SMP never booted"; void=$((void + 1)); continue; fi
    strings "$LOG" | grep -E "HARD-|PANIC|kybernet: (emergency|shell)" | sed 's/^/    /'
    echo "  -- -smp $SMP verdicts --"
    for p in $PHASES; do
        if strings "$LOG" | grep -qE "HARD-$p-OK"; then ok "[$SMP] $p"; else bad "[$SMP] $p ($(strings "$LOG" | grep -E "HARD-$p-" | head -1))"; fi
    done
    case "$R3_ACCEL" in
        *kvm*) if strings "$LOG" | grep -qE "HARD-FAULTS-OK x=7 y=0"; then ok "[$SMP] every exception was raised (KVM)"; else bad "[$SMP] every exception was raised (KVM)"; fi ;;
        *) echo "  note: [$SMP] without KVM QEMU raises no #XM and answers #GP for #SS; the KVM boot covers both" ;;
    esac
    if strings "$LOG" | grep -q "HARD-DONE"; then ok "[$SMP] the driver finished"; else bad "[$SMP] the driver finished"; fi
    if strings "$LOG" | grep -qE -- "$SMOKE_INVARIANT_DENY"; then
        bad "[$SMP] no latched kernel invariant line"; strings "$LOG" | grep -E -- "$SMOKE_INVARIANT_DENY" | head -5 | sed 's/^/        /'
    else ok "[$SMP] no latched kernel invariant line"; fi
done
echo ""
echo "ring3-harden-smoke: $pass passed, $fail failed, $void void"
[ "$fail" -gt 0 ] && exit 1
[ "$void" -gt 0 ] && exit 2
exit 0
