#!/bin/sh
# Test the AGNOS kernel build
# Supports: x86_64 (default), aarch64 (--aarch64), both (--all)
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CYRIUS_HOME="${CYRIUS_HOME:-$HOME/.cyrius}"
CYRB="$CYRIUS_HOME/bin/cyrius"

# kashi sibling/fetch handling — same contract as scripts/build.sh (see comment there).
# ⛔ MEASURED 2026-08-28 (1.56.51): THE THREE SCRIPTS HAD DIVERGED AGAIN, AND THIS COMMENT NAMED A
# FOURTH VALUE. build.sh defaulted 1.0.6, test.sh and bench.sh 1.0.4, and the line above said
# "Pinned at 1.0.0". This is invisible on a dev box — cyrius.cyml declares `[deps.kashi] path`, and
# the path WINS, so every local build silently uses the sibling working tree (1.0.6 here) whatever
# any script's default says. It only bites a CLEAN CHECKOUT, where the kashi you get depends on
# WHICH SCRIPT RAN FIRST, and the kernel that ships is then built against different glyph data than
# the kernel that was tested. All three now default 1.0.6, matching ../kashi/VERSION.
# ⚠ Keep them in step and re-verify against kashi's own VERSION at every cut. This has now
# re-diverged twice; it is a recurring failure, not an incident.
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
    # ⛔ Refuse to delete a git checkout (2026-09-13) — see the rekha block in scripts/build.sh.
    if [ -d "$KASHI_DIR/.git" ]; then
        echo "ERROR: $KASHI_DIR is a git checkout without src/font_data.cyr — refusing to delete it." >&2
        echo "  Regenerate/commit the file there or check out a ref that carries it (KASHI_REF=$KASHI_REF); the clone fallback only replaces an ABSENT sibling." >&2
        exit 1
    fi
    echo "  kashi not at $KASHI_DIR — cloning $KASHI_REF for test..." >&2
    rm -rf "$KASHI_DIR"
    git clone --quiet --depth 1 --branch "$KASHI_REF" \
        https://github.com/MacCracken/kashi.git "$KASHI_DIR" >&2 || {
        echo "ERROR: kashi clone failed (ref=$KASHI_REF)" >&2
        exit 1
    }
fi
dep_pin_sync kashi "$KASHI_DIR" "$KASHI_REF"
# rekha sibling/fetch handling (1.57.2) — same contract as kashi above and as scripts/build.sh
# (see the comment there). REKHA_REF MUST match build.sh's and bench.sh's default: the kashi
# triple's drift history above is the warning, and a face verified by the smoke but built from a
# different tag in CI is the exact silent failure it describes.
REKHA_DIR="${REKHA_DIR:-$ROOT/../rekha}"
REKHA_REF="${REKHA_REF:-1.1.2}"
if [ ! -f "$REKHA_DIR/fonts/face_data.cyr" ]; then
    # ⛔ Refuse to delete a git checkout — the untracked-sentinel hazard is written up at the same
    # block in scripts/build.sh; this guard MUST stay in step with build.sh's and bench.sh's.
    if [ -d "$REKHA_DIR/.git" ]; then
        echo "ERROR: $REKHA_DIR is a git checkout without fonts/face_data.cyr — refusing to delete it." >&2
        echo "  Regenerate/commit the file there or check out a ref that carries it (REKHA_REF=$REKHA_REF); the clone fallback only replaces an ABSENT sibling." >&2
        exit 1
    fi
    echo "  rekha not at $REKHA_DIR — cloning $REKHA_REF for test..." >&2
    rm -rf "$REKHA_DIR"
    git clone --quiet --depth 1 --branch "$REKHA_REF" \
        https://github.com/MacCracken/rekha.git "$REKHA_DIR" >&2 || {
        echo "ERROR: rekha clone failed (ref=$REKHA_REF)" >&2
        exit 1
    }
fi
dep_pin_sync rekha "$REKHA_DIR" "$REKHA_REF"
# The aarch64 cross-compiler's existence gates test_aarch64; the cyrius wrapper invokes it
# internally — we never call it directly.
# ⛔⛔ MEASURED 2026-08-28 (1.56.51): THIS PROBED A BINARY THAT HAS NOT EXISTED SINCE cyrius v6.1.0.
# The backend was renamed cc5_aarch64 -> cycc_aarch64 at v6.0.0 and the back-compat symlink dropped
# at v6.1.0; this tree is on 6.5.41. build.sh HIT THIS EXACT BUG AND WAS FIXED FOR IT (see its
# ⚠ comment at the CC_ARM assignment) — the fix was simply never carried across to here. So
# test_aarch64 took its `[ ! -x "$CC_ARM" ]` early-return on EVERY invocation for the whole 6.1+
# era: `sh scripts/test.sh --aarch64` printed one SKIP line, ran zero checks and exited 0, and
# `--all` reported "4 passed, 0 failed" with the entire aarch64 half inert. CLAUDE.md's closeout
# step calls for `scripts/test.sh --all` 7/7; 7 was not reachable.
CC_ARM="$CYRIUS_HOME/bin/cycc_aarch64"
[ -x "$CC_ARM" ] || CC_ARM="$CYRIUS_HOME/bin/cc5_aarch64"
# Kernel-stdlib is at kernel/klib/ (renamed from kernel/lib/ to dodge the
# cyrius wrapper's ./lib/ shadow contract). No CYRIUS_NO_WARN_SHADOW_LIB
# needed — the wrapper sees no ./lib/ at compile cwd.
pass=0
fail=0

check() {
    if [ "$3" = "$2" ]; then
        echo "  PASS: $1"
        pass=$((pass + 1))
    else
        echo "  FAIL: $1 (expected $2, got $3)"
        fail=$((fail + 1))
    fi
}

test_x86() {
    echo "=== AGNOS Kernel Tests [x86_64] ==="

    # Build kernel (requires cyrius for multi-file includes).
    # `-D ARCH_X86_64` does not propagate into nested #ifdef blocks, so
    # we still prepend `#define ARCH_X86_64` to a temp source.
    mkdir -p $ROOT/build
    rm -f $ROOT/build/agnos_test
    # ⛔⛔ MEASURED 2026-08-28 (1.56.51): THIS BUILT A DIFFERENT KERNEL THAN THE ONE THAT SHIPS,
    # AND THEN VALIDATED THE DIFFERENCE AS CORRECT. build.sh prepends `#define ELF64_KERNEL` and
    # exports `CYRIUS_ELF64_KERNEL=1` — the source-side and backend-side halves of the ELF64
    # multiboot2 emit, which its own comment says "must be set in lockstep". test.sh set NEITHER,
    # so it produced the legacy multiboot1/ELF32 kernel while build/agnos is multiboot2/ELF64.
    # Measured side by side on the same tree:
    #     test.sh's agnos_test : ELF32, entry 0x100060, 0x1BADB002 @84,  1,988,056 B
    #     build.sh's agnos     : ELF64, entry 0x1000a8, 0xE85250D6 @120, 1,988,256 B
    # The ELF assertion below was pinned to the FIRST column, so it passed — on a kernel nothing
    # boots. gnoboot parses the multiboot2 header; the multiboot1 path was retired with Path A on
    # 2026-05-13. The test suite has therefore never once validated the artifact that ships: break
    # build/agnos's boot header tomorrow and this still reports PASS.
    # Both gates are now set here exactly as build.sh sets them, so the two agree by construction.
    export CYRIUS_ELF64_KERNEL=1
    if [ -x "$CYRB" ]; then
        PREPPED="$ROOT/build/agnos_prepped.cyr"
        (echo '#define ARCH_X86_64' && echo '#define ELF64_KERNEL' \
            && cat "$KASHI_DIR/src/font_data.cyr" && cat "$REKHA_DIR/fonts/face_data.cyr" \
            && cat "$ROOT/kernel/agnos.cyr") > "$PREPPED"
        (cd "$ROOT/kernel" && "$CYRB" build --no-deps "$PREPPED" $ROOT/build/agnos_test) 2>&1
        rm -f "$PREPPED"
    else
        echo "ERROR: cyrius not found at $CYRB" >&2
    fi
    # Check build produced a valid file
    if [ -f $ROOT/build/agnos_test ] && [ -s $ROOT/build/agnos_test ]; then
        check "x86 kernel builds" "0" "0"
    else
        check "x86 kernel builds" "0" "1"
        # Skip remaining tests if build failed
        return
    fi

    # Validate the boot header. Shape is DERIVED from EI_CLASS rather than hardcoded to one
    # protocol — the same form build.sh validates build/agnos with, so the two cannot drift apart
    # again the way they did before 1.56.51. ELF64/multiboot2 is what ships; the ELF32/multiboot1
    # arm is kept only so the legacy emit is still checkable, not because anything boots it.
    # ⚠ The expected shape is asserted, not just the magic: an ELF64 kernel carrying a multiboot1
    # header (or the reverse) is exactly the failure this missed for months.
    python3 -c "
import struct
with open('$ROOT/build/agnos_test','rb') as f: d=f.read()
if len(d) <= 1000: print('  WARN: kernel is implausibly small'); exit(1)
eic = d[4]
if eic == 2:   mb_off, exp_mb, exp_entry, label = 120, 0xe85250d6, 0x1000a8, 'multiboot2 (ELF64)'
elif eic == 1: mb_off, exp_mb, exp_entry, label = 84,  0x1badb002, 0x100060, 'multiboot1 (ELF32)'
else:          print('  WARN: unknown EI_CLASS {}'.format(eic)); exit(1)
mb    = struct.unpack_from('<I',d,mb_off)[0]
entry = struct.unpack_from('<I',d,24)[0]
if mb != exp_mb:
    print('  WARN: {} expected magic 0x{:x} at offset {}, got 0x{:x}'.format(label, exp_mb, mb_off, mb)); exit(1)
if entry != exp_entry:
    print('  WARN: {} expected entry 0x{:x}, got 0x{:x}'.format(label, exp_entry, entry)); exit(1)
if eic != 2:
    print('  WARN: built ELF32/multiboot1 — build.sh ships ELF64/multiboot2; the gates have drifted'); exit(1)
exit(0)
"
    check "x86 boot header matches the shipped ELF64/multiboot2 shape" "0" "$?"

    # Size check — ceiling bumped to 700KB at 1.31.3, then 800KB at 1.33.4
    # (the WRITE arc + symlink resolution + uninit materialization carried the
    # binary 675→708 KB; it crossed 700KB with bites 2/3 of 1.33.4). The
    # 1.34.x FAT-family arc reached ~799 KB; 1.35.x DNS crossed 800 KB, so the
    # sanity ceiling moved 800K → 1.2M. The 1.44.x preemptive-scheduler + 1.45.x
    # net-stack/server arcs then closed on it (1.45.10 = 1,199,984 B, 16 B under),
    # and the 1.45.11 TCP slot-leak fix + persistent HTTP listen-smoke crossed it
    # (~1,200,544 B), so the ceiling moved 1.2M → 1.4M. The 1.54.x GPU arc (F0
    # ~1.40M; C0+ add the CP/MEC/RLC/PSP register tables) moved it 1.4M → 1.5M —
    # generous headroom for the compute bites while still catching a runaway-bloat
    # regression. (Note: ~41 KB is DCE-eliminable unreachable fns — CYRIUS_DCE=1 —
    # if a real squeeze is ever wanted; the ceiling, not DCE, is the growth knob.)
    # ⛔ 1.57.14: CYRIUS_DCE IS NOT A SIZE LEVER FOR THIS KERNEL ON ANY PIN. Through cyrius 6.6.19 its compaction moved
    # .bss/.rodata out from under every patched address (the image died before its banner — filed by agnos 1.57.12,
    # cyrius issues/archived/2026-10-10-agnos-kernel-dce-compaction-moves-data.md — RESOLVED in cyrius 6.7.11; at the 1.57.16 pin 6.7.18
    # it compacts (−165,280 B) but build.sh's placeholder gate refuses that image — roadmap § Dead-code audit); 6.6.20's REVBE-01 DECLINES
    # compaction on a `kernel;` image, so CYRIUS_DCE=1 now only NOP-fills the dead bodies and the image does not shrink
    # (the compile's own note says so). 210 unreachable fns / ~165 KB at 1.57.14.
    # The 1.55.x DISPLAY arc then closed on THAT one exactly as 1.45.10 did — the
    # display-audio bite landed at 1,560,016 B, 16 B over — so it moved 1.5M → 1.6M.
    # The 1.55.x shutdown arc then closed on 1.6M (1,600,712 B) — moved 1.6M → 1.7M.
    # The 1.56.x SHADER arc closed on 1.7M (1,700,472 B) — moved 1.7M → 1.8M.
    # The arc's growth is register tables (OTG timing, the HDMI/AFMT/ACR block) plus
    # their derivations, not bloat: those tables are the compressed form of what the
    # burns proved, and losing them costs another burn to re-learn.
    # ⭐⭐ 1.57.9 (SIZEGATE) — superseded: the raise history above ended at a 2 MiB grant (2026-07-26,
    # "a grant, not a measurement, and it expires"), and 1.57.2 weighed the embedded face out of it. This
    # copy then carried its own number and subtraction "in lockstep" with check.sh — and had drifted: its
    # unreadable-face path set FACE=0 and passed only because the raw size exceeded the grant. The number,
    # the face subtraction and the derivation now live ONLY in scripts/check/weighed-size-check.sh (read
    # its header): GRANT 0x290000 = 2,686,976 B (0x260000 at 1.57.11, 0x220000 before), placed above the weighed size at which the plain image
    # hits the image-layout wall (LOAD end 0x400000, 2,669,724 B since 1.57.12; 0x3D0000 / 2,473,116 B at 1.57.11; 0x390000 / 2,210,972 B before), so the layout gate binds
    # first; the helper fails closed on an unreadable face and on a wall that has risen to the grant.
    # Operator ruling: this row "is NOT A HARD LIMIT — it can be expanded" — but only by re-deriving it.
    # ⛔ 1.57.9 ENDFIX SG-1: for GROWTH it is REPORT-ONLY (GRANT > WALL, so a weight at the grant is past the
    # wall and build.sh's own image-layout run refuses the flag build first); it enforces the readable face,
    # the floor and the ORDERING re-derivation, and prints the headroom.
    SZOUT=$(REKHA_DIR="$REKHA_DIR" sh "$ROOT/scripts/check/weighed-size-check.sh" "$ROOT/build/agnos_test" 2>&1)
    SZRC=$?
    check "x86 size reasonable (weighed-size tripwire: ${SZOUT%%
*})" "0" "$SZRC"
    [ "$SZRC" = "0" ] || echo "$SZOUT" | sed -n '2,$s/^/    /p'

    # Build kernel_hello via cyrius (cc5 wants a managed entry, not raw stdin)
    # ⛔ 1.57.14 — FROM kernel/, LIKE EVERY OTHER KERNEL COMPILE HERE. It ran from the caller's cwd — the repo root,
    # whose cyrius.cyml declares `[deps.kashi] path = "../kashi"` / `[deps.rekha] path = "../rekha"`, and the wrapper
    # validates those modules even under --no-deps (6.6.6 and 6.6.20 alike): in a checkout with no ../kashi (KASHI_DIR
    # pointed elsewhere, as worktree builds do) the row read "x86 kernel_hello builds … FAIL" for a freestanding file
    # that names neither sibling. kernel/ has no manifest — the x86 build above compiles from there for the same reason.
    if [ -f "$ROOT/kernel/kernel_hello.cyr" ]; then
        (cd "$ROOT/kernel" && "$CYRB" build --no-deps kernel_hello.cyr "$ROOT/build/kernel_hello_test") >/dev/null 2>&1
        check "x86 kernel_hello builds" "0" "$?"
    fi

    rm -f $ROOT/build/agnos_test $ROOT/build/kernel_hello_test
}

test_aarch64() {
    echo "=== AGNOS Kernel Tests [aarch64] ==="

    # ⛔⛔ MEASURED 2026-08-28 (1.56.51): THIS FUNCTION COULD NOT PRODUCE A FAILURE, BY TWO
    # INDEPENDENT ROUTES, AND BOTH ARE FIXED HERE.
    #   ① The cross-compiler probe named a binary dropped at cyrius v6.1.0 (see the CC_ARM comment
    #     above), so it took this early return every time — a bare `return` that runs zero checks,
    #     contributing neither a pass nor a fail. `test.sh --aarch64` exited 0 having tested nothing.
    #   ② Even past that probe, the compile-failure branch below printed "SKIP: … (x86 inline asm
    #     not yet ported)" and recorded NOTHING. A broken cross-compile and a working one produced
    #     the same tally.
    # From 1.56.51 to 1.57.12 the compile honestly FAILED here (30, then 32-33 reachable undefined
    # functions; ~20, then 17 undefined variables at 46-47 sites), which turned `test.sh --all` RED
    # on purpose.
    # ⭐ 1.57.13 cleared that compile debt (arch/aarch64/stubs.cyr § "1.57.13"), so `--all` is green
    # again — and a red here now means the stub surface has fallen behind core/ once more: a shared
    # file reached a name that lives in agnos.cyr's x86_64 block. Stub it there (the shape that file
    # documents) or guard the x86-only caller. ⚠ COMPILES IS NOT BOOTS: nothing boots this image;
    # the port is a later line (roadmap.md). check.sh and both CI workflows invoke `sh scripts/test.sh` with no
    # argument (x86 only), so this half gates nothing on its own.
    if [ ! -x "$CC_ARM" ]; then
        echo "  aarch64 cross-compiler not found at $CC_ARM"
        echo "  (expected \$CYRIUS_HOME/bin/cycc_aarch64; the legacy cc5_aarch64 name was dropped at cyrius v6.1.0)"
        check "aarch64 cross-compiler present" "0" "1"
        return
    fi

    # Build kernel via cyrius wrapper (cross-compile mode). cd into
    # kernel/ so relative `include "arch/..."` paths resolve.
    # 1.57.13: the output lives under $ROOT/build like the x86 half's agnos_test — it was the fixed
    # /tmp/agnos_arm_test, one path shared by every checkout on the box, so two worktrees running
    # this at once read (and deleted) each other's image.
    mkdir -p $ROOT/build
    PREPPED_ARM="$ROOT/build/agnos_arm_prepped.cyr"
    ARM_OUT="$ROOT/build/agnos_arm_test"
    rm -f "$ARM_OUT"
    (echo '#define ARCH_AARCH64' && cat "$KASHI_DIR/src/font_data.cyr" && cat "$REKHA_DIR/fonts/face_data.cyr" \
        && cat "$ROOT/kernel/agnos.cyr") > "$PREPPED_ARM"
    (cd "$ROOT/kernel" && "$CYRB" build --aarch64 --no-deps "$PREPPED_ARM" "$ARM_OUT" >/dev/null 2>&1)
    rc=$?
    rm -f "$PREPPED_ARM"
    if [ "$rc" = "0" ]; then
        check "aarch64 kernel compiles" "0" "0"

        # Size check
        SZ=$(wc -c < "$ARM_OUT")
        if [ "$SZ" -gt 50000 ]; then
            check "aarch64 size reasonable (${SZ}B)" "0" "0"
        else
            check "aarch64 size reasonable (${SZ}B)" "0" "1"
        fi
        file "$ARM_OUT" | grep -q "ARM aarch64"
        check "aarch64 valid ELF" "0" "$?"

        # ⛔ 1.57.13 — "THE COMPILER SAID OK" IS NOT "EVERY CALL RESOLVED". cycc (6.6.6, both backends)
        # drops an undefined function from its "reachable undefined" refusal when the name's FIRST
        # reference sits in an unreachable function, even if a later call site is live — and the
        # aarch64 backend does not even warn. The live call is emitted as the unresolved placeholder,
        # an all-zero word (`udf #0`), and the build prints OK. Measured: with only the 32 functions +
        # 17 variables the compiler reported stubbed, this image compiled "OK" carrying 103 of them —
        # kprint's fb_print among them, i.e. a trap on the first kernel line. The scan is the shared
        # scripts/check/placeholder-check.sh (build.sh runs it after every build): FAIL-CLOSED — an
        # image with no section table or no executable section exits 2 and scores red here, never a
        # vacuous 0 (the 1.57.13 review: the inline first version read 0 on an e_shnum=0 copy of a holed
        # image) — and it excludes at most 3 trailing zero words of .text alignment pad (0 or 1 measured,
        # moving with the layout), not every trailing zero word.
        PHOUT=$(sh "$ROOT/scripts/check/placeholder-check.sh" "$ARM_OUT" 2>&1) && PHRC=0 || PHRC=$?
        [ "$PHRC" = "0" ] || echo "$PHOUT" | sed 's/^/    | /'
        PHHEAD=$(echo "$PHOUT" | head -n 1)
        check "aarch64 image has no unresolved calls (${PHHEAD#*: })" "0" "$PHRC"
    else
        echo "  aarch64 kernel compile FAILED — rerun for detail:  sh scripts/build.sh --aarch64"
        echo "  (it compiles since 1.57.13; a failure means a shared file now reaches a name that lives in the"
        echo "   x86_64 block — stub it in arch/aarch64/stubs.cyr or guard the x86-only caller)"
        check "aarch64 kernel compiles" "0" "1"
    fi

    rm -f "$ARM_OUT"
}

# Parse args
if [ "$1" = "--aarch64" ]; then
    test_aarch64
elif [ "$1" = "--all" ]; then
    test_x86
    echo ""
    test_aarch64
else
    test_x86
fi

echo ""
echo "=========================="
echo "$pass passed, $fail failed"
exit $fail
