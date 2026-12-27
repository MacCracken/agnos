# 2026-12-24 — A failed system call does not say why

**Status:** 🔴 OPEN. Filed by kriya 1.9.5, from its hardening pass. The ABI document (§1, *Return convention*) already calls a richer channel "a future option"; this is
what its absence costs the coreutils.
**Checked against:** agnos 1.58.2.
**Severity:** low for safety, medium for use. Nothing is lost, but the message is a guess and some behaviour has to be.

## What happens

`open`#7, `unlink`, `mkdir`, `rename` and the rest answer -1 for a missing name, a full disk, a directory where a file was meant, a read-only mount and a bad pointer
alike. A program that has to act differently on them cannot:

| Command | What it must know | What kriya does without it |
|---|---|---|
| `rm -f x` | "not there" (fine) from "could not" (an error) | asks `lstat`#102 again after the failure: a race |
| `mkdir -p a/b` | "already there" from "no room" | the same |
| `cp`, `tee` on a full disk | ENOSPC | prints a general input/output error |
| `find`, `ls -R` on an unreadable directory | denied or gone | cannot say |
| `ln`, `mv` onto an existing name | EEXIST from the rest | asks first, then acts: a race |

The second question is asked after the first call has failed, so another process can change the answer in between.

## The ask

A way to read the last failure's reason. Any of these would do, and none changes an existing return:

- `last_error()`: the calling thread's reason for its most recent -1, in Linux's numbers where one fits;
- a thread flag that makes failures return `-errno` instead of -1, off by default. ⚠ Some calls already give -2 and -3 meanings of their own (`read`#5's
  non-blocking answers, `waitpid`#4), so those would have to stay as they are;
- if only a few can be told apart cheaply: not found, exists, no space, not a directory, is a directory, not empty, read-only.

## How to confirm it

`kriya mkdir /no/such/dir` and `kriya mkdir` on a full volume give the kernel two different refusals and userland one -1.
