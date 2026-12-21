#!/bin/bash
# thread-ring3-smoke — agnos 1.58.0: ring-3 threads. thread_create#117, thread_exit#118, futex#119, thread_self#120,
# end to end on a PLAIN kernel: tests/thread seeded as /bin/agnsh (the driver) and /bin/thrx (the children whose whole
# process ends). docs/architecture/threads.md; tests/thread/thrx.cyr has the phases:
#   ID ARGS CONC     one pid, a tid each; bad descriptors refused; both threads run at once
#   FUTEX PINGPONG MUTEX   mismatch / timeout / wake counts; 5,000 round trips with no missed wake; 80,000 exact increments
#   TLS              six thread pointers, 300,000 reads each, across preemption and migration
#   FDS MUNMAP EPOLL one descriptor table; a sleeping read holds up nobody; munmap refuses a range a syscall is using;
#                    a sibling's epoll_ctl wakes the waiter, a sibling's close ends it
#   TLB              an unmapped page is gone from every CPU before its frame and its address are reused
#   HANDOFF          90,000 contended system calls of two threads: no lost wake of the process lock
#   MANY CHURN       the table fills (-11) and empties; 300 create / join rounds and 3 s of six busy threads leak nothing
#   JOINFREE         a joiner frees the stack and the tid word the moment the word reads 0
#   PING EXECWAIT    an echo reply reaches a slot past 15; #37's child is not another thread's to reap
#   LIST             #99 shows one record for a five-thread process; a tid is no pid
#   EXIT MAINEXIT LEADER ALLRET ECHO FAULT KILL DEADLEAD FORK KILLS STOP CAP   every way such a process ends or stops: status,
#                    memory back, 40 kills at 40 different moments, stop / continue of every thread, one CPU cap for all
# Two boots, both GATED: -smp 1 and -smp 4 (smoke_accel's accelerator).
# Exit 0 only when every phase of every boot passes; 2 when a boot never reached the kernel (firmware VOID).
# Env: THR_SMP (default "1 4"), THR_KERNEL (a prebuilt kernel: the falsification hook), QEMU_TIMEOUT (default 300).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
. "$ROOT/scripts/smoke/lib/ring3-seed.sh"

echo "=== thread smoke (ring-3 threads: create, futex, thread pointers, the group death) ==="
ring3_seed_init || exit 1
command -v cyrius >/dev/null 2>&1 || { echo "  ERROR: cyrius not found — this gate measured NOTHING"; exit 1; }
WORK="$ROOT/build/thread-ring3-smoke"; LOGS="$ROOT/build/thread-ring3-smoke-logs"
rm -rf "$WORK" "$LOGS"; mkdir -p "$WORK" "$LOGS"

if [ -n "${THR_KERNEL:-}" ]; then
    KERNEL="$THR_KERNEL"
    echo "Using the PREBUILT kernel $KERNEL (the falsification hook)."
else
    echo "Building the PLAIN kernel..."
    sh "$ROOT/scripts/build.sh" > "$LOGS/build-plain.log" 2>&1 || { echo "  ERROR: plain build failed (see $LOGS/build-plain.log)"; exit 1; }
    KERNEL="$WORK/agnos-plain"
    cp "$ROOT/build/agnos" "$KERNEL"
fi
echo "Building tests/thread/thrx (--agnos)..."
( cd "$ROOT/tests/thread" && cyrius build --agnos thrx.cyr "$WORK/thrx" ) > "$LOGS/thrx-build.log" 2>&1 \
    || { echo "  ERROR: thrx build failed (see $LOGS/thrx-build.log)"; exit 1; }
SEED="$WORK/seed"; mkdir -p "$SEED/bin"
cp "$WORK/thrx" "$SEED/bin/agnsh"
cp "$WORK/thrx" "$SEED/bin/thrx"
ring3_seed_image "$WORK/T.img" "$KERNEL" "$SEED" "AGNOS-THREAD" || { echo "  ERROR: image"; exit 1; }

pass=0; fail=0; void=0
ok()  { echo "  PASS: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }
PHASES="ID ARGS CONC FUTEX PINGPONG MUTEX TLS FDS MUNMAP TLB HANDOFF MANY EPOLL JOINFREE PING EXECWAIT CHURN LIST EXIT MAINEXIT LEADER ALLRET ECHO FAULT KILL DEADLEAD FORK KILLS STOP CAP"
for SMP in ${THR_SMP:-1 4}; do
    LOG="$LOGS/thr-smp$SMP.log"; : > "$LOG"
    R3_ACCEL="$(smoke_accel "$SMP")"; export R3_ACCEL
    echo ""
    echo "Boot -smp $SMP  accel: $R3_ACCEL"
    cp "$WORK/T.img" "$WORK/T-$SMP.img"
    ring3_seed_boot "$WORK/T-$SMP.img" "$LOG" "kybernet: shell exited" "${QEMU_TIMEOUT:-300}" "$WORK" -smp "$SMP" \
        -netdev user,id=n0 -device virtio-net-pci,netdev=n0
    brc=$?
    if [ "$brc" -eq 2 ]; then echo "  VOID: -smp $SMP never booted"; void=$((void + 1)); continue; fi
    strings "$LOG" | grep -E "THR-|PANIC|kybernet: (emergency|shell)" | sed 's/^/    /'
    echo "  -- -smp $SMP verdicts --"
    if strings "$LOG" | grep -q "second stack pool installed (32 slots)"; then ok "[$SMP] the second kernel-stack pool is installed"; else bad "[$SMP] the second kernel-stack pool is installed"; fi
    for p in $PHASES; do
        if strings "$LOG" | grep -qE "THR-$p-OK"; then ok "[$SMP] $p"; else bad "[$SMP] $p ($(strings "$LOG" | grep -E "THR-$p-" | head -1))"; fi
    done
    if strings "$LOG" | grep -q "THR-DONE"; then ok "[$SMP] the driver finished"; else bad "[$SMP] the driver finished"; fi
    if strings "$LOG" | grep -q "kybernet: shell exited"; then ok "[$SMP] a worker's exit ended the pinned first thread too"; else bad "[$SMP] a worker's exit ended the pinned first thread too"; fi
    if strings "$LOG" | grep -qE -- "$SMOKE_INVARIANT_DENY"; then
        bad "[$SMP] no latched kernel invariant line"; strings "$LOG" | grep -E -- "$SMOKE_INVARIANT_DENY" | head -5 | sed 's/^/        /'
    else ok "[$SMP] no latched kernel invariant line"; fi
done
echo ""
echo "thread-ring3-smoke: $pass passed, $fail failed, $void void"
[ "$fail" -gt 0 ] && exit 1
[ "$void" -gt 0 ] && exit 2
exit 0
