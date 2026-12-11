# 2026-12-10 — The ext2 writer stops at 4 MiB a file, and cannot free a larger one

**Status:** ✅ **RESOLVED in agnos 1.57.20** (2026-12-11; not run on iron). All four asks are done, and extent files with
them: they are freed whole, at every depth. What is still limited is under "Outcome" below. Filed from ark and takumi
(2026-12-10).
**Checked against:** agnos **aef48206** (1.57.19), built with `ARK_INSTALL_SELFTEST=1`, and **ark 1.5.4** built with
`--agnos`, under QEMU + KVM, `-m 1G`, on a 4 KiB-block ext2 root from `mkfs.ext2`.
**Severity:** high.
- **No package with a file over 4,243,456 bytes can be installed on agnos.** Most compilers, libraries and desktop
  programs have one.
- **Replacing or deleting a larger file loses its blocks** until somebody runs fsck.

## What happens

`ext2_bmap_alloc` (`kernel/core/ext2.cyr:4030`) allocates direct and single-indirect blocks and returns 0 past them
(`:4083`, "double/triple-indirect allocation deferred (base-stage cap)"). With 4 KiB blocks that is 12 + 1,024 blocks, or
4,243,456 bytes. `ext2_write_at` then stops and returns a short count. Reading has no such limit.

`ext2_truncate_zero` (`:4198`) refuses a file that has double- or triple-indirect blocks ("we never create them"). Such
files do reach agnos: agnova writes them, up to 4.29 GiB, and so does `mkfs -d`. Neither caller looks at the refusal:

- `ext2_inode_free_now` (`:2954`) frees the inode anyway, so its blocks stay allocated with no owner.
- `open#7` with `AO_TRUNC` (`kernel/core/syscall.cyr:2264`) goes on with the old file.

**Measured**, with `ark install` of one package at a time:

| File in the package | Result |
|---|---|
| 4,194,304 bytes | installed, the bytes are right |
| 4,243,456 bytes | installed, the bytes are right |
| 4,243,457 bytes | `ark: install failed — cannot write /t/c-over`, exit 1. ark removes what it wrote; `e2fsck -fn` is clean |
| 4 bytes, over an existing file of 6,291,456 | installed, but `e2fsck -fn` reports `Block bitmap differences: -(1531--3069)`: the old file's 1,539 blocks are lost |

**Read from the code, not measured:**

- A file over 4,243,456 bytes that is opened with `AO_TRUNC` and rewritten keeps its old size, so the new contents are
  followed by the rest of the old ones.
- Past 4 GiB the size would wrap: `ext2_write_at` stores only the low half (`:4174`), and nothing sets `i_size_high` or
  the LARGE_FILE feature. The reader uses both halves.

Not looked at: the other file systems, and files with extents (ext4 made on Linux). Those take another path, and the
roadmap already has a row for their blocks leaking in the same way.

## Who it affects

- **ark** on agnos, for nearly every package that is not one small static binary. `ark` for agnos is itself 3.9 MB.
- **Upgrades of anything agnova installed**: each replaced file over the limit loses its space.
- **takumi and ark's work on packages over 2 GB** (both roadmaps). On agnos this comes first.

## The ask

1. **Allocate double- and triple-indirect blocks** in `ext2_bmap_alloc`. The reader already walks all three levels
   (`:2032` on), so the layout and the scratch buffers are there.
2. **Free them** in `ext2_truncate_zero`, and have both callers check what it returns. `open#7` should fail when the
   truncation fails.
3. **Store the size's high half**, and set LARGE_FILE in the superblock when a file first passes 2 GiB.
4. **A smoke**: write 4,243,456 bytes, one more, and 6 MiB; compare the bytes on the host; replace and delete each; one
   write past 4 GiB at an offset, which needs no large disk; `e2fsck -fn` clean after all of it.

The first two belong together: a kernel that writes such files and cannot free them would lose more space than today.

## Outcome (2026-12-11)

The sections above describe 1.57.19 and are left as filed. The code is `kernel/core/ext2.cyr`; the rules it keeps are in
[`docs/architecture/ext2-block-maps.md`](../../../architecture/ext2-block-maps.md); the smoke is
`scripts/smoke/ext2-bigfile-smoke.sh`, a sweep row.

| Ask | Done |
|---|---|
| 1. Allocate double- and triple-indirect blocks | `ext2_bmap_alloc`: the missing part of the path is built whole and linked by one write |
| 2. Free them; both callers check | `ext2_truncate_zero` frees any block map. `open`#7 returns -1 when it fails; `ext2_inode_free_now` returns -1 and keeps the inode marked in use |
| 3. The size's high half and LARGE_FILE | in `ext2_write_at`; LARGE_FILE goes to disk before the inode |
| 4. A smoke | four lanes; 1.57.19 fails 227 of its checks |

**The half this issue had not looked at, extent files**, was the larger one on the AGNOS disk image: every file it ships
is an extent file, so `rm` of any of them lost its blocks. Both measured again on a copy of that image, at its own prompt:

| Command | 1.57.19 | Now |
|---|---|---|
| `cp` of 6,291,456 bytes to a new name | `no space left on device` | copied, the bytes are right |
| `rm` of a shipped 6 MiB file | `Block bitmap differences: -(11304--12839)` | 1,536 blocks back, `e2fsck -fn` clean |

`ark install` of a package with files of 20,971,521, 6,291,456 and 4,243,457 bytes: exit 1 on 1.57.19, installed now, every
byte right on the host.

**Found on the way, and fixed with it:**
- An `open` of a directory with `AO_TRUNC` emptied the directory and was refused afterwards.
- Deleting a device node freed the block its device number spelled.
- The extended-attribute block of a deleted file was lost.

**Still limited:** holes in extent files cannot be filled, and an extent file stops at one index block of leaves (115,600
extents on 4 KiB blocks). (A directory with extents could not grow either: fixed in the same release,
[`2026-12-10-a-directory-with-extents-cannot-take-names-past-its-blocks.md`](2026-12-10-a-directory-with-extents-cannot-take-names-past-its-blocks.md).)
