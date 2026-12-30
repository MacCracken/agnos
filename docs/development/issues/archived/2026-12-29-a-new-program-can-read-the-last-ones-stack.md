# 2026-12-29 — A new program could read the last one's stack

**Status:** ✅ **FIXED in 1.59.1** (2026-12-29). Both loaders clear the 2 MB stack page before the program gets it (`elf_load` and `elf_load_from_file`,
`kernel/core/elf.cyr`), for ELF and FAE. **Not run on hardware.**
**Gated by:** `ring3-harden-smoke`'s phase `STACK` (`tests/harden/hardx.cyr`), at `-smp 1` and `-smp 4`.
Was: 🔴 OPEN. Found by reading, while looking for pages the kernel takes for zero, then measured.
**Checked against:** agnos 1.59.0's loaders. The code was older.
**Severity:** medium. A program got the memory of one that ended before it: keys, passwords and file contents that were on its stack. After a warm restart it could be
the last boot's.

## What happened

Both loaders gave a new process a 2 MB stack page and wrote only the arguments and the environment into it. The rest held what its last owner left:
`pmm_alloc_2mb` and `pmm_free_2mb` do not clear.

Measured on 2026-12-29 in QEMU: a program that looks at the lower 1 MB of its stack, then fills it with a marker word and exits, run three times from the shell.

| Run | Marker words it found |
|---|--:|
| 1 | 0 |
| 2 | 131,072: all of it |
| 3 | 131,072 |

## The other ways a program gets memory

Read on 2026-12-29, and none of them has it: the segments of a program, `mmap`#27 and both kinds of shared memory (`#71`, `#86`) are cleared, and `fork`#96 copies the whole
page. Registers and FPU state start clean. `spawn_user_proc` does not clear, and only the kernel's own tests use it, with their own code.

## How it was tested

The phase starts five programs one after another, through `spawn_path`#43, `#43`, `spawn`#3, `#3` and `#43`. Each counts the marker words in its whole stack page and fills it with them.

| Kernel | Result |
|---|---|
| before the repair | the second program finds them |
| cleared in `elf_load` only | the second program finds them (`#43`) |
| cleared in `elf_load_from_file` only | the third finds them (`#3`) |
| 1.59.1 | none does |

## What it costs

About 0.45 ms for each launch. Measured with a 4 KB program, 200 launches a row, the best of four rows (KVM, 4 CPUs):

| | Before | After |
|---|--:|--:|
| `spawn_path`#43 | 1.58 ms | 2.03 ms |
| `spawn`#3 | 0.58 ms | 1.02 ms |
