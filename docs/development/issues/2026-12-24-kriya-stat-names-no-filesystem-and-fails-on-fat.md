# 2026-12-24 — `stat`#33 does not say which filesystem a file is on, and fails outright on FAT and exFAT

**Status:** 🔴 OPEN. Filed by kriya 1.9.5, from its hardening pass.
**Checked against:** agnos 1.58.2, by reading `kernel/core/syscall.cyr` (#33, #102), `ext2_fill_stat`, `zfs_stat` and the ABI document §4.1.
**Severity:** medium. A refused copy, and tools that cannot see a file that `open`#7 can.

## 1. Two files on two mounts can look like one file

The 48-byte record has `st_ino` and no device. An inode number is unique only within one filesystem: an ext2 root and a ZFS dataset both have
an inode 34. Every "are these the same file?" test in a coreutil needs the pair, so on agnos it has half of it.

What kriya does with it today, for `/a` and `/tank/b` that happen to share a number:

```
cp -f /a /tank/b     kriya cp: '/a' and '/tank/b' are the same file      (nothing copied, exit 1)
```

`find -xdev`, `du -x` and `rm --one-file-system` cannot be written for agnos at all, and a walk that follows links can take a directory on
another mount for one it is already inside.

## 2. `stat` on FAT and exFAT is -1

ABI decision **O4** says `stat` there "fills `st_ino=0` + size/type from the dirent". The arm says `if (be33 != FS_EXT2) { … return 0 - 1; }`, with
"O4's ino=0+size/type fill is a follow-on" above it. So `ls -l /boot`, `cp /boot/x .` and `test -e` see nothing where `getdents`#29 lists a file.

## The ask

1. A device number a caller can compare: any value that differs between two mounts and does not change while they are mounted. §4.1's record is
   frozen at 48 bytes by a call with no length, so this is a new number, or a separate `fs_id(path)`. If a new record is cut, `st_atime`, `st_ctime`,
   `st_uid` and `st_gid` would fit in it too; `ls -lu`, `find -newer` and `stat` print zeros for them now.
2. O4's fill for FAT and exFAT. ⚠ `st_ino` 0 for every file there makes the pair useless again, so the document should say that 0 means "no
   number", or the first cluster should stand in for one.

## How to confirm it

With an ext2 root and a pool mounted at `/tank`: create files on both until two `stat` records agree in the word at offset 24, then run the `cp` above. For
part 2, `kriya stat /boot/<any file>` fails while `kriya ls /boot` lists it.

kriya's side: `src/lib/sys.cyr` `_k_agnos_stat` leaves `st_dev` at 0; `fs_same_file` compares the pair.
