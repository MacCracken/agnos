#!/bin/bash
# fs-hostile-smoke — agnos 1.58.0: a disk that lies, or that was pulled out. What the file systems read off it is somebody
# else's word: a volume longer than its partition, a root directory past the end, a superblock whose groups do not fit their
# bitmaps, a journal whose ring holds older transactions after the newest.
#
# Code: kernel/core/ext2.cyr (ext2_init's geometry, ext2_blk_ok, ext2_jbd2_replay), fatfs.cyr (fatfs_parse_bpb, fat_vol_ok),
#       exfat.cyr (exfat_parse_boot, exfat_vol_ok).
#
# PLAIN kernel, tests/append seeded as /bin/agnsh with a file /hostile, which makes it try to create a file and a directory on every
# mount and end. One boot per lane:
#   short     ext2, FAT and exFAT each made longer than its partition, every block inside the partition in use; behind each, a
#             partition of zeros. Creates and writes are refused (1.58.1: a FAT / exFAT write at the write, as ext2's), and the
#             zeros are still zeros.
#   fatroot   a FAT whose root directory starts past its partition's end (the same check).
#   bpg       ext2 with 2^31 - 8 blocks per group: read-only, and the box is up after the refused creates.
#   isize     ext2 with 200-byte inodes; desc: 8-byte group descriptors: not mounted.
#   stale     ext4, a journal with one transaction and, after it in the log, a whole older one; many: 100 transactions; wrap: one
#             over the end of the log. What the file holds afterwards is the newest one's.
#   gdtcsum   ext4 with uninit_bg checksums (which agnos cannot write) and a dirty journal: replayed, and still read-only.
# Env: FSH_LANES (default all); FSH_KERNEL=<plain kernel> boots a prebuilt kernel (the falsification hook); QEMU_TRIES;
#      QEMU_TIMEOUT (default 120); SMOKE_KVM.
# Exit 0 = every check PASSED; 1 = any FAIL; 2 = a boot never booted and nothing failed.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
. "$ROOT/scripts/smoke/lib/ring3-seed.sh"
LIB="$ROOT/scripts/smoke/lib"

echo "=== fs-hostile smoke (a disk that lies: ext2 / ext4 / FAT / exFAT geometry and the journal's ring) ==="
ring3_seed_init || exit 1
for t in debugfs e2fsck mkfs.ext4 cyrius python3 mkfs.vfat mkfs.exfat cmp; do
    command -v "$t" >/dev/null 2>&1 || { echo "  ERROR: missing tool '$t' — this gate measured NOTHING"; exit 1; }
done

WORK="$ROOT/build/fs-hostile-smoke"; LOGS="$ROOT/build/fs-hostile-smoke-logs"
rm -rf "$WORK" "$LOGS"; mkdir -p "$WORK" "$LOGS"
pass=0; fail=0; void=0
ok()   { echo "  PASS: $1"; pass=$((pass + 1)); }
bad()  { echo "  FAIL: $1"; fail=$((fail + 1)); }
want() { if strings "$LOG" | grep -qE -- "$1"; then ok "$2"; else bad "$2 (missing: $1)"; fi; }
deny() { if strings "$LOG" | grep -qE -- "$1"; then bad "$2"; strings "$LOG" | grep -E -- "$1" | head -5 | sed 's/^/        /'; else ok "$2"; fi; }

if [ -n "${FSH_KERNEL:-}" ]; then
    KERNEL="$FSH_KERNEL"
    echo "  using the PREBUILT kernel $KERNEL (the falsification hook)"
else
    sh "$ROOT/scripts/build.sh" > "$LOGS/build-plain.log" 2>&1 || { echo "  ERROR: plain build failed (see $LOGS/build-plain.log)"; exit 1; }
    smoke_require_image "$ROOT/build/agnos" "" || exit 1
    KERNEL="$WORK/agnos-plain"
    cp "$ROOT/build/agnos" "$KERNEL"
fi
( cd "$ROOT/tests/append" && rm -f build/appx && cyrius build --agnos appx.cyr build/appx ) > "$LOGS/appx-build.log" 2>&1 \
    || { echo "  ERROR: appx build failed (see $LOGS/appx-build.log)"; exit 1; }
SEED="$WORK/seed"; mkdir -p "$SEED/bin"
cp "$ROOT/tests/append/build/appx" "$SEED/bin/agnsh"
touch "$SEED/hostile"
head -c 4096 /dev/zero | tr '\0' '-' > "$SEED/j.txt"

R3_MEM="${R3_MEM:-512M}"; export R3_MEM
R3_ACCEL="$(smoke_accel 1)"; export R3_ACCEL
EX2="^resize_inode,^dir_index,^metadata_csum,^64bit,^uninit_bg"

# image <root volume> <its partition's MiB> [<type> <volume> <MiB>]...: the ESP 1-33, the root, and after EVERY partition from the
# root on, a 24 MiB one of zeros. Sets IMG, and ZAT, the MiB offsets of the zeros.
image() {
    IMG="$WORK/$L.img"; ZAT=""
    local at=33 n=2 args="mkpart ESP fat32 1MiB 33MiB set 1 esp on" types="" copies="" v m t
    t=8300
    while [ $# -gt 0 ]; do
        v="$1"; m="$2"; shift 2
        args="$args mkpart v$n ${at}MiB $((at + m))MiB mkpart z$n $((at + m))MiB $((at + m + 24))MiB"
        types="$types -t $n:$t -t $((n + 1)):8301"
        copies="$copies $v:$at:$m"; ZAT="$ZAT $((at + m))"
        at=$((at + m + 24)); n=$((n + 2))
        t=0700
    done
    rm -f "$IMG"; truncate -s $((at + 1))M "$IMG" || return 1
    parted -s "$IMG" mklabel gpt $args || return 1
    sgdisk $types "$IMG" >/dev/null || return 1
    mformat -i "$IMG"@@1048576 -F || return 1
    mmd -i "$IMG"@@1048576 ::EFI ::EFI/BOOT ::boot || return 1
    mcopy -i "$IMG"@@1048576 "$R3_GNOBOOT" ::EFI/BOOT/BOOTX64.EFI || return 1
    mcopy -i "$IMG"@@1048576 "$KERNEL" ::boot/agnos || return 1
    for v in $copies; do
        dd if="${v%%:*}" of="$IMG" bs=1M seek="$(echo "$v" | cut -d: -f2)" count="${v##*:}" conv=notrunc status=none || return 1
    done
    return 0
}
boot() {
    LOG="$LOGS/$L.log"; : > "$LOG"
    ring3_seed_boot "$IMG" "$LOG" "$1" "${QEMU_TIMEOUT:-120}" "$WORK" -smp 1
    if [ $? -eq 2 ]; then echo "  VOID: [$L] never booted"; void=$((void + 1)); return 1; fi
    strings "$LOG" | grep -E "APPX|ext2: |jbd2: (replay|DIRTY|clean)|fat: mounted|exfat: mounted|kybernet: (exec|emergency)|PANIC|EXCEPTION" | sed 's/^/    /'
    return 0
}
alive() {
    want "APPX-HOSTILE-DONE" "[$L] the ring-3 program ran to its end"
    deny "$SMOKE_INVARIANT_DENY" "[$L] no latched invariant"
}
zeros() {
    local z i=0
    for z in $ZAT; do
        i=$((i + 1))
        if dd if="$IMG" bs=1M skip="$z" count=24 status=none | cmp -s - <(head -c $((24 * 1048576)) /dev/zero); then
            ok "[$L] the partition behind volume $i is untouched"
        else bad "[$L] the partition behind volume $i was WRITTEN"; fi
    done
}
ext() { rm -f "$WORK/$1"; truncate -s "$2" "$WORK/$1"; shift; shift; "$@"; }
poke() { python3 -I -c "
import struct,sys
f=open(sys.argv[1],'r+b'); f.seek(1024+int(sys.argv[2])); f.write(struct.pack(sys.argv[3],int(sys.argv[4])))" "$@"; }

for L in ${FSH_LANES:-short fatroot bpg isize desc stale many wrap gdtcsum}; do
    echo ""; echo "Lane $L"
    case "$L" in
    short)
        ext e.vol 67M mkfs.ext2 -F -q -b 4096 -m 0 -O "$EX2" -d "$SEED" "$WORK/e.vol" || exit 1
        ext f.vol 60M mkfs.vfat -F 32 -s 1 "$WORK/f.vol" >/dev/null || exit 1
        ext x.vol 60M mkfs.exfat -c 4096 "$WORK/x.vol" >/dev/null 2>&1 || exit 1
        python3 -I "$LIB/short-volume.py" ext2 "$WORK/e.vol" 47 && python3 -I "$LIB/short-volume.py" fat "$WORK/f.vol" 40 \
            && python3 -I "$LIB/short-volume.py" exfat "$WORK/x.vol" 40 || exit 1
        image "$WORK/e.vol" 47 "$WORK/f.vol" 40 "$WORK/x.vol" 40 || { echo "  ERROR: image"; exit 1; }
        boot "APPX-HOSTILE-DONE" || continue
        want "ext2: the file system is larger than its partition" "[$L] ext2 says it is cut short"
        # 1.58.1: FAT and exFAT write in place, so the write itself is refused, as ext2's is, and the close has nothing left
        # to write (0). At 1.58.0 the bytes went out at the close: the write answered its count and the close -1.
        want "APPX-HOSTILE FAT open=ok write=-1 close=0 mkdir=-1" "[$L] FAT: the write is refused, the mkdir too"
        want "APPX-HOSTILE EXFAT open=ok write=-1 close=0 mkdir=-1" "[$L] exFAT: the same"
        want "APPX-HOSTILE EXT2 open=ok write=-1" "[$L] ext2: the write is refused"
        alive; zeros ;;
    fatroot)
        ext e.vol 40M mkfs.ext2 -F -q -b 4096 -m 0 -O "$EX2" -d "$SEED" "$WORK/e.vol" || exit 1
        ext f.vol 60M mkfs.vfat -F 32 -s 1 "$WORK/f.vol" >/dev/null || exit 1
        python3 -I "$LIB/short-volume.py" fatroot "$WORK/f.vol" 40 || exit 1
        image "$WORK/e.vol" 40 "$WORK/f.vol" 40 || { echo "  ERROR: image"; exit 1; }
        boot "APPX-HOSTILE-DONE" || continue
        want "APPX-HOSTILE FAT open=-1 write=-1 close=-1 mkdir=-1" "[$L] nothing is created in it"
        alive; zeros ;;
    bpg|isize|desc)
        o="$EX2"; [ "$L" = desc ] && o="^resize_inode,^dir_index,^metadata_csum,64bit,extent,^uninit_bg"
        ext e.vol 40M mkfs.ext4 -F -q -b 4096 -m 0 -O "^has_journal,$o" -d "$SEED" "$WORK/e.vol" || exit 1
        case "$L" in
        bpg)   poke "$WORK/e.vol" 32 "<I" 2147483640 ;;
        isize) poke "$WORK/e.vol" 88 "<H" 200 ;;
        desc)  poke "$WORK/e.vol" 254 "<H" 8 ;;
        esac
        image "$WORK/e.vol" 40 || { echo "  ERROR: image"; exit 1; }
        if [ "$L" = bpg ]; then
            boot "APPX-HOSTILE-DONE" || continue
            want "ext2: a group is larger than its bitmap -- read-only" "[$L] mounted read-only, and says why"
            want "APPX-HOSTILE EXT2 open=-1 write=-1 close=-1 mkdir=-1" "[$L] nothing is created"
            alive
        else
            boot "kybernet: " || continue
            if [ "$L" = isize ]; then want "ext2: inode_size is not 128 or 256: 200" "[$L] refused by name"
            else want "ext2: s_desc_size is not 32 or 64: 8" "[$L] refused by name"; fi
            deny "ext2: mounted" "[$L] not mounted"
            deny "$SMOKE_INVARIANT_DENY" "[$L] no latched invariant"
        fi ;;
    stale|many|wrap|gdtcsum)
        o="metadata_csum"; [ "$L" = gdtcsum ] && o="^metadata_csum,uninit_bg"
        ext e.vol 64M mkfs.ext4 -F -q -b 4096 -m 0 -O "$o" -J size=4 -d "$SEED" "$WORK/e.vol" || exit 1
        lane="$L"; [ "$L" = gdtcsum ] && lane=stale
        T="$(python3 -I "$LIB/jbd2-seed.py" "$WORK/e.vol" /j.txt "$lane")" || { echo "  ERROR: journal"; exit 1; }
        image "$WORK/e.vol" 64 || { echo "  ERROR: image"; exit 1; }
        boot "APPX-HOSTILE-DONE" || continue
        n=1; [ "$L" = many ] && n=100; [ "$L" = wrap ] && n=2
        want "jbd2: replay: APPLIED $n tx" "[$L] $n replayed"
        dd if="$IMG" of="$WORK/part" bs=1M skip=33 count=64 status=none
        G="$(debugfs -R "cat /j.txt" "$WORK/part" 2>/dev/null | head -1)"
        [ "$G" = "$T" ] && ok "[$L] on disk: the file holds the newest transaction's bytes ('$T')" || bad "[$L] on disk: the file holds '$G', want '$T'"
        if [ "$L" = gdtcsum ]; then
            want "read-only all the same" "[$L] the replay does not make it writable"
            want "APPX-HOSTILE EXT2 open=-1 write=-1 close=-1 mkdir=-1" "[$L] nothing is created"
        else
            want "APPX-HOSTILE EXT2 open=ok write=3000 close=0 mkdir=0" "[$L] and it is writable after it"
        fi
        if e2fsck -fn "$WORK/part" > "$LOGS/$L.e2fsck.log" 2>&1; then ok "[$L] e2fsck -fn clean"
        else bad "[$L] e2fsck -fn reported problems:"; sed 's/^/        /' "$LOGS/$L.e2fsck.log" | head -12; fi
        alive; rm -f "$WORK/part" ;;
    *)  echo "  ERROR: no lane '$L'"; exit 1 ;;
    esac
    rm -f "$IMG"
done

echo ""
echo "=== fs-hostile-smoke: $pass passed, $fail failed, $void void ==="
[ "$fail" -gt 0 ] && exit 1
[ "$void" -gt 0 ] && exit 2
exit 0
