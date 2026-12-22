#!/bin/sh
# Build the AGNOS kernel
# Supports: x86_64 (default), aarch64 (--aarch64)
# Requires: Cyrius toolchain (~/.cyrius/bin/cyrius)
#
# All compilation goes through `cyrius build` — we never invoke cc5
# directly. The cyrius wrapper resolves includes, manages the temp
# tree, and dispatches to cc5 / cc5_aarch64 internally.
set -e

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CYRIUS_HOME="${CYRIUS_HOME:-$HOME/.cyrius}"
CYRB="$CYRIUS_HOME/bin/cyrius"

# kashi freestanding font-data core (1.37.5 fold-in). Located via env var
# with a sibling-checkout default — works on a local devbox where both
# repos live under ~/Repos/ AND in CI where actions/checkout only fetches
# this repo. When the sibling is absent we clone the pinned tag (override
# via KASHI_REF=<tag-or-branch>). Pinned at 1.3.0 — kashi's latest tag (cyrius 6.7.18), as of 2026-11-04 (agnos 1.57.16, with the cyrius 6.7.18 move;
# 1.3.0's src/font_data.cyr differs from 1.2.0's only by comments and one bound — kashi_cp437_from_unicode clamps its
# binary search to the 128-slot index (kashi audit C1); no glyph byte moved and agnos does not call that fn;
# 1.2.0 at 1.57.15 (cyrius 6.7.9; font_data byte-identical to 1.1.1), 1.1.1 at 1.57.14, 1.1.0 at 1.57.12, 1.0.10 at 1.57.5, 1.0.8 at 1.57.4, 1.0.6 as of
# 2026-08-28. Bump it as kashi cuts new 1.x releases — to the tag whose cyrius pin is agnos's. Affects ONLY the clone fallback: cyrius.cyml
# declares `[deps.kashi] path`, and the path wins, so a box with the sibling checkout never reads
# this value. That is exactly why it rots unnoticed.
# ⚠ scripts/test.sh AND scripts/bench.sh carry the same default and MUST move with it — all three
# had diverged by 1.56.51 (1.0.6 / 1.0.4 / 1.0.4). See the measured note at test.sh's KASHI_REF.
# (The freestanding font_data.cyr was byte-identical across the 1.0.x bumps, which is what kept the
# divergence from producing a visible symptom. 1.1.0 is the first bump that CHANGES it: +~6 KB — the
# Unicode->CP437 map and two extension glyphs, cells 0x20..0xFF byte-identical — so from here a
# stale default builds a different kernel image than the sibling path does.)
# 1.1.1 (agnos 1.57.14) changes it again, and only in STORAGE: the three glyph tables are declared in u64 slots
# (`[452]`/`[226]`/`[904]`, was the byte counts — 8x reserved), so a 1.1.1 kernel is 88,584 B smaller (6.6.20) with
# every glyph byte, offset and accessor result unchanged (kashi issue 2026-10-13-font-arrays-declared-u64-for-byte-tables,
# filed by agnos at 1.57.12, RESOLVED there). The buffers now end flush: a reader past a cell's 16 rows reaches the
# next table, not zeros — fb_console.cyr reads exactly 16 rows of a 0x20..0x7F cell and gpu.cyr goes through
# kashi_glyph_row, so nothing here reads past a span.
# ⭐ 1.57.12 — a fallback clone is a CACHE of the pinned tag, and a cache has to match its key. From a
# .claude/worktrees/<x> checkout, $ROOT/../kashi is not the dev sibling but the clone an earlier build left
# behind: one sat at kashi 1.0.3 from July to 2026-10-09 while the pin moved to 1.0.10 and then 1.1.0 —
# harmless only while font_data.cyr stayed byte-identical, which 1.1.0 ends. A SHALLOW, CLEAN clone whose
# VERSION is not the pin is moved to the pinned tag IN PLACE (fetch + checkout — never rm -rf, see the rekha
# note); a dirty one is refused; a full checkout (the dev sibling) is used as is, with a note.
# ⚠ build.sh, test.sh and bench.sh carry this function verbatim — move them together.
dep_pin_sync() { # <name> <dir> <ref>
    _dv=$(cat "$2/VERSION" 2>/dev/null)
    if [ -z "$_dv" ] || [ "$_dv" = "$3" ]; then return 0; fi
    if [ "$(git -C "$2" rev-parse --is-shallow-repository 2>/dev/null)" != "true" ]; then
        echo "  note: $1 at $2 is $_dv (a full checkout, used as is); the pin is $3" >&2
        return 0
    fi
    if [ -n "$(git -C "$2" status --porcelain 2>/dev/null)" ]; then
        echo "ERROR: the $1 fallback clone at $2 is $_dv WITH LOCAL CHANGES; the pin is $3 — refusing to touch it." >&2
        exit 1
    fi
    echo "  the $1 fallback clone at $2 is $_dv, the pin is $3 — moving it to the tag..." >&2
    git -C "$2" fetch --quiet --depth 1 origin tag "$3" >&2 \
        && git -C "$2" -c advice.detachedHead=false checkout --quiet "$3" >&2 \
        || { echo "ERROR: could not move the $1 fallback clone at $2 to $3" >&2; exit 1; }
}
KASHI_DIR="${KASHI_DIR:-$ROOT/../kashi}"
KASHI_REF="${KASHI_REF:-1.3.0}"
if [ ! -f "$KASHI_DIR/src/font_data.cyr" ]; then
    # ⛔ Same guard as the rekha block below (2026-09-13): the fallback replaces an ABSENT sibling
    # only, never a checkout that happens to lack the file — see the note there.
    if [ -d "$KASHI_DIR/.git" ]; then
        echo "ERROR: $KASHI_DIR is a git checkout without src/font_data.cyr — refusing to delete it." >&2
        echo "  Regenerate/commit the file there or check out a ref that carries it (KASHI_REF=$KASHI_REF); the clone fallback only replaces an ABSENT sibling." >&2
        exit 1
    fi
    echo "  kashi not at $KASHI_DIR — cloning $KASHI_REF for build..." >&2
    rm -rf "$KASHI_DIR"
    git clone --quiet --depth 1 --branch "$KASHI_REF" \
        https://github.com/MacCracken/kashi.git "$KASHI_DIR" >&2 || {
        echo "ERROR: kashi clone failed (ref=$KASHI_REF)" >&2
        exit 1
    }
fi
dep_pin_sync kashi "$KASHI_DIR" "$KASHI_REF"
# rekha freestanding default-face data (1.57.2 — the kernel-embedded TrueType face behind
# /fonts, core/kfont.cyr). SAME contract as kashi above, mirrored line for line: sibling checkout
# by default, clone the pinned tag when absent (override via REKHA_REF=<tag-or-branch>). Pinned at
# 1.1.2 — rekha's latest tag (cyrius 6.7.18), as of 2026-11-04 (agnos 1.57.16, the cyrius 6.7.18 move; fonts/face_data.cyr
# is BYTE-IDENTICAL from 0.9.0 through 1.1.2, so the kernel image does not move with it; 1.1.0 at 1.57.15, 1.0.0 at 1.57.14, 0.9.0 at 1.57.5, 0.3.9 at 1.57.4; 0.3.8 was the first tag carrying fonts/face_data.cyr).
# ⚠ scripts/test.sh AND scripts/bench.sh carry the same default and MUST move with it — the kashi
# triple diverged three times before 1.56.51 for exactly this reason, and the same failure mode
# applies here: `[deps.rekha] path` wins locally, so a stale default is invisible until a clean CI
# checkout builds against a different face than the one that was tested.
REKHA_DIR="${REKHA_DIR:-$ROOT/../rekha}"
REKHA_REF="${REKHA_REF:-1.1.2}"
if [ ! -f "$REKHA_DIR/fonts/face_data.cyr" ]; then
    # ⛔ NEVER rm -rf A GIT CHECKOUT (2026-09-13). The sentinel probed above is UNTRACKED in a rekha
    # working tree that has not committed fonts/ yet, so ordinary hygiene in the sibling — `git
    # stash -u`, `git clean -fd`, `git checkout 0.3.7` — makes this branch fire against a LIVE
    # checkout. The unconditional `rm -rf` that used to sit here then deleted the whole sibling
    # INCLUDING .git (and any stash inside it) BEFORE the clone, and the clone cannot succeed on a
    # tag that has not been cut, so the entire uncommitted arc was gone with no recovery path — and
    # silently, because check.sh/sweep.sh run this script with output to /dev/null. The kashi block
    # this mirrors was safe only because kashi's src/font_data.cyr is committed on every tag; that
    # precondition does not carry over by copying the lines. The fallback exists for an ABSENT
    # sibling (a clean CI checkout); a checkout that lacks the file is the operator's to fix.
    if [ -d "$REKHA_DIR/.git" ]; then
        echo "ERROR: $REKHA_DIR is a git checkout without fonts/face_data.cyr — refusing to delete it." >&2
        echo "  Regenerate/commit the file there or check out a ref that carries it (REKHA_REF=$REKHA_REF); the clone fallback only replaces an ABSENT sibling." >&2
        exit 1
    fi
    echo "  rekha not at $REKHA_DIR — cloning $REKHA_REF for build..." >&2
    rm -rf "$REKHA_DIR"
    git clone --quiet --depth 1 --branch "$REKHA_REF" \
        https://github.com/MacCracken/rekha.git "$REKHA_DIR" >&2 || {
        echo "ERROR: rekha clone failed (ref=$REKHA_REF)" >&2
        exit 1
    }
fi
dep_pin_sync rekha "$REKHA_DIR" "$REKHA_REF"
# ⚠ The aarch64 backend was renamed cc5_aarch64 -> cycc_aarch64 at cyrius v6.0.0; the back-compat
# symlink lived through the v6.0.x window and DROPPED at v6.1.0. This probed only the old name, so
# from v6.1.0 on the aarch64 build died with "cross-compiler not in toolchain" while the compiler
# sat in the same directory under its current name. Prefer the 6.x name, accept the legacy one.
CC_ARM="$CYRIUS_HOME/bin/cycc_aarch64"
[ -x "$CC_ARM" ] || CC_ARM="$CYRIUS_HOME/bin/cc5_aarch64"
echo "  toolchain: $CYRB" >&2
ARCH="x86_64"

if [ "$1" = "--aarch64" ]; then
    ARCH="aarch64"
    shift
fi

if [ ! -x "$CYRB" ]; then
    echo "ERROR: cyrius wrapper not found at $CYRB" >&2
    echo "Install: curl -sSf https://raw.githubusercontent.com/MacCracken/cyrius/main/scripts/install.sh | sh" >&2
    exit 1
fi

# ── TOOLCHAIN PIN ENFORCEMENT (1.56.51) ──────────────────────────────────────
# ⛔⛔ MEASURED 2026-08-28: BEFORE THIS BLOCK, THE ROOT MANIFEST'S `cyrius` PIN WAS READ BY NOTHING
# DURING A KERNEL BUILD, AND THE WRAPPER'S DRIFT WARNING WAS STRUCTURALLY UNREACHABLE HERE.
# The mechanism is one line below and its own comment at the `cat` site already NAMES it without
# drawing the conclusion: the compile runs as `(cd "$ROOT/kernel" && "$CYRB" build ...)`, and the
# wrapper resolves cyrius.cyml AT THE COMPILE CWD WITH NO ANCESTOR WALK-UP. There is no
# `kernel/cyrius.cyml`, so the wrapper sees NO manifest, falls back to the default toolchain, and
# has nothing to compare a pin against. Probed directly:
#   · root pin 6.5.36 -> build/agnos e59a781e…, no warning
#   · root pin 6.3.9  -> build/agnos e59a781e… BYTE-IDENTICAL, and STILL NO WARNING
# Twelve minors of declared drift produced the same bytes and the same silence. That also means
# every "byte-identical across the pin move" measurement previously recorded for this kernel was
# comparing a binary to ITSELF: both halves were built by the installed cycc, not by the pins named.
# ⚠ The wrapper's warning is real and does fire — just not here. In a directory that DOES have a
# manifest it prints `warning: cyrius.cyml pins X but cycc is Y — toolchain drift`. So this was not
# a missing feature upstream; it was this script standing outside the feature's reach.
# ⚠ CI IS NOT AFFECTED THE SAME WAY, AND THAT ASYMMETRY IS THE HAZARD: the runner installs exactly
# ONE cyrius (read from this same root manifest) so its default toolchain IS the pin by
# construction. The dev box has ~480 versions cached and its default is whatever was installed
# last. Identical trees, different compilers, no signal on the box where the work happens — the
# same shape scripts/check/toolchain-pin-check.sh exists to kill for the nested manifests.
#
# ⭐ THE GATE NEVER BUILDS ANYTHING TO DECIDE. It compares two strings: the pin text from the root
# manifest, and the version the wrapper reports FROM THE COMPILE CWD (`$ROOT/kernel`) — which is
# the same resolution the real compile gets, so it cannot answer differently than the build does.
# A gate that compiled a probe to test this would have its verdict decided by the contents of
# ~/.cyrius/versions/, which is the bug, not the test.
PIN=$(grep -oE '^cyrius = "[^"]+"' "$ROOT/cyrius.cyml" 2>/dev/null | sed -E 's/.*"([^"]+)".*/\1/')
if [ -z "$PIN" ]; then
    echo "ERROR: no 'cyrius = \"X.Y.Z\"' pin found in $ROOT/cyrius.cyml" >&2
    echo "  The pin is what CI installs (.github/workflows/ci.yml:37); without it the build is unpinned." >&2
    exit 1
fi
# Resolved from $ROOT/kernel — the compile cwd — so this is the toolchain the build WILL use, not
# the one a root-relative query would suggest.
TCV=$(cd "$ROOT/kernel" && "$CYRB" --version 2>/dev/null | sed -n '1s/^cyrius \([0-9][^ ]*\).*/\1/p')
if [ -z "$TCV" ]; then
    echo "ERROR: could not read a version from '$CYRB --version'" >&2
    exit 1
fi
if [ "$PIN" != "$TCV" ]; then
    if [ -n "${AGNOS_ALLOW_PIN_DRIFT:-}" ]; then
        echo "  ⚠ PIN DRIFT ALLOWED: cyrius.cyml pins $PIN, building with $TCV (AGNOS_ALLOW_PIN_DRIFT set)" >&2
    else
        echo "ERROR: toolchain drift — cyrius.cyml pins $PIN but the build would use $TCV" >&2
        echo "  The kernel compiles from \$ROOT/kernel, which has no manifest, so the wrapper cannot" >&2
        echo "  see the pin and will silently use its default toolchain. This gate is the only thing" >&2
        echo "  that notices. Resolve it deliberately, one of:" >&2
        echo "    · bump the pin to $TCV:  sed -i 's/^cyrius = .*/cyrius = \"$TCV\"/' cyrius.cyml" >&2
        echo "      (then re-run scripts/check/toolchain-pin-check.sh — EVERY manifest moves together: 25 at 1.57.14)" >&2
        echo "    · install and default to the pin:  cyriusly use $PIN" >&2
        echo "    · build off-pin ON PURPOSE:  AGNOS_ALLOW_PIN_DRIFT=1 sh scripts/build.sh" >&2
        exit 1
    fi
fi

mkdir -p "$ROOT/build"

if [ "$ARCH" = "aarch64" ]; then
    if [ ! -x "$CC_ARM" ]; then
        echo "ERROR: aarch64 cross-compiler not in toolchain ($CC_ARM)" >&2
        exit 1
    fi
    echo "Building AGNOS kernel [aarch64]..."
    # `cyrius build -D ARCH_AARCH64` does not propagate into nested #ifdef
    # blocks reached via `include`. Workaround: prepend the define.
    PREPPED_ARM="$ROOT/build/agnos_arm.cyr"
    # ⛔ MEASURED 2026-08-28 (1.56.51): DELETE THE OUTPUT BEFORE COMPILING, so a failed build leaves
    # NOTHING rather than a stale binary. `set -e` aborts this script the moment the compile fails,
    # which means the old code never reached its own chmod/size lines — and never touched the
    # previous artifact either. On this box that left `build/agnos-aarch64` sitting at 93,640 B
    # dated MAY 12 while every aarch64 build since had failed with 30 reachable undefined functions.
    # A months-old kernel that looks exactly like a fresh one is the failure mode burn-prep.sh
    # already refuses to allow for x86_64 ("absence is the only reliable failure mode"); the
    # cross-compile had no such discipline.
    rm -f "$ROOT/build/agnos-aarch64" "$ROOT/build/agnos-aarch64.placeholder-refused"
    # 1.57.2 — rekha's face_data.cyr rides the aarch64 prep too: core/kfont.cyr sits in the
    # UNCONDITIONAL core block of agnos.cyr (next to vfs/devs), so its rekha_face_default_* calls
    # exist on every arch. kashi is NOT cat'd here because its only consumer (fb_console.cyr) is
    # x86-only; test.sh's aarch64 prep cats both. REKHA_DIR resolved above.
    (echo '#define ARCH_AARCH64' && cat "$REKHA_DIR/fonts/face_data.cyr" && cat "$ROOT/kernel/agnos.cyr") > "$PREPPED_ARM"
    (cd "$ROOT/kernel" && "$CYRB" build --aarch64 --no-deps "$PREPPED_ARM" "$ROOT/build/agnos-aarch64")
    rm -f "$PREPPED_ARM"
    chmod +x "$ROOT/build/agnos-aarch64"
    SZ=$(wc -c < "$ROOT/build/agnos-aarch64")
    echo "  -> build/agnos-aarch64 ($SZ bytes)"
    # ⛔ 1.57.13 — "OK" FROM THE COMPILER IS NOT "EVERY CALL RESOLVED" (scripts/check/placeholder-check.sh header).
    # cycc_aarch64 drops an undefined function from its refusal when the name's first reference sits in a dead fn,
    # says nothing, and emits every call to it as `udf #0`: this build printed OK over 103 of them before the 1.57.13
    # stubs. So the image is scanned here, every build, and a holed one is REFUSED — moved to
    # build/agnos-aarch64.placeholder-refused, exit 1 — exactly as image-layout-check.sh refuses an x86 flag image.
    # release.yml's compile test runs this script, so it cannot record `compiled` over a hole. FAIL-CLOSED: an image
    # the scan cannot read (no python3, no section table) is refused too — nothing boots this image, but its
    # "compiles" is a claim release.yml and test.sh --aarch64 publish.
    sh "$ROOT/scripts/check/placeholder-check.sh" "$ROOT/build/agnos-aarch64" > "$ROOT/build/placeholder-aarch64.log" 2>&1 && PRC=0 || PRC=$?
    if [ "$PRC" != "0" ]; then
        cat "$ROOT/build/placeholder-aarch64.log" >&2
        mv -f "$ROOT/build/agnos-aarch64" "$ROOT/build/agnos-aarch64.placeholder-refused"
        echo "ERROR: build/agnos-aarch64 fails the unresolved-call placeholder gate (above, rc $PRC) — moved to build/agnos-aarch64.placeholder-refused" >&2
        exit 1
    fi
    echo "  placeholders: $(head -n 1 "$ROOT/build/placeholder-aarch64.log")"
    echo "Boot: qemu-system-aarch64 -M virt -cpu cortex-a57 -kernel build/agnos-aarch64 -serial stdio -display none"
else
    echo "Building AGNOS kernel [x86_64]..."
    # ELF64 multiboot2 emit (cyrius 5.11.43+). Routes through
    # EMITELF64_KERNEL: ELF64 header + multiboot2 + EFI64-entry tag.
    # Sovereign UEFI handoff: gnoboot (PE32+ UEFI bootloader) walks
    # the multiboot2 program headers, maps the kernel, then `jmp rax`
    # with RDI = &boot_info (magic 0x41474E4F). The kernel captures
    # RDI in kernel/arch/x86_64/mbi.cyr at entry (v1.30.0+).
    # Design: agnosticos/docs/development/path-c-sovereign-uefi.md.
    # The Path-A GRUB-MB2-EFI approach was retired 2026-05-13 (strict
    # W^X UEFI faults inside grub_relocator64_efi_boot); see
    # agnosticos/docs/development/path-a-elf64-multiboot2.md (archived
    # in place) for the dead-end audit trail.
    export CYRIUS_ELF64_KERNEL=1
    PREPPED="$ROOT/build/agnos_x86.cyr"
    PREPPED_DEFS="$ROOT/build/agnos_x86.defs"
    # `#define ELF64_KERNEL` is the *source-side* gate (kernel shim selects
    # 64-bit entry under `#ifdef ELF64_KERNEL`); `CYRIUS_ELF64_KERNEL=1`
    # above is the *cyrius-backend* gate (selects EMITELF64_KERNEL emit
    # path). Both must be set in lockstep. Prepended rather than `-D`'d
    # because `-D` doesn't propagate into included files (cyrius caveat
    # — same reason `ARCH_X86_64` is prepended, not `-D`'d).
    #
    # Optional gates (env-var driven, same prepend mechanism):
    #   TEST=1          — compile in the kernel `test` shell verb + its suite
    #                     (user/test.cyr: PMM/heap/VFS/proc/syscall/kstdlib/
    #                     initrd assertions, gated by `#ifdef TEST` in agnos.cyr
    #                     + user/shell.cyr). Used by scripts/ktest.sh, which
    #                     rewrites core/boot_finish.cyr to run sh_cmd_test() at
    #                     boot in place of the kybernet launch.
    #   KTEST=1         — boot-time in-kernel self-tests (Syscall, Context
    #                     Switch, VFS/initrd, Userland Exec) emit their
    #                     output and CMOS checkpoints. Off by default;
    #                     production boots skip the test spam.
    #   XHCI_VERBOSE=1  — xhci developmental debug detail (cmd_submit#,
    #                     evt# trace, PP=1 bitmap, CRCR.CRR readback,
    #                     enable_slot entry idx). High-level confirmation
    #                     lines (halted/reset clean, dev_notifications,
    #                     controller running, port N connected, error
    #                     cases) stay unconditional.
    #   AHCI_RW_DEMO=1  — boot-time sentinel write + read-back on the
    #                     first initialized SATA port, the original
    #                     sector saved first and written back after
    #                     (1.57.12). DEFAULT OFF in production iron
    #                     builds: it WRITES the disk. On a GPT disk the
    #                     LBA is one outside the GPT and every partition
    #                     (gpt_scratch_lbas_on; LBA 5, inside the entry
    #                     array, until 1.57.12), LBA 5 on a disk with no
    #                     GPT. Enable for QEMU smoke or known-scratch
    #                     drives to validate the WRITE DMA EXT path;
    #                     ahci_read_demo (LBA 0 readback) runs
    #                     unconditionally either way.
    #   NET_VERBOSE=1   — boot net diagnostics: the 1.1.1.1:80 outbound-TCP
    #                     smoke + the r8169 silicon tally readback
    #                     (rx_uc/rx_bc/rx_mc/missed). Off by default — the
    #                     1.32.x unicast-RX arc is closed, so production
    #                     boots end cleanly at "net: L2 OK". Enable to
    #                     re-confirm end-to-end connectivity on iron.
    #   FATFS_SELFTEST=1 — boot-time FAT read self-test (1.34.x): mount the
    #                     FAT, list root, read the seeded multi-cluster
    #                     FATTEST.BIN back via the cluster chain + byte-
    #                     verify. Gated by scripts/smoke/fat-smoke.sh.
    #   EXFAT_SELFTEST=1 — boot-time exFAT read self-test (1.34.1): mount,
    #                     locate the bitmap/upcase system files, and read
    #                     the upcase table back over its FAT chain to
    #                     reproduce its TableChecksum (independent oracle,
    #                     no file seeding). Gated by scripts/smoke/exfat-smoke.sh.
    #   ZFS_SELFTEST=1 — boot-time read-only ZFS walk (1.57.11): every directory,
    #                     symlink and regular file of the grafted pool, each file
    #                     SHA-256'd through the read#5 path; diffed against the
    #                     OpenZFS manifest by scripts/smoke/zfs-smoke.sh.
    #   ZFS_WRITE_SELFTEST=1 — the ZFS writer's selftest (1.57.12): B1 replays
    #                     EVERY metaslab strictly at mount (production loads
    #                     bitmaps on first use) and dumps the allocator state
    #                     (zfs-wms per metaslab, zfs-wlog per log space map,
    #                     zfs-wpool, zfs-wzil, zfs-wds) to SERIAL; zfs-smoke.sh
    #                     (built with ZFS_SELFTEST=1 too) diffs it against a
    #                     host replay (scripts/smoke/lib/zfs-wms-check.py);
    #                     since B3a it also runs the in-memory exercises
    #                     (zfs-wb3: lines — the writer's code on each rw pool's
    #                     real state, every change undone) at every rw mount.
    #   ZFS_WRITE_OPS=1 — the ZFS writer's op list (1.57.12, core/zfs_write.cyr
    #                     zfs_wtest): after mount, right before the ZFS_SELFTEST
    #                     walk, every rw fixture pool gets the op list (B2's
    #                     uberblock-only commit, then B3-B11: null txgs, dataset
    #                     COWs, creates, file data, removals and renames, fat
    #                     ZAPs, snapshotted datasets, log hygiene, policy B, the
    #                     crash cut), each op read back from the device; a
    #                     read-only pool must refuse every op. Deterministic ub
    #                     timestamps. Gated by scripts/smoke/zfs-write-smoke.sh
    #                     (built ZFS_SELFTEST=1 ZFS_WRITE_SELFTEST=1 with it),
    #                     which has OpenZFS judge the pools. ⛔ WRITES TO THE
    #                     POOL: a test-image flag, never an iron build.
    #   EXFAT_WRITE_SELFTEST=1 — boot-time exFAT write self-test (1.34.1
    #                     bite 3): create a file by writing its dir-set
    #                     (0x85/0xC0/0xC1 + SetChecksum + NameHash). Gated
    #                     by scripts/smoke/exfat-write-smoke.sh (fsck.exfat -n).
    #   FAT_ALLOW_ESP_WRITE=1 — override the ESP-write safety guard (1.34.x):
    #                     FAT/exFAT writes are refused on an ESP-type GPT
    #                     partition by default (the boot ESP is read-only).
    #                     Set this ONLY for the QEMU fat-write-smoke, whose
    #                     ESP image is a throwaway test volume. NEVER on an
    #                     iron build — the burn targets a data volume.
    #   DNS_SELFTEST=1   — boot-time DNS stub self-test (1.35.x): prints the
    #                     DHCP-captured resolver (option 6), runs a hermetic
    #                     RFC 1035 parse test (compression-pointer answer ->
    #                     93.184.216.34), and attempts a live lookup. Gated
    #                     by scripts/smoke/dns-smoke.sh.
    #   ICMP_SELFTEST=1  — boot-time ICMP echo self-test (1.35.x): hermetic
    #                     checksum self-verify (a valid ICMP message sums to
    #                     0) + a best-effort gateway ping. Gated by
    #                     scripts/smoke/icmp-smoke.sh.
    #   TCP_SELFTEST=1   — boot-time TCP receive-ring self-test (1.35.1 B1):
    #                     hermetic FIFO-order + buffer-wrap reassembly check on
    #                     the in-order ring. Gated by scripts/smoke/tcp-smoke.sh.
    #   NTP_SELFTEST=1   — boot-time SNTP parse self-test (1.35.x): hermetic
    #                     transmit-timestamp → Unix epoch conversion + UTC
    #                     breakdown. Gated by scripts/smoke/ntp-smoke.sh.
    #   MMAP_SELFTEST=1  — boot-time anonymous-mmap allocator self-test
    #                     (1.35.3): hermetic 2 MB-contiguous alloc/free/count +
    #                     mmap length-rounding. Gated by scripts/smoke/mmap-smoke.sh.
    #   RTC_SELFTEST=1   — boot-time RTC boot-clock self-test (1.35.5): hermetic
    #                     civil_to_unix anchors + BCD decode + a live-bounded
    #                     CMOS read sanity. Gated by scripts/smoke/rtc-smoke.sh.
    #   HARDENING_SELFTEST=1 — arc-close hardening self-test (1.35.7): hermetic
    #                     ip_safe_payload_len ingress-clamp table. Gated by
    #                     scripts/smoke/hardening-smoke.sh.
    # --- Selftest flag DEPENDENCIES (fail loud; a silent no-op costs an iron burn) -------------------
    # Some selftests refuse to run unless an EARLIER selftest set its proof flag. gpu_shader_cov_test and
    # gpu_shader_rect_test both open with
    #     if (gpu_blend_ok != 1) { "gpu: skipping ... (blend math unproven)"; return 0; }
    # and gpu_blend_ok is set ONLY by gpu_shader_blend_test, which compiles only under SHADER_BLEND. So
    # SHADER_COV=1 or SHADER_RECT=1 WITHOUT SHADER_BLEND=1 builds a kernel that prints "skipping" and
    # proves nothing — indistinguishable from a pass unless you read for an absent line.
    #
    # This cost the first 1.56.4 burn (2026-07-22): glyph and gradient passed, coverage never ran, and the
    # coverage re-proof was the one arm that burn actually owed. Checked HERE rather than in burn-prep.sh
    # because burns have historically been driven by hand-exported defines straight to this script, which
    # bypasses burn-prep entirely.
    if [ -n "${SHADER_COV:-}${SHADER_RECT:-}${SHADER_PERM:-}" ] && [ -z "${SHADER_BLEND:-}" ]; then
        echo "ERROR: SHADER_COV / SHADER_RECT / SHADER_PERM require SHADER_BLEND=1." >&2
        echo "       Their selftests early-return on gpu_blend_ok, which only SHADER_BLEND sets," >&2
        echo "       so this build would print 'gpu: skipping ...' and prove nothing." >&2
        echo "       (SHADER_PERM's packed-blend half uses the f32 kernel as its ORACLE, so it is not" >&2
        echo "        merely gated on it — without SHADER_BLEND there is nothing to compare against.)" >&2
        echo "       Re-run with: SHADER_BLEND=1 ${SHADER_RECT:+SHADER_RECT=1 }${SHADER_COV:+SHADER_COV=1 }${SHADER_PERM:+SHADER_PERM=1 }..." >&2
        exit 1
    fi

    {
        echo '#define ARCH_X86_64'
        echo '#define ELF64_KERNEL'
        [ -n "$TEST" ]           && echo '#define TEST'
        [ -n "$KTEST" ]          && echo '#define KTEST'
        [ -n "$XHCI_VERBOSE" ]   && echo '#define XHCI_VERBOSE'
        [ -n "$AHCI_RW_DEMO" ]   && echo '#define AHCI_RW_DEMO'
        [ -n "$MSC_RW_DEMO" ]    && echo '#define MSC_RW_DEMO'
        [ -n "$RAMDISK_ENABLE" ] && echo '#define RAMDISK_ENABLE'
        [ -n "$TCP_LISTEN_SMOKE" ] && echo '#define TCP_LISTEN_SMOKE'
        [ -n "$NET_VERBOSE" ]    && echo '#define NET_VERBOSE'
        # ⛔ EDGE_CAP_PROBE removed 1.56.25 — it emitted a define NO kernel source ever tested, so setting it
        # produced a byte-identical kernel while burn-prep.sh offered it as a distinct burn profile. See the
        # tombstone in scripts/burn/burn-prep.sh. GPU_EDGE_CAP is an unconditional 256 and the real bound is
        # the measured GPU_EDGE_WORK_MAX work product.
        [ -n "$TSC_SELFTEST" ]       && echo '#define TSC_SELFTEST'
        [ -n "$DE_SELFTEST" ]        && echo '#define DE_SELFTEST'
        [ -n "$EDGE_ABI_SELFTEST" ]  && echo '#define EDGE_ABI_SELFTEST'
        [ -n "$EXT2_WRITE_SELFTEST" ] && echo '#define EXT2_WRITE_SELFTEST'
        [ -n "$EXT2_EXTENT_WRITE_SELFTEST" ] && echo '#define EXT2_EXTENT_WRITE_SELFTEST'
        [ -n "$MULTICHUNK_SELFTEST" ] && echo '#define MULTICHUNK_SELFTEST'
        # EXT2_RNCUT_SELFTEST=1 — 1.57.17: rename-replace crash cuts (ext2.cyr ext2_rncut_selftest): one rename over an
        # existing name from the host-seeded /rncut, the box HALTED after the cut it names. scripts/smoke/ext2-rename-replace-smoke.sh.
        [ -n "$EXT2_RNCUT_SELFTEST" ] && echo '#define EXT2_RNCUT_SELFTEST'
        [ -n "$EXEC_SELFTEST" ]      && echo '#define EXEC_SELFTEST'
        [ -n "$SYMLINK_SELFTEST" ]   && echo '#define SYMLINK_SELFTEST'
        [ -n "$CHAN_RING3_SELFTEST" ] && echo '#define CHAN_RING3_SELFTEST'
        [ -n "$ARK_SELFTEST" ]       && echo '#define ARK_SELFTEST'
        [ -n "$ARK_INSTALL_SELFTEST" ] && echo '#define ARK_INSTALL_SELFTEST'
        [ -n "$BASESTACK_SELFTEST" ] && echo '#define BASESTACK_SELFTEST'
        [ -n "$BOTE_SELFTEST" ] && echo '#define BOTE_SELFTEST'
        [ -n "$BENCH_CONNECT_SELFTEST" ] && echo '#define BENCH_CONNECT_SELFTEST'
        [ -n "$FAULT_SELFTEST" ]     && echo '#define FAULT_SELFTEST'
        # FORK_SELFTEST=1 — 1.56.54: fork#96 end to end from ring 3 via /bin/forker. Needs the tool
        # staged (scripts/burn/stage-tools.sh) — fork cannot be tested from kernel context at all.
        [ -n "$FORK_SELFTEST" ]      && echo '#define FORK_SELFTEST'
        [ -n "$PIPE_RC_SELFTEST" ]   && echo '#define PIPE_RC_SELFTEST'
        # SPAWN_SELFTEST=1 — 1.57.6: spawn_path#43 codes, per-process #62/CH_ENDOW arms, CLEANFD shaping,
        # the argv-blob validator and the pipe last-reference lifetime (core/selftests.cyr, after the
        # proc-table bootstrap). Driven by scripts/smoke/spawn-smoke.sh, which also runs PIPE_RC_SELFTEST.
        [ -n "$SPAWN_SELFTEST" ]     && echo '#define SPAWN_SELFTEST'
        [ -n "$DOOM_SELFTEST" ]      && echo '#define DOOM_SELFTEST'
        [ -n "$DOOM_DIRECTMAP" ]     && echo '#define DOOM_DIRECTMAP'
        [ -n "$AETHERSAFHA_SELFTEST" ] && echo '#define AETHERSAFHA_SELFTEST'
        # ELF_PDE_PROBE (2026-08-03) — DIAGNOSTIC, not a gate. Reads each PT_LOAD/stack PDE back
        # through cr3 -> PML4[0] -> PDPT[0] -> PD immediately after elf_load_from_file maps it, and
        # records the result to the klug ring. It answers the one question no fault address can:
        # did the PDE write LAND (and get undone later), or did it never land? For the -smp 4
        # large-image #PF, agnos docs/development/issues/archived/2026-08-02-large-image-ptload-pde-absent-smp.md.
        # ⚠ It probes elf_load_from_file (the #43 spawn_path path) ONLY — NOT elf_load's in-memory
        # #3 path, which an earlier attempt probed by mistake.
        # ⚠ VALIDATE BEFORE TRUSTING: run at -smp 1 (which passes) and confirm every page reports
        # MATCH. A probe that reports MISMATCH on a healthy boot is broken and its -smp 4 output
        # means nothing. Build: ELF_PDE_PROBE=1 sh scripts/build.sh ; read with run /bin/klug.
        # GPU_LOCK_SELFTEST=1 — 1.58.2: gpu_lock (gpu.cyr § THE GPU LOCK) checks itself — no two holders, a 200 us hold, a TLB
        # shootdown from inside every 16th hold, a scanout owner faked where there is no display — and #94's arm 'LKRE'
        # prints the counters. scripts/smoke/gpu-lock-smoke.sh with tests/gpulock.
        [ -n "$GPU_LOCK_SELFTEST" ]  && echo '#define GPU_LOCK_SELFTEST'
        [ -n "$TLB_SHOOT_PROBE" ]    && echo '#define TLB_SHOOT_PROBE'
        [ -n "$ELF_PDE_PROBE" ]      && echo '#define ELF_PDE_PROBE'
        # ⛔ AETHERSAFHA_SETU_SELFTEST removed 2026-08-03 — the hook assigned net_ip = 0x7F000001 in the
        # kernel before launching the compositor, which is the ONLY reason a setu-over-TCP client
        # handshake completed on agnos BEFORE net_src_for (1.56.34). Every "green" that rode this
        # define was a FALSE GREEN. (After net_src_for an un-rigged connect DID land —
        # scripts/harness/aethersafha-clients-test.py, "connected: 2, presented: 2", 2026-08-02,
        # QEMU -smp 1, never on iron. TCP-on-loopback is retired as the WRONG PRIMITIVE for local
        # display IPC, not as a thing that never worked.) The desktop transport is naadi. See agnos
        # docs/development/planning/ipc.md §9-§10. Do not re-add this define under any name.
        [ -n "$DOOM_AUDIO_SELFTEST" ] && echo '#define DOOM_AUDIO_SELFTEST'
        [ -n "$TONEGEN_SELFTEST" ]   && echo '#define TONEGEN_SELFTEST'
        [ -n "$VANITONE_AUDIO_SELFTEST" ] && echo '#define VANITONE_AUDIO_SELFTEST'
        [ -n "$MISHRAN_AUDIO_SELFTEST" ] && echo '#define MISHRAN_AUDIO_SELFTEST'
        # ⛔ MISHRAN_JALWA_SELFTEST removed 2026-08-03 — a different defect from the two hooks either
        # side of it: it assigned no net_ip, it was a buildable gate that ASSERTED the retired
        # transport works. Its smoke passed only if jalwa printed "audio routed through the mishran
        # mixer", which jalwa prints only on a completed loopback:7701 connect — impossible on an
        # ordinary agnos boot BEFORE net_src_for (1.56.34), and in any case asserting a transport
        # that is now retired as the wrong primitive. Local IPC is naadi, not TCP. See agnos
        # docs/development/planning/ipc.md §9/§10. The in-process mixer proof is
        # MISHRAN_AUDIO_SELFTEST above (mishtone, msh_router_* only — no sockets); it is honest, keep it.
        # ⛔ MISHRAN_DUPLEX_SELFTEST removed 2026-08-03 — same defect as AETHERSAFHA_SETU_SELFTEST above:
        # the hook manufactured the loopback address the duplex client needed, so its pass proved the
        # hook, not the path. See agnos docs/development/planning/ipc.md §10.
        [ -n "$FP_SELFTEST" ]        && echo '#define FP_SELFTEST'
        [ -n "$FP_AREA_SELFTEST" ]   && echo '#define FP_AREA_SELFTEST'
        [ -n "$FP_NM_SELFTEST" ]     && echo '#define FP_NM_SELFTEST'
        [ -n "$FP_RING3_SELFTEST" ]  && echo '#define FP_RING3_SELFTEST'
        [ -n "$FP_CTXSW_SELFTEST" ]  && echo '#define FP_CTXSW_SELFTEST'
        [ -n "$NAAD_RING3_SELFTEST" ] && echo '#define NAAD_RING3_SELFTEST'
        [ -n "$BLK_RING3_SELFTEST" ] && echo '#define BLK_RING3_SELFTEST'
        # KFONT_RING3_SELFTEST=1 — 1.57.2: /bin/kfont opens the kernel-embedded face from ring 3 (scripts/smoke/kfont-smoke.sh).
        [ -n "$KFONT_RING3_SELFTEST" ] && echo '#define KFONT_RING3_SELFTEST'
        # SMP_STACK_SELFTEST=1 — 1.57.3: after the AP wake, print each AP's live RSP + whether it lies in
        # the region-7 window, then re-hash the rekha chunk literals IN PLACE (the .rodata the 1.57.2
        # region-1 AP windows sat on) against the generator FNV-1a. scripts/smoke/ap-stack-smoke.sh (-smp 4).
        [ -n "$SMP_STACK_SELFTEST" ] && echo '#define SMP_STACK_SELFTEST'
        # NVME_SELFTEST=1 — 1.57.8: force one late NVMe completion (zero poll budget) and prove the CQ does not shift,
        # the late command's buffer is not reused, and a lost completion disables the controller. DESTRUCTIVE (writes
        # LBAs at nsze/2) and leaves NVMe OFF: QEMU scratch disks only. scripts/smoke/nvme-late-smoke.sh.
        [ -n "$NVME_SELFTEST" ] && echo '#define NVME_SELFTEST'
        # AHCI_SELFTEST=1 — 1.57.9: force one timed-out AHCI command (zero poll budget) and prove the port is recovered
        # before its buffer / slot 0 / CT is reused, a PxIS error does not wedge the port, and an engine that will not
        # stop ends in an HBA reset with every port offline. DESTRUCTIVE (writes sectors at capacity/2 of the SATA disk)
        # and leaves AHCI OFF: QEMU scratch disks only. scripts/smoke/ahci-late-smoke.sh.
        [ -n "$AHCI_SELFTEST" ] && echo '#define AHCI_SELFTEST'
        # DMA_SHADOW_SELFTEST=1 — 1.57.8: under a hand-built CR3 whose PD[2..127] (the whole pmm identity window) all
        # map ONE 0xA5 region — what a ring-3 PT_LOAD over that window does — every block backend (virtio-blk, NVMe incl.
        # its PRP list, AHCI) must transfer byte-exact and an HDA verb must round-trip. DESTRUCTIVE (virtio/AHCI sectors
        # 64..95, NVMe nsze/2..): QEMU scratch disks only. scripts/smoke/dma-shadow-smoke.sh.
        [ -n "$DMA_SHADOW_SELFTEST" ] && echo '#define DMA_SHADOW_SELFTEST'
        [ -n "$BLK_WRITE_SELFTEST" ] && echo '#define BLK_WRITE_SELFTEST'
        [ -n "$GPT_WRITE_SELFTEST" ] && echo '#define GPT_WRITE_SELFTEST'
        [ -n "$AGNOVA_INSTALL_SELFTEST" ] && echo '#define AGNOVA_INSTALL_SELFTEST'

        [ -n "$NET_SELFTEST" ]       && echo '#define NET_SELFTEST'
        [ -n "$LOOPBACK_SELFTEST" ]  && echo '#define LOOPBACK_SELFTEST'
        [ -n "$NET_CSUM_SELFTEST" ]   && echo '#define NET_CSUM_SELFTEST'
        # TCP_ADDR_SELFTEST=1 — 1.57.7 S5: IF=0 kernel arms for socket ownership (TCP + UDP), the wire martian
        # filter, the 127/8 + net_ip TCP gate, lo-only listeners and sock_peer. scripts/smoke/sock-owner-smoke.sh.
        [ -n "$TCP_ADDR_SELFTEST" ]  && echo '#define TCP_ADDR_SELFTEST'
        # HID_RECLAIM_SELFTEST=1 — 1.56.52: prove a HID Transfer Event consumed by one of the xHCI
        # synchronous waiters is handed back to the owning interrupt-IN ring. Fully hermetic: brings
        # its own event ring, transfer ring and doorbell page, so it needs no USB hardware.
        [ -n "$HID_RECLAIM_SELFTEST" ] && echo '#define HID_RECLAIM_SELFTEST'
        # USERWIN_SELFTEST=1 — 1.56.52: does "user pointer" mean the CALLER'S memory, or merely a low
        # address? Runs under a real per-process CR3 (the boot CR3 takes is_user_range's exemption and
        # would score a meaningless pass) and checks both directions: kernel memory inside the low
        # window is REJECTED, pages the address space owns — low arena AND high arena — are ACCEPTED.
        [ -n "$USERWIN_SELFTEST" ] && echo '#define USERWIN_SELFTEST'
        # DHCP_OPT_SELFTEST=1 — 1.56.52: dhcp_find_option must refuse an option SHORTER than the
        # width its caller is about to read. Hermetic: pure function over an in-memory blob, which is
        # the only way to test an attack that otherwise needs a hostile DHCP server on the boot exchange.
        [ -n "$DHCP_OPT_SELFTEST" ] && echo '#define DHCP_OPT_SELFTEST'
        # DHCP_STATIC_IP=1 — 1.32.4 item 9: skip the wire-DHCP exchange and take net_ip/gateway/netmask from
        # the DHCP_STATIC_*_VAL constants at the top of core/net_dhcp.cyr (192.168.1.42/24 via .1). The arm
        # (`#ifdef DHCP_STATIC_IP`, net_dhcp.cyr dhcp_init) has been in the tree since 1.32.4 and its comment
        # says "when build defines DHCP_STATIC_IP=1" — but NO line here ever emitted the define, so the arm
        # was unreachable through scripts/build.sh for 25 minors. Wired 1.57.5 (the flag-vs-#ifdef audit).
        [ -n "$DHCP_STATIC_IP" ] && echo '#define DHCP_STATIC_IP'
        [ -n "$PMM_FULLRAM_SELFTEST" ] && echo '#define PMM_FULLRAM_SELFTEST'
        [ -n "$PMM_HIRAM_SELFTEST" ] && echo '#define PMM_HIRAM_SELFTEST'
        [ -n "$PMM_RAMSTRESS_SELFTEST" ] && echo '#define PMM_RAMSTRESS_SELFTEST'
        # Boot-CR3 → own-PML4 switch is DEFAULT-ON since 1.50.1 (iron-validated). Opt OUT with
        # BOOTCR3_KEEP_GNOBOOT_CR3=1 to keep running boot/idle on gnoboot's transient boot CR3.
        [ -n "$BOOTCR3_KEEP_GNOBOOT_CR3" ] && echo '#define BOOTCR3_KEEP_GNOBOOT_CR3'
        [ -n "$PDPT_GUARD_SELFTEST" ] && echo '#define PDPT_GUARD_SELFTEST'
        [ -n "$FB_ANSI_SELFTEST" ]   && echo '#define FB_ANSI_SELFTEST'
        [ -n "$FB_ANSI_VISUAL" ]     && echo '#define FB_ANSI_VISUAL'
        [ -n "$KLUG_SELFTEST" ]      && echo '#define KLUG_SELFTEST'
        [ -n "$FS_SYSCALL_SELFTEST" ] && echo '#define FS_SYSCALL_SELFTEST'
        [ -n "$EXEC_REDIRECT_SELFTEST" ] && echo '#define EXEC_REDIRECT_SELFTEST'
        [ -n "$SYSCALL_HARDEN_SELFTEST" ] && echo '#define SYSCALL_HARDEN_SELFTEST'
        [ -n "$FATFS_SELFTEST" ] && echo '#define FATFS_SELFTEST'
        [ -n "$FATFS_WRITE_SELFTEST" ] && echo '#define FATFS_WRITE_SELFTEST'
        [ -n "$EXFAT_SELFTEST" ] && echo '#define EXFAT_SELFTEST'
        [ -n "$EXFAT_WRITE_SELFTEST" ] && echo '#define EXFAT_WRITE_SELFTEST'
        [ -n "$ZFS_SELFTEST" ] && echo '#define ZFS_SELFTEST'
        [ -n "$ZFS_WRITE_SELFTEST" ] && echo '#define ZFS_WRITE_SELFTEST'
        [ -n "$ZFS_WRITE_OPS" ] && echo '#define ZFS_WRITE_OPS'
        [ -n "$FAT_ALLOW_ESP_WRITE" ] && echo '#define FAT_ALLOW_ESP_WRITE'
        [ -n "$DNS_SELFTEST" ]   && echo '#define DNS_SELFTEST'
        [ -n "$ICMP_SELFTEST" ]  && echo '#define ICMP_SELFTEST'
        [ -n "$TCP_SELFTEST" ]   && echo '#define TCP_SELFTEST'
        [ -n "$NTP_SELFTEST" ]   && echo '#define NTP_SELFTEST'
        [ -n "$MMAP_SELFTEST" ]  && echo '#define MMAP_SELFTEST'
        [ -n "$MSC_SHORT_INJECT" ] && echo '#define MSC_SHORT_INJECT'
        [ -n "$MSC_CDB_CANARY" ] && echo '#define MSC_CDB_CANARY'
        # MSC_BOUNCE_SELFTEST=1 — 1.57.9: msc_blk_* with kmalloc / direct-map / .bss buffers (scripts/smoke/msc-cdb-smoke.sh [bounce]).
        [ -n "$MSC_BOUNCE_SELFTEST" ] && echo '#define MSC_BOUNCE_SELFTEST'
        # XHCI_SHADOW_SELFTEST=1 — 1.57.8: the xHCI command / EP0 / MSC bulk / HID paths under a CR3 whose whole pool
        # window is shadowed by junk (msc.cyr xhci_shadow_selftest; scripts/smoke/xhci-shadow-smoke.sh). Test-only.
        [ -n "$XHCI_SHADOW_SELFTEST" ] && echo '#define XHCI_SHADOW_SELFTEST'
        # DEVHARD_SELFTEST=1 — 1.58.0: hostile-device and malformed-table arms over the xHCI / HID / MSC / HDA / AHCI /
        # ACPI code (selftests.cyr devhard_selftest; scripts/smoke/dev-hostile-smoke.sh). Test-only.
        [ -n "$DEVHARD_SELFTEST" ] && echo '#define DEVHARD_SELFTEST'
        # VTD_SELFTEST=1 — 1.57.10: under VT-d translation, an ungranted page is BLOCKED (fault recorded), a grant made after
        # TE gets exactly the invalidation Caching Mode needs, and the page then works (iommu.cyr vtd_selftest; NVMe
        # IDENTIFY as the DMA engine; scripts/smoke/vtd-smoke.sh). Test-only.
        [ -n "$VTD_SELFTEST" ] && echo '#define VTD_SELFTEST'
        # VTD_REGISTER_INV=1 — 1.57.13: never enable VT-d queued invalidation, so the REGISTER interface (the fallback a unit
        # without ECAP.QI gets) is booted on QEMU, whose unit always offers QI (iommu.cyr iommu_qi_forbid;
        # scripts/smoke/vtd-smoke.sh boot AR). Test-only.
        [ -n "$VTD_REGISTER_INV" ] && echo '#define VTD_REGISTER_INV'
        # HID_MOUSE_DEFER_SELFTEST=1 — 1.57.8: mouse reports completing while the drain is held (IF=0 + hid_poll_lock)
        # must all fold in ONE drain (hid.cyr hid_mouse_defer_selftest; scripts/smoke/hid-mouse-deferred-smoke.sh).
        [ -n "$HID_MOUSE_DEFER_SELFTEST" ] && echo '#define HID_MOUSE_DEFER_SELFTEST'
        [ -n "$MMAP_HIMEM_SELFTEST" ] && echo '#define MMAP_HIMEM_SELFTEST'
        [ -n "$MMAP_HIMEM_E2E_SELFTEST" ] && echo '#define MMAP_HIMEM_E2E_SELFTEST'
        [ -n "$MMAP_HIMUNMAP_SELFTEST" ] && echo '#define MMAP_HIMUNMAP_SELFTEST'
        [ -n "$MMAP_HIMEM_PERPROC_SELFTEST" ] && echo '#define MMAP_HIMEM_PERPROC_SELFTEST'
        [ -n "$RTC_SELFTEST" ]   && echo '#define RTC_SELFTEST'
        [ -n "$HARDENING_SELFTEST" ] && echo '#define HARDENING_SELFTEST'
        [ -n "$JBD2_LOGDUMP" ]       && echo '#define JBD2_LOGDUMP'
        [ -n "$JBD2_TX_SELFTEST" ]   && echo '#define JBD2_TX_SELFTEST'
        [ -n "$JBD2_WP_SELFTEST" ]   && echo '#define JBD2_WP_SELFTEST'
        [ -n "$JBD2_INT_SELFTEST" ]  && echo '#define JBD2_INT_SELFTEST'
        [ -n "$JBD2_CRASH_SELFTEST" ] && echo '#define JBD2_CRASH_SELFTEST'
        [ -n "$JBD2_NO_REPLAY" ]     && echo '#define JBD2_NO_REPLAY'
        [ -n "$THREAD_SELFTEST" ]    && echo '#define THREAD_SELFTEST'
        [ -n "$RING3_SELFTEST" ]     && echo '#define RING3_SELFTEST'
        # KSTACK_SELFTEST=1 — 1.57.6 (Path 2, S3.3): per-process kernel stacks, CPL0 switch windows, the lock-holder /
        # storm / fallback phases and the region-7 guard walk (scripts/smoke/kstack-smoke.sh).
        [ -n "$KSTACK_SELFTEST" ]    && echo '#define KSTACK_SELFTEST'
        # KSTACK_HW=1 — 1.57.6 (S3-fix): paint every per-process kernel stack when its slot is handed out and print
        # "kstack-hw: max=..." on COM1 whenever a reap / hand-out finds a deeper one (core/proc.cyr). DERIVED from
        # KSTACK_SELFTEST too (its probes read the paint), so that flag now costs two define slots.
        { [ -n "$KSTACK_SELFTEST" ] || [ -n "$KSTACK_HW" ]; } && echo '#define KSTACK_HW'
        [ -n "$SCHED_STRESS_SELFTEST" ] && echo '#define SCHED_STRESS_SELFTEST'
        # (FLOCK_SELFTEST retired 1.57.7: its asserts are ktest T9 — sched.cyr test_flock.)
        [ -n "$WINSIZE_SELFTEST" ]   && echo '#define WINSIZE_SELFTEST'
        [ -n "$NBREAD_SELFTEST" ]    && echo '#define NBREAD_SELFTEST'
        # TTY_SELFTEST=1 — 1.57.13: console_mode#110's geometry knob (CM_T_SAME / CM_T_SHRINK / CM_T_RESTORE drive the
        # real fb_set_geom, so SIGWINCH's post path runs under QEMU, where no live modeset is reachable). A production
        # kernel refuses the knob's bits as unknown. Driven by scripts/smoke/tty-smoke.sh (tests/waits/waitx mode tty).
        [ -n "$TTY_SELFTEST" ]       && echo '#define TTY_SELFTEST'
        [ -n "$FBSCALE_SELFTEST" ]   && echo '#define FBSCALE_SELFTEST'
        # HDA_TONE=1 — B4 first-tone: hda_stream_arm fills the PCM ring with a
        # ~375 Hz triangle instead of silence. Gated so production boots stay
        # silent. Drives scripts/smoke/hda-tone-smoke.sh (QEMU -audiodev wav RMS) and
        # the archaemenid front-jack audible test.
        [ -n "$HDA_TONE" ]           && echo '#define HDA_TONE'
        # SND_SELFTEST=1 — Gate 2 (B6): hermetic snd_* band self-test (hda_snd_selftest
        # in hda.cyr) — drives the #64-69 handlers + fills the ring with a tone the DMA
        # loops. Drives scripts/smoke/snd-smoke.sh (QEMU -audiodev wav + serial PASS marker).
        [ -n "$SND_SELFTEST" ]       && echo '#define SND_SELFTEST'
        # HDA_HDMI=1 — HDMI-audio arc bite 2b: probe + enumerate a SECOND HD-Audio
        # controller as instance 1 (archaemenid 04:00.1 HDMI/DP, or a 2nd QEMU
        # -device intel-hda). Instance 0 (analog) stays the default sink. Gated so the
        # production/MVP kernel stays single-controller. Drives scripts/smoke/hda-dual-smoke.sh.
        [ -n "$HDA_HDMI" ]           && echo '#define HDA_HDMI'
        # HDMI_AUDIO_DUMP=1 — dump the display-audio register block AFTER the enable path
        # has run, in the exact order + naming of agnosticos/scripts/dump-dcn-audio.py, so
        # the agnos side can be DIFFED against the known-good captured off amdgpu on the
        # same silicon (/tmp/amdgpu-good.txt). Diagnostic-only: this is a raw hex dump and
        # therefore gated OUT of every normal build per the kernel-log rule (plain driver
        # statements, never hex). Capture with: run /bin/klug > dump.txt
        [ -n "$HDMI_AUDIO_DUMP" ]    && echo '#define HDMI_AUDIO_DUMP'
        # HDMI_AUDIO_SWEEP=1 — in-boot HDMI-audio FIX-PROFILE sweep. Post-sti, with the HDA tone
        # already streaming to the HDMI sink, cycle gpu_hdmi_audio_profile(0..N) — each applies a
        # candidate structural/sequencing/clock fix to the live encoder, prints its name, and holds
        # ~3s. The operator watches serial + LISTENS: one boot tests the whole hypothesis matrix
        # instead of one-per-reflash. Requires HDA_HDMI + HDA_TONE (the streaming tone + HDMI sink).
        [ -n "$HDMI_AUDIO_SWEEP" ]   && echo '#define HDMI_AUDIO_SWEEP'
        # HDMI_QUIET_HOLD=1 — THE QUIET HOLD. Bring the HDMI audio link up once at boot and then touch
        # NOTHING for 90 s across two tone phases, listening for any sound and for the pitch change. Exists
        # because every other experiment in the arc re-bounces the link — the 2026-08-10 sweep capture holds
        # `display link switched to HDMI signalling` 34 times in 5.5 minutes — so a sink that needs a long
        # stable lock before it unmutes has never been given one. ⛔ Do not combine with MODESET_AUDIO: that
        # suppresses the boot-time enable and there is no link to hold.
        [ -n "$HDMI_QUIET_HOLD" ]    && echo '#define HDMI_QUIET_HOLD'
        # HID_CC_INJECT=1 — TEST ONLY. Forces the first 20 HID transfer completions to be rejected
        # (non-halting Data Buffer Error), which is more than the 16 TRBs armed at init. This is the
        # only way to exercise the "re-arm even when the report is unusable" path, since QEMU never
        # emits a rejected completion code on its own. ⛔ Never flash a kernel built with this.
        # ⛔ 1.57.1 — THE TWO INJECT FLAGS ARE MUTUALLY EXCLUSIVE. Both declare `hid_cc_inject_left`
        # and both write the same path with no guard between them, and the non-halting block runs
        # SECOND — so with both set it overwrites ccode=6 with ccode=2 and silently neuters the halt
        # injection while "HALT INJECTION ARMED" still prints. The author considered each flag alone
        # (hid.cyr says "either may be defined alone") and not both at once. Fail at the operator
        # here rather than emit source that lies about what it is testing.
        if [ -n "${HID_CC_INJECT:-}" ] && [ -n "${HID_CC_INJECT_HALT:-}" ]; then
            echo "build.sh: ERROR — HID_CC_INJECT and HID_CC_INJECT_HALT are mutually exclusive." >&2
            echo "          Both inject into the same path; the non-halting one wins and silently" >&2
            echo "          neuters the halt injection. Set exactly one." >&2
            exit 1
        fi
        [ -n "$HID_CC_INJECT" ]      && echo '#define HID_CC_INJECT'
        # HID_CC_INJECT_HALT=1 — TEST ONLY, and it exercises a DIFFERENT path from the flag above.
        # HID_CC_INJECT forces ccode 2, which is deliberately NOT a halting code, so it can never set
        # hid_ep_needs_reset and can never reach hid_recover_halted. This one injects **6 (Stall)**,
        # which does set the flag — so the recovery path runs and the 1.56.59 halt-tally oracle is
        # exercisable in-tree for the first time.
        # ⚠ IT DOES NOT FAKE A HALT, AND THAT DISTINCTION IS THE WHOLE POINT. The completion code is
        # software-injected but `xhci_ep_state()` still reads the CONTROLLER's real Output EP Context,
        # and under QEMU the controller never actually halted — so the state comes back Running and
        # recovery correctly DECLINES. That decline is precisely the branch that used to be silent.
        # ⇒ Under QEMU this proves the ORACLE (the burn can distinguish its three outcomes). It does
        # NOT prove the Reset/Set-TR-Dequeue sequence, which still needs a real stall on real silicon.
        # ⛔ This is NOT the build-gated stub seam withdrawn at 1.56.57: nothing here fabricates the
        # controller's verdict, which is the thing that ruling forbade.
        [ -n "$HID_CC_INJECT_HALT" ] && echo '#define HID_CC_INJECT_HALT'
        # HDMI_DCCG=1 — apply the DCCG symbol-clock re-prime (SYMCLKA on) in gpu_hdmi_audio_enable: the
        # host-visible DCCG writes amdgpu makes for HDMI (abs 0x159-0x15c, 0x176) that agnos omitted, replicated
        # from the amdgpu modeset capture (ground truth). No PHY power-cycle ⇒ display-safe. Requires HDA_HDMI.
        [ -n "$HDMI_DCCG" ]          && echo '#define HDMI_DCCG'
        # HDMI_SYMCLK_AB=1 — the IN-BOOT A/B for the DCCG symbol-clock block (A4 attribution control). Post-sti,
        # while the HDA tone streams, alternate two labelled ~6 s listening windows: symclk RESTORED to the GOP's
        # values (window A) then amdgpu's values APPLIED (window B), twice, each bracketed by a five-register
        # readout — then run the ACR N-scale discriminator. One flash, one sink state, one cable, one volume:
        # the only thing that changes between windows is the five stores. This is the control the 1.55.24 burn
        # lacked, and without which "the symclk armed the sink" could not be told from sink drift. Requires
        # HDA_HDMI + HDA_TONE. Use INSTEAD OF HDMI_DCCG, not with it — HDMI_DCCG applies the write at boot,
        # which would leave window A already-on and destroy the experiment. Display-safe (host DCCG only).
        [ -n "$HDMI_SYMCLK_AB" ]     && echo '#define HDMI_SYMCLK_AB'
        # BURN_AUDIO_TEARDOWN=1 — the metered HDMI-audio teardown ladder (shutdown arc
        # bite 11). Six labelled rungs ~1 s apart on the shutdown path: assert+HOLD
        # AVMUTE, stop SAMPLE_SEND, stop the codec feed, disable the AZ endpoint,
        # stop the packet generators, drop the audio clock. DEFAULT OFF and it must
        # stay that way until A4 closes: the shutdown release-pop is the arc's only
        # sink-side instrument, and this ladder exists to ask WHICH RUNG produces it.
        # A pop at the SD_RUN rung would falsify "the payload is digital silence".
        [ -n "$BURN_AUDIO_TEARDOWN" ] && echo '#define BURN_AUDIO_TEARDOWN'
        # HDMI_ACR_CTS=1 — program the HDMI ACR CTS registers (48/44/32_0) to amdgpu's literal 0x3AF5C000
        # (241500). The one real register-value delta in the full agnos-vs-amdgpu diff: agnos left them 0.
        # In the audio-clock-regeneration path — the exact mechanism for a sink that receives a stream but
        # decodes clean silence. Display-safe (audio only). Requires HDA_HDMI.
        [ -n "$HDMI_ACR_CTS" ]       && echo '#define HDMI_ACR_CTS'
        # SCANOUT_LINEAR=1 — ⚠ RETIRED (v3): wrote the WRONG register (0x607) under the OTG lock and BLACKED the
        # box on iron. gpu_scanout_clear_tiling is now a no-op. Do NOT use this flag; kept for the source gate only.
        [ -n "$SCANOUT_LINEAR" ]     && echo '#define SCANOUT_LINEAR'
        # SCANOUT_PATTERN=1 — P4 bisector (register-truth 2026-07-20): flip scanout to an agnos-owned buffer
        # painted with bars/stripes/checker via the P0-verified address flip ONLY (zero hang risk — byte-identical
        # to gpu_blit_present). A photo splits the banding into scan-geometry (sheared) vs surface-content (crisp).
        # The corrected read-only 0x603/0x609 diagnostic rides in EVERY build regardless of this flag.
        [ -n "$SCANOUT_PATTERN" ]    && echo '#define SCANOUT_PATTERN'
        # SCANOUT_REDIRECT=1 — THE P4 FIX: redirect fb_console onto the agnos buffer the pattern proved scans
        # band-free, via the P0-verified address flip (zero hang risk). The console text is the oracle: legible.
        [ -n "$SCANOUT_REDIRECT" ]   && echo '#define SCANOUT_REDIRECT'
        # SCANOUT_REGDUMP=1 — read-only dump of the live-pipe HUBP register block to klug, to re-anchor the real
        # pitch/viewport offsets against known geometry (the surface is scaled ~800x600→2560x1440). Pure reads.
        [ -n "$SCANOUT_REGDUMP" ]    && echo '#define SCANOUT_REGDUMP'
        # GPU_AUDIO_PROBE=1 — the P3a read-only display-audio state probe (DP-vs-HDMI via DCCG DP_DTO_ENABLE,
        # live pixel clock + DPREFCLK, which DIG carries the lit stream, Azalia D3 state, GOP DTO/AFMT state).
        # Gated at 1.56.25: it had been printing a labeled-hex line per endpoint on every production boot, long
        # past its own stated removal trigger (P3b, landed 1.55.12). Still useful for the remaining HDMI-audio
        # candidates (cut 1.56.32) — arm it deliberately, do not restore it to the default boot path.
        [ -n "$GPU_AUDIO_PROBE" ]    && echo '#define GPU_AUDIO_PROBE'
        # ⛔ SCANOUT_MATCHGEOM removed 1.57.5 — the same trap as EDGE_CAP_PROBE (1.56.25), and older than it:
        # the 2026-07-20 commit that shipped gpu_scanout_matchgeom() shipped it UNCONDITIONALLY (main.cyr and
        # gpu.cyr call it on every boot since 1.55.28) and, in the same commit, added this define, a burn-prep
        # profile and a marker check for it. NO kernel source ever carried `#ifdef SCANOUT_MATCHGEOM`, so
        # `SCANOUT_MATCHGEOM=1` produced a kernel BYTE-IDENTICAL to the default while burn-prep offered it as
        # "the P4 MATCHGEOM kernel" and then verified a serial marker ('scanout matchgeom armed') that no kernel
        # has ever printed — the profile could not have flashed. Found by a static flag-vs-#ifdef set difference
        # during the 6.6.6 pin audit. The feature is the default; there is nothing to arm.
        # SDMA_PROBE=1 — P9.0 read-only SDMA0 register-discovery dump (anchor the ring/status/ucode offsets +
        # report ucode residency before any SDMA write). Read-only; small hang risk if SDMA's clock is gated.
        [ -n "$SDMA_PROBE" ]         && echo '#define SDMA_PROBE'
        # SDMA_RING=1 — P9.1 SDMA0 GFX-ring bring-up: PSP-load SDMA ucode, un-halt the F32, program the ring
        # (regdump-anchored offsets), verify un-halt+idle. NO packet/kick. Needs /fw/sdma.bin on the agnos-fs.
        [ -n "$SDMA_RING" ]          && echo '#define SDMA_RING'
        # SDMA_COPY=1 — P9.2 first SDMA packet: one COPY_LINEAR (4KB carveout→carveout) + FENCE, kick via RB_WPTR,
        # gate on the fence sentinel, verify dst==src. Needs SDMA_RING too (the ring must be up).
        [ -n "$SDMA_COPY" ]          && echo '#define SDMA_COPY'
        # CP_DMA_COPY=1 — P9 (PIVOTED off SDMA): 2D copy via a PM4 DMA_DATA (CP-DMA) packet on the PROVEN
        # MEC compute ring (no SDMA/doorbell/firmware). 4KB carveout→carveout + WRITE_DATA done-marker,
        # register-wptr kick, verify dst==src. Gated on gpu_fence_ok (the compute ring's C2e coherence proof).
        [ -n "$CP_DMA_COPY" ]        && echo '#define CP_DMA_COPY'
        # SHADER_PROBE=1 — 1.56.x S1+D0: read-only compute-state + DCN MPC probes. No writes, no ring traffic;
        # S1's key check is COMPUTE_TMPRING_SIZE (stale scratch ring), D0's is a six-constraint base anchor.
        [ -n "$SHADER_PROBE" ]       && echo '#define SHADER_PROBE'
        # SHADER_BLEND=1 — 1.56.x S2: the first per-pixel alpha blend on the CUs (premultiplied f32).
        [ -n "$SHADER_BLEND" ]       && echo '#define SHADER_BLEND'
        # SHADER_RECT=1 — 1.56.x plan-S5 (grid > 1 workgroup) + the first half of plan-S7: that blend over a
        # 2-D grid, into the scanout back buffer, presented. (Released under the label "S3" at 1.56.1; the
        # plan's S3 is the four-arm coherence characterisation, which has NOT run. See the CHANGELOG erratum.)
        [ -n "$SHADER_RECT" ]        && echo '#define SHADER_RECT'
        # SHADER_COV=1 — 1.56.x plan-S10: coverage (anti-aliased) blend — uniform colour x 8bpp mask.
        # (Released under the label "S7" at 1.56.3.)
        [ -n "$SHADER_COV" ]         && echo '#define SHADER_COV'
        # SHADER_GLYPH=1 — 1.56.x plan-S9: 1bpp -> 32bpp glyph expansion (transparent background).
        # (Released under the label "S8" at 1.56.3.)
        [ -n "$SHADER_GLYPH" ]       && echo '#define SHADER_GLYPH'
        # SHADER_GRAD=1 — 1.56.x plan-S11: vertical linear gradient (no source buffer).
        # (Released under the label "S9" at 1.56.3.)
        [ -n "$SHADER_GRAD" ]        && echo '#define SHADER_GRAD'
        # SHADER_COHERE=1 — 1.56.x plan-S3: the four-arm GL2/scanout/CP-DMA coherence characterisation.
        # The ONLY build in which gpu_cohere_wb / gpu_cohere_inv are ever cleared, and then for exactly one
        # dispatch at a time through gpu_cohere_run, which restores both. Production is unaffected: both
        # default to 1 and decision D-6 keeps the pre-dispatch invalidate unconditional there.
        # Needs no other shader flag — it drives the RUNTIME arm (gpu_blend_arm), not a boot selftest.
        [ -n "$SHADER_COHERE" ]      && echo '#define SHADER_COHERE'
        # SHADER_PERM=1 — 1.56.x plan-S4: the v_perm_b32 byte crossbar (identity + RGBX<->BGRX channel
        # swap) and the VOP3P packed blend. ⚠ REQUIRES SHADER_BLEND — gpu_shader_blend_pk_test gates on
        # gpu_blend_ok because the f32 kernel is its oracle; without it the packed half silently skips.
        # Enforced in the dependency guard above, the same way SHADER_COV/SHADER_RECT are.
        [ -n "$SHADER_PERM" ]        && echo '#define SHADER_PERM'
        # SHADER_BATCH=1 — 1.56.x plan-S12: the one-submission batched frame, compared pixel-for-pixel
        # against the same frame composited op-by-op. Needs no other shader flag: it drives the RUNTIME
        # arms (gpu_*_arm), not the boot selftests.
        [ -n "$SHADER_BATCH" ]       && echo '#define SHADER_BATCH'
        # DCN_DLANE is RETIRED (2026-07-23). D1 (HUBPRET crossbar) + D2 (MPCC global alpha) closed after
        # five iron burns and the code is deleted — there is nothing left for the flag to compile. Do not
        # re-add it; if a future display bite needs the same primitives they are still in gpu.cyr
        # (gpu_otg_lock / gpu_dcn_write_committed).
        # HDMI_ATOM=1 — A4 (1.55.x): run the sovereign ATOM interpreter's HDMI transmitter bring-up
        # (DIGxEncoderControl(HDMI) + DIG1TransmitterControl(ENABLE)) before gpu_hdmi_audio_enable(). This
        # is the firmware-driven encoder/PHY setup the GOP did as DVI and the raw DIG_MODE flip cannot
        # reproduce — the missing subsystem the 1.55.x arc converged on. Console-risky (drives the PHY);
        # requires HDA_HDMI. Recovery: flash without it.
        [ -n "$HDMI_ATOM" ]          && echo '#define HDMI_ATOM'
        # ATOM_TRACE=1 — print every MMIO write the ATOM interpreter makes (idx + value) for diffing the
        # live write sequence against the atom-interp.py oracle. Bring-up debug aid; pairs with HDMI_ATOM.
        [ -n "$ATOM_TRACE" ]         && echo '#define ATOM_TRACE'
        # ATOM_DRY=1 — dry-run validation: the interpreter's atom_reg_read() returns 0 and atom_reg_write()
        # SUPPRESSES the store (traced, never applied). Runs the full control flow without touching the PHY, so
        # the console survives. WITHOUT this, HMDI_ATOM drives the PHY live. (Was missing 2026-07-18 — the
        # "DRY" burn built byte-identical to LIVE and drove the PHY, blacking the iron display. The
        # atom_hdmi_transmitter_bringup() banner now prints DRY vs LIVE so the boot log is dispositive.)
        [ -n "$ATOM_DRY" ]           && echo '#define ATOM_DRY'
        # ATOM_HALT=1 — ISOLATION diagnostic: after the ATOM path, halt (freeze the FB for a photo) BEFORE
        # gpu_hdmi_audio_enable()'s DIG_MODE flip. Pairs with ATOM_DRY to isolate ATOM-path vs DIG-flip as the
        # cause of the iron black-screen. Never in a shipping build.
        [ -n "$ATOM_HALT" ]          && echo '#define ATOM_HALT'
        # ATOM_RUN_TRANSMITTER=1 — also run DIG1TransmitterControl(ENABLE) after the encoder setup. OFF by
        # default: on iron (1.55.23) the transmitter's PHY power-cycle blanks the live console pipe non-
        # recoverably. The default HDMI_ATOM build runs the encoder setup ONLY (DIG front-end, PHY-safe).
        # Enable this only with a full modeset (SetPixelClock + OTG recommit) in place.
        [ -n "$ATOM_RUN_TRANSMITTER" ] && echo '#define ATOM_RUN_TRANSMITTER'
        # ATOM_TX_CYCLE=1 — M8e: run #76 DISABLE then ENABLE, i.e. a REAL transmitter edge. OFF by default.
        # ⛔ THE DESTRUCTIVE ONE. ENABLE alone is a proven no-op on an already-enabled transmitter (snapshot
        # DRY: 4r/2w/0d, zero PHY writes), so the only way to produce an edge is to take the link DOWN and
        # bring it back — the panel goes dark between the two halves by design. Only survivable inside M6's
        # OTG envelope with the H2 latch armed. ATOM_RUN_TRANSMITTER (enable-only) is its negative control.
        [ -n "$ATOM_TX_CYCLE" ] && echo '#define ATOM_TX_CYCLE'
        # ATOM_RUN_PIXCLK=1 — 1.56.33: let MDO_OP_PIXCLK actually call ATOM #12 SetPixelClock.
        # ⛔⛔ THIS FLAG WAS REFERENCED BY `#ifdef ATOM_RUN_PIXCLK` IN syscall.cyr, BY THE KERNEL'S OWN
        # "this build cannot execute #12 (ATOM_RUN_PIXCLK unset)" MESSAGE, AND BY /bin/modeset — AND IT
        # WAS DECLARED NOWHERE. Setting it in the environment produced a byte-identical kernel, so the
        # only reachable outcome was the refusal, and a person who set it would have read that refusal
        # as evidence about silicon rather than about a flag that does not exist.
        # ⚠ That is the SAME defect shape this cut already paid for twice: a rubric naming a
        # `--pixclk` flag the tool did not have, where "no output" is indistinguishable from "refused
        # silently". Declaring it here makes the guarded code compilable and inspectable — it does NOT
        # make #12 reachable on iron, because gpu_pixclk_source_check() still refuses unconditionally.
        # ⛔ DO NOT SET THIS FOR A BURN until a rule DERIVES the PLL instance from live silicon.
        # atom_run_set_pixel_clock() refuses pll_id < 3 (bail branches) AND 20-24, which the
        # 2026-07-30 full-space sweep measured as driving a PHY/RDPCS instance and calling table 77 —
        # a superset of #76's writes, on the command that has blanked this panel twice.
        # ⚠ IT REQUIRES HDMI_ATOM, and finding that out cost a link error: on its own the flag makes
        # mdo_pixclk call an atom_run_set_pixel_clock() that is not in the build, and cyrius refuses
        # the binary with "1 reachable undefined function". A flag whose failure mode is a link error
        # two minutes into a build is barely better than one that silently does nothing, so the
        # dependency is checked HERE, by name, and says what to do about it.
        if [ -n "$ATOM_RUN_PIXCLK" ] && [ -z "$HDMI_ATOM" ]; then
            echo "ERROR: ATOM_RUN_PIXCLK=1 requires HDMI_ATOM=1 (it calls into core/atom.cyr)." >&2
            echo "       Use: HDMI_ATOM=1 ATOM_RUN_PIXCLK=1 sh scripts/build.sh" >&2
            echo "       Note this only makes #12 COMPILABLE -- gpu_pixclk_source_check() still refuses" >&2
            echo "       unconditionally, so the op cannot reach silicon in this build either." >&2
            exit 1
        fi
        [ -n "$ATOM_RUN_PIXCLK" ] && echo '#define ATOM_RUN_PIXCLK'
        # ATOM_TX_ANY — derived, never set by hand: "some form of #76 runs". Cyrius has no
        # `#if defined(A) || defined(B)`, and the post-edge infoframe replay is needed by BOTH transmitter
        # rungs, so emit one symbol rather than duplicate the block (a duplicated block is how the two
        # copies drift apart).
        if [ -n "$ATOM_RUN_TRANSMITTER" ] || [ -n "$ATOM_TX_CYCLE" ]; then echo '#define ATOM_TX_ANY'; fi
        # MODESET_AUDIO=1 — M9: SPLIT the HDMI audio path around a real transmitter edge. Off by default,
        # and off means byte-identical behaviour to every prior audio burn.
        # With it: gpu_hdmi_audio_enable() STAGES MUTED — AZ AUDIO_ENABLED, the slot map and SAMPLE_SEND all
        # leave staging for gpu_hdmi_audio_unmute(), which the modeset op issues AFTER the #76 edge (amdgpu
        # does exactly this, ~22 ms after OTG master-enable; capture 0x04000800 -> 0x04000801). It also
        # compiles STAGE-1 OUT — that block is agnos's hand-rolled IMITATION of a transmitter edge, and
        # running it alongside the real one would make any sound unattributable.
        # ⛔ Pair with HDA_HDMI + HMDI_ATOM + ATOM_TX_CYCLE. Do NOT pair with HDA_TONE: a fixed kernel sine
        # is exactly guessable and would void the blinded ear oracle.
        [ -n "$MODESET_AUDIO" ] && echo '#define MODESET_AUDIO'
        # GPU_RECOVER=1 — 3D arc rung 5: the GPU hang-recovery ladder's CONTROLLED WEDGE arm.
        # ⛔ OFF BY DEFAULT AND IT MUST STAY THAT WAY. With it, /bin/gpuwedge can ask the kernel
        # to submit a WAIT_REG_MEM that can never be satisfied — i.e. to hang its own GPU on
        # purpose, so rung 4's bracket can be proven to localise it and the R-2/R-3/R-4 ladder
        # can be proven to clear it. A production kernel must not carry a "hang yourself" verb.
        # ⚠ The RECOVERY LADDER itself is always compiled — a shipping kernel must be able to
        # recover from a hang it did not ask for. Only the deliberate wedge is behind this flag.
        [ -n "$GPU_RECOVER" ] && echo '#define GPU_RECOVER'
        # MODESET_AUDIO_ARMS — derived, never set by hand: MODESET_AUDIO *and* a REAL transmitter edge.
        # This is what gates the M9 op pair (AUDIO_PRE / AUDIO_POST) being advertised at all, and the two
        # conditions are not interchangeable:
        #   MODESET_AUDIO alone -> the staging/unmute halves exist, but there is NO EDGE for them to be
        #                          before or after, so the "control" and the "treatment" are the SAME
        #                          experiment wearing two op codes. That is the ATOM_DRY defect class one
        #                          layer up: two runs that differ in name and not in behaviour.
        #   ATOM_TX_CYCLE alone -> there is an edge, but gpu_hdmi_audio_enable() still unmutes inline, so
        #                          both arms unmute BEFORE it regardless of which one was asked for.
        # ⚠ ATOM_TX_CYCLE specifically, NOT the derived ATOM_TX_ANY: ATOM_RUN_TRANSMITTER is the ENABLE-only
        # negative control, and an enable with no preceding disable is not an edge the sink can latch on.
        if [ -n "$MODESET_AUDIO" ] && [ -n "$ATOM_TX_CYCLE" ]; then echo '#define MODESET_AUDIO_ARMS'; fi
        # ATOM_MATH_SELFTEST=1 — H6 (modeset arc): run the DIV32/MUL32 unit sweep against the
        # atom-interp.py oracle and print pass/fail. PURE ARITHMETIC — no MMIO, no VBIOS, no bytecode, no
        # PHY. Safe anywhere, needs no iron; QEMU is the intended venue. Requires HDMI_ATOM because the
        # helpers live inside that gate. Vectors regenerate with
        # `python3 agnosticos/scripts/atom-math-vectors.py`.
        # KLUG_SPILL_SELFTEST=1 — H1 (modeset arc): late in boot, write the klug ring to /klug.txt on
        # agnos-fs and print the byte count, so a smoke can mount the image from the host and byte-compare
        # the spill against the serial capture. The prepare half runs unconditionally at mount; this flag
        # only adds the test spill.
        [ -n "$KLUG_SPILL_SELFTEST" ] && echo '#define KLUG_SPILL_SELFTEST'
        # KLUG_SPILL_WRAPTEST=1 — H1 wrap exercise: force the ring past 64 KB, plant two ordered markers,
        # re-spill. Proves klug_spill()'s WRAPPED branch reorders to chronological. A normal boot never
        # wraps (QEMU ~2.5 KB, iron ~16-20 KB, ring 64 KB), so this branch is otherwise untested and its
        # failure mode is a silently ROTATED log. Implies KLUG_SPILL_SELFTEST.
        [ -n "$KLUG_SPILL_WRAPTEST" ] && echo '#define KLUG_SPILL_WRAPTEST'
        # KLUG_SPILL_SCANOUT_TEST=1 — exercise for klug_spill_covered_console(), the spill that fires when a
        # full-screen app releases the scanout. Its real call site sits behind `gpu_scanout_pid`, which only
        # `gpu_blit_present` (#84, DCN writes) sets — so on QEMU it is unreachable and the code would ship to
        # iron unexecuted. This runs it at boot and asserts a non-zero byte count AND that CR3 was restored.
        [ -n "$KLUG_SPILL_SCANOUT_TEST" ] && echo '#define KLUG_SPILL_SCANOUT_TEST'
        # MODESET_LATCH_SELFTEST=1 — H2: arm the latch and enter a SYNTHETIC risky step that wedges
        # (cli;hlt;jmp $), placed LATE per the S12 placement rule. Boot the SAME binary twice on the SAME
        # disk: boot 1 arms and wedges, boot 2 must find the latch and REFUSE. Boot 2 must be byte-identical
        # to boot 1, which is why the lane is one flag and not two.
        [ -n "$MODESET_LATCH_SELFTEST" ] && echo '#define MODESET_LATCH_SELFTEST'
        # MODESET_LATCH_DISARM=1 — H2 disarm lane: skip the wedge, then exercise modeset_latch_is_path
        # (positive AND negative) and modeset_disarm. Implies MODESET_LATCH_SELFTEST.
        [ -n "$MODESET_LATCH_DISARM" ] && echo '#define MODESET_LATCH_DISARM'
        # MODESET_TOOL_SELFTEST=1 — H3: run the staged /bin/modeset from ring 3 at boot (sh_exec) so its
        # #93 caps output + `run: exit NN` reach serial. The smoke stages /bin/modeset into the ext2 image.
        [ -n "$MODESET_TOOL_SELFTEST" ] && echo '#define MODESET_TOOL_SELFTEST'
        [ -n "$ATOM_MATH_SELFTEST" ] && echo '#define ATOM_MATH_SELFTEST'
        # ATOM_INSTR_SELFTEST=1 — H4 (modeset arc): prove every abnormal interpreter exit is DISTINCT and
        # NON-ZERO, by executing four synthetic in-RAM command tables (clean EOT / reserved opcode /
        # out-of-range opcode / impossible header). No real VBIOS, no MMIO reachable, no PHY — safe
        # anywhere, QEMU is the venue. Requires HDMI_ATOM (the interpreter lives inside that gate).
        # ⚠ Both selftests call helpers that exist only inside `#ifdef HDMI_ATOM` (atom.cyr:30-1173):
        # atom_div64_32 / atom_mul32_split (17 + 10 sites) and atom_init_mem / atom_execute_table. Their
        # comments say so and the two smokes pass HDMI_ATOM=1 — but until 1.57.5 only ATOM_RUN_PIXCLK's
        # dependency was CHECKED (above), so `ATOM_MATH_SELFTEST=1 sh scripts/build.sh` alone died two minutes
        # in with "N reachable undefined functions". Checked here by name, like its sibling.
        if [ -n "$ATOM_MATH_SELFTEST" ] && [ -z "$HDMI_ATOM" ]; then
            echo "ERROR: ATOM_MATH_SELFTEST=1 requires HDMI_ATOM=1 (atom_div64_32/atom_mul32_split live inside that gate)." >&2
            echo "       Use: HDMI_ATOM=1 ATOM_MATH_SELFTEST=1 sh scripts/build.sh" >&2
            exit 1
        fi
        if [ -n "$ATOM_INSTR_SELFTEST" ] && [ -z "$HDMI_ATOM" ]; then
            echo "ERROR: ATOM_INSTR_SELFTEST=1 requires HDMI_ATOM=1 (the interpreter lives inside that gate)." >&2
            echo "       Use: HDMI_ATOM=1 ATOM_INSTR_SELFTEST=1 sh scripts/build.sh" >&2
            exit 1
        fi
        [ -n "$ATOM_INSTR_SELFTEST" ] && echo '#define ATOM_INSTR_SELFTEST'
        :   # the group's status must not be the last `[ -n ... ] &&` test's (set -e)
    } > "$PREPPED_DEFS"
    # ⭐ 1.57.7 (IMG) — the #defines above are collected on their own so the flag-build image guard
    # below knows whether this build set ANY flag (everything past the two fixed lines is one).
    BUILD_FLAGS=$(grep -v -x -e '#define ARCH_X86_64' -e '#define ELF64_KERNEL' "$PREPPED_DEFS" | sed 's/^#define //' | tr '\n' ' ' | sed 's/ *$//')
    {
        cat "$PREPPED_DEFS"
        # Freestanding kashi font-data core (1.37.5 fold-in). Inlined here
        # rather than via cyrius dep resolution because `cyrius build` looks
        # for cyrius.cyml at cwd and we cd into kernel/ for relative include
        # resolution. The [deps.kashi] block in cyrius.cyml documents the
        # contract; this cat is the mechanism. Zero-stdlib by construction.
        # KASHI_DIR resolved above (sibling checkout locally, auto-clone in CI).
        cat "$KASHI_DIR/src/font_data.cyr"
        # Freestanding rekha default-face data (1.57.2) — the 101 x 4 KB literal chunks that
        # core/kfont.cyr assembles + verifies into /fonts/default.ttf at boot. Same mechanism as
        # kashi's line above and for the same reason; the `[deps.rekha]` block in cyrius.cyml
        # documents it. REKHA_DIR resolved above. ⛔ It MUST precede agnos.cyr — kfont.cyr calls
        # rekha_face_default_* by name and nothing else defines them.
        cat "$REKHA_DIR/fonts/face_data.cyr"
        cat "$ROOT/kernel/agnos.cyr"
    } > "$PREPPED"
    rm -f "$PREPPED_DEFS"
    # 1.57.13: the compiler's stderr is captured (and replayed to stderr, unchanged) so the placeholder gate below can
    # read its `warning: undefined function` lines — the only place an x86 hole is NAMED. Same status as before: a
    # failed compile exits this script with the compiler's code, the prepped source left for inspection.
    CC_STDERR="$ROOT/build/agnos.compile-stderr.log"
    rm -f "$CC_STDERR" "$ROOT/build/agnos.placeholder-refused" "$ROOT/build/agnos.lateinit-refused"
    (cd "$ROOT/kernel" && "$CYRB" build --no-deps "$PREPPED" "$ROOT/build/agnos") 2> "$CC_STDERR" && CCRC=0 || CCRC=$?
    cat "$CC_STDERR" >&2
    [ "$CCRC" = "0" ] || exit "$CCRC"
    # ⛔ 1.57.14 — A LATE-REPLAYED INITIALIZER IS A ZERO READ, AND FROM CYRIUS 6.6.16 THE COMPILER NAMES IT. An x86
    # `kernel;` build runs a declaration-zone initializer that is not a constant (a string literal, a call, an
    # expression over a variable) AFTER the top-level program — and this kernel's program never returns, so the global
    # reads 0 forever (`var X = "…";` is a NULL pointer). Constants and enum-named initializers are baked into the image
    # since 6.6.16 and do not warn. At the 6.6.20 move two such gvars were dropped (`_AGNOS_VERSION`, `kernel_hostname` —
    # nothing read either: roadmap § "Recorded by cyrius 6.6.16"), and the warning became this refusal, so a new one is
    # stopped at the build that adds it instead of shipping a global that silently reads 0. The fix is a constant, an
    # accessor fn (version.cyr's agnos_version_str), or an assignment in the program. Same disposition as the arity
    # warning check.sh promotes: the compiler's warning is the evidence, the build is where it must stop.
    if grep -q 'in a kernel build the initializer of' "$CC_STDERR"; then
        mv -f "$ROOT/build/agnos" "$ROOT/build/agnos.lateinit-refused"
        echo "ERROR: the compile named a global whose initializer an x86 kernel build never runs (the warning(s) above)" >&2
        echo "  — the image is moved to build/agnos.lateinit-refused. Use a constant, an accessor fn, or assign it in the program." >&2
        exit 1
    fi
    rm -f "$PREPPED"
    SZ=$(wc -c < "$ROOT/build/agnos")
    echo "  -> build/agnos ($SZ bytes)"

    # Validate. EI_CLASS at byte 4: 1=ELF32 (legacy multiboot1 path),
    # 2=ELF64 (multiboot2 + EFI64). Multiboot header position differs:
    # ELF32 file offset 84 (after 52+32 = ELF32+PH32), ELF64 file offset
    # 120 (after 64+56 = ELF64+PH64). Entry is e_entry low 32 bits in
    # both classes — ELF32 e_entry is u32 at offset 24; ELF64 e_entry
    # is u64 at offset 24, low half also at offset 24.
    python3 -c "
import struct
with open('$ROOT/build/agnos','rb') as f: d=f.read()
eic = d[4]
if eic == 1:
    mb_off, exp_mb, exp_entry, label = 84, 0x1badb002, 0x100060, 'multiboot1 (ELF32)'
elif eic == 2:
    mb_off, exp_mb, exp_entry, label = 120, 0xe85250d6, 0x1000a8, 'multiboot2 (ELF64)'
else:
    print('WARN: unknown EI_CLASS'); exit(1)
mb = struct.unpack_from('<I',d,mb_off)[0]
entry = struct.unpack_from('<I',d,24)[0]
if mb != exp_mb: print('WARN: bad multiboot magic (got 0x{:x} at file offset {}, expected 0x{:x})'.format(mb, mb_off, exp_mb)); exit(1)
if entry != exp_entry: print('WARN: bad entry point (got 0x{:x}, expected 0x{:x})'.format(entry, exp_entry)); exit(1)
print('  ' + label + ': OK')
print('  entry: 0x{:x}'.format(entry))
" 2>/dev/null && VRC=0 || VRC=$?
    # ⚠ `&& VRC=0 || VRC=$?` rather than a bare `VRC=$?` on the next line: this script runs under
    # `set -e`, so an unguarded failing command aborts BEFORE the assignment and both branches
    # below become unreachable — the build would die silently and the python3-absent soft skip
    # would become fatal. Putting the command in a condition context is what keeps `set -e` off it
    # while still capturing the real status. (Caught in the 1.56.51 audit against this very block.)
    # ⛔ MEASURED 2026-08-28 (1.56.51): THIS VALIDATION COULD NOT FAIL THE BUILD, AND MISREPORTED
    # WHY. The old form was `python3 -c "…" 2>/dev/null || echo "  (python3 not available, skipping
    # validation)"`. A `||` consumes the non-zero status, so `set -e` never saw it — and every one
    # of the interpreter's OWN failure exits (bad multiboot magic, wrong entry point, unknown
    # EI_CLASS) printed "python3 not available" as its explanation. The two conditions that must be
    # told apart — "we could not check" and "we checked and it is WRONG" — were collapsed into the
    # one message that is wrong in the second case, and neither stopped the build.
    # They are now distinct: the interpreter's absence is probed separately and remains a soft skip;
    # a real validation failure is fatal, because shipping a kernel whose boot header does not match
    # what the bootloader will parse is not a warning-grade event.
    if ! command -v python3 >/dev/null 2>&1; then
        echo "  (python3 not available, skipping multiboot/ELF validation)"
    elif [ "$VRC" != "0" ]; then
        echo "ERROR: build/agnos failed multiboot/ELF validation (see WARN above)" >&2
        exit 1
    fi

    # ⭐⭐ 1.57.7 (IMG) — IMAGE-LAYOUT GUARD. check.sh gate 34 measures only the PLAIN image, and the 1.57.7
    # P0 table found three FLAG builds the smokes boot already past the old bound (RING3_SELFTEST=1 0x375850 —
    # sweep's ring3-smoke row; EDGE_ABI_SELFTEST=1 0x371260 — sweep's edge-abi-smoke row; EXEC+EXT2_WRITE+RING3
    # 0x37B288 — exec-smoke's ring-3 variant): every sweep booted a kernel whose BSP boot stack could grow down
    # into its .rodata, and nothing said so. So EVERY x86_64 build now runs scripts/check/image-layout-check.sh
    # on the image it just wrote (⭐ 1.57.12: the bound is LOAD end <= 0x400000, the top of region 1 — the BSP
    # stacks left region 1, the boot stack for the image's own .bss — and the gate also decodes the shim's
    # stack load from the image; the "PASS: LOAD end ... — headroom" line grepped below is unchanged):
    #   · a build that set ANY flag FAILS when the image is over the bound (non-zero, the gate's output on
    #     stderr, the image moved to build/agnos.layout-refused) — a smoke then dies at build time, loudly,
    #     instead of booting a stack-overlapped image. ⭐ (IMG-fix, review B4) it also fails CLOSED when
    #     python3 is missing: an unmeasured flag image is refused exactly like an over-bound one — the multiboot
    #     validation's soft skip above is about a header this script can live without checking; this guard
    #     exists to stop a boot, and a guard that waves the image through when it cannot look is no guard.
    #   · (IMG-fix, review A5) a PLAIN build is measured too — a plain image built from REWRITTEN sources
    #     (bench.sh's bench_run_all kernel) or with a non-default KASHI_REF/REKHA_REF face is still "plain" to the
    #     flag test and used to go unmeasured. Over the bound it prints the gate's FAIL block on stderr as a loud
    #     WARNING and leaves build/agnos in place, so check.sh gate 34 still builds and SCORES it (the M1 mutation
    #     record lives there) and CI's explicit `image-layout-check.sh` step (ci.yml, release.yml) fails the push.
    #   · ⭐ 1.57.12 (the second ROOM review, 2026-10-12): ONLY the bound itself is warn-only for a plain build. Any
    #     OTHER failure — a source/image CONTRACT check, (2)-(10), or the gate dying without a FAIL line — refuses the
    #     plain image exactly like a flag build (moved to build/agnos.layout-refused, exit 1). WHY: the warn-only plain
    #     path was written when the gate measured only the LOAD end, whose violation is at least measured and loud in
    #     the gate; (10)'s class is silent at runtime — a leftover `&NAME + off` for a ROOM array compiles to the
    #     address of its 8-byte pointer cell and corrupts the .bss after it — and every plain-image smoke booted
    #     whatever build.sh left (the room's mutation M6, `&lo_ring`: "build warns, gate rc 1"). check.sh gate 34
    #     scores the REFUSED image when build.sh refused this run's, so its row still prints the gate's FAIL block.
    #   · the over-bound plain image that stays is recorded `layout=over-bound` in build/agnos.flags, and
    #     smoke_require_image refuses any record whose layout is not `pass` — so the plain smokes that check
    #     provenance (agnsh, console-line, ext2, gpt-geometry, hda, shutdown) refuse it as well.
    # ⭐ (IMG-fix, reviews A6/B6) every image that survives gets a provenance record, build/agnos.flags
    # ("flags=<the #defines beyond ARCH_X86_64/ELF64_KERNEL>", "md5=<the image>", and since the second ROOM review
    # "layout=pass|over-bound|unmeasured"): smoke_require_image (scripts/smoke/lib/qemu-dwell.sh) refuses to boot a
    # kernel a smoke was not written for — shutdown-smoke booted doom-smoke's leftover DOOM_SELFTEST image and scored
    # PASS in the IMG run — and, since that review, one whose layout verdict is not `pass`.
    # ⛔ 1.57.13 — THE UNRESOLVED-CALL PLACEHOLDER GATE (scripts/check/placeholder-check.sh). cycc warns
    # `undefined function 'NAME'` and does NOT refuse when the name's first reference sits in a dead fn, emitting every
    # call to it as `ud2; ud2; nop` — a kernel that says OK and traps where the call was. 0 in every x86_64 image
    # measured 2026-10-13; the aarch64 build carried 103 (the arm above). Every x86_64 build — plain or flag — that
    # carries one, or whose compile log names an undefined function, is REFUSED: moved to build/agnos.placeholder-refused,
    # exit 1 (a placeholder is a trap, not a bound: no warn-only arm). When python3 is missing the layout block below
    # already refuses a flag build and records a plain one `layout=unmeasured`, which smoke_require_image refuses.
    if command -v python3 >/dev/null 2>&1; then
        sh "$ROOT/scripts/check/placeholder-check.sh" "$ROOT/build/agnos" "$CC_STDERR" > "$ROOT/build/placeholder-x86.log" 2>&1 && PRC=0 || PRC=$?
        if [ "$PRC" != "0" ]; then
            cat "$ROOT/build/placeholder-x86.log" >&2
            mv -f "$ROOT/build/agnos" "$ROOT/build/agnos.placeholder-refused"
            rm -f "$ROOT/build/agnos.flags"
            echo "ERROR: build [${BUILD_FLAGS:-plain}] fails the unresolved-call placeholder gate (above, rc $PRC) — moved to build/agnos.placeholder-refused; it must not be booted" >&2
            exit 1
        fi
        echo "  placeholders (${BUILD_FLAGS:-plain}): $(head -n 1 "$ROOT/build/placeholder-x86.log")"
    fi
    rm -f "$ROOT/build/agnos.layout-refused" "$ROOT/build/image-layout-flag.log" "$ROOT/build/agnos.flags"
    LAYOUT=pass
    if ! command -v python3 >/dev/null 2>&1; then
        if [ -n "$BUILD_FLAGS" ]; then
            mv -f "$ROOT/build/agnos" "$ROOT/build/agnos.layout-refused"
            echo "ERROR: python3 not available — the image-layout guard cannot measure this flag build [$BUILD_FLAGS]; refused (moved to build/agnos.layout-refused), it must not be booted unmeasured" >&2
            exit 1
        fi
        echo "WARNING: python3 not available — the plain image was NOT measured against the region-1 bound (check.sh gate 34 / CI will); recorded layout=unmeasured, which smoke_require_image refuses" >&2
        LAYOUT=unmeasured
    else
        sh "$ROOT/scripts/check/image-layout-check.sh" "$ROOT/build/agnos" > "$ROOT/build/image-layout-flag.log" 2>&1 && IRC=0 || IRC=$?
        if [ "$IRC" != "0" ]; then
            cat "$ROOT/build/image-layout-flag.log" >&2
            # The bound's own FAIL line vs every other one. A non-zero exit with no FAIL line at all (a traceback, an
            # assert) counts as a contract failure: an unmeasured image is not an over-bound one.
            ILC_BOUND=$(grep -c '^FAIL: LOAD end 0x[0-9a-f]* exceeds ' "$ROOT/build/image-layout-flag.log" || true)
            ILC_OTHER=$(grep '^FAIL' "$ROOT/build/image-layout-flag.log" | grep -v '^FAIL: LOAD end 0x[0-9a-f]* exceeds ' || true)
            if [ -n "$BUILD_FLAGS" ] || [ -n "$ILC_OTHER" ] || [ "${ILC_BOUND:-0}" = "0" ]; then
                # Moved aside, not left in place: a caller that ignores this status must find NO kernel
                # rather than boot this one (the image is kept for inspection).
                mv -f "$ROOT/build/agnos" "$ROOT/build/agnos.layout-refused"
                if [ -n "$BUILD_FLAGS" ]; then
                    echo "ERROR: flag build [$BUILD_FLAGS] fails the image-layout gate (above) — moved to build/agnos.layout-refused; it must not be booted" >&2
                else
                    echo "ERROR: this PLAIN image fails a source/image CONTRACT of the image-layout gate (above: a FAIL other than the LOAD-end bound, or the gate died without a FAIL line) — moved to build/agnos.layout-refused; it must not be booted (check.sh gate 34 scores the refused image)" >&2
                fi
                exit 1
            fi
            echo "WARNING: this PLAIN image is over the region-1 bound (above) and passes every other check — left in build/agnos for check.sh gate 34 to score, recorded layout=over-bound (smoke_require_image refuses it); do NOT boot or ship it" >&2
            LAYOUT=over-bound
        else
            echo "  image-layout (${BUILD_FLAGS:-plain}): $(grep -o 'PASS: LOAD end 0x[0-9a-f]* <= 0x[0-9a-f]* — headroom[^;]*' "$ROOT/build/image-layout-flag.log")"
        fi
    fi
    printf 'flags=%s\nmd5=%s\nlayout=%s\n' "$BUILD_FLAGS" "$(md5sum "$ROOT/build/agnos" | cut -d' ' -f1)" "$LAYOUT" > "$ROOT/build/agnos.flags"

    # ELF64 kernel boot — gnoboot maps the kernel, sets RDI=&boot_info,
    # and jmp rax's into the 64-bit entry (kernel/arch/x86_64/mbi.cyr
    # captures RDI as the first instruction). Iron-validated on
    # archaemenid NUC AMD Zen 2026-05-15 (boot-to-shell MVP cleared the
    # kernel-init layer). QEMU: use OVMF + gnoboot (see
    # gnoboot/tests/ovmf_smoke.sh). Legacy `qemu -kernel` is gone —
    # ELF64 has no PVH note; QEMU rejects it on the Linux-protocol path.
    echo "Boot: gnoboot + OVMF (QEMU) or install-usb.sh (iron)"
fi
