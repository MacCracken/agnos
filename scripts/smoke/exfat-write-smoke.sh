#!/bin/bash
# exFAT write smoke (agnos 1.34.1 bite 3 — dir-set create / content / delete).
#
# Boots the EXFAT_WRITE_SELFTEST kernel against a GPT disk (FAT32 ESP boot
# path + a `mkfs.exfat -c 512` Microsoft-Basic-Data p2). AGNOS mutates the
# exFAT volume (3a: creates EXWRITE.BIN by writing its 0x85/0xC0/0xC1
# dir-set with SetChecksum + NameHash). No seeding needed — AGNOS is the
# writer. After boot we extract the (now-mutated) exFAT partition back out
# of the image and run **`fsck.exfat -n`** — the independent structure +
# checksum oracle (the exFAT analogue of `fsck.fat -n` / `e2fsck -fn`).
# Gates:
#     exfatw: create EXWRITE.BIN rc=0   (AGNOS wrote the dir-set)
#     exfatw: create find-back OK       (AGNOS re-reads its own set)
#     fsck.exfat -n  -> clean, files >= 1   (host blesses the structure)
#
# Build first:  EXFAT_WRITE_SELFTEST=1 ./scripts/build.sh
# Requires: qemu-system-x86_64, OVMF, parted, sgdisk, mtools, mkfs.exfat,
#           fsck.exfat (exfatprogs), dd, strings, awk. gnoboot at ../gnoboot/build/.
# Exit 0 if all gates pass; 1 otherwise.

set -u

# ⚠ TWO levels up: this script lives in scripts/<group>/ since the 1.56.22 split.
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GNOBOOT_ROOT="${GNOBOOT_ROOT:-${SIBLINGS_ROOT:-$ROOT/..}/gnoboot}"

OVMF_CODE_CANDIDATES="
    /usr/share/edk2/x64/OVMF_CODE.4m.fd
    /usr/share/edk2/x64/OVMF_CODE.fd
    /usr/share/OVMF/OVMF_CODE.fd
    /usr/share/OVMF/OVMF_CODE_4M.fd
"
OVMF_VARS_CANDIDATES="
    /usr/share/edk2/x64/OVMF_VARS.4m.fd
    /usr/share/edk2/x64/OVMF_VARS.fd
    /usr/share/OVMF/OVMF_VARS.fd
    /usr/share/OVMF/OVMF_VARS_4M.fd
"
OVMF_CODE=""; for c in $OVMF_CODE_CANDIDATES; do [ -f "$c" ] && { OVMF_CODE="$c"; break; }; done
OVMF_VARS_SRC=""; for c in $OVMF_VARS_CANDIDATES; do [ -f "$c" ] && { OVMF_VARS_SRC="$c"; break; }; done
[ -z "$OVMF_CODE" ] || [ -z "$OVMF_VARS_SRC" ] && { echo "ERROR: OVMF not found"; exit 1; }

for tool in qemu-system-x86_64 parted sgdisk mformat mmd mcopy mkfs.exfat fsck.exfat dd strings awk; do
    command -v "$tool" >/dev/null 2>&1 || { echo "ERROR: missing tool '$tool'"; exit 1; }
done

GNOBOOT="$GNOBOOT_ROOT/build/BOOTX64.EFI"
AGNOS="$ROOT/build/agnos"
[ -f "$GNOBOOT" ] || { echo "ERROR: gnoboot not built at $GNOBOOT"; exit 1; }
[ -f "$AGNOS" ]   || { echo "ERROR: agnos not built — run EXFAT_WRITE_SELFTEST=1 ./scripts/build.sh"; exit 1; }

WORK="$ROOT/build/exfat-write-smoke"
LOGS="$ROOT/build/exfat-write-smoke-logs"
rm -rf "$WORK" "$LOGS"; mkdir -p "$WORK" "$LOGS"

IMG="$WORK/agnos-exfat.img"

echo "Building GPT disk (FAT32 ESP + exFAT MSFT-Basic partition)..."
dd if=/dev/zero of="$IMG" bs=1M count=128 status=none
parted -s "$IMG" mklabel gpt \
    mkpart ESP fat32 1MiB 33MiB set 1 esp on \
    mkpart exfatdata 33MiB 100MiB
sgdisk -t 2:0700 "$IMG" >/dev/null

mformat -i "$IMG"@@1048576 -F
mmd -i "$IMG"@@1048576 ::EFI ::EFI/BOOT ::boot
mcopy -i "$IMG"@@1048576 "$GNOBOOT" ::EFI/BOOT/BOOTX64.EFI
mcopy -i "$IMG"@@1048576 "$AGNOS" ::boot/agnos

P2_FIRST=$(sgdisk -i 2 "$IMG" | awk '/First sector:/ {print $3}')
P2_SECTORS=$(sgdisk -i 2 "$IMG" | awk '/Partition size:/ {print $3}')
[ -n "$P2_FIRST" ] && [ -n "$P2_SECTORS" ] || { echo "ERROR: could not read p2 geometry"; exit 1; }
echo "  p2: first_lba=$P2_FIRST sectors=$P2_SECTORS"

EXPART="$WORK/exfat.part"
dd if=/dev/zero of="$EXPART" bs=512 count="$P2_SECTORS" status=none
mkfs.exfat -c 512 "$EXPART" >/dev/null 2>&1 || { echo "ERROR: mkfs.exfat failed"; exit 1; }
dd if="$EXPART" of="$IMG" bs=512 seek="$P2_FIRST" conv=notrunc status=none

echo "Booting EXFAT_WRITE_SELFTEST kernel (AGNOS mutates the exFAT volume)..."
cp "$OVMF_VARS_SRC" "$WORK/vars.fd"; chmod +w "$WORK/vars.fd"
LOG="$LOGS/exfat-write-selftest.log"
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
qemu_dwell_kernel "$LOG" "agnos>" "${QEMU_TIMEOUT:-150}" "$WORK/vars.fd" "$OVMF_VARS_SRC" \
    qemu-system-x86_64 \
    -machine q35 -m 512M -cpu max \
    -drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE" \
    -drive "if=pflash,format=raw,file=$WORK/vars.fd" \
    -drive "file=$IMG,format=raw,if=none,id=disk0" \
    -device "nvme,drive=disk0,serial=AGNOS-EXFATWR" \
    -serial stdio -display none -no-reboot

if [ ! -s "$LOG" ]; then
    echo "  ERROR: QEMU produced NO boot output (0-byte log) — launch failure, not an exFAT result."
    echo "         Check stale loop mounts: losetup -a ; mount | grep exfat — then re-run. Log: $LOG"
    exit 2
fi

echo ""
echo "  --- exfat write lines from boot log ---"
strings "$LOG" | grep -E "^(\[[^]]*\] )?exfat:|^exfatw:" | sed 's/^/  /'
echo ""

# Wrong-build guard. The exFAT write self-test only exists in a kernel built
# with EXFAT_WRITE_SELFTEST=1; a production / EXEC_SELFTEST build boots fine
# but emits ZERO `exfatw:` lines, so AGNOS never mutates the volume. Without
# this guard that surfaces as 25 red gates + "fsck clean but no file counted"
# — a misleading cascade that reads like an exFAT-backend / mkfs-format bug
# (it was misfiled exactly that way as the 2026-05-31 mkfs-1.3.2-drift issue,
# whose real cause was the smoke run against a leftover exec-iron build).
# Distinguish "kernel booted but selftest absent" from a genuine result.
if ! strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw:"; then
    echo "  ERROR: kernel booted but produced NO 'exfatw:' lines — this build does"
    echo "         NOT contain the exFAT write self-test. Rebuild with the flag:"
    echo "             EXFAT_WRITE_SELFTEST=1 ./scripts/build.sh"
    echo "         (a leftover production / EXEC_SELFTEST build/agnos is the usual cause). Log: $LOG"
    exit 2
fi

# Extract the mutated exFAT partition back out of the image and fsck it.
EXAFTER="$WORK/exfat-after.part"
dd if="$IMG" of="$EXAFTER" bs=512 skip="$P2_FIRST" count="$P2_SECTORS" status=none
echo "  --- fsck.exfat -n (post-boot partition) ---"
FSCK_OUT="$(fsck.exfat -n "$EXAFTER" 2>&1)"
echo "$FSCK_OUT" | sed 's/^/  /'
echo ""

rc=0
# 3a — empty-file create (dir-set + SetChecksum + NameHash)
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: create EXWRITE.BIN rc=0" \
    && echo "  PASS: 3a AGNOS wrote the dir-set (create rc=0)" \
    || { echo "  FAIL: 3a create rc != 0"; rc=1; }
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: create find-back OK" \
    && echo "  PASS: 3a AGNOS re-read its own dir-set (find-back)" \
    || { echo "  FAIL: 3a find-back"; rc=1; }
# 3b — content write (bitmap alloc + contiguous clusters + round-trip read)
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: write EXDATA.BIN rc=0" \
    && echo "  PASS: 3b AGNOS wrote content (write rc=0)" \
    || { echo "  FAIL: 3b write rc != 0"; rc=1; }
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: write round-trip OK" \
    && echo "  PASS: 3b multi-cluster content round-trip byte-exact" \
    || { echo "  FAIL: 3b round-trip"; rc=1; }
# 3c — delete + truncate-to-zero (clusters freed; fsck-clean is the gate)
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: delete EXDELME.BIN wrc=0 drc=0" \
    && echo "  PASS: 3c delete (write rc=0, delete rc=0)" \
    || { echo "  FAIL: 3c delete"; rc=1; }
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: trunc EXTRUNC.BIN wrc=0 trc=0" \
    && echo "  PASS: 3c truncate-to-zero (write rc=0, trunc rc=0)" \
    || { echo "  FAIL: 3c truncate"; rc=1; }
# 1.34.2 — write parity: overwrite-existing, arbitrary truncate, ENOSPC
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: overwrite round-trip OK" \
    && echo "  PASS: 1.34.2 overwrite-existing (1000 B -> 2000 B, byte-exact)" \
    || { echo "  FAIL: 1.34.2 overwrite"; rc=1; }
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: truncate round-trip OK" \
    && echo "  PASS: 1.34.2 arbitrary-length truncate (3000 B -> 1000 B)" \
    || { echo "  FAIL: 1.34.2 arbitrary truncate"; rc=1; }
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: enospc clean -- no partial file" \
    && echo "  PASS: 1.34.2 ENOSPC rollback (oversize request, no partial file)" \
    || { echo "  FAIL: 1.34.2 ENOSPC"; rc=1; }
# 1.34.4 bite 1 — root-directory extension: 10 new files past the 16-entry root
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: rootext 10 new files nfail=0" \
    && echo "  PASS: 1.34.4 root extension (10 new files created past single-cluster root)" \
    || { echo "  FAIL: 1.34.4 root extension (some creates failed)"; rc=1; }
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: rootext readback OK" \
    && echo "  PASS: 1.34.4 extended-root file readback byte-exact" \
    || { echo "  FAIL: 1.34.4 rootext readback"; rc=1; }
# 1.34.5 — Unicode name: Café.txt (0xE9 'é'). fsck.exfat recomputes the
# NameHash via the volume up-case table (é→É); ASCII-upcase → mismatch.
# The fsck-clean gate above is the discriminator; these confirm create+find.
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: unicode Cafe-acute rc=0" \
    && echo "  PASS: 1.34.5 non-ASCII name create (real up-case NameHash)" \
    || { echo "  FAIL: 1.34.5 non-ASCII create"; rc=1; }
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: unicode find+read OK" \
    && echo "  PASS: 1.34.5 non-ASCII name find + content readback" \
    || { echo "  FAIL: 1.34.5 non-ASCII find/read"; rc=1; }
# 1.39.3 VFS-lift bite 3: the shell write verbs reach exFAT (sh_cmd_touch /
# sh_echo_redirect -> vfs_create_secondary / vfs_write_secondary ->
# exfat_create / exfat_write_file). In-kernel find-back + content round-trip;
# fsck.exfat -n (below) confirms the structure stayed clean after the writes.
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: shell touch find-back OK" \
    && echo "  PASS: 1.39.3 shell 'touch' created file on exFAT (vfs_create_secondary)" \
    || { echo "  FAIL: 1.39.3 shell touch over exFAT"; rc=1; }
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: shell echo round-trip OK" \
    && echo "  PASS: 1.39.3 shell 'echo >' wrote content on exFAT (vfs_write_secondary)" \
    || { echo "  FAIL: 1.39.3 shell echo> over exFAT"; rc=1; }
# 1.39.4 VFS-lift bite 4: shell `rm` over exFAT (vfs_delete_secondary ->
# exfat_delete). In-kernel find after rm must miss; fsck.exfat -n (below)
# confirms the dir-set + clusters were freed cleanly.
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: shell rm gone OK" \
    && echo "  PASS: 1.39.4 shell 'rm' removed file on exFAT (vfs_delete_secondary)" \
    || { echo "  FAIL: 1.39.4 shell rm over exFAT (target still present)"; rc=1; }
# 1.39.6 VFS-lift bite 6: shell mkdir/rmdir over exFAT (vfs_mkdir_secondary/
# vfs_rmdir_secondary -> exfat_mkdir/exfat_rmdir). In-kernel find confirms
# the created dir-set + that the removed one is gone; fsck.exfat -n (below)
# confirms the Directory dir-set + cluster are structurally sound.
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: shell mkdir find-back OK" \
    && echo "  PASS: 1.39.6 shell 'mkdir' created dir on exFAT (exfat_mkdir)" \
    || { echo "  FAIL: 1.39.6 shell mkdir over exFAT"; rc=1; }
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: shell rmdir gone OK" \
    && echo "  PASS: 1.39.6 shell 'rmdir' removed dir on exFAT (exfat_rmdir)" \
    || { echo "  FAIL: 1.39.6 shell rmdir over exFAT (dir still present)"; rc=1; }
# 1.39.7 VFS-lift bite 7: shell mv (rename) over exFAT (vfs_rename_secondary
# -> exfat_rename re-emit-at-same-clusters). In-kernel: dst found + src gone;
# fsck.exfat -n (below) confirms no cross-link / orphan after the re-emit.
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: shell mv OK" \
    && echo "  PASS: 1.39.7 shell 'mv' renamed file on exFAT (exfat_rename)" \
    || { echo "  FAIL: 1.39.7 shell mv over exFAT"; rc=1; }
# 1.39.9 VFS-lift bite 9: subdirectory paths. Slashed paths inside SHEXDIR —
# create/write/rm/mkdir/mv — exercise exfat_resolve_parent + the *_in_dir
# finders + emit_set_in. In-kernel find-back inside SHEXDIR's cluster + the
# `cat` output ("SUBDIR-EXFAT-OK") in the log; fsck.exfat (below) confirms the
# subdir dir-sets + chains are clean.
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: subdir find-back OK" \
    && echo "  PASS: 1.39.9 subdir write+find inside SHEXDIR (exfat_resolve_parent)" \
    || { echo "  FAIL: 1.39.9 subdir write/find over exFAT"; rc=1; }
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: subdir rm gone OK" \
    && echo "  PASS: 1.39.9 subdir 'rm' removed SHEXDIR/SUBRM.TXT" \
    || { echo "  FAIL: 1.39.9 subdir rm over exFAT (target still present)"; rc=1; }
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}exfatw: subdir renamed-dir OK" \
    && echo "  PASS: 1.39.9 subdir 'mkdir'+'mv' dir rename inside SHEXDIR" \
    || { echo "  FAIL: 1.39.9 subdir mkdir/mv over exFAT"; rc=1; }
strings "$LOG" | grep -q "SUBDIR-EXFAT-OK" \
    && echo "  PASS: 1.39.9 subdir 'cat' SHEXDIR/SUBKEEP.TXT read back via slashed path" \
    || { echo "  FAIL: 1.39.9 subdir cat over exFAT (no 'SUBDIR-EXFAT-OK' in log)"; rc=1; }
# 1.40.1 exec-from-disk bite 1: vfs_read_file reads a 6000-byte file fully
# (past the 4 KB memfile cap) — the read primitive the exec load path needs.
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}vfsrf: exFAT whole-file read past 4KB OK" \
    && echo "  PASS: 1.40.1 vfs_read_file whole-file read past 4 KB cap (exFAT)" \
    || { echo "  FAIL: 1.40.1 vfs_read_file over exFAT (no 'whole-file read past 4KB OK')"; rc=1; }
# 1.41.7: syscall write path over exFAT — open(AO_WRONLY|CREAT|TRUNC)+write+close
# (VFS_SEC_WFILE -> vfs_write_on -> exfat_write_file) then read-back.
# Wstatfs on exFAT: statfs#103's exFAT backend (1.56.57). ⛔ NOTE WHAT IS AND IS NOT CHECKED HERE.
# f_bsize is cross-checked against a HARNESS-KNOWN value (`mkfs.exfat -c 512` above; fsck.exfat -v
# confirms "cluster size: 512.00 B" on the same image). f_bfree has NO host oracle — fsck.exfat
# reports geometry but no free count, unlike FAT's mtools `minfo` and ext2's `debugfs -R stats` — so
# it rests on the in-kernel live arm: write a file, require the count to drop. That is stated rather
# than papered over, because a reader comparing the three backends' gates should know exFAT's is the
# weakest of them and why.
strings "$LOG" | grep -E "^(\[[^]]*\] )?exfatw: Wstatfs (bsize|free after)" | sed 's/^/  /'
if strings "$LOG" | grep -q "exfatw: Wstatfs OK"; then
    echo "  PASS: Wstatfs on exFAT (cluster size is the mkfs 512, path resolved, bitmap count is live)"
elif strings "$LOG" | grep -q "exfatw: Wstatfs MISMATCH"; then
    echo "  FAIL: Wstatfs on exFAT — see the named exfatw: Wstatfs line(s) above"; rc=1
else
    echo "  FAIL: Wstatfs exFAT marker absent entirely (selftest did not run?)"; rc=1
fi

strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}syswr: exFAT write+readback OK" \
    && echo "  PASS: 1.41.7 syscall write+read-back over exFAT (open/write/close ABI)" \
    || { echo "  FAIL: 1.41.7 syscall exFAT write (no 'syswr: exFAT write+readback OK')"; rc=1; }
# 1.57.18 — fsync#115 on the exFAT write-back fd: its 16 bytes readable through another fd BEFORE the close, the fd kept
# (4 more bytes land at the close: 20).
strings "$LOG" | grep -q "^\(\[[^]]*\] \)\{0,1\}syswr: exFAT fsync#115 write-through OK" \
    && echo "  PASS: 1.57.18 fsync#115 on an exFAT write-back fd wrote its buffer through before the close, the fd kept" \
    || { echo "  FAIL: 1.57.18 fsync#115 over exFAT ($(strings "$LOG" | grep -o 'syswr: exFAT fsync#115.*' | head -1))"; rc=1; }
# fsck must report clean AND see at least the one created file.
if echo "$FSCK_OUT" | grep -qi "clean"; then
    if echo "$FSCK_OUT" | grep -qiE "files? (1|[1-9][0-9]*)"; then
        echo "  PASS: fsck.exfat -n clean, file present (structure + SetChecksum/NameHash valid)"
    else
        echo "  FAIL: fsck clean but no file counted (set not recognized)"; rc=1
    fi
else
    echo "  FAIL: fsck.exfat flagged the volume (see output above)"; rc=1
fi

echo ""
echo "=========================================="
if [ "$rc" = "0" ]; then echo "exFAT write smoke: PASS"; else echo "exFAT write smoke: FAIL"; fi
echo "Logs: $LOG"
echo "=========================================="
exit $rc
