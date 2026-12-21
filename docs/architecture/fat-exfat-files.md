# FAT and exFAT files: written in place, through one fd (1.58.1)

**Invariant.** An fd on a FAT or exFAT file names the file's **directory entry**. Every `read`#5, `write`#1 and `SEEK_END` finds that entry again under `fs_lock`, takes the
first cluster and the size from it, and works on the file's own clusters. Nothing is held back: when `write`#1 returns, the bytes and the size are with the device.

Code: `kernel/core/secfile.cyr`. Gates: `scripts/smoke/fat-rw-smoke.sh` (`tests/fatrw`), `append-smoke.sh`. Issue:
[`2026-12-21-fat-and-exfat-open-for-writing-empties-the-file`](../development/issues/archived/2026-12-21-fat-and-exfat-open-for-writing-empties-the-file.md).

## The fd

`VFS_SEC_FILE`: `payload[0]` the position, `[1]` where the entry is and how the file was opened (`SecFd`), `[2]` the entry's identity when last seen: its first cluster and a check of its name.

⛔ **An entry's place is used again.** Remove a file and the next create can get the same slot, and its first cluster can be the old one's. The identity alone would accept that file, so removal
marks every open fd of the file dead in every process's table (`sec_fds_move`), and a rename moves them to the new place. Anything new that frees or moves an entry has to call it. A child's
table is copied and published in one `fs_lock` hold for the same reason.

A child's copy of the fd has its own position, as an ext2 fd's has.

## The order on the disk

For a write that grows the file: the new clusters are marked and joined to the chain, the data is written, then the entry gets the new size. A cut before the entry leaves a chain longer than
the size, or clusters nothing names. `fsck` cuts or frees them, and no reader sees them. ⛔ An entry never names a free cluster, and the size never covers a byte that was not written.
`AO_TRUNC` and removal go the other way: the entry first, then the clusters.

A write that starts past the end fills the gap with zeros first, 1 MiB per `fs_lock` hold, and gives the CPU up between, with interrupts open. If the volume fills on the way, or the process is killed,
the file goes back to its old size, but never past what another process has written to it meanwhile.

exFAT:

- A contiguous file (`NoFatChain`) grows into the clusters after it while they are free. When they are not, its run is written into the FAT and it goes on as a chain.
- ⛔ **`fsck.exfat` deletes a file whose entry set fails its `SetChecksum`.** So a set is written in ONE disk command, across two sectors as well (`exfat_set_store`; about one file in five
  has one). That needs the sectors to follow each other, which fails only at a cluster's edge, so a new set never lies across one: it starts in the next cluster, behind entries marked not
  in use. A set another system laid across an edge still takes two writes.
- A set is written over only when its checksum holds, or its names still hash to its `NameHash` (what such a cut leaves; the write then makes it whole). It is never one put together
  from the wrong sectors: in a contiguous directory the FAT entries mean nothing, and following them leads to another cluster.
- A new set is written last sector first, so the directory ends before it until it is all there. A rename to a name of the same number of entries changes the set where it is, in one write.

⛔ **After a failed write of an entry, its new clusters stay taken.** The write may have landed, and freeing them would leave an entry that names free clusters. `fsck` finds the leak.

## What makes it fast enough

- **Free clusters are searched from where the last search ended** (`fat_free_hint`, `exfat_free_hint`), and a FAT or bitmap sector's worth is one write.
- **The last four chains' positions are kept** (`sec_pc_*`): cluster number `idx` of the chain that starts at `first`. ⛔ Growing a chain leaves them true. Freeing a cluster does not, because it can start
  another file next, so every free empties the lot. A free that skipped it wrote one file's data over another's; the `STALE` check is that case.
- **exFAT's PercentInUse** is counted once per mount and written when the number changes. **FAT32's FSInfo** counts are marked unknown once per mount.

A 64 MiB file written in 64 KiB pieces costs a fifth of what ext2 costs per MiB on the same disk.

## Limits

- A file can be as large as the format and the volume allow: 4 GiB - 1 on FAT.
- FAT12 is read-only. An open for writing there is -1.
- `rename`#31 onto an existing name is refused on both.
- Timestamps are not kept.
- One write call is one `fs_lock` hold, however large, as on ext2.
