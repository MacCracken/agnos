#!/bin/sh
# fae-smoke (1.59.0) — the kernel loads FAE programs beside ELF ones, and refuses damaged ones.
#
# Design: docs/development/proposals/2026-12-28-fae-executable-format.md. The head's rules one by one and the hash itself are
# the in-kernel suite's ([fae] F1-F2, ktest-smoke.sh); this row is the loader end to end, on a PLAIN kernel.
#
# THREE BOOTS, each banner-gated:
#   A  -smp 1 — tests/fae/faex.cyr as /bin/agnsh. Its children are the same program packed as FAE (plain, with DUST, with
#      the DUST cut off), ten files that must be refused with the right code, spawn#3 from memory, a generated program
#      whose code and data each take two 2 MB pages, and two programs that take turns under one name while it
#      is launched, in both formats: every launch runs one of them, whole.
#   B  -smp 4 — the same, with the APs scheduling: three processes load programs at once, so a hash that kept its state in
#      shared memory fails here and nowhere else.
#   C  -smp 1 — the real shell, packed as FAE, as /bin/agnsh: kybernet's own launch path, up to the shell's banner.
#
# Env: FAE_SMP ("1 4"), QEMU_TIMEOUT (default 300), AGNSH_BIN / AGNOSHI_ROOT (boot C's shell, never built here).
# Exit: 0 all PASS, 1 any FAIL, 2 VOID (a boot never handed off). Leaves a PLAIN build in build/agnos.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/smoke/lib/qemu-dwell.sh"
. "$ROOT/scripts/smoke/lib/ring3-seed.sh"
AGNOSHI="${AGNOSHI_ROOT:-${SIBLINGS_ROOT:-$ROOT/..}/agnoshi}"
AGNSH="${AGNSH_BIN:-$AGNOSHI/build/agnsh_agnos}"

echo "=== fae smoke (FAE programs from disk and memory, refusals, concurrent loads, the shell as FAE) ==="
ring3_seed_init || exit 1
for t in cyrius python3; do
    command -v "$t" >/dev/null 2>&1 || { echo "  ERROR: $t not found — this gate measured NOTHING"; exit 1; }
done
[ -f "$AGNSH" ] || { echo "  ERROR: no agnsh at $AGNSH ('cyrius build --agnos src/agnsh.cyr build/agnsh_agnos' in agnoshi)"; exit 1; }

WORK="$ROOT/build/fae-smoke"; LOGS="$ROOT/build/fae-smoke-logs"
rm -rf "$WORK" "$LOGS"; mkdir -p "$WORK/seed/bin" "$WORK/shell/bin" "$LOGS"

echo "Building the PLAIN kernel and tests/fae/faex (--agnos)..."
sh "$ROOT/scripts/build.sh" > "$LOGS/build.log" 2>&1 || { echo "  ERROR: kernel build failed (see $LOGS/build.log)"; exit 1; }
cp "$ROOT/build/agnos" "$WORK/agnos"
( cd "$ROOT/tests/fae" && cyrius build --agnos faex.cyr build/faex ) > "$LOGS/faex-build.log" 2>&1 \
    || { echo "  ERROR: faex build failed (see $LOGS/faex-build.log)"; exit 1; }

PYTHONDONTWRITEBYTECODE=1 python3 - "$ROOT/scripts/tool" "$ROOT/tests/fae/build/faex" "$WORK/seed/bin" "$AGNSH" "$WORK/shell/bin/agnsh" <<'PY' || { echo "  ERROR: the test programs could not be made"; exit 1; }
import random
import struct
import sys
sys.path.insert(0, sys.argv[1])
import fae

elf, out = open(sys.argv[2], 'rb').read(), sys.argv[3]


def put(name, b):
    open(out + '/' + name, 'wb').write(b)


def flip(b, at):
    b = bytearray(b)
    b[at] ^= 1
    return bytes(b)


def field(b, off, v):
    b = bytearray(b)
    struct.pack_into('<I', b, off, v)
    return bytes(b)


f = fae.pack(elf, 'faex', '0.1.0')
cs, ds = struct.unpack_from('<II', f, 28)
at = fae.up(4096 + cs, 4096)
dusty = fae.pack(elf, 'faex', '0.1.0', dust=b'DUST' + bytes(range(256)) * 40)
put('agnsh', elf)
put('faexe', elf)
put('faexf', f)
put('faexd', dusty)
put('faexs', dusty[:at + ds])                                   # the head still names its DUST
put('badcode', flip(f, 4096 + cs - 1))
put('baddata', flip(f, at + ds - 1))
put('badhash', flip(f, 64 + 31))
rnd = random.Random(1590)
other = fae.build(rnd.randbytes(cs), rnd.randbytes(ds), 0, fae.elf_image(elf)[2], 0, 'other', '1')
put('mixed', f[:4096] + other[4096:])                           # one program's head on another's code and data
put('cut', f[:-1])
put('headonly', f[:4096])
put('stub', f[:100])
put('arm', field(f, 12, 2))
put('newer', field(f, 4, 2))
put('flagged', field(f, 20, 1))

# exit(the byte at 0x600000): movzx edi, byte [0x600000]; xor eax, eax; syscall; ud2
tail = bytes.fromhex('31c00f050f0b')
put('tiny', fae.build(bytes.fromhex('0fb63c2500006000') + tail, bytes([42, 0, 0, 0, 0, 0, 0, 0]), 0, 0x600000, 0, 'tiny', '1'))

# Two pages of code and two of data. It starts on the second code page, and its exit code is the last data byte ORed with
# the last zeroed byte: movzx edi, byte [last data]; movzx eax, byte [last zero]; or edi, eax; xor eax, eax; syscall; ud2
DATA, ZERO, ADDR, START = 3 << 20, 5000, 0x800000, 0x200100
stub = b'\x0f\xb6\x3c\x25' + struct.pack('<I', ADDR + DATA - 1) + b'\x0f\xb6\x04\x25' + struct.pack('<I', ADDR + DATA + ZERO - 1) + b'\x09\xc7' + tail
code = bytearray(rnd.randbytes(2600 << 10))
code[START:START + len(stub)] = stub
data = rnd.randbytes(DATA - 1) + b'\0'
big = fae.build(bytes(code), data, ZERO, ADDR, START, 'big', '1')
put('bigf', big)
put('bigbad', flip(big, 4096 + 0x240000))


def as_elf(code, data, zero, daddr, entry):
    h = bytearray(4096)
    h[:20] = b'\x7fELF\x02\x01\x01'.ljust(16, b'\0') + struct.pack('<HH', 2, 0x3E)
    struct.pack_into('<IQQQIHHH', h, 20, 1, fae.BASE + entry, 64, 0, 0, 64, 56, 2)
    at = fae.up(4096 + len(code), 4096)
    struct.pack_into('<IIQQQQQQ', h, 64, 1, 5, 4096, fae.BASE, fae.BASE, len(code), len(code), 4096)
    struct.pack_into('<IIQQQQQQ', h, 120, 1, 6, at, daddr, daddr, len(data), len(data) + zero, 4096)
    return (bytes(h) + bytes(code)).ljust(at, b'\0') + data


e = as_elf(code, data, ZERO, ADDR, START)
assert fae.load(big) == fae.elf_image(e)
put('bige', e)

# The swapped pair, 3 MB each: the code starts at the front of the file and names one half of the exit code, and the last
# byte of the data is the other half. movzx edi, byte [last data]; or edi, HALF; xor eax, eax; syscall; ud2
for name, code_half, data_half in (('.a', 0x10, 1), ('.b', 0x20, 2)):
    n = 2 << 20
    c = bytearray(rnd.randbytes(1 << 20))
    s = b'\x0f\xb6\x3c\x25' + struct.pack('<I', 0x600000 + n - 1) + b'\x83\xcf' + bytes([code_half]) + tail
    c[:len(s)] = s
    d = rnd.randbytes(n - 1) + bytes([data_half])
    put('swapf' + name, fae.build(bytes(c), d, 0, 0x600000, 0, 'swap', '1'))
    put('swape' + name, as_elf(c, d, 0, 0x600000, 0))

shell = open(sys.argv[4], 'rb').read()
open(sys.argv[5], 'wb').write(fae.pack(shell, 'agnsh', '1'))
PY

pass=0; fail=0; void=0
ok()   { echo "  PASS: $1"; pass=$((pass + 1)); }
bad()  { echo "  FAIL: $1"; fail=$((fail + 1)); }
want() { if strings "$LOG" | tr -d '\r' | grep -qxF -- "$1"; then ok "$2"; else bad "$2 (no line that is exactly: $1)"; fi; }
wantre() { if strings "$LOG" | tr -d '\r' | grep -qxE -- "$1"; then ok "$2"; else bad "$2 (no line that matches: $1)"; fi; }
deny() { if strings "$LOG" | grep -qE -- "$1"; then bad "$2"; strings "$LOG" | grep -E -- "$1" | head -5 | sed 's/^/        /'; else ok "$2"; fi; }

ring3_seed_image "$WORK/R.img" "$WORK/agnos" "$WORK/seed" "AGNOS-FAE" || { echo "  ERROR: image"; exit 1; }
for smp in ${FAE_SMP:-1 4}; do
    LOG="$LOGS/ring3-smp$smp.log"
    R3_ACCEL="$(smoke_accel "$smp")"; export R3_ACCEL
    echo "Boot (ring 3, -smp $smp, $R3_ACCEL)..."
    cp "$WORK/R.img" "$WORK/R-$smp.img"
    ring3_seed_boot "$WORK/R-$smp.img" "$LOG" "FAEX-DONE" "${QEMU_TIMEOUT:-300}" "$WORK" -smp "$smp"
    if [ $? -eq 2 ]; then void=$((void + 1)); continue; fi
    strings "$LOG" | grep -E "FAEX-|^fault:" | sed 's/^/    /'
    for m in ELF-STILL-RUNS RUNS WITH-DUST-RUNS STRIPPED-DUST-RUNS ARGV-REACHES-IT EXECWAIT-RUNS \
             CODE-BYTE-REFUSED DATA-BYTE-REFUSED HASH-BYTE-REFUSED TWO-PROGRAMS-MIXED-REFUSED CUT-FILE-REFUSED \
             HEAD-ALONE-REFUSED 100-BYTES-REFUSED OTHER-MACHINE-REFUSED VERSION-2-REFUSED UNKNOWN-FLAG-REFUSED \
             EXECWAIT-REFUSES RUNS-AFTER-REFUSALS REFUSALS-LOSE-NO-MEMORY TINY-READ SPAWN3-RUNS \
             SPAWN3-REFUSES-A-CHANGED-BYTE THREE-LOADERS-AT-ONCE BIG-PROGRAM-RUNS BIG-SECOND-PAGE-BYTE-REFUSED \
             ELF-RENAMED-WHILE-LOADING FAE-RENAMED-WHILE-LOADING ELF-FREED-WHILE-LOADING FAE-FREED-WHILE-LOADING \
             REPLACED-FILES-GIVE-THEIR-BLOCKS-BACK DELETED-WHILE-LOADING; do
        want "FAEX-$m-OK" "[smp$smp] $m"
    done
    want "FAEX-LOG fae: faex 0.1.0 is the first FAE program of this boot; signatures are not checked yet" "[smp$smp] the log names the first FAE program"
    wantre "FAEX-LOG fae: refused faex from pid 0x[0-9A-Fa-f]+: its code does not match its hash" "[smp$smp] the log names a refused program, who launched it and its code"
    wantre "FAEX-LOG fae: refused faex from pid 0x[0-9A-Fa-f]+: its data does not match its hash" "[smp$smp] the log names a refused program, who launched it and its data"
    deny "FAEX-[A-Z0-9-]*-BAD" "[smp$smp] no check failed"
    deny "kybernet: emergency shell" "[smp$smp] /bin/agnsh (faex) exited 0"
    deny "$SMOKE_INVARIANT_DENY" "[smp$smp] no latched kernel invariant line"
    want "FAEX-DONE pass=31 fail=0" "[smp$smp] the program ran to its end, 31 checks"
done

LOG="$LOGS/shell.log"
R3_ACCEL="$(smoke_accel 1)"; export R3_ACCEL
echo "Boot (the real shell as FAE)..."
ring3_seed_image "$WORK/S.img" "$WORK/agnos" "$WORK/shell" "AGNOS-FAESH" || { echo "  ERROR: shell image"; exit 1; }
ring3_seed_boot "$WORK/S.img" "$LOG" "agnoshi " "${QEMU_TIMEOUT:-300}" "$WORK"
if [ $? -eq 2 ]; then void=$((void + 1)); else
    if [ "$(head -c 3 "$WORK/shell/bin/agnsh")" = "FAE" ]; then ok "[shell] the seeded /bin/agnsh is a FAE file"; else bad "[shell] the seeded /bin/agnsh is not FAE"; fi
    if strings "$LOG" | grep -q "agnoshi "; then ok "[shell] agnsh ran from a FAE file and printed its own banner"; else bad "[shell] no agnsh banner"; fi
    deny "kybernet: emergency shell" "[shell] no fallback to the emergency shell"
    deny "$SMOKE_INVARIANT_DENY" "[shell] no latched kernel invariant line"
fi

echo ""
echo "=== fae-smoke: $pass passed, $fail failed, $void void ==="
if [ "$fail" -ne 0 ]; then echo "fae-smoke: FAIL"; exit 1; fi
if [ "$void" -ne 0 ]; then echo "fae-smoke: VOID (a boot never handed off — infrastructure, not the kernel)"; exit 2; fi
echo "fae-smoke: PASS"
exit 0
