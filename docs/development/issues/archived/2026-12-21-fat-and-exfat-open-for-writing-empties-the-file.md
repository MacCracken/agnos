# 2026-12-21 — On FAT and exFAT, opening a file for writing empties it, a read-write fd cannot read or seek, and a written file ends at 4096 bytes

**Status:** ✅ RESOLVED in agnos **1.58.1** (2026-12-21): files are read and written in place, with no 4096-byte limit (`kernel/core/secfile.cyr`,
[`fat-exfat-files.md`](../../../architecture/fat-exfat-files.md)). `scripts/smoke/fat-rw-smoke.sh` holds the table below, 64 MiB files, a full volume and a cut after every disk write.
⚠ Two points below turned out differently. A gap is filled with zeros on exFAT too: a `ValidDataLength` cannot stop before the gap and start again after it. And `fsck.exfat` deletes a file whose entry set
is half written, so point 8 needed more than the order of the writes.
**Checked against:** agnos 1.58.0 and 1.57.20, on QEMU, a FAT32 and an exFAT data partition. Both behave the same, so it is not a 1.58.0 regression.
**Severity:** high. Files on a USB stick or a data partition lose their contents with no error, and a common command does it.

## What happens

Measured from ring 3, each row starting from a file holding `abcdef`:

| Steps | ext2 | FAT and exFAT |
|---|---|---|
| open `AO_RDWR`, `read` 6 bytes | 6 | **-1** |
| the same fd, `lseek` to 0 | 0 | **-1** |
| close it, nothing written | `abcdef` | **empty** |
| open `AO_WRONLY`, close, nothing written | `abcdef` | **empty** |
| open `AO_RDWR`, write `XY`, close | `XYcdef` | **`XY`** |
| open `AO_RDONLY`, `lseek` to 2 | 2 | **-1** |

No call reports an error except the reads and the seeks. A file opened with `AO_APPEND` keeps its bytes since 1.58.0.

**The limit:** a program cannot make a file longer than 4096 bytes there. The write that crosses it is short, and the next is -1. An append to a longer file is refused at the open.

Who runs into it, from their code and not run:

- **`kriya touch` on a file that exists** opens it `O_WRONLY | O_CREAT` and closes it. On FAT and exFAT that empties the file.
- **cyrius's `file_append_locked`** (6.7.24) opens `O_WRONLY | O_CREAT`, seeks to the end and writes. The seek fails there and is not checked, so the file becomes the new record alone.
  The cyrius filing of 2026-12-21 asks for `AO_APPEND`, placed at 6.8.1. That fixes this one caller.
- Lock files and stores that open `O_RDWR` and write later (patra, agnosai, agnostic, phylax, stiva, thoth's session lock) would lose what they hold if they lived on such a partition.

## Cause

`sys_open_sec` (`kernel/core/syscall.cyr`) gives every open with write access a write-back fd (`VFS_SEC_WFILE`): "AO_TRUNC is implicit (whole-file replace)". That dates from 1.41.7,
when these fds existed only for `echo > file`. `vfs_sec_wfile_take` (`kernel/core/vfs.cyr`) starts with an empty buffer and marks it changed, so the close writes an empty file. `vfs_read`
has no arm for that fd, and `lseek`#58 takes ext2 and ZFS files only.

## The design: write in place, like the read fd

The buffer goes away. A write fd names the file's directory entry, as `VFS_SEC_RFILE` has done for reads since 1.58.0, finds it again on every call under `fs_lock`, and writes
the file's own clusters. That one change fixes the lost contents, the missing read and seek, and the limit, and it ends the pool of four write buffers for the whole machine.

What is there to build on: `fatfs_rd_entry` / `exfat_rd_entry` (the entry, checked), `fatfs_read_at` / `exfat_read_at`, `fat_alloc_cluster` and `fat_set_entry` (every FAT copy),
`exfat_alloc_contiguous`, `exfat_bitmap_set`, `exfat_fat_set`, and `exfat_dir_grow_inner`, which already turns a contiguous run into a chain for directories.

## The ask

**Behaviour**

1. An open without `AO_TRUNC` changes nothing on the disk, whatever the file's size. With it the file is emptied at the open, as on ext2; today the old contents stay until the close.
2. `write`#1 goes at the fd's position, keeps every other byte and grows the file. It is on the disk when the call returns, and an error is that write's, not the close's.
3. `read`#5 works on an `AO_RDWR` fd. On an `AO_WRONLY` fd it stays -1, as
   [`2026-12-21-ext2-write-through-a-read-only-fd`](2026-12-21-ext2-write-through-a-read-only-fd.md) asks of ext2 and ZFS.
4. `lseek`#58 works on both kinds of fd, `SEEK_END` from the directory entry.
5. No 4096-byte limit, `AO_APPEND` included: the end is found inside the write, so two appenders interleave whole writes instead of whole closes. What is left is the format's: 4 GiB - 1 on FAT.
   A full disk is a short write, then -1.
6. A write past the end fills the gap with zeros. FAT has no holes. exFAT may leave `ValidDataLength` short instead, which `exfat_read_at` already reads as zeros.
7. A write to a file that has been removed is -1, as a read is. Today the close makes the file again.

**What to watch**

8. **Order of the disk writes:** data, then the allocation, then the directory entry with the new size. A power cut may leak clusters, which fsck frees; it may never leave an entry naming a free one.
   `fatfs_write_file` and `exfat_write_file` follow this already.
9. **Speed.** `fat_alloc_cluster` looks for a free cluster from cluster 2 every time, `exfat_alloc_contiguous` does the same, and `fatfs_read_at` walks the chain from its start on every call. None of
   it shows at 4096 bytes. At a few hundred MB each becomes quadratic, under `fs_lock`. The allocators need a next-free hint and the fd (or the module) the last cluster it reached.
10. **exFAT growth:** take the cluster after the last one while it is free, so the file stays contiguous. When it is not, write the run into the FAT and clear `NoFatChain`. `exfat_truncate` refuses
    chained files today and has to learn them.
11. **The caller's buffer is user memory.** `fat_blk_write_sectors` is handed kernel buffers today. The bytes go through a kernel buffer, as `fatfs_read_at` does the other way.
12. **The position moves into the fd entry.** Today every inherited copy of a write fd shares one position, because it is the buffer's length. ext2 gives each copy its own. `append-smoke.sh`'s
    INHERITED-CLOSED and REDIRECTED phases must stay green.
13. `fsync`#115 becomes the device flush alone, and the write-back at close, exec and process death goes. The boot tests call `fatfs_write_file` and `exfat_write_file` directly; those stay.

**Order of work,** one step at a time, each booted: the two in-place writers with growth, driven by a boot test; the fd switched over to them; read-write and seek; append without the limit; then speed.

**Tests**

14. The table above on both file systems, and `touch` on an existing file.
15. Files of 1 cluster, 1 cluster + 1 byte and 64 MiB, written in small and large pieces, compared on the host by hash; overwrites in the middle; on exFAT a file that has to become a chain.
16. A disk that fills up in the middle of a write, a cut after every disk write with fsck, and fsck after every lane.
17. `append-smoke.sh`'s AT-4096 and BIG-APPEND-REFUSED phases check the limit, so they turn into their opposites.
18. The time of a 64 MiB write, to catch point 9.
19. The ABI document: `open`#7, `write`#1, `lseek`#58, `fsync`#115 and the `AO_RDWR`, `AO_TRUNC` and `AO_APPEND` rows.

Prior art: Linux `do_open` truncates only for `O_TRUNC`, and vfat reads, writes and seeks through the page cache like any file. FreeBSD's msdosfs does the same through `msdosfs_write`.
For growth: Linux `fat_add_cluster` with the FSInfo next-free hint, `fat_cont_expand` for the zeros, and `exfat_map_cluster` / `exfat_chain_cont_cluster` for the contiguous run that
turns into a chain.

## What changes for callers

A program that rewrites a file with something shorter and does not pass `AO_TRUNC` gets the old tail after its own bytes. That is what ext2 and ZFS already do. The shell's `>` passes it.

A rewrite with `AO_TRUNC` that is cut off by a power loss leaves a short file, where today the old one survives until the close. A program that needs the old contents safe writes a new file and renames it, as
on ext2.
