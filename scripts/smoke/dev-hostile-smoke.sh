#!/bin/sh
# dev-hostile-smoke.sh — 1.58.0: the drivers against a hostile or merely odd device or firmware table.
#
#   self      DEVHARD_SELFTEST=1 (selftests.cyr devhard_selftest), usb-kbd + usb-storage + HDA: an EP0 STALL and the
#             request before it, the EP0 ring's wrap, an LBA past 2^32, a drain inside a disk command, a rollover report,
#             a Babble, a late HDA response, a 4Kn IDENTIFY, an XSDT entry that points nowhere.
#   reader    the PLAIN kernel with an EMPTY drive on the first USB slot and a good stick behind it, whose INQUIRY product
#             carries ESC, BEL and a line break: the stick is registered, and none of its bytes reach the log raw.
#   vblk-rp   ... with a virtio-blk disk behind a PCIe root port (bus 1): it comes up and reads.
#   nvme-ms   the PLAIN kernel with an NVMe namespace formatted 512+8 (metadata interleaved): refused by name, not used.
#   nvme-64k  ... with 64 KB LBAs: refused BEFORE the boot demo reads one into a 4 KB page.
#
# Exit: 0 PASS, 1 FAIL or a missing prerequisite, 2 VOID (the kernel never ran).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
GNOBOOT="${GNOBOOT_ROOT:-${SIBLINGS_ROOT:-$ROOT/..}/gnoboot}/build/BOOTX64.EFI"
OVMF_CODE=/usr/share/edk2/x64/OVMF_CODE.4m.fd
OVMF_VARS=/usr/share/edk2/x64/OVMF_VARS.4m.fd
[ -f "$GNOBOOT" ]   || { echo "ERROR: gnoboot not built at $GNOBOOT — this gate measured NOTHING"; exit 1; }
[ -f "$OVMF_CODE" ] || { echo "ERROR: OVMF_CODE not found at $OVMF_CODE — this gate measured NOTHING"; exit 1; }
[ -f "$OVMF_VARS" ] || { echo "ERROR: OVMF_VARS not found at $OVMF_VARS — this gate measured NOTHING"; exit 1; }
for t in qemu-system-x86_64 parted mformat mmd mcopy strings mkfs.ext2; do
    command -v "$t" >/dev/null 2>&1 || { echo "ERROR: $t not installed — this gate measured NOTHING"; exit 1; }
done
LOGS="$ROOT/build/dev-hostile-logs"; rm -rf "$LOGS"; mkdir -p "$LOGS"
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT INT TERM

pass=0; fail=0; void=0
ok()  { echo "  PASS: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }
klines() { strings "$1" | tr -d '\r' | sed -E 's/^\[ *[0-9]+\.[0-9]+\] //'; }
want()   { if klines "$LOG" | grep -qF -- "$1"; then ok "$2"; else bad "$2 (missing: $1)"; fi; }
deny()   { if klines "$LOG" | grep -qE -- "$1"; then bad "$2"; klines "$LOG" | grep -E -- "$1" | head -5 | sed 's/^/        /'; else ok "$2"; fi; }
die()    { echo "ERROR: $1 — a harness fault, not the kernel; this gate measured NOTHING"; exit 1; }

echo "=== hostile-device smoke ==="
if [ -n "${DEVH_KERNEL_SELF:-}" ]; then cp "$DEVH_KERNEL_SELF" "$WORK/agnos-self"; else
DEVHARD_SELFTEST=1 sh "$ROOT/scripts/build.sh" > "$LOGS/build-self.log" 2>&1 \
    || { echo "ERROR: DEVHARD_SELFTEST build failed ($LOGS/build-self.log)"; sh "$ROOT/scripts/build.sh" >/dev/null 2>&1; exit 1; }
cp "$ROOT/build/agnos" "$WORK/agnos-self"; fi
if [ -n "${DEVH_KERNEL:-}" ]; then cp "$DEVH_KERNEL" "$WORK/agnos-plain"; else
sh "$ROOT/scripts/build.sh" > "$LOGS/build-plain.log" 2>&1 \
    || { echo "ERROR: plain build failed ($LOGS/build-plain.log) — this gate measured NOTHING"; exit 1; }
cp "$ROOT/build/agnos" "$WORK/agnos-plain"; fi
if strings "$WORK/agnos-plain" | grep -qF 'devhard:'; then bad "the plain kernel carries the instrument"
else ok "the instrument is compiled out of production"; fi

boot() {   # $1 kernel, $2 label, $3 done marker, $4 smp, then the extra QEMU args; sets LOG; 1 on VOID
    _k="$1"; LBL="$2"; _mk="$3"; _smp="$4"; shift 4
    W="$WORK/$LBL"; mkdir -p "$W"; IMG="$W/d.img"; LOG="$LOGS/$LBL.log"
    dd if=/dev/zero of="$IMG" bs=1M count=64 status=none || die "[$LBL] image"
    parted -s "$IMG" mklabel gpt mkpart ESP fat32 1MiB 33MiB set 1 esp on >/dev/null 2>&1 || die "[$LBL] parted"
    mformat -i "$IMG"@@1048576 -F && mmd -i "$IMG"@@1048576 ::EFI ::EFI/BOOT ::boot || die "[$LBL] ESP"
    mcopy -i "$IMG"@@1048576 "$GNOBOOT" ::EFI/BOOT/BOOTX64.EFI || die "[$LBL] gnoboot"
    mcopy -i "$IMG"@@1048576 "$_k" ::boot/agnos || die "[$LBL] kernel"
    qemu_dwell_kernel "$LOG" "$_mk" "${QEMU_TIMEOUT:-150}" "$W/vars.fd" "$OVMF_VARS" \
        qemu-system-x86_64 -machine q35 -m 512M $(smoke_accel "$_smp") -smp "$_smp" \
        -drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE" \
        -drive "if=pflash,format=raw,file=$W/vars.fd" \
        -drive "file=$IMG,format=raw,if=none,id=boot0" \
        -device "ide-hd,drive=boot0,bus=ide.0,bootindex=0" \
        "$@" -serial stdio -display none -no-reboot
    rm -f "$IMG"
    if ! qemu_assert_booted "$LOG"; then echo "  VOID: [$LBL] the kernel never ran — no assertion scored"; void=1; return 1; fi
    return 0
}
stick() { dd if=/dev/zero of="$1" bs=1M count=8 status=none && printf 'MSCLBA0!' | dd of="$1" bs=1 conv=notrunc status=none; }

for SMP in ${DEVH_SMP:-1 4}; do
    echo "[self] -smp $SMP"
    stick "$WORK/u$SMP.img" || die "stick"
    if boot "$WORK/agnos-self" "self-smp$SMP" "agnos>" "$SMP" \
        -device qemu-xhci,id=xhci -device usb-kbd,bus=xhci.0 \
        -drive "file=$WORK/u$SMP.img,format=raw,if=none,id=st" -device usb-storage,bus=xhci.0,drive=st \
        -device ich9-intel-hda -device hda-output,audiodev=n0 -audiodev none,id=n0; then
        klines "$LOG" | grep '^devhard:' | sed 's/^/        /'
        want "devhard: PASS" "[self smp$SMP] every arm"
        [ "$(klines "$LOG" | grep -c '^devhard: .* OK$')" -eq 15 ] && ok "[self smp$SMP] 15 arms ran" || bad "[self smp$SMP] 15 arms ran"
        deny "devhard: (FAIL|VOID)|^devhard: .* FAIL$" "[self smp$SMP] no failure or VOID line"
        deny "$SMOKE_INVARIANT_DENY" "[self smp$SMP] no latched kernel invariant"
    fi
done

echo "[reader] an empty drive first, a stick with control bytes in its product string second"
stick "$WORK/r.img" || die "stick"
PROD="$(printf 'EV\033[31mIL\007\nX')"
if boot "$WORK/agnos-plain" reader "agnos>" 1 -device qemu-xhci,id=xhci -device usb-kbd,bus=xhci.0 \
    -device usb-bot,id=b1,bus=xhci.0,port=2 -device scsi-cd,bus=b1.0,lun=0 \
    -drive "file=$WORK/r.img,format=raw,if=none,id=st" -device usb-bot,id=b2,bus=xhci.0,port=3 \
    -device "scsi-hd,bus=b2.0,lun=0,drive=st,product=$PROD"; then
    klines "$LOG" | grep -E "^msc: slot|^msc: registered" | cat -v | sed 's/^/        /'
    if [ "$(klines "$LOG" | grep -c 'BBB intf=')" -eq 2 ]; then ok "[reader] both devices enumerated"; else bad "[reader] both devices enumerated"; fi
    want "msc: registered as tertiary block_dev" "[reader] the stick behind the empty drive is registered"
    want "product='EV.[31mIL..X'" "[reader] its control bytes print as dots"
    if grep -aF "product='EV" "$LOG" | grep -q "$(printf '\033')\[31m"; then bad "[reader] no raw escape sequence from the device"; else ok "[reader] no raw escape sequence from the device"; fi
    deny "$SMOKE_INVARIANT_DENY" "[reader] no latched kernel invariant"
fi

nvme_lane() {   # label, nvme-ns properties, the refusal line
    dd if=/dev/zero of="$WORK/$1.nv" bs=1M count=64 status=none || die "$1"
    if boot "$WORK/agnos-plain" "$1" "agnos>" 1 -device nvme,serial=BAD,id=n0 \
        -drive "file=$WORK/$1.nv,format=raw,if=none,id=nv" -device "nvme-ns,drive=nv,bus=n0,nsid=1,$2"; then
        klines "$LOG" | grep -E "^nvme: |^ahci: registered" | sed 's/^/        /'
        want "$3" "[$1] refused by name"
        deny "^nvme: (registered|I/O queue|ns1 LBA0)" "[$1] no I/O queue, no demo read, not registered"
        want "ahci: registered as block_dev" "[$1] the boot went on with the other disk"
        deny "$SMOKE_INVARIANT_DENY" "[$1] no latched kernel invariant"
    fi
}
echo "[vblk-rp] a virtio-blk disk on bus 1, behind a root port"
dd if=/dev/zero of="$WORK/v.img" bs=1M count=16 status=none && mkfs.ext2 -q -F -b 4096 \
    -O ^resize_inode,^dir_index,^metadata_csum,^64bit "$WORK/v.img" || die "vblk-rp"
if boot "$WORK/agnos-plain" vblk-rp "agnos>" 1 -device pcie-root-port,id=rp1,bus=pcie.0,chassis=1 \
    -drive "file=$WORK/v.img,format=raw,if=none,id=v0" -device virtio-blk-pci,drive=v0,bus=rp1,disable-legacy=on; then
    klines "$LOG" | grep -iE "virtio|vblk|^ext2" | head -8 | sed 's/^/        /'
    want "VirtIO-blk: 32768 sectors" "[vblk-rp] the disk came up"
    want "ext2: probe matched backend=1" "[vblk-rp] and reads: its own function was enabled, not bus 0's"
    deny "$SMOKE_INVARIANT_DENY" "[vblk-rp] no latched kernel invariant"
fi

echo "[nvme-ms] 512+8, metadata interleaved"
nvme_lane nvme-ms "ms=8,mset=1" "nvme: ns1 REFUSED - formatted with 8 bytes of metadata per LBA"
echo "[nvme-64k] 64 KB LBAs"
nvme_lane nvme-64k "logical_block_size=65536,physical_block_size=65536" "nvme: ns1 REFUSED - LBA size is 2^16 bytes"

echo "=== dev-hostile-smoke: $pass passed, $fail failed$( [ "$void" = 1 ] && echo ', VOID boot(s)') — logs in $LOGS ==="
if [ "$fail" -gt 0 ]; then echo "dev-hostile-smoke: FAIL"; exit 1; fi
if [ "$void" = 1 ]; then echo "dev-hostile-smoke: VOID"; exit 2; fi
echo "dev-hostile-smoke: PASS"
exit 0
