#!/bin/bash
# gpu-lock-smoke — agnos 1.58.2: the GPU lock (kernel/core/gpu.cyr § THE GPU LOCK, docs/architecture/gpu-lock.md; issue
# 2026-12-21-gpu-syscalls-have-no-lock-between-cpus). QEMU drives no GPU, so every GPU call returns early here — inside the
# lock. A GPU_LOCK_SELFTEST kernel checks the lock itself: no two holders at once, a 200 us hold the other CPUs contend, a TLB
# shootdown sent from inside every 16th hold, and a scanout owner faked where there is no display. tests/gpulock (seeded as
# /bin/agnsh and /bin/gplk) drives it:
#   CALLS RACE   every GPU call (blit#39, #82–#94, shm_write/read#72/#73) once, then from three processes at once
#   OWNERS       while two hammers run: 12 scanout owners killed as they spin in ring 3 — the timer interrupt's death, which
#                only TRIES the lock and leaves the hand-back owed when it is busy — and 6 that exit
#   CHURN        two processes create / write / check / free #71 buffers beside two hammers whose GPU calls freeze the buffer
#                table: values intact, all 16 slots creatable afterwards, and (-smp 4) frees landed during a call and were deferred
#   SILENT       (-smp 4) one CPU answers nothing for 300 ms, three times, while two hammers' calls send shootdowns: each has to
#                be waited for. Through 1.58.3 a sender gave up after 2,000,000 turns of a pause loop, 47 ms on the desktop machine
#   REPORT       #94's arm 'LKRE' prints the kernel's counters:
#                `gpu-lock: enters= contended= overlap= shoots= tlb_timeouts= isr_busy= isr_won= restores= owner= shm_deferred=`
#   DEAD         (-smp 4, last) the same with one silence of 4,000 ms: the sender gives up after a second and the machine goes on
# Verdicts per boot: overlap 0 (no two holders), tlb_timeouts 0 (a CPU spinning on the lock answers the holder's shootdown),
# restores 18 and owner -1 (every owner's screen went back, the owed ones included), shootdowns sent; at -smp 4 the lock was
# contended and at least one interrupt death found it busy (the owed path ran); at -smp 1 nothing contended (a holder is
# never switched out). What it cannot show: a real GPU's ring — that is `gplk iron` on the desktop machine.
# Two boots, -smp 1 and -smp 4 (smoke_accel's accelerator). Exit 0 only when every check of both passes; 2 when a boot never
# reached the kernel (firmware VOID).
# Env: GPLK_SMP (default "1 4"), GPLK_KERNEL (a prebuilt GPU_LOCK_SELFTEST kernel: the falsification hook), QEMU_TIMEOUT
# (default 300).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
. "$ROOT/scripts/smoke/lib/ring3-seed.sh"

echo "=== gpu-lock smoke (the GPU lock: one holder, contended, shootdowns answered, owed hand-backs) ==="
ring3_seed_init || exit 1
command -v cyrius >/dev/null 2>&1 || { echo "  ERROR: cyrius not found — this gate measured NOTHING"; exit 1; }
WORK="$ROOT/build/gpu-lock-smoke"; LOGS="$ROOT/build/gpu-lock-smoke-logs"
rm -rf "$WORK" "$LOGS"; mkdir -p "$WORK" "$LOGS"

if [ -n "${GPLK_KERNEL:-}" ]; then
    KERNEL="$GPLK_KERNEL"
    echo "Using the PREBUILT kernel $KERNEL (the falsification hook)."
else
    echo "Building the GPU_LOCK_SELFTEST kernel..."
    GPU_LOCK_SELFTEST=1 sh "$ROOT/scripts/build.sh" > "$LOGS/build.log" 2>&1 \
        || { echo "  ERROR: GPU_LOCK_SELFTEST build failed — this gate measured NOTHING (see $LOGS/build.log)"; exit 1; }
    KERNEL="$WORK/agnos-gpulock"
    cp "$ROOT/build/agnos" "$KERNEL"
    sh "$ROOT/scripts/build.sh" > "$LOGS/build-plain.log" 2>&1 || echo "  WARN: the plain rebuild failed (see $LOGS/build-plain.log)"
fi
echo "Building tests/gpulock/gplk (--agnos)..."
( cd "$ROOT/tests/gpulock" && cyrius build --agnos gplk.cyr "$WORK/gplk" ) > "$LOGS/gplk-build.log" 2>&1 \
    || { echo "  ERROR: gplk build failed (see $LOGS/gplk-build.log)"; exit 1; }
SEED="$WORK/seed"; mkdir -p "$SEED/bin"
cp "$WORK/gplk" "$SEED/bin/agnsh"
cp "$WORK/gplk" "$SEED/bin/gplk"
ring3_seed_image "$WORK/G.img" "$KERNEL" "$SEED" "AGNOS-GPULOCK" || { echo "  ERROR: image"; exit 1; }

pass=0; fail=0; void=0
ok()  { echo "  PASS: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }
# twait <phase> <name>: name= on the first tlb-wait: line after that phase's own (what the shootdowns' senders saw in it).
twait() { strings "$LOG" | awk "/GPLK-$1 times=/{f=1;next} f&&/tlb-wait:/{print;exit}" | tr ' ' '\n' | sed -n "s/^$2=//p"; }
# kv <name>: the value of name= on the kernel's gpu-lock: line (empty when there is none).
kv() { strings "$LOG" | grep -oE 'gpu-lock: enters=.*' | tail -1 | tr ' ' '\n' | sed -n "s/^$1=//p"; }
for SMP in ${GPLK_SMP:-1 4}; do
    LOG="$LOGS/gplk-smp$SMP.log"; : > "$LOG"
    R3_ACCEL="$(smoke_accel "$SMP")"; export R3_ACCEL
    echo ""
    echo "Boot -smp $SMP  accel: $R3_ACCEL"
    cp "$WORK/G.img" "$WORK/G-$SMP.img"
    ring3_seed_boot "$WORK/G-$SMP.img" "$LOG" "GPLK-DONE" "${QEMU_TIMEOUT:-300}" "$WORK" -smp "$SMP"
    brc=$?
    if [ "$brc" -eq 2 ]; then echo "  VOID: -smp $SMP never booted"; void=$((void + 1)); continue; fi
    strings "$LOG" | grep -E "GPLK-|gpu-lock:|tlb-wait:|gpu: lock|PANIC|kybernet: (emergency|shell)" | sed 's/^/    /'
    echo "  -- -smp $SMP verdicts --"
    if strings "$LOG" | grep -q "gpu: lock primitives OK"; then ok "[$SMP] the lock's hand-asm primitives move the real global"; else bad "[$SMP] the lock's hand-asm primitives move the real global"; fi
    PHASES="CALLS RACE OWNERS CHURN REPORT"; [ "$SMP" = 1 ] || PHASES="CALLS RACE OWNERS CHURN SILENT REPORT DEAD"
    NPH=$(echo "$PHASES" | wc -w)
    for p in $PHASES; do
        if strings "$LOG" | grep -qE "GPLK-$p-OK"; then ok "[$SMP] $p"; else bad "[$SMP] $p ($(strings "$LOG" | grep -E "GPLK-(FAIL-)?$p" | head -1))"; fi
    done
    if strings "$LOG" | grep -q "GPLK-IRON-SKIP"; then ok "[$SMP] no GPU here: the iron check is skipped, as it must be"; else bad "[$SMP] the iron check was not skipped"; fi
    if strings "$LOG" | grep -qE "GPLK-DONE pass=$NPH fail=0"; then ok "[$SMP] the driver finished, $NPH of $NPH"; else bad "[$SMP] the driver finished, $NPH of $NPH"; fi
    E="$(kv enters)"; C="$(kv contended)"; O="$(kv overlap)"; SH="$(kv shoots)"; T="$(kv tlb_timeouts)"
    IB="$(kv isr_busy)"; IW="$(kv isr_won)"; R="$(kv restores)"; OW="$(kv owner)"; SD="$(kv shm_deferred)"
    if [ -z "$E" ]; then bad "[$SMP] the kernel printed its gpu-lock: counters"
    else
        ok "[$SMP] the kernel printed its gpu-lock: counters (enters=$E contended=$C shoots=$SH isr_busy=$IB isr_won=$IW)"
        [ "$E" -ge 5400 ] && ok "[$SMP] $E holds (>= 5,400: 3 x 150 x 12 GPU calls in RACE alone)" || bad "[$SMP] only $E holds (>= 5,400 expected)"
        [ "$O" = 0 ] && ok "[$SMP] no two holders at once (overlap 0)" || bad "[$SMP] overlap=$O: two CPUs held the GPU lock at once"
        [ "$SH" -ge 1 ] && ok "[$SMP] $SH TLB shootdowns sent from inside a hold" || bad "[$SMP] no shootdown was sent from inside a hold"
        [ "$T" = 0 ] && ok "[$SMP] every shootdown before the DEAD phase was answered (tlb_timeouts 0)" || bad "[$SMP] tlb_timeouts=$T: a shootdown sent under the GPU lock went unanswered"
        [ "$R" = 18 ] && ok "[$SMP] 18 owners' screens handed back (12 killed in ring 3, 6 exits)" || bad "[$SMP] restores=$R (18 expected: a hand-back was lost or doubled)"
        [ "$OW" = -1 ] && ok "[$SMP] the console owns the scanout at the end (owner -1)" || bad "[$SMP] owner=$OW at the end: a dead process still owns the screen"
        if [ "$SMP" != 1 ]; then
            ST="$(twait SILENT timeouts)"; SL="$(twait SILENT longest_us)"; DT="$(twait DEAD timeouts)"; DL="$(twait DEAD longest_us)"
            [ "${ST:-x}" = 0 ] && [ "${SL:-0}" -ge 200000 ] && ok "[$SMP] a CPU silent for 300 ms was waited for (longest wait $SL us, 0 gave up)" \
                || bad "[$SMP] a CPU silent for 300 ms: longest wait ${SL:-none} us, ${ST:-no count} gave up"
            [ "${DT:-0}" -ge 1 ] && [ "${DL:-0}" -ge 1000000 ] && ok "[$SMP] a CPU silent for 4,000 ms was given up on after $DL us, and the machine went on" \
                || bad "[$SMP] a CPU silent for 4,000 ms: longest wait ${DL:-none} us, ${DT:-no count} gave up"
        fi
        if [ "$SMP" = 1 ]; then
            [ "$C" = 0 ] && ok "[$SMP] nothing contended on one CPU (a holder is never switched out)" || bad "[$SMP] contended=$C on one CPU: a holder was switched out"
            [ "$IB" = 0 ] && ok "[$SMP] no interrupt death found the lock busy on one CPU" || bad "[$SMP] isr_busy=$IB on one CPU: the lock was held across a tick"
        else
            [ "$C" -ge 1 ] && ok "[$SMP] the lock was contended ($C waits)" || bad "[$SMP] the lock was never contended: the race measured nothing"
            [ "$IB" -ge 1 ] && ok "[$SMP] $IB interrupt deaths found the lock busy, and their hand-backs ran owed" || bad "[$SMP] no interrupt death found the lock busy: the owed path never ran (isr_won=$IW)"
            [ "${SD:-0}" -ge 1 ] && ok "[$SMP] $SD buffers freed during a GPU call were kept until it ended, then given back" || bad "[$SMP] no buffer was freed during a GPU call (shm_deferred=${SD:-none}): the freeze was not exercised"
            KC="$(strings "$LOG" | grep -oE 'GPLK-OWNERS .*killed_on_cpu=[0-9]+' | sed 's/.*killed_on_cpu=//' | tail -1)"
            VT="$(strings "$LOG" | grep -cE 'GPLK-KLOG lifecycle: #[0-9a-f]+ kill .* via=tick')"
            # The driver waits up to 2 s for each owner to be RUNNING before the kill; on a loaded host a vCPU can miss that, and the
            # kill is then the killer's (via=claim). One owner killed while it ran is what the owed path needs (isr_busy above).
            [ "${KC:-0}" -ge 1 ] && ok "[$SMP] ${KC} of 12 owners were killed while they ran" || bad "[$SMP] no owner was running when killed"
            [ "$VT" -ge 1 ] && ok "[$SMP] $VT of the kills ended in the timer interrupt (via=tick)" || bad "[$SMP] no kill ended in the timer interrupt: the try path was not exercised"
        fi
    fi
    if strings "$LOG" | grep -qE -- "$SMOKE_INVARIANT_DENY"; then
        bad "[$SMP] no latched kernel invariant line"; strings "$LOG" | grep -E -- "$SMOKE_INVARIANT_DENY" | head -5 | sed 's/^/        /'
    else ok "[$SMP] no latched kernel invariant line"; fi
done
echo ""
echo "gpu-lock-smoke: $pass passed, $fail failed, $void void"
[ "$fail" -gt 0 ] && exit 1
[ "$void" -gt 0 ] && exit 2
exit 0
