---
name: FAE and DUST — AGNOS's own executable format
description: Accepted design for FAE (Formatted AGNOS Executable) and DUST (Debug and Unwind Symbol Table) — the byte layout, what the loader checks and what it no longer has to, the signing model, the stages, and the operator's decisions
type: design
---

# FAE and DUST — AGNOS's own executable format

*For Faezeh.*

> **Status**: 🟢 **ACCEPTED by the operator, 2026-12-28. Stage 1, the loader, is built in agnos 1.59.0** (`kernel/core/fae.cyr`), tested in
> QEMU and not yet on hardware. The operator set the frame on 2026-12-27: FAE is
> the Formatted AGNOS Executable and DUST its Debug and Unwind Symbol Table · **cyrius writes it, the agnos kernel loads it,
> sigil signs it** · the signature is in the header from version 1 · **ELF stays** for Linux builds and foreign programs.
> The byte layout, the stages and the answers under *Decisions* were accepted as drafted on 2026-12-28.
> **Cyrius's half** is filed in its own repo: `cyrius/docs/development/proposals/2026-12-28-agnos-fae-executable-format-and-dust.md`.

## Summary

Every program AGNOS runs is an ELF64 file. FAE replaces that for AGNOS's own programs with a file that says only what this
kernel needs: a size for each part, a hash of each part, and room for a signature. DUST carries the names, source lines and
frame facts that turn a faulting address into a function and a line.

Three things get better:

1. **The kernel can tell that a program is the one that was built.** Today it cannot: nothing is checked at launch.
2. **Several loader bugs become impossible to write**, because the file has no field that could express them.
3. **A crash names the function and line.** Today `klug` prints an address, and finding the function takes a rebuild.

## What was measured

On the 51 ELF programs staged in `build/rootfs/bin` (agnos 1.58.4, 2026-12-28):

| | |
|---|---|
| Shape | 49 have the same two segments, code then data, with the same entry point. The other two (`selfkill`, `sleeper`) are hand-built tests of under 300 bytes |
| Through FAE | those 49, repacked by `scripts/tool/fae.py`, load to **the same memory image, byte for byte**: with DUST, without it, and with it cut off |
| Refusals | 20 altered fields and 2 truncated files, each refused by the rule meant for it |
| Size | 3.7 KB more per program than ELF, most of it the 4 KB head |
| DUST, functions and names only | 7.5 % of the file for kriya (2,636 functions), 8.1 % for cyim (2,371), 13.2 % for aethersafha (9,988). **Line data is not measured**: cyrius does not record it yet |

That was a script on the host, before the loader existed. What the kernel does is tested by `scripts/smoke/fae-smoke.sh`.

## The format, version 1

### The file

Four parts in this order, each starting on a 4 KB boundary. All numbers are little-endian and unsigned.

| Part | Where | Loaded into memory |
|---|---|---|
| Head, 4,096 bytes | 0 | no |
| Code | 4,096 | read + execute, at `0x400000` |
| Data | the next 4 KB boundary after the code | read + write, at `data_addr`, followed by `zero_size` zero bytes |
| DUST (may be absent) | the next 4 KB boundary after the data | never |

**The file never states where a part is or what may be done with it.** Both follow from the sizes and from which part it is.
Padding between parts is zero. The code is padded even when no data follows it.

### The head

Bytes 0–511 are what gets signed. Bytes 512–4,095 hold the signatures.

| Offset | Size | Field | Rule |
|--:|--:|---|---|
| 0 | 4 | `magic` | `FAE` and a zero byte: `46 41 45 00` |
| 4 | 4 | `version` | 1 |
| 8 | 4 | `head_len` | 512, the signed length |
| 12 | 4 | `machine` | 1 x86_64 · 2 aarch64 · 3 riscv64; a kernel takes only its own |
| 16 | 4 | `kind` | 1, a program. Any other value is refused; 2 is set aside for the kernel, longer term |
| 20 | 4 | `flags` | 0 |
| 24 | 4 | `entry` | an offset into the code, below `code_size` |
| 28 | 4 | `code_size` | bytes. The code and the data together, with the head and the padding, are at most 16 MB |
| 32 | 4 | `data_size` | bytes in the file |
| 36 | 4 | `zero_size` | bytes of zeroed memory after the data; `data_size` + `zero_size` is at most 32 MB |
| 40 | 4 | `data_addr` | a multiple of 2 MB, at or after the end of the code; the data and zero bytes end by `0x10000000` |
| 44 | 4 | `dust_size` | bytes, or 0 when none was written |
| 48 | 16 | reserved | 0 |
| 64 | 32 | `code_hash` | SHA-256 of the `code_size` code bytes |
| 96 | 32 | `data_hash` | SHA-256 of the `data_size` data bytes |
| 128 | 32 | `dust_hash` | SHA-256 of the DUST bytes; 0 exactly when `dust_size` is 0 |
| 160 | 32 | `name` | the project's name, up to 31 bytes, then zeros to the end of the field |
| 192 | 16 | `release` | its version, up to 15 bytes, then zeros to the end of the field |
| 208 | 304 | reserved | 0 |

A reserved byte or a flag that is not 0 is refused, so version 1 can never be handed a rule it does not know.

**Signatures**, from offset 512: a count (4 bytes; 0 means unsigned), 4 zero bytes, then for each one its algorithm (4 bytes),
its length (4 bytes), a 32-byte key id (SHA-256 of the public key) and the signature itself, padded to 8 bytes.
Algorithm 1 is Ed25519 (64 bytes) and 2 is ML-DSA-65 (3,309 bytes). One of each takes 3,464 of the 3,584 bytes, so a
post-quantum signature fits beside the first one with no new version. The message signed is bytes 0–511 exactly.

### DUST

A block of its own, so it can sit at the end of a FAE file or beside it as a separate file.

| Part | Contents |
|---|---|
| Header, 64 bytes | `DUST` · version 1 · function count · file count · size of the line data · size of the names · zeros. All 4-byte fields |
| Functions, 24 bytes each, sorted by `start` | `start` and `size` (offsets into the code) · `name` · `lines` (offset into the line data, all ones for none) · `file` (2 bytes) · `frame` (1 byte) · `saved` (1 byte) · 4 zero bytes |
| Files, 4 bytes each | the offset of a path in the names. **Paths are relative to the project's root, never absolute** |
| Line data | for each function, pairs of (code bytes advanced, lines advanced), as unsigned and signed LEB128. An advance of 0 code bytes means the next number is a new file index, for a body that was inlined from another file |
| Names | zero-terminated UTF-8 |

- `frame`: 0 the standard frame, 1 the start of a stack (stop here), 2 no frame (stop here, and say so).
- `saved`: which callee-saved registers the function stored, bit *i* for the slot at `frame − 8·(i + 1)`.

**Unwinding needs no table per instruction.** cyrius gives every function a frame pointer, on x86_64, aarch64 and riscv64
alike, except `#naked` functions and top-level code. On all three the caller's frame pointer is at `[frame]` and the return
address at `[frame + 8]`, so one rule walks every stack and `frame` only marks where it must stop. The few instructions
before the frame is set up and after it is taken down are recognised by their fixed bytes.

**What a reader has to know** (cyrius's answers of 2026-12-28, for its 6.8.6; accepted, and none changes a byte above):

- **A function can have several entries**: closures and generic instances are compiled inside other functions. Its parts share one `name` offset, and
  a distance from the start counts from the first part. So two functions with the same name have two strings.
- Entries never overlap. **Code that no entry covers** is the earlier body of a function defined twice: only its first instruction, a jump, can be reached.
- Code outside every function is `<top level>`, with `frame` 1. A closure is `<closure>`.
- `saved` on x86_64: rbx, r12, r13, r14, r15, from bit 0.
- **The return address is at `[rsp]`, not in the frame,** at a function's first byte, at a `ret` (`C3`, after `C9`), and at the jump of a tail call (`E9` right after
  `48 89 EC 5D`; all four bytes, since a loop's jump can follow any one of them). One byte into a function it is at `[rsp + 8]`.
- Look up a return address minus 1: a call can be the last instruction of its function. A function that ended in a tail call is not among the callers.

## What the loader does

`elf_load` (`spawn`#3, from memory) and `elf_load_from_file` (`execwait`#37, `spawn_path`#43) look at the first 4 bytes and go
to the ELF or the FAE path. The address space, the stack, argv and the environment are shared and do not change.

1. Read the first 4,096 bytes. Check the head by the table above, before anything is allocated.
2. Apply the caps that exist today: the file size (counting code and data, not DUST) and the process's memory cap.
3. Map and fill the code and the data. **Hash the bytes in the new process's memory**, not the file.
4. Compare each hash as its part is filled. On a difference, free the address space and answer −8, `SPAWN_E_HASH`.
5. Make the process ready to run.

Hashing what was loaded matters because a file can change during a load. When this was written the loader looked the path up again for
every 64 KB, and a program replaced meanwhile ran as a mix of two: 9 of 16 ELF launches in `fae-smoke`'s control, where FAE refused all 37 of its
own. 1.59.0 holds the file it found first, for both formats ([issue](../issues/archived/2026-12-28-an-elf-program-replaced-while-it-loads-runs-as-a-mix-of-both.md)).
What is left for the hash is a file written in place.

**The kernel never reads DUST.** Debug information is untrusted input, and a parser for it does not belong in ring 0.

### Checks that go away

Each of these was a real repair in `elf.cyr`. FAE has no field for any of them:

| Repair | ELF field | In FAE |
|---|---|---|
| A negative file offset read kernel memory into the child (1.56.51) | `p_offset` | no offsets, and sizes are read as unsigned 32-bit |
| A negative table offset halted the machine (1.58.0) | `e_phoff` | no table |
| An entry point outside user memory halted the machine (1.58.0) | `e_entry` | an offset, checked against the code size |
| Two segments in one 2 MB page leaked memory on each launch (1.57.7) | `p_vaddr` | one address, checked against the end of the code |
| A segment both writable and executable (1.57.2) | `p_flags` | no permission bits |

They stay for the ELF path, which stays.

### What it costs

Launching has to hash the program. Measured from ring 3 on 2026-12-28 (1.59.0, KVM on archaemenid, 4 CPUs, the fastest of five launches of
the real aethersafha, 3.2 MB):

| | |
|---|--:|
| as ELF | 156 ms |
| as FAE | 207 ms |

**The hash is 51 ms of that, about 62 MB/s: a third on top of the launch.** At that rate the middle program (326 KB) pays 5 ms. On a busy host
the disk hides it: `fae-smoke`'s generated 5.8 MB program took 1.17 s as ELF and 1.27 s as FAE. Not measured on hardware.

The loader is not preemptible, so its CPU does nothing else meanwhile. It uses plain instructions. The CPU's SHA instructions are about
16 times faster in sigil's own benchmarks (64 KB in 0.044 ms against 0.732), but they use the vector registers, which the kernel would have to
save first. **That is next in the 1.59.x line, with the move to cyrius 6.8.x** (the operator, 2026-12-28; planned as 1.59.1, which became the warm-restart repair), and so before FAE is the default.

## Signing

The signature covers the 512-byte head, and the head holds the hash of every part, so it covers the whole program. The
kernel hashes each part as it places it, then checks one short message. tula signs its whole file instead, which a loader
would have to read to the end before it could trust any of it.

- **A hash alone is not protection.** Anyone who can change the code can change the hash. Until signatures are checked, FAE
  catches damage and mixed files, not an attacker.
- **`name` and `release` are signed**, so a genuine but old or different program put in another one's place can be noticed.
- **DUST can be stripped** without touching the signature: its hash stays in the head and the loader does not need the bytes.
  A separate DUST file is matched by the same hash.
- **The kernel has no Ed25519 or SHA-512 today**, and sigil's `ed25519` bundle needs an allocator, thread-local storage and a
  logger. Checking in the kernel waits on a verify-only bundle from sigil that needs none of them. Until then `ark` can
  check at install time, as it does for `.ark` packages.

## Stages

Each is usable on its own. **Stage 1 is agnos 1.59.0** (the operator, 2026-12-28). The next cut in the line makes the hash faster. The others have no
release yet; the kernel's parts of stages 3 and 5 belong to the 1.59.x line.

1. ✅ **The kernel loads FAE beside ELF**, with the hash check. Built in 1.59.0. Tested with repacked programs, so it does not wait for cyrius, and it is
   built with the 6.7.24 that agnos pins.
2. **cyrius writes FAE for agnos on request** (`[build] fae = true`, `CYRIUS_FAE=1` or `--fae`), with DUST's function table. Files from the
   writer staged for cyrius 6.8.6 boot: on 2026-12-28 1.59.0 ran `fae-smoke`'s program built by it, 31 of 31 checks at `-smp 1` and `-smp 4`, the
   shell up to its prompt, and ten commands of kriya, iam, agnsh, aethersafha and klug with the same output and exit code as their ELF builds. A crash
   address resolved through its DUST to the function that faulted. All of it under QEMU, not on hardware. This is placed in cyrius 6.8.6 (the operator, 2026-12-28), and agnos stays on 6.7.x until later in
   the 6.8 line (the operator, 2026-12-28), so real programs stay ELF until that move. ELF stays the default until a kernel with stage 1 has run on hardware.
3. **`klug` names the function and line.** The kernel's part is small: the `fault:` line in `fault_kill_current` gains the
   program's name, the first 8 bytes of `code_hash`, the two words at `[rsp]`, and up to 16 return addresses read through the page tables. The two words are
   for a fault before the frame is up or after it is down, where the frame pointer skips the direct caller.
4. **sigil signs, ark checks at install.**
5. **The kernel checks the signature at launch.** Waits on sigil's verify-only bundle.
6. **FAE is the default for agnos builds**, and AGNOS's own programs move over.
7. **Longer term, the kernel joins them.** The next section.

## The kernel, longer term

The aim is one format for everything AGNOS builds for itself, and a boot loader that can check the kernel it starts. It comes
after the programs have moved, because a mistake in a program's file costs a program and one in the kernel's costs the boot.

What stands between today's kernel and a FAE file:

| Today | Needed |
|---|---|
| **One segment, writable and executable**, with code and data together (`readelf -lW build/agnos`) | Code and data apart, each on its own pages. FAE cannot express today's image. The split is worth having by itself: it closes the roadmap's *Write-protect the kernel's `.rodata`* row and makes the kernel's own code read-only |
| Loaded at `0x100000`, or at a random 2 MB boundary for a `CYRIUS_PIE=1` build | `kind` 2, whose address the loader chooses. Its data must keep its distance from its code, so the head has to give that distance and not an address |
| gnoboot reads ELF only (`elf_check`, `elf_place`) | gnoboot reads both, and has shipped before the first FAE kernel exists |
| The kernel repeats gnoboot's check before it installs a new kernel (`esp_elf_ok`, for `boot_kernel`#116) | the same check for FAE |
| gnoboot does not check a signature; its roadmap lists that as the missing half of Secure Boot | gnoboot checks the signed head, with the same verify-only bundle from sigil as stage 5 |

**The fallback kernel stays ELF until a FAE kernel has run on hardware**, so the trial boot always has something to go back to.
With DUST, a kernel panic can name its function as well; for a kernel at a random address the reader subtracts
the base that the kernel already prints. `kind` 2 changes the rules for addresses, so it is a new version of the format, not
a use of version 1.

## What else reads agnos programs

| Repo | Today | Needs |
|---|---|---|
| mirshi | hands the program to Linux to run | rebuild an ELF in memory from the FAE file. It already runs `spawn`#3 images from memory |
| phylax | recognises files by the ELF magic | know FAE |
| klug | prints the kernel log | stage 3: look addresses up in DUST |
| ark, takumi | sign and check packages | stage 4 |
| sigil | signs files, tula models and UEFI images | stage 4, and the verify-only bundle for stage 5 |
| gdb, `readelf`, objdump | read ELF | nothing: an ELF build of the same program stays one flag away |

## Decisions

The operator's, all on 2026-12-28.

1. **An unsigned program runs, and the log says so.** A wrong hash or a wrong signature is
   always refused. Refusing unsigned programs is a later setting, once everything shipped is signed.
2. **The kernel image stays ELF in version 1 and becomes a FAE file longer term** (the operator, the same day). See
   *The kernel, longer term*.
3. **Trusted keys are built into the kernel.** The details are settled at stage 5.
4. **Stage 1 is agnos 1.59.0.** The lines that were planned after 1.58.x each move back by one.

## Left out of version 1

Shared libraries and relocation (the agnos loader takes static programs only, today too) · a read-only data part (cyrius puts constants in the writable
data today, and each part costs 2 MB of memory) · the syscall level or capabilities a program needs · variable names and
types in DUST. The reserved bytes leave room, and each would be a new version.

## Names

Checked 2026-12-28. **Both are free as formats.** The full magic database of `file` has no entry for either, there is no public
repo of either name under the project's account, and a web search found no executable or debug format with either name. Two uses of the
words exist and do not collide:

- `.fae` is listed as an old Microsoft Office converter's file extension. AGNOS programs have no extension.
- `dust` is a disk-usage tool, listed among agnosticos's third-party tools. So DUST should stay a format's name and not become
  a command's.

## Prior art

| Source | Taken | Not taken |
|---|---|---|
| Plan 9, [`a.out(6)`](https://9p.io/magic/man2html/6/a.out) | the header holds sizes only; symbols and a table from address to line follow the data | the magic that names the machine; big-endian numbers |
| Apple, [`CodeDirectory`](https://github.com/apple-oss-distributions/xnu/blob/main/osfmk/kern/cs_blobs.h) in xnu | sign a list of hashes, with the program's identity in it | a hash for each page, which suits loading on demand |
| Linux, [fs-verity](https://docs.kernel.org/filesystems/fsverity.html) | sign a digest, never the file | the tree of hashes. It becomes worth having if agnos ever loads pages on demand |
| Windows, [PE](https://learn.microsoft.com/en-us/windows/win32/debug/pe-format) | signatures are not loaded | the certificate table was added to a finished format, and some data may be left out of the hash. FAE leaves out only the signatures and the padding |
| NetBSD, [veriexec](https://man.netbsd.org/veriexec.4) | the kernel checks at launch | hashes kept by path in a separate list |
| GNU [SFrame](https://sourceware.org/binutils/docs/sframe-spec.html), Linux [ORC](https://docs.kernel.org/arch/x86/orc-unwinder.html) | sorted, fixed-size function records | a row for each change of the stack. cyrius keeps a frame pointer, so there is nothing to record |
| Go, [`symtab.go`](https://github.com/golang/go/blob/master/src/internal/abi/symtab.go) | a mark for the function where a stack starts | the rest of its table, which serves its garbage collector |

## The reference script

`scripts/tool/fae.py`. `pack` repacks a two-segment agnos ELF, and `check` applies the rules and names the one that refuses a file. It was
written before the kernel's loader and shares no code with it, so each checks the other. It has no part in a build. It does not check
signatures, padding or the inside of DUST.
