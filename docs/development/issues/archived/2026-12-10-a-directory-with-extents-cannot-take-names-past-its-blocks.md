# 2026-12-10 — A directory Linux made cannot take names past its existing blocks

**Status:** ✅ **RESOLVED in agnos 1.57.20** (2026-12-11, all three asks). `ext2_dir_insert` appends through the map the
directory has, and the 12-block stop is gone. Gate: `ext2-bigfile-smoke.sh --dirs` (600 names of 105 bytes into a directory
`mkfs` made and into one agnos made, on ext2 and ext4 with 4 KiB blocks and ext4 with 1 KiB, emptied and removed again);
1.57.19 fails it. **Found with it and fixed:** (1) a directory Linux had hash-indexed was written over: the first name
agnos added went into the room where the index lives, and `e2fsck` called its root node invalid. Such a directory is made
linear first now (`ext2_dir_unindex`, what Linux's own ext2 does). (2) A create refused at its last step (a full
directory, a full disk) left its inode on disk with one link and no name. (3) `i_links_count` stops at 65,000, now that a
directory can hold enough subdirectories to wrap its 16 bits. Found while fixing
[`2026-12-10-ext2-writer-stops-at-4-mib-and-cannot-free-larger-files.md`](2026-12-10-ext2-writer-stops-at-4-mib-and-cannot-free-larger-files.md).
**Checked against:** 1.57.19 plus that fix (the code involved is unchanged by it), under QEMU + KVM.
**Severity:** medium. On the AGNOS disk image `/`, `/bin`, `/etc` and `/share` are all such directories, one 4 KiB block
each, so `ark` can add only so many files to them.

## What happens

`ext2_dir_insert` (`kernel/core/ext2.cyr`) looks for room in the directory's blocks, and when there is none appends one
through `ext2_bmap_alloc`. That function refuses an inode with extents (`i_flags` 0x80000) and returns 0, so the insert
fails and the create is -1. Every directory from `mkfs.ext4 -d` has extents. A directory agnos makes does not.

**Measured:** a directory seeded with 35 names of 100 bytes each, then four more created from ring 3:

| Root | 1st | 2nd | 3rd | 4th |
|---|---|---|---|---|
| `mkfs.ext4` defaults, 4 KiB blocks | created | created | **-1** | **-1** |
| `mkfs.ext2`, 4 KiB blocks | created | created | created | created |

Nothing is damaged: `e2fsck -fn` is clean after both.

**Read from the code, not measured:** any directory, with extents or not, stops at 12 blocks (`if (nblocks >= 12)`), which
is 48 KiB on 4 KiB blocks.

## The ask

1. Append through `ext2_extent_bmap_alloc` when the directory has extents, as `ext2_write_at` does for a file, and write
   the new leaf's checksum tail.
2. Lift the 12-block stop: `ext2_bmap_alloc` now reaches every depth.
3. A smoke: fill a seeded directory past one block and past 12, remove it all, `e2fsck -fn` clean, on an ext2 root and an
   ext4 one.
