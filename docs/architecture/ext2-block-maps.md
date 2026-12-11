# ext2 / ext4 block maps: building them, and giving them back

What the ext2 driver keeps true when it adds blocks to a file and when it frees a file, and what a change near it must
not break. The code is `kernel/core/ext2.cyr` (`ext2_bmap_alloc`, `ext2_free_blocks`, `ext2_truncate_zero` and the block
above it, `ext2_inode_free_now`); the proof is `scripts/smoke/ext2-bigfile-smoke.sh` and `tests/bigfile/bigfile.cyr`.
Names and links are the other half: [`ext2-rename-replace-and-orphans.md`](ext2-rename-replace-and-orphans.md).

## Two kinds of map

| Map | Which files | Grown by | Limit of growth |
|---|---|---|---|
| Indirect: 12 direct pointers, then one, two and three levels of pointer blocks | every file agnos creates, on ext4 too (`ext2_create_m` leaves `i_flags` 0) | `ext2_bmap_alloc` | `ext2_max_filesize` |
| Extent tree: the root in the inode, up to five levels of nodes below it | files a Linux tool put there (`mkfs.ext4 -d` makes every file this way), and such a file after `AO_TRUNC` | `ext2_extent_bmap_alloc` | appends only, and a tree two levels deep (below) |

Both are freed by the same code.

## 1. Growing an indirect file: the branch is built whole, then linked by one write

When a block is missing, so may be the pointer blocks above it. `ext2_bmap_alloc` allocates all of them together, writes
each new pointer block naming the next one, and only then writes the ONE pointer, in an existing pointer block or in the
inode, that makes the branch reachable.

- No pointer on disk ever names a block that holds garbage.
- A cut before the last write loses blocks (marked in use, nobody's) and nothing else. `e2fsck` gives them back.
- A disk that fills half way gives every block back; no empty pointer block stays in the file.

## 2. Emptying a file: check, commit, free

1. **Check.** Walk the whole map and change nothing: every block number in range, every extent node's magic, entry count,
   depth and checksum right, no more blocks than the file system has. A map that fails is refused, and the file is as it
   was.
2. **Commit.** Write the inode empty.
3. **Free.** Walk the saved map again and free what it names, in runs.

⚠ **The inode goes first.** With the blocks freed first there is a cut where a live file names free blocks, and the next
create takes them. Measured by replaying every write the guest issued (QEMU `blklogwrites`) up to each cut and asking
`e2fsck -fn`: of the 346 cuts judged, through rewrites, deletes and a 6 MiB write, none leaves a live file naming a free
block; with steps 2 and 3 exchanged, three do (`Block bitmap differences: +(2168--3703)`).

`ext2_free_blocks` writes one bitmap, one descriptor and one superblock for each block group a run touches, however long
the run is. A pointer block is taken before the blocks it names, because it sits just ahead of them on disk and the two
then make one run.

**Both callers look at the answer.** `open`#7 with `AO_TRUNC` returns -1 when the file could not be emptied.
`ext2_inode_free_now` keeps the inode's bitmap bit: links 0 with a deletion time and the bit still set reads as one
unfinished deletion, and `e2fsck` completes it. With the bit given back, the next create takes the inode over and erases
the only record of whose blocks they were.

**Not every inode has a map.** A short symlink keeps its target in `i_block[]` and a device node its device number
(`ext2_inode_has_map`). Read as block pointers, those bytes free somebody else's blocks: `c 1 3` is block 259.

**The attribute block is not part of the map.** It stays when a file is truncated (and stays counted in `i_blocks`), and
goes when the inode does. Files may share one, so `ext2_xattr_release` drops a reference and frees the block with the last.

**No journal revoke is needed.** jbd2 revokes a freed metadata block so that a later replay cannot write its old logged
copy over whatever took the block. agnos writes nothing until a dirty journal has been replayed and marked empty, and
each transaction it commits ends the same way, so its log never holds a block this code frees. ⚠ A journal that stays
non-empty between operations would need revoke records here.

## 3. Directories

`ext2_dir_insert` appends a block through whichever map the directory has: one agnos made is indirect, one from
`mkfs.ext4 -d` or Linux has extents.

⚠ **A hash-indexed directory is made linear before it is changed** (`ext2_dir_unindex`). Linux keeps the index in the slack
behind `..` in block 0, where a driver that knows no index sees free room; until 1.57.20 the first name agnos added went
there, over the index. Without the INDEX_FL flag the same blocks are a valid linear directory; with metadata_csum the index
blocks are also written out as linear ones, because they end in a different checksum. Removing a name, or pointing one at
another inode, leaves the index right and the directory indexed.

## 4. Sizes

`i_size` is written in both halves, and the first file of 2 GiB or more sets LARGE_FILE in the superblock BEFORE the inode
is written. A write stops at `ext2_max_filesize`, the smallest of what the map can name, what `i_blocks` can count
(2,194,719,883,264 bytes for an indirect file on 4 KiB blocks, unless the file system has HUGE_FILE) and 2^31 - 1 on a
revision-0 file system, which has no feature words. The first and the last were measured at the limit; no file system with
HUGE_FILE was filled that far.

## What is still limited

- **A hole in an extent file cannot be filled**, and an unwritten extent cannot be written: extents are only appended. The
  write comes back short. Indirect files have no such limit.
- **An extent file cannot grow past one index block of leaves**: 340 x 340 = 115,600 extents on 4 KiB blocks, 7,056 on
  1 KiB ones. Reading and freeing go to the five levels the format allows.
- **A large write costs about five device writes a block** (bitmap, descriptor, superblock, pointer block, data).
- **An attribute value stored in its own inode** (the EA_INODE feature, off by default) is not released.
- **A directory never shrinks**, and one Linux had indexed stays linear until `e2fsck -D` indexes it again.

## Sources

The layout is from the format documentation (Linux `Documentation/filesystems/ext4/` `ifork.rst`, `inodes.rst`,
`checksums.rst`, `super.rst`; nongnu *The Second Extended File System*) and from code that is not Linux: FreeBSD
`sys/fs/ext2fs` (`ext2_balloc`, `ext2_ind_truncate` and `ext2_indirtrunc`, `ext4_ext_remove_space`, `ext2_blkfree`,
`ext2_extattr_free`), NetBSD `sys/ufs/ext2fs` (`ext2fs_setsize`) and Haiku's `ext2` add-on (`DataStream`,
`ExtentStream::Shrink`). Where they differ from this code: FreeBSD and Haiku shorten an extent tree leaf by leaf, writing
each node as they go, while this code only ever empties a file, so it writes the inode once. They check each node as they
reach it; this code checks the whole map first.
