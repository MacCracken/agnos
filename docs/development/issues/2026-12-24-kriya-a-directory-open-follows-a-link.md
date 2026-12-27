# 2026-12-24 — `open`#7 with AO_DIRECTORY ignores AO_NOFOLLOW on ext2, and `lstat`#102 of `link/` answers for the link

**Status:** 🔴 OPEN. Filed by kriya 1.9.5, from its hardening pass.
**Checked against:** agnos 1.58.2, by reading the kernel, and by running kriya on it in QEMU.
**Severity:** medium. The first half is a race that a recursive delete cannot close.

## 1. AO_DIRECTORY | AO_NOFOLLOW on ext2 follows the last component

`sys_open_ext2_inner` (`kernel/core/syscall.cyr`) begins with

```
if ((arg3 & 0x800) != 0) { return ext2_open_dir(arg1, arg2); }
```

and tests AO_NOFOLLOW (0x1000) after it. `ext2_open_dir` calls `ext2_path_lookup`, which follows a final link. So the flag is silently without
effect on a directory, the one kind of open where a tool that deletes depends on it. ZFS honours it: `zfs_open` resolves with `follow` 0.

`rm -r`, `find -delete` and `cp -R` look at an entry with `lstat`#102, see a directory, and open it. If somebody replaces the directory with a link in
between, the open enters the link's target and the walk deletes there. On Linux the open answers ELOOP. kriya cannot close it from outside: there is no
`fstat` to compare what was opened with what was looked at.

**The ask:** pass the flag to the lookup, `ext2_path_lookup_ex(path, len, 0)`, when 0x1000 is set, and refuse a final link. No caller other than kriya sets both bits.

**To see it:** `/etc/lk` a link to a directory; `open("/etc/lk", 7, AO_DIRECTORY | AO_NOFOLLOW)` returns a descriptor, and `getdents`#29 lists the target.

## 2. `lstat`#102 of a link with a slash after it

`lstat("/etc/lk/")` answers for the link. POSIX (Pathname Resolution) has a trailing slash name what the link points to, and `stat`#33 and every mid-path lookup do that already.
kriya asks `stat`#33 for such a name since 1.9.5, so nothing waits for this; any other caller of #102 will meet it. Taking `follow_last` as 1 when the path ends in
`/` would do.

kriya's side: `src/lib/walk.cyr` (`_wk_restore`, `_wk_openat`) and `src/lib/sys.cyr` `_k_agnos_stat`.
