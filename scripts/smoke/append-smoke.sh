#!/bin/bash
# append-smoke — agnos 1.58.0: open#7's AO_APPEND on ext2, ZFS, FAT and exFAT, and what the FAT / exFAT fds were losing.
#
# Issue:  2026-12-21-an-append-open-writes-from-the-start-of-the-file (thoth 0.56.4): the bit was accepted and ignored, so
#         an append overwrote the start of the file and answered its full count.
# Code:   kernel/core/vfs.cyr (vfs_write's ext2 arm; the write-back pool vfs_sec_wfile_*; the read fd vfs_sec_rfile_*),
#         kernel/core/zfs_write.cyr zfs_fd_write, kernel/core/fatfs.cyr, kernel/core/exfat.cyr.
#
# PLAIN kernel, tests/append seeded as /bin/agnsh, one GPT disk with five partitions: the ESP, an ext2 root, the ZFS fixture's
# pool (scripts/tool/zfs-fixture.sh --ensure, the zfs-ring3-smoke payload), a FAT32 partition and an exFAT one — the last two
# "Microsoft basic data", so they mount writable at /mnt/fat and /mnt/exfat. The exFAT one is built here byte by byte
# (scripts/smoke/lib/exfat-seed.py): a contiguous directory of three clusters and a file over 4 GiB, which no tool on the
# host writes without mounting. One boot per -smp (default 1 and 4), each on a fresh copy: the APPX-* markers (header of
# tests/append/appx.cyr), no latched invariant, and then on the host the files as the disk has them, e2fsck, fsck.vfat and
# fsck.exfat clean.
# Env: APPX_SMP (default "1 4"); APPX_ZFS (default 1; 0 = no pool, its clauses are VOID); APPX_KERNEL=<plain kernel> boots a
#      prebuilt kernel (the falsification hook); QEMU_TRIES; QEMU_TIMEOUT (default 300); SMOKE_KVM (0 = TCG).
# Exit 0 = every check of every boot PASSED; 1 = any FAIL; 2 = a boot never booted, or no ZFS pool, and nothing failed.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
. "$ROOT/scripts/smoke/lib/ring3-seed.sh"

echo "=== append smoke (AO_APPEND on ext2, ZFS, FAT, exFAT; the FAT / exFAT write-back pool and read fd) ==="
ring3_seed_init || exit 1
for t in debugfs e2fsck cyrius python3 mkfs.vfat fsck.vfat mkfs.exfat fsck.exfat mtype; do
    command -v "$t" >/dev/null 2>&1 || { echo "  ERROR: missing tool '$t' — this gate measured NOTHING"; exit 1; }
done

WORK="$ROOT/build/append-smoke"; LOGS="$ROOT/build/append-smoke-logs"
rm -rf "$WORK" "$LOGS"; mkdir -p "$WORK" "$LOGS"

pass=0; fail=0; void=0
ok()   { echo "  PASS: $1"; pass=$((pass + 1)); }
bad()  { echo "  FAIL: $1"; fail=$((fail + 1)); }
want() { if strings "$LOG" | grep -qE -- "$1"; then ok "$2"; else bad "$2 (missing: $1)"; fi; }
deny() { if strings "$LOG" | grep -qE -- "$1"; then bad "$2"; strings "$LOG" | grep -E -- "$1" | head -5 | sed 's/^/        /'; else ok "$2"; fi; }

# ── the kernel ──
if [ -n "${APPX_KERNEL:-}" ]; then
    KERNEL="$APPX_KERNEL"
    echo "  using the PREBUILT kernel $KERNEL (the falsification hook)"
else
    sh "$ROOT/scripts/build.sh" > "$LOGS/build-plain.log" 2>&1 || { echo "  ERROR: plain build failed (see $LOGS/build-plain.log)"; exit 1; }
    smoke_require_image "$ROOT/build/agnos" "" || exit 1
    KERNEL="$WORK/agnos-plain"
    cp "$ROOT/build/agnos" "$KERNEL"
fi

# ── the probe (rebuilt every run: the stale-artifact lesson) ──
( cd "$ROOT/tests/append" && rm -f build/appx && cyrius build --agnos appx.cyr build/appx ) > "$LOGS/appx-build.log" 2>&1 \
    || { echo "  ERROR: appx build failed (see $LOGS/appx-build.log)"; exit 1; }
SEED="$WORK/seed"
mkdir -p "$SEED/bin" "$SEED/mnt/zfs"
cp "$ROOT/tests/append/build/appx" "$SEED/bin/agnsh"

# ── the ZFS pool (the zfs-ring3-smoke payload, so the fixture it ensured serves this run too) ──
POOL=""
if [ "${APPX_ZFS:-1}" = "1" ]; then
    ( cd "$ROOT/tests/zfs" && rm -f build/zfsx && cyrius build --agnos zfsx.cyr build/zfsx ) > "$LOGS/zfsx-build.log" 2>&1
    if [ -f "$ROOT/tests/zfs/build/zfsx" ]; then
        mkdir -p "$WORK/payload"; cp "$ROOT/tests/zfs/build/zfsx" "$WORK/payload/zfsx"
        FIX="$(bash "$ROOT/scripts/tool/zfs-fixture.sh" --ensure --payload "$WORK/payload" 2>"$LOGS/zfs-fixture.log" | tail -1)"
        if [ -n "$FIX" ] && [ -f "$FIX/DONE" ] && [ -f "$FIX/main.img" ]; then POOL="$FIX/main.img"; fi
    fi
    if [ -z "$POOL" ]; then echo "  NOTE: no ZFS fixture (see $LOGS/zfs-fixture.log) — the ZFS clauses will be VOID"; fi
fi
PMIB=1
[ -n "$POOL" ] && { PMIB=$(( ($(stat -c %s "$POOL") + 1048575) / 1048576 )); echo "  pool: $POOL ($PMIB MiB)"; }

# ── the data partitions ──
FATMIB=40; EXMIB=5120
python3 -I -c "
import sys
open(sys.argv[1],'wb').write(bytes(((i*7 + i//256) & 255) for i in range(10000)))" "$WORK/BIG.BIN" || exit 1
truncate -s "${FATMIB}M" "$WORK/fat.img" && mkfs.vfat -F 32 -s 1 -n APPFAT "$WORK/fat.img" >/dev/null || exit 1
mcopy -i "$WORK/fat.img" "$WORK/BIG.BIN" ::BIG.BIN || exit 1
truncate -s "${EXMIB}M" "$WORK/exfat.img" && mkfs.exfat -c 4096 -L APPEX "$WORK/exfat.img" > "$LOGS/mkfs-exfat.log" 2>&1 || exit 1
python3 -I "$ROOT/scripts/smoke/lib/exfat-seed.py" seed "$WORK/exfat.img" "$WORK/BIG.BIN" || { echo "  ERROR: exfat seed"; exit 1; }
fsck.exfat -n "$WORK/exfat.img" > "$LOGS/exfat-seed.fsck.log" 2>&1 || { echo "  ERROR: the seeded exFAT volume is not clean"; tail -5 "$LOGS/exfat-seed.fsck.log"; exit 1; }

FATAT=$(( 100 + PMIB )); EXAT=$(( FATAT + FATMIB )); END=$(( EXAT + EXMIB ))
IMG="$WORK/A.img"
truncate -s $(( END + 1 ))M "$IMG" || exit 1
parted -s "$IMG" mklabel gpt \
    mkpart ESP fat32 1MiB 33MiB set 1 esp on \
    mkpart agnos-fs ext2 33MiB 100MiB \
    mkpart zfs 100MiB ${FATAT}MiB \
    mkpart fatdata ${FATAT}MiB ${EXAT}MiB \
    mkpart exdata ${EXAT}MiB ${END}MiB || exit 1
sgdisk -t 2:8300 -t 3:a504 -t 4:0700 -t 5:0700 "$IMG" >/dev/null || exit 1
mformat -i "$IMG"@@1048576 -F || exit 1
mmd -i "$IMG"@@1048576 ::EFI ::EFI/BOOT ::boot || exit 1
mcopy -i "$IMG"@@1048576 "$R3_GNOBOOT" ::EFI/BOOT/BOOTX64.EFI || exit 1
mcopy -i "$IMG"@@1048576 "$KERNEL" ::boot/agnos || exit 1
mkfs.ext2 -F -q -L AGNOS-APP -b 4096 -m 0 \
    -O "${EXT2_SMOKE_FEATURES:-^resize_inode,^dir_index,^metadata_csum,^64bit,^uninit_bg}" \
    -d "$SEED" -E offset=$(( 33 * 1048576 )) "$IMG" $(( 67 * 1048576 / 4096 )) || exit 1
[ -n "$POOL" ] && { dd if="$POOL" of="$IMG" bs=1M seek=100 conv=notrunc,sparse status=none || exit 1; }
dd if="$WORK/fat.img" of="$IMG" bs=1M seek=$FATAT conv=notrunc,sparse status=none || exit 1
dd if="$WORK/exfat.img" of="$IMG" bs=1M seek=$EXAT conv=notrunc,sparse status=none || exit 1
rm -f "$WORK/fat.img" "$WORK/exfat.img"

STREAM="MODE-READ MODE-WRITE MODE-BOTH MODE-CREAT ROW1 POSITION ROW2 ROW3 ROW4 TWO-PROCESSES INHERITED READER-SEES TRUNC CREAT AFTER-TRUNC RDWR"
BUFFER="$STREAM BIG CHILD-EXITS OVER-4096 TRUNC2 CREAT2 FSYNC POOL-NOT-LEAKED INHERITED-CLOSED REDIRECTED TWO-READERS EMPTY UNLINK-DIR DOTS UD-GONE BIG-READ BIG-APPEND"
MARKS=""
for m in $STREAM; do MARKS="$MARKS EXT2-$m"; done
[ -n "$POOL" ] && for m in $STREAM BIG; do MARKS="$MARKS ZFS-$m"; done
for m in $BUFFER; do MARKS="$MARKS FAT-$m"; done
for m in $BUFFER HOSTDIR-READ HOSTDIR-GROW GROWN-NOT-EMPTY HUGE-RENAME; do MARKS="$MARKS EXFAT-$m"; done
NMARK=$(echo $MARKS | wc -w)

R3_MEM="${R3_MEM:-1024M}"; export R3_MEM
for smp in ${APPX_SMP:-1 4}; do
    LOG="$LOGS/append-smp$smp.log"; : > "$LOG"
    R3_ACCEL="$(smoke_accel "$smp")"; export R3_ACCEL
    P="[smp$smp]"
    echo ""
    echo "Boot $P: -smp $smp  accel: $R3_ACCEL"
    cp --sparse=always "$IMG" "$WORK/A-$smp.img"
    ring3_seed_boot "$WORK/A-$smp.img" "$LOG" "APPX-DONE" "${QEMU_TIMEOUT:-300}" "$WORK" -smp "$smp"
    if [ $? -eq 2 ]; then echo "  VOID: $P never booted"; void=$((void + 1)); continue; fi
    strings "$LOG" | grep -E "APPX|kybernet: (exec|emergency)" | sed 's/^/    /'
    want "kybernet: exec /bin/agnsh"     "$P kybernet launched appx"
    for m in $MARKS; do want "APPX-$m-OK" "$P $m"; done
    if [ -z "$POOL" ]; then echo "  VOID: $P the ZFS clauses (no pool attached)"; void=$((void + 1)); fi
    want "APPX-DONE pass=$NMARK fail=0"  "$P APPX-DONE pass=$NMARK fail=0"
    deny "APPX-FAIL-"                    "$P no FAIL marker"
    deny "kybernet: emergency"           "$P appx exited 0"
    deny "$SMOKE_INVARIANT_DENY"         "$P no latched invariant"

    # ── what the disk has ──
    dd if="$WORK/A-$smp.img" of="$WORK/ext2.part" bs=1M skip=33 count=67 status=none
    if e2fsck -fn "$WORK/ext2.part" > "$LOGS/append-smp$smp.e2fsck.log" 2>&1; then ok "$P e2fsck -fn clean"
    else bad "$P e2fsck -fn reported problems:"; sed 's/^/        /' "$LOGS/append-smp$smp.e2fsck.log" | head -20; fi
    [ "$(debugfs -R "cat /ap/KEEP.TXT" "$WORK/ext2.part" 2>/dev/null | tr '\n' '|')" = "k1|k2|" ] \
        && ok "$P on disk: ext2 KEEP.TXT has both lines" || bad "$P on disk: ext2 KEEP.TXT"
    dd if="$WORK/A-$smp.img" of="$WORK/fat.part" bs=1M skip=$FATAT count=$FATMIB status=none
    if fsck.vfat -n "$WORK/fat.part" > "$LOGS/append-smp$smp.fsckvfat.log" 2>&1; then ok "$P fsck.vfat -n clean"
    else bad "$P fsck.vfat -n reported problems:"; sed 's/^/        /' "$LOGS/append-smp$smp.fsckvfat.log" | head -20; fi
    [ "$(mtype -i "$WORK/fat.part" ::KEEP.TXT 2>/dev/null | tr '\n' '|')" = "k1|k2|" ] \
        && ok "$P on disk: FAT KEEP.TXT has both lines" || bad "$P on disk: FAT KEEP.TXT"
    dd if="$WORK/A-$smp.img" of="$WORK/exfat.part" bs=1M skip=$EXAT count=$EXMIB conv=sparse status=none
    if fsck.exfat -n "$WORK/exfat.part" > "$LOGS/append-smp$smp.fsckexfat.log" 2>&1; then ok "$P fsck.exfat -n clean"
    else bad "$P fsck.exfat -n reported problems:"; sed 's/^/        /' "$LOGS/append-smp$smp.fsckexfat.log" | head -20; fi
    python3 -I "$ROOT/scripts/smoke/lib/exfat-seed.py" check "$WORK/exfat.part" > "$LOGS/append-smp$smp.exfat.log" 2>&1
    while IFS= read -r l; do
        case "$l" in "OK "*) ok "$P on disk: exFAT ${l#OK }" ;; *) bad "$P on disk: exFAT $l" ;; esac
    done < "$LOGS/append-smp$smp.exfat.log"
    [ "$(grep -c '^OK ' "$LOGS/append-smp$smp.exfat.log")" = 4 ] || bad "$P on disk: the exFAT reader did not reach its four checks"
    rm -f "$WORK/ext2.part" "$WORK/fat.part" "$WORK/exfat.part" "$WORK/A-$smp.img"
done

echo ""
echo "=== append-smoke: $pass passed, $fail failed, $void void ==="
[ "$fail" -gt 0 ] && exit 1
[ "$void" -gt 0 ] && exit 2
exit 0
