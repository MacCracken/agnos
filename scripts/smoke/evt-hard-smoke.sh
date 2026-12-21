#!/bin/bash
# evt-hard-smoke — agnos 1.58.0: the hardening sweep of the event, IPC and fd-table syscalls, from ring 3 on a PLAIN
# kernel. tests/evt (evh.cyr: the phases and what each attacker does) is seeded as /bin/agnsh and /bin/evh. Two boots, both
# gated: -smp 1 (TCG) and -smp 4 (smoke_accel). Every phase is red at -smp 4 on the 1.57.20 kernel
# (EVH_KERNEL=<that image>), and all but the races (MINT, SHM, SHMUAF) at -smp 1.
# Env: EVH_SMP (default "1 4"), EVH_KERNEL (a prebuilt kernel, skips the build), QEMU_TIMEOUT (default 240).
# Exit 0 all green · 1 a red or nothing measured · 2 a boot never reached the kernel (firmware VOID).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
. "$ROOT/scripts/smoke/lib/ring3-seed.sh"

echo "=== evt-hard smoke (event / IPC / fd-table syscalls against bad arguments and races) ==="
ring3_seed_init || exit 1
command -v cyrius >/dev/null 2>&1 || { echo "  ERROR: cyrius not found — this gate measured NOTHING"; exit 1; }
WORK="$ROOT/build/evt-hard-smoke"; LOGS="$ROOT/build/evt-hard-smoke-logs"
rm -rf "$WORK" "$LOGS"; mkdir -p "$WORK" "$LOGS"

if [ -n "${EVH_KERNEL:-}" ]; then
    KERNEL="$EVH_KERNEL"
    echo "Using the PREBUILT kernel $KERNEL (the falsification hook)."
else
    echo "Building the PLAIN kernel..."
    sh "$ROOT/scripts/build.sh" > "$LOGS/build-plain.log" 2>&1 || { echo "  ERROR: plain build failed (see $LOGS/build-plain.log)"; exit 1; }
    KERNEL="$WORK/agnos-plain"
    cp "$ROOT/build/agnos" "$KERNEL"
fi
echo "Building tests/evt/evh (--agnos)..."
( cd "$ROOT/tests/evt" && cyrius build --agnos evh.cyr "$WORK/evh" ) > "$LOGS/evh-build.log" 2>&1 \
    || { echo "  ERROR: evh build failed (see $LOGS/evh-build.log)"; exit 1; }
SEED="$WORK/seed"; mkdir -p "$SEED/bin"
cp "$WORK/evh" "$SEED/bin/agnsh"
cp "$WORK/evh" "$SEED/bin/evh"
ring3_seed_image "$WORK/H.img" "$KERNEL" "$SEED" "AGNOS-EVH" || { echo "  ERROR: image"; exit 1; }

pass=0; fail=0; void=0
ok()   { echo "  PASS: $1"; pass=$((pass + 1)); }
bad()  { echo "  FAIL: $1"; fail=$((fail + 1)); }
want() { if strings "$LOG" | grep -qE -- "$1"; then ok "$2"; else bad "$2 (missing: $1)"; fi; }
deny() { if strings "$LOG" | grep -qE -- "$1"; then bad "$2"; strings "$LOG" | grep -E -- "$1" | head -5 | sed 's/^/        /'; else ok "$2"; fi; }

for SMP in ${EVH_SMP:-1 4}; do
    LOG="$LOGS/evh-smp$SMP.log"; : > "$LOG"
    R3_ACCEL="$(smoke_accel "$SMP")"; export R3_ACCEL
    echo ""
    echo "Boot -smp $SMP  accel: $R3_ACCEL"
    cp "$WORK/H.img" "$WORK/H-$SMP.img"
    ring3_seed_boot "$WORK/H-$SMP.img" "$LOG" "EVH-DONE" "${QEMU_TIMEOUT:-240}" "$WORK" -smp "$SMP"
    if [ "$?" -eq 2 ]; then echo "  VOID: -smp $SMP never booted"; void=$((void + 1)); continue; fi
    strings "$LOG" | grep -E "EVH-|kybernet: (exec|emergency|shell)|PANIC" | sed 's/^/    /'
    echo "  -- -smp $SMP verdicts --"
    want "EVH-ONESHOT-OK"   "[$SMP] a one-shot timerfd fires once; a periodic one goes on; a negative time is refused"
    want "EVH-MINT-OK"      "[$SMP] concurrent CH_MINTs: every channel handed out works, none is lost"
    want "EVH-SHM-OK"       "[$SMP] concurrent shm_create: no two processes hold one buffer, no page is lost"
    want "EVH-SHMUAF-OK"    "[$SMP] shm_free under a writer: the writer never reaches the page's next owner"
    want "EVH-TTYCLOSE-OK"  "[$SMP] a program's CH_CLOSE on its terminal does not take it from the shell"
    want "EVH-CHCLOSE-OK"   "[$SMP] close#6 of a channel end's last fd closes the end; of any other fd, nothing"
    want "EVH-FORKRO-OK"    "[$SMP] a fork's code is read-only"
    want "EVH-TFDMAX-OK"    "[$SMP] epoll_wait on a timerfd past the clock's range sleeps, and can be killed"
    want "EVH-DONE"         "[$SMP] EVH-DONE"
    deny "EVH-BAD-ROLE|EVH-NO-ROLE" "[$SMP] no bad role"
    deny "fault: pid=|#GP|#PF|PANIC" "[$SMP] no fault / PANIC on the console (FORKRO's child dies quietly, 142)"
    deny "$SMOKE_INVARIANT_DENY" "[$SMP] no latched invariant"
    deny "kybernet: emergency" "[$SMP] the driver exited 0 (no emergency shell)"
done

echo ""
echo "=== evt-hard-smoke: $pass passed, $fail failed, $void void ==="
[ "$fail" -gt 0 ] && exit 1
[ "$void" -gt 0 ] && exit 2
exit 0
