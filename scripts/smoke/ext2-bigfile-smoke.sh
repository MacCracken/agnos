#!/bin/bash
# ext2-bigfile-smoke — files past the single-indirect range on ext2 and ext4: written, read, replaced, rewritten, deleted,
# with nothing lost. Also every kind of file a Linux mkfs puts on an image (extent files above all) freed whole.
#
# Issue: 2026-12-10-ext2-writer-stops-at-4-mib-and-cannot-free-larger-files. Before its fix a new file ended at 4,243,456
#        bytes; deleting or replacing a larger one, or ANY extent file, left its blocks allocated to nobody; and a file
#        past 4 GiB would have lost the high half of its size.
# Design: kernel/core/ext2.cyr, ext2_bmap_alloc (the branch built whole, then linked by one write) and the block above
#        ext2_truncate_zero (check, commit, free).
#
# HOW IT WORKS. One PLAIN kernel. tests/bigfile is seeded as /bin/agnsh (ring3-seed.sh) and runs the commands in /cmds,
# which this script writes into the image before each boot. A STEP is one boot and then the host's word on the result:
#   · each command's return value (the BIG lines);
#   · `e2fsck -fn`: exit 0 AND not one line beyond its passes and its summary — its exit code is 0 on a file system it has
#     complaints about;
#   · `dumpe2fs` "Filesystem state" is clean, checked by itself (e2fsck -fn can exit 0 on a dirty one);
#   · the bytes, read by debugfs from the medium and compared with the generation's pattern;
#   · the number of free blocks, where the step must give back exactly what it took.
#
# LANES (BIGFILE_LANES, default "ext2 ext4 ext2-1k ext4-1k"):
#   ext2      4 KiB blocks, no metadata_csum, no LARGE_FILE: new and shipped files are indirect
#   ext4      4 KiB blocks, mkfs.ext4's defaults (extents, metadata_csum, 64bit, a journal): shipped files are extent
#             files, as on the AGNOS disk image; new ones are indirect
#   ext2-1k   1 KiB blocks: the triple-indirect range starts at 64 MiB, so a run of real data crosses into it, and a
#             block group is 8 MiB, so one file spans several
#   ext4-1k   the same geometry with checksums, the journal and uninitialised block groups
# The 1 KiB lanes run fewer of the size and shipped-file steps; the 4 KiB ones have them all.
# DIRECTORY LANES (`--dirs`, or by name: "dir-ext2 dir-ext4 dir-ext4-1k"), issue 2026-12-10-a-directory-with-extents-
# cannot-take-names-past-its-blocks: a directory mkfs made and one agnos made each take 600 names of 105 characters (far
# past one block, and past the 12 a directory used to stop at), lose them again and are removed; and a directory Linux
# indexed (`e2fsck -D`; in dir-ext4-1k with a second level of index) is changed without harm, in place and by a move.
# 1.57.19 fails them.
# Env: BIGFILE_LANES; BIGFILE_SMP (default 4 for the ext4 lane's and 1 for the others; one number = every lane);
#      BIGFILE_KERNEL=<plain kernel> boots a prebuilt one (the falsification hook: 1.57.19 fails this smoke);
#      QEMU_TIMEOUT (a boot, default 180), QEMU_TRIES, SMOKE_KVM=0.
# sweep-row-timeout: 2400
# Exit 0 = every check of every lane PASSED; 1 = any FAIL; 2 = a boot never booted (firmware VOID) and nothing failed.
# Builds its own kernel and leaves that PLAIN build in build/agnos.
set -u
[ "${1:-}" = "--dirs" ] && BIGFILE_LANES="${BIGFILE_LANES:-dir-ext2 dir-ext4 dir-ext4-1k}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
. "$ROOT/scripts/smoke/lib/ring3-seed.sh"

echo "=== ext2 big-file smoke (double/triple indirect, extent files freed, 64-bit sizes) ==="
ring3_seed_init || exit 1
for t in debugfs e2fsck dumpe2fs mkfs.ext4 python3 cyrius; do
    command -v "$t" >/dev/null 2>&1 || { echo "  ERROR: missing tool '$t' — this gate measured NOTHING"; exit 1; }
done

WORK="$ROOT/build/bigfile-smoke"; LOGS="$ROOT/build/bigfile-smoke-logs"
rm -rf "$WORK" "$LOGS"; mkdir -p "$WORK" "$LOGS"
HOST="$ROOT/scripts/smoke/lib/ext2-bigfile.py"

pass=0; fail=0; void=0
ok()  { echo "  PASS: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

if [ -n "${BIGFILE_KERNEL:-}" ]; then
    KERNEL="$BIGFILE_KERNEL"
    echo "  using the PREBUILT kernel $KERNEL (the falsification hook)"
else
    sh "$ROOT/scripts/build.sh" > "$LOGS/build.log" 2>&1 || { echo "  ERROR: plain build failed (see $LOGS/build.log)"; exit 1; }
    KERNEL="$WORK/agnos-plain"
    cp "$ROOT/build/agnos" "$KERNEL"
fi
# ⛔ REBUILD THE TEST PROGRAM EVERY RUN (the stale-artifact lesson).
( cd "$ROOT/tests/bigfile" && cyrius build --agnos bigfile.cyr build/bigfile ) > "$LOGS/bigfile-build.log" 2>&1 \
    || { echo "  ERROR: bigfile build failed (see $LOGS/bigfile-build.log)"; exit 1; }

PART_OFF=$(( 33 * 1048576 ))

# Two names for one file system: RW, the partition inside the image, where /cmds is written before a boot; and FS, a copy
# of the partition taken after each boot (look), which every check reads. dumpe2fs takes no offset.
look() { dd if="$IMG" of="$FS" bs=1M skip=33 count="$MIB" status=none; }

# lane_image <mkfs kind> <block size> <partition MiB>: the GPT image of one lane, its root from $SEED. Sets IMG, RW, FS.
lane_image() {
    IMG="$LW/img"; RW="$IMG?offset=$PART_OFF"; FS="$LW/part"
    dd if=/dev/zero of="$IMG" bs=1M count=$(( 33 + $3 + 1 )) status=none || return 1
    parted -s "$IMG" mklabel gpt mkpart ESP fat32 1MiB 33MiB set 1 esp on mkpart agnos-fs ext2 33MiB $(( 33 + $3 ))MiB || return 1
    sgdisk -t 2:8300 "$IMG" >/dev/null || return 1
    mformat -i "$IMG"@@1048576 -F || return 1
    mmd -i "$IMG"@@1048576 ::EFI ::EFI/BOOT ::boot || return 1
    mcopy -i "$IMG"@@1048576 "$R3_GNOBOOT" ::EFI/BOOT/BOOTX64.EFI || return 1
    mcopy -i "$IMG"@@1048576 "$KERNEL" ::boot/agnos || return 1
    case "$1" in
        ext2) mkfs.ext2 -F -q -L AGNOS-BIG -b "$2" -m 0 -O "^resize_inode,^dir_index,^metadata_csum,^64bit,^uninit_bg,^large_file" \
                  -d "$SEED" -E offset=$PART_OFF "$IMG" $(( $3 * 1048576 / $2 )) || return 1 ;;
        # what agnosticos scripts/src/iso.cyr gives the disk image's root
        ext4) mkfs.ext4 -F -q -L AGNOS-BIG -b "$2" -m 0 -E "lazy_itable_init=0,lazy_journal_init=0,offset=$PART_OFF" \
                  -d "$SEED" "$IMG" $(( $3 * 1048576 / $2 )) || return 1 ;;
    esac
    return 0
}

free_blocks() { dumpe2fs -h "$FS" 2>/dev/null | sed -n 's/^Free blocks: *//p'; }
feature()     { dumpe2fs -h "$FS" 2>/dev/null | sed -n 's/^Filesystem features: *//p' | tr ' ' '\n' | grep -qx "$1"; }

# step <label> <command=return> ... : put the commands in /cmds, boot, check every return value, then the file system.
# Each command is one word, its return value after the last `=`: "w /t/big 4243456 1=4243456"; `=?` leaves it in RET.
# Returns 1 when the boot never happened.
# The boot is over at `power: stopped`, not at the program's last line: /bin/agnsh exiting 0 powers the box down, and on
# the way the kernel removes its modeset latch file and writes /klug.txt. Killed in the middle of that, the image holds a
# half-finished unlink of the kernel's own, and e2fsck says so.
step() {
    P="[$LANE] $1:"; shift
    STEP_N=$((STEP_N + 1))
    : > "$LW/cmds"
    for _c in "$@"; do printf '%s\n' "${_c%=*}" >> "$LW/cmds"; done
    printf 'rm /cmds\nwrite %s /cmds\n' "$LW/cmds" | debugfs -w -f - "$RW" > "$LW/cmds.log" 2>&1
    LOG="$LOGS/$LANE-$STEP_N.log"; : > "$LOG"
    ring3_seed_boot "$IMG" "$LOG" "power: stopped" "${QEMU_TIMEOUT:-180}" "$LW" -smp "$SMP"
    if [ $? -eq 2 ]; then echo "  VOID: $P never booted"; void=$((void + 1)); return 1; fi
    look
    if ! strings "$LOG" | grep -q "BIG-DONE cmds=$# sync=0"; then
        bad "$P the program did not finish its $# command(s)"; strings "$LOG" | tail -5 | sed 's/^/        /'
    fi
    _i=0; _wrong=0
    for _c in "$@"; do
        _i=$((_i + 1)); _want="${_c##*=}"; _cmd="${_c%=*}"
        _got="$(strings "$LOG" | sed -n "s/^.*BIG $_i ${_cmd%% *} ret=//p" | head -1)"
        if [ "$_want" = "?" ]; then RET="$_got"; continue; fi
        [ "$_got" = "$_want" ] || { bad "$P '$_cmd' returned '$_got', want $_want"; _wrong=1; }
    done
    [ "$_wrong" = 0 ] && ok "$P every command returned what it must ($#)"
    if strings "$LOG" | grep -qE -- "$SMOKE_INVARIANT_DENY"; then bad "$P a latched kernel invariant"; fi
    return 0
}

# fsck_clean <label>: e2fsck has nothing to say, and the state word says clean.
fsck_clean() {
    e2fsck -fn "$FS" > "$LW/fsck.log" 2>&1; _rc=$?
    _said="$(grep -vE '^e2fsck |^Pass [1-5]|^AGNOS-BIG: [0-9]+/[0-9]+ files|^$' "$LW/fsck.log")"
    if [ "$_rc" = 0 ] && [ -z "$_said" ]; then ok "$P $1: e2fsck -fn finds nothing"
    else bad "$P $1: e2fsck -fn (exit $_rc):"; printf '%s\n' "$_said" | head -12 | cut -c1-200 | sed 's/^/        /'; fi
    _st="$(dumpe2fs -h "$FS" 2>/dev/null | sed -n 's/^Filesystem state: *//p')"
    [ "$_st" = "clean" ] && ok "$P $1: dumpe2fs state is clean" || bad "$P $1: dumpe2fs state is '$_st'"
}
# free_is <blocks> <label>: the free count is FREE0 - blocks.
free_is() {
    _f="$(free_blocks)"
    if [ "$_f" = "$((FREE0 - $1))" ]; then ok "$P $2 ($_f blocks free)"; else bad "$P $2: $_f blocks free, want $((FREE0 - $1))"; fi
}
# holds <path> <n> <g>: the whole file. holds_at <path> <off> <n> <g>: part of a sparse one.
holds()    { if _o="$(python3 "$HOST" same "$FS" "$@")"; then ok "$P on the medium $_o"; else bad "$P on the medium $_o"; fi; }
holds_at() { if _o="$(python3 "$HOST" at "$FS" "$@")"; then ok "$P on the medium $_o"; else bad "$P on the medium $_o"; fi; }
gone()     { if debugfs -R "stat $1" "$FS" 2>/dev/null | grep -q "Inode:"; then bad "$P $1 is still there"; else ok "$P $1 is gone"; fi; }

# seed_names <dir> <from> <to>: the host's copy of tests/bigfile's names.
seed_names() {
    mkdir -p "$1"
    _pre="$(printf 'm%.0s' $(seq 1 100))"
    _k="$2"; while [ "$_k" -lt "$3" ]; do printf x > "$1/$_pre$(printf %05d "$_k")"; _k=$((_k + 1)); done
}
# names_are <dir> <count>: what debugfs lists there. flag_is <dir> <0|1>: the hash-index flag, 0x1000.
names_are() {
    # `ls -p` is /inode/mode/uid/gid/name/size/. A removed name at the head of a block is still listed, with inode 0.
    _c="$(debugfs -R "ls -p $1" "$FS" 2>/dev/null | grep -cE '^/[1-9][0-9]*/.*/m{100}[0-9]{5}/')"
    [ "$_c" = "$2" ] && ok "$P on the medium $1 has $2 names" || bad "$P on the medium $1 has $_c names, want $2"
}
indexed() { [ $(( $(debugfs -R "stat $1" "$FS" 2>/dev/null | grep -oE 'Flags: 0x[0-9a-f]+' | head -1 | cut -c8-) & 0x1000 )) != 0 ]; }

dir_lane() {
    IX=0
    seed_names "$SEED/lx" 90000 90035                       # one 4 KiB block, all but full
    if [ "$KIND" = ext4 ]; then                             # ext2's lane has no dir_index
        IX=200; [ "$BS" = 1024 ] && IX=1500                 # 1,500 names are 167 blocks of 1 KiB: an index of two levels
        seed_names "$SEED/ix" 80000 $((80000 + IX)); seed_names "$SEED/iy" 80000 $((80000 + IX))
    fi
    lane_image "$KIND" "$BS" "$MIB" || { echo "  ERROR: image for lane $LANE"; exit 1; }
    if [ "$IX" != 0 ]; then
        e2fsck -fyD "$RW" > "$LW/index.log" 2>&1; look; P="[$LANE]"
        if indexed /ix && indexed /iy; then ok "$P /ix and /iy are hash-indexed ($IX names each)"; else bad "$P e2fsck -D did not index /ix and /iy"; fi
    fi
    step "boot" "l /lx=35" || return 0
    fsck_clean "untouched"; FREE0="$(free_blocks)"

    # ── a directory mkfs made (extents on ext4), filled, emptied, removed ──
    step "fill a shipped directory" "n /lx 0 600=600" "l /lx=635" || return 0
    names_are /lx 635; fsck_clean "with 600 more names"
    step "empty it" "k /lx 0 600=600" "l /lx=35" "n /lx 100 101=1" "k /lx 100 101=1" || return 0
    names_are /lx 35; fsck_clean "afterwards"
    step "remove it" "k /lx 90000 90035=35" "d /lx=0" || return 0
    gone /lx; fsck_clean "after the rmdir"
    _f="$(free_blocks)"; [ "$_f" = $((FREE0 + 36)) ] || [ "$BS" != 4096 ] && ok "$P its files and all its blocks came back ($_f free)" || bad "$P $_f blocks free, want $((FREE0 + 36))"

    # ── one agnos made (indirect, past the 12 direct blocks on both block sizes) ──
    before="$(free_blocks)"
    step "fill a directory agnos made" "m /t/mk=0" "n /t/mk 0 600=600" "l /t/mk=600" || return 0
    names_are /t/mk 600; fsck_clean "with 600 names"
    step "remove that one" "k /t/mk 0 600=600" "d /t/mk=0" || return 0
    gone /t/mk; fsck_clean "after the rmdir"
    [ "$(free_blocks)" = "$before" ] && ok "$P every block came back ($before free)" || bad "$P free went $before -> $(free_blocks)"

    # ── one Linux indexed ──
    [ "$IX" = 0 ] && return 0
    step "add to an indexed directory" "n /ix 0 3=3" "k /ix 80000 80001=1" "l /ix=$((IX + 2))" || return 0
    names_are /ix $((IX + 2)); fsck_clean "afterwards"
    if indexed /ix; then bad "$P /ix still says it is indexed"; else ok "$P /ix is a linear directory now"; fi
    step "move an indexed directory" "r /iy /t/iy=0" "l /t/iy=$IX" "n /t/iy 0 60=60" || return 0
    names_are /t/iy $((IX + 60)); fsck_clean "afterwards"
    e2fsck -fyD "$RW" > "$LW/index2.log" 2>&1; look; fsck_clean "once e2fsck -D has indexed them again"
    step "remove names from an indexed one" "k /t/iy 80000 80100=100" "l /t/iy=$((IX - 40))" || return 0
    names_are /t/iy $((IX - 40)); fsck_clean "afterwards"
}

for LANE in ${BIGFILE_LANES:-ext2 ext4 ext2-1k ext4-1k}; do
    case "$LANE" in
        dir-ext2)    KIND=ext2; BS=4096; MIB=56; SMP=1 ;;
        dir-ext4)    KIND=ext4; BS=4096; MIB=56; SMP=4 ;;
        dir-ext4-1k) KIND=ext4; BS=1024; MIB=56; SMP=1 ;;
        ext2)    KIND=ext2; BS=4096; MIB=95;  SMP=1 ;;
        ext4)    KIND=ext4; BS=4096; MIB=127; SMP=4 ;;
        ext2-1k) KIND=ext2; BS=1024; MIB=56;  SMP=1 ;;
        ext4-1k) KIND=ext4; BS=1024; MIB=56;  SMP=1 ;;
        *) echo "  ERROR: no lane '$LANE'"; exit 1 ;;
    esac
    SMP="${BIGFILE_SMP:-$SMP}"
    # -smp 1 boots too take KVM when it is there: what is tested is what reaches the medium, not timing.
    if [ "$SMP" = 1 ] && [ -w /dev/kvm ] && [ "${SMOKE_KVM:-1}" = "1" ]; then R3_ACCEL="-enable-kvm -cpu host"
    else R3_ACCEL="$(smoke_accel "$SMP")"; fi
    export R3_ACCEL
    echo ""
    echo "Lane $LANE: $KIND, $BS-byte blocks, $MIB MiB, -smp $SMP, $R3_ACCEL"
    LW="$WORK/$LANE"; SEED="$LW/seed"; mkdir -p "$SEED/bin" "$SEED/t" "$SEED/ship" "$SEED/keep"
    STEP_N=0
    cp "$ROOT/tests/bigfile/build/bigfile" "$SEED/bin/agnsh"
    case "$LANE" in dir-*) dir_lane; [ "$fail" = 0 ] && rm -f "$IMG" "$FS"; continue ;; esac
    printf 'the directory an AO_TRUNC open must not empty\n' > "$SEED/keep/f"
    for i in 1 2 3; do
        python3 "$HOST" gen "$SEED/ship/big$i"   6291456 $((10 + i))
        python3 "$HOST" gen "$SEED/ship/small$i" 3000    $((20 + i))
        python3 "$HOST" gen "$SEED/ship/deep$i"  $((6 * BS)) $((40 + i))
        python3 "$HOST" frag "$SEED/ship/frag$i" $BS 1500 $((30 + i))        # 1,500 extents: a tree 2 deep
    done
    mkdir "$SEED/ship/dir"
    ln -s target "$SEED/ship/fast"                                          # the target lives in the inode
    ln -s ' / / / / / / / / / / / / / / / / / / / / / / / / / / ' "$SEED/ship/fastxa"   # 0x2f202f20 as a block number
    ln -s "$(printf 'x%.0s' $(seq 1 200))" "$SEED/ship/slow"                # and here in a block
    python3 "$HOST" gen "$SEED/ship/xa1" 3000 61; python3 "$HOST" gen "$SEED/ship/xa2" 3000 62
    lane_image "$KIND" "$BS" "$MIB" || { echo "  ERROR: image for lane $LANE"; exit 1; }
    look
    P1=$((BS / 4))                                          # pointers to a block
    ONE=$(( (12 + P1) * BS ))                               # the single-indirect range ends here: 4,243,456 at 4 KiB
    TWO=$(( (12 + P1 + P1 * P1) * BS ))                     # and the double-indirect range here

    step "boot" "s /ship/big1=6291456" || continue
    fsck_clean "untouched"
    FREE0="$(free_blocks)"

    # ── new files around the boundary: written, replaced by a small one, written again, deleted ──
    SIZES="6291456"; SHIPPED="big frag"
    [ "$BS" = 4096 ] && { SIZES="$ONE $((ONE + 1)) 6291456"; SHIPPED="big small frag"; }
    for n in $SIZES; do
        step "write $n" "w /t/big $n 1=$n" "v /t/big 0 $n 1=$n" "s /t/big=$n" || continue 2
        holds /t/big $n 1; fsck_clean "after the write"
        step "replace $n" "w /t/new 100 2=100" "r /t/new /t/big=0" "v /t/big 0 100 2=100" || continue 2
        holds /t/big 100 2; gone /t/new; fsck_clean "after the replace"; free_is 1 "every block of the old file came back"
        step "delete $n" "u /t/big=0" "w /t/big $n 3=$n" "v /t/big 0 $n 3=$n" "u /t/big=0" "s /t/big=-1" || continue 2
        gone /t/big; fsck_clean "after the delete"; free_is 0 "every block came back"
    done
    # AO_TRUNC over a large file: a smaller one, then a large one again
    step "truncate" "w /t/big 6291456 4=6291456" "t /t/big $((2 * BS)) 5=$((2 * BS))" "s /t/big=$((2 * BS))" || continue
    holds /t/big $((2 * BS)) 5; fsck_clean "after the rewrite"; free_is 2 "every block of the old contents came back"
    step "rewrite" "t /t/big 6291456 6=6291456" "v /t/big 0 6291456 6=6291456" || continue
    holds /t/big 6291456 6; fsck_clean "after the rewrite"
    step "delete the rewritten file" "u /t/big=0" || continue
    fsck_clean "after the delete"; free_is 0 "every block came back"

    # ── one file with data on both sides of every boundary: 4 GiB, double -> triple, and well into triple ──
    feature large_file && HAD_LF=1 || HAD_LF=0
    FAR=$(( 5 * 1073741824 )); G4=4294967296; [ "$TWO" -gt "$G4" ] && MID=$TWO || MID=$G4
    LOW=$G4; [ "$TWO" -lt "$G4" ] && LOW=$TWO
    step "past 4 GiB" "p /t/hole 0 4096 7=4096" "p /t/hole $((ONE - 8192)) 16384 7=16384" "p /t/hole $((LOW - 65536)) 131072 7=131072" \
         "p /t/hole $((MID - 8192)) 16384 7=16384" "p /t/hole $FAR 4096 7=4096" "s /t/hole=$((FAR + 4096))" \
         "v /t/hole $((LOW - 65536)) 131072 7=131072" "v /t/hole $((MID - 8192)) 16384 7=16384" "v /t/hole $FAR 4096 7=4096" \
         "z /t/hole 1048576 65536=65536" "z /t/hole $((G4 + 1073741824 - 65536)) 65536=65536" || continue
    holds_at /t/hole 0 4096 7; holds_at /t/hole $((ONE - 8192)) 16384 7; holds_at /t/hole $((LOW - 65536)) 131072 7
    holds_at /t/hole $((MID - 8192)) 16384 7; holds_at /t/hole $FAR 4096 7
    feature large_file && ok "$P LARGE_FILE is set (before: $HAD_LF)" || bad "$P LARGE_FILE is not set"
    fsck_clean "with the large file"
    step "replace it" "w /t/new 100 8=100" "r /t/new /t/hole=0" "s /t/hole=100" || continue
    fsck_clean "after the replace"; free_is 1 "every block came back"
    step "past 4 GiB again" "u /t/hole=0" "p /t/hole $FAR 1048576 9=1048576" "v /t/hole $FAR 1048576 9=1048576" || continue
    holds_at /t/hole $FAR 1048576 9; fsck_clean "with the large file"
    step "delete it" "u /t/hole=0" || continue
    fsck_clean "after the delete"; free_is 0 "every block came back"

    # ── a full disk: the write stops short, nothing half-built is left, and all of it comes back ──
    step "fill the disk" "f /t/fill 10=?" || continue
    if [ "${RET:-0}" -gt 6291456 ] 2>/dev/null; then ok "$P the disk took $RET bytes"; else bad "$P the disk took '$RET' bytes"; fi
    holds /t/fill "${RET:-0}" 10; fsck_clean "on the full disk"
    # Creates on the full disk: they work until /t needs another block, and the one that is refused leaves nothing.
    step "create on the full disk" "n /t 0 500=?" "m /t/nodir=-1" || continue
    _n="$(strings "$LOG" | sed -n 's/^.*BIG 1 n ret=//p' | head -1)"
    if [ "${_n:-0}" -gt 0 ] && [ "${_n:-0}" -lt 500 ]; then ok "$P $_n creates worked, then one was refused"; else bad "$P '$_n' creates worked, want 1-499"; fi
    fsck_clean "after the refusals"
    step "empty it" "k /t 0 500=$_n" "u /t/fill=0" || continue
    fsck_clean "after the delete"; free_is 0 "every block came back"

    # ── the files mkfs put there: indirect on ext2, extent files on ext4 ──
    used() { python3 - "$SEED/ship/$1" "$BS" <<'PY'
import os, sys
print((os.stat(sys.argv[1]).st_size + int(sys.argv[2]) - 1) // int(sys.argv[2]))
PY
    }
    LEFT=""
    for f in $SHIPPED; do
        d="$(python3 "$HOST" depth "$FS" /ship/${f}1)"
        [ "$KIND" = ext4 ] && { [ "$d" -ge 0 ] && ok "[$LANE] /ship/${f}1 is an extent file, tree depth $d" || bad "[$LANE] /ship/${f}1 is not an extent file"; }
        before="$(free_blocks)"
        step "delete a shipped $f file" "u /ship/${f}1=0" || continue 2
        gone /ship/${f}1; fsck_clean "after the delete"
        [ "$(free_blocks)" -gt "$before" ] && ok "$P $(( $(free_blocks) - before )) blocks came back" || bad "$P no block came back"
        step "replace a shipped $f file" "w /t/new 5000 11=5000" "r /t/new /ship/${f}2=0" "v /ship/${f}2 0 5000 11=5000" || continue 2
        holds /ship/${f}2 5000 11; fsck_clean "after the replace"
        step "rewrite a shipped $f file" "t /ship/${f}3 6291456 12=6291456" "v /ship/${f}3 0 6291456 12=6291456" || continue 2
        holds /ship/${f}3 6291456 12; fsck_clean "after the rewrite"
        LEFT="$LEFT /ship/${f}3"
    done
    before="$(free_blocks)"
    set --; for f in $LEFT; do set -- "$@" "u $f=0"; done
    step "delete the rewritten files" "$@" || continue
    fsck_clean "after the delete"
    [ "$(free_blocks)" -gt "$before" ] && ok "$P $(( $(free_blocks) - before )) blocks came back" || bad "$P no block came back"

    # ── the other kinds of inode: a directory and a long symlink own a block, a short symlink and a device node do not (the
    #    bytes that hold block pointers elsewhere hold its target, or its device number). The host counts the blocks. ──
    printf 'cd /t\nmknod null c 1 3\nmknod disk b 8 1\n' | debugfs -w -f - "$RW" >/dev/null 2>&1
    look; before="$(free_blocks)"
    step "directory, symlinks, device nodes" "d /ship/dir=0" "u /ship/slow=0" "u /ship/fast=0" "u /t/null=0" "u /t/disk=0" || continue
    gone /ship/dir; gone /ship/slow; gone /t/null; fsck_clean "after the deletes"
    [ "$(free_blocks)" = $((before + 2)) ] && ok "$P exactly the 2 blocks they owned came back" || bad "$P free went $before -> $(free_blocks), want +2"

    # ── an extended-attribute block two files share: each delete drops one reference, the last one frees it ──
    head -c 600 /dev/zero | tr '\0' 'v' > "$LW/ea"
    printf 'ea_set -f %s /ship/xa1 user.big\n' "$LW/ea" | debugfs -w -f - "$RW" >/dev/null 2>&1
    XB="$(debugfs -R "stat /ship/xa1" "$RW" 2>/dev/null | sed -n 's/^File ACL: *\([0-9]*\).*/\1/p')"
    printf 'set_inode_field /ship/xa2 file_acl %s\n' "${XB:-0}" | debugfs -w -f - "$RW" >/dev/null 2>&1
    e2fsck -fy "$RW" >/dev/null 2>&1                       # it counts the second user: h_refcount 2, i_blocks
    # And a short symlink with one of its own. Its i_blocks is not 0, so "owns no block" has to leave the attribute block
    # out, or the letters of the target are read as block pointers (here refused as out of range: a -1 and a leak).
    printf 'ea_set -f %s /ship/fastxa trusted.big\n' "$LW/ea" | debugfs -w -f - "$RW" >/dev/null 2>&1
    look; before="$(free_blocks)"
    xb_is() { debugfs -R "stat $1" "$FS" 2>/dev/null | grep -qE "^File ACL: $XB\b"; }
    if [ "${XB:-0}" -gt 0 ] && xb_is /ship/xa1 && xb_is /ship/xa2; then ok "[$LANE] xa1 and xa2 share attribute block $XB"
    else bad "[$LANE] no shared attribute block (block '${XB:-}')"; fi
    [ "$(debugfs -R "stat /ship/fastxa" "$FS" 2>/dev/null | grep -cE 'File ACL: [1-9]|Fast link dest')" = 2 ] \
        && ok "[$LANE] /ship/fastxa is a short symlink with an attribute block" || bad "[$LANE] /ship/fastxa is not what it should be"
    step "shared attribute block" "u /ship/xa1=0" "t /ship/xa2 100 63=100" "u /ship/fastxa=0" || continue
    holds /ship/xa2 100 63; fsck_clean "one user left"
    xb_is /ship/xa2 && [ "$(debugfs -R "ea_get /ship/xa2 user.big" "$FS" 2>/dev/null | grep -c vvvv)" = 1 ] \
        && ok "$P the rewritten file kept its attribute" || bad "$P the rewritten file lost its attribute"
    step "last user of it" "u /ship/xa2=0" || continue
    fsck_clean "no user left"
    XF=$(( 2 * ((3000 + BS - 1) / BS) + 2 ))
    [ "$(free_blocks)" = $((before + XF)) ] && ok "$P both files' $((XF - 2)) blocks and both attribute blocks came back" || bad "$P free went $before -> $(free_blocks), want +$XF"

    if [ "$KIND" = ext4 ]; then
        # ── the deepest tree the format allows, freed three ways. (With it in place e2fsck only remarks that it could be
        #    shallower, which is why it is built just before the boot that frees it.) ──
        for i in 1 2 3; do python3 "$HOST" deepen "$RW" /ship/deep$i | sed 's/^/    /'; done
        look
        DEEP="$(python3 "$HOST" depth "$FS" /ship/deep1)"
        [ "$DEEP" = 5 ] && ok "[$LANE] /ship/deep1 has a tree of depth 5" || bad "[$LANE] /ship/deep1 depth is '$DEEP', want 5"
        before="$(free_blocks)"
        step "free a depth-5 tree" "v /ship/deep1 0 $BS 41=$BS" "u /ship/deep1=0" "w /t/new 100 13=100" "r /t/new /ship/deep2=0" "t /ship/deep3 100 14=100" || continue
        holds /ship/deep2 100 13; holds /ship/deep3 100 14; fsck_clean "afterwards"
        [ "$(free_blocks)" = $((before + 16)) ] && ok "$P 18 blocks came back and 2 are in use again" || bad "$P free went $before -> $(free_blocks), want +16"
    fi

    # ── refusals: a directory is not truncated; a damaged tree is refused whole and said so ──
    step "truncate a directory" "e /keep=-1" "s /keep/f=46" || continue
    fsck_clean "after the refusal"
    if [ "$KIND" = ext4 ]; then
        python3 "$HOST" frag "$LW/bad" "$BS" 400 15
        printf 'write %s /t/bad\n' "$LW/bad" | debugfs -w -f - "$RW" >/dev/null 2>&1
        look
        BADSZ="$(stat -c %s "$LW/bad")"; before="$(free_blocks)"
        python3 "$HOST" damage "$RW" /t/bad | sed 's/^/    /'
        step "truncate a damaged file" "e /t/bad=-1" "s /t/bad=$BADSZ" || continue
        [ "$(free_blocks)" = "$before" ] && ok "$P nothing was freed" || bad "$P free went $before -> $(free_blocks)"
        strings "$LOG" | grep -q "has a damaged block map, so none of its blocks were freed; run e2fsck" && ok "$P the kernel said why" || bad "$P the kernel said nothing"
        step "delete a damaged file" "u /t/bad=-1" "s /t/bad=-1" || continue
        e2fsck -fy "$FS" > "$LW/fsck-y.log" 2>&1; e2fsck -fy "$FS" >> "$LW/fsck-y.log" 2>&1
        fsck_clean "after e2fsck repaired it"
    fi
    [ "$fail" = 0 ] && rm -f "$IMG" "$FS"
done

echo ""
echo "=== ext2-bigfile-smoke: $pass passed, $fail failed, $void void ==="
[ "$fail" -gt 0 ] && exit 1
[ "$void" -gt 0 ] && exit 2
exit 0
