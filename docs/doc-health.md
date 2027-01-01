---
name: AGNOS Documentation Health
description: Living state of doc currency in the agnos repo — fresh / stale / archive / open-question, refreshed as docs are touched
type: state
---

# Documentation Health — agnos

> **Last refresh**: 2026-12-27 (**1.58.4 — a TLB shootdown waits for a busy CPU**; see the 1.58.4 block below). Before that: 2026-12-26 (**1.58.3 — one GPU wait per 256 rows**; see the 1.58.3 block below). Before that: 2026-12-21 (**1.58.2 — the GPU lock**; see the 1.58.2 block below). Before that: 2026-12-21 (**1.58.1 — FAT and exFAT in place, two issues archived**; see the 1.58.1 block below). Before that: 2026-12-21 (**1.58.0 — ring-3 threads, four issues archived, a P(-1) sweep**; see the 1.58.0 block below). Before that: 2026-12-11 (**1.57.20 — every open issue repaired, five archived**; see the 1.57.20 block below). Before that: 2026-11-09 (**1.57.19 — the 1.57.18 sweep's two reds: the ZFS write row's edgec literal and the EXEC + RING3 spawn lanes; the one open issue archived**; see the 1.57.19 block below). Before that: 2026-11-08 (**1.57.18 — the eight filed consumer issues, merged from six tracks; eight issues archived, one filed (the ZFS write row's edgec literal, 1.57.19)**; see the 1.57.18 block below). Before that: 2026-11-04 (**1.57.17 — the five filed consumer issues + the ZFS full lane, merged from five tracks; six issues archived**; see the 1.57.17 block below). Before that: 2026-11-04 (**1.57.16 — the cyrius 6.7.18 step: pin, sibling refs, sandhi's two new leaves, the ABI mark dropped, the docs it touched**; see the 1.57.16 block below). Before that: 2026-11-04 (**1.57.15 — the cyrius 6.7.9 step: pin, sibling refs, test locks, the docs it touched**; see the 1.57.15 block below). Before that: 2026-10-13 (**1.57.14 closeout — the full sweep 73/74 (row 1 KNOWN RED by design), check.sh 39/40, test.sh --all 8/8; the release tallies filled**; see the 1.57.14 closeout block below). Before that: 2026-10-13 (**1.57.14 — the three repair tracks (pin, fault, hyg) merged and read together; the aarch64 release ruling recorded; two defects found along the way fixed**; see the 1.57.14 merge block below). Before that: 2026-10-13 (**1.57.13 closeout — the full sweep 72/73 (row 1 KNOWN RED by design), check.sh 38/39, test.sh --all 8/8; the release tallies filled**; see the 1.57.13 block below). Before that: 2026-10-13 (**1.57.13 — the five repair tracks merged and read together; the ABI bookkeeping for #109–#111; state / roadmap / CLAUDE.md / build.md reconciled**). Before that: 2026-10-13 (**1.57.13 track a64**). Before that: 2026-10-13 (**1.57.12 B12 gates — every flag build re-weighed, the § i.4 mutation table, the full sweep 71/71, k.134; the closeout tallies filled**; see the first 1.57.12 block below). Before that: 2026-10-13 (**1.57.12 closeout docs — B12: the ZFS write path written up for release; `architecture/zfs-read-only.md` → `architecture/zfs.md`**). Before that: 2026-10-13 (**the ZFS writer's B10 (log hygiene) and B11 (policy B, the deferral window, the crash cut), built in two parallel tracks, reviewed and merged**). Before that: 2026-10-12 (**the B8 / B9 / ROOM merge**). Before that: 2026-10-12 (**the B7 review: five findings fixed, and k.70, the free_bpobj budget its coverage found**). Before that: 2026-10-11 (**ZFS write bite B7 (unlink / rmdir / rename / link) and k.68, the space map histograms its gate found**). Previous: 2026-10-09 (**1.57.11 — read-only ZFS; the BSP stacks moved up 256 KB**). Before that: 2026-09-26 (**1.57.10 — VT-d translation runs for the first time, AHCI bounces its buffer, the harness backlog cleared (gate 36, known-red rows); three issue files closed, one filed; see the 1.57.10 block**).
>
>
>
> ### 1.59.2 (2026-12-31) — the Super keys reach a program
>
> ✅ **`CHANGELOG.md` [1.59.2]** — new. ✅ **`development/agnos-userland-abi.md`** — `kbscan`#42 names its extended keys; `waitpid`#4, `execwait`#37 and `spawn_path`#43 say 48 slots. ✅ **`development/state.md`**, `scripts/harness/README.md`.
>
> ### 1.59.1 (2026-12-29) — a warm restart comes back up
>
> ✅ **`CHANGELOG.md` [1.59.1]** — new. ✅ **`development/issues/archived/2026-12-29-a-warm-restart-panics-in-xhci-on-stale-page-tables.md`** — closed. ✅ **`development/issues/archived/2026-12-29-a-new-program-can-read-the-last-ones-stack.md`** — new and closed. ✅ **`development/agnos-userland-abi.md`** — § 4.6: the stack page is zero besides the init block.
> ✅ **`development/roadmap.md`**, **`development/proposals/2026-12-28-fae-executable-format.md`** — the faster hash is next in the line, no longer 1.59.1. ✅ **`development/state.md`**, **`CLAUDE.md`** (the tallies), `scripts/harness/README.md`.
>
> ### 1.59.0 (2026-12-28) — the kernel loads FAE programs
>
> ✅ **`CHANGELOG.md` [1.59.0]** — new. ✅ **`development/agnos-userland-abi.md`** — § 4.13 (new), rows #3, #37 and #43, codes −5 and −8.
> ✅ **`development/proposals/2026-12-28-fae-executable-format.md`** — the measured cost, stage 1 built, what a DUST reader has to know. ✅ **`development/roadmap.md`**, **`development/state.md`**.
> ✅ **`development/issues/archived/2026-12-28-an-elf-program-replaced-while-it-loads-runs-as-a-mix-of-both.md`** — new and closed. ✅ **`architecture/ext2-rename-replace-and-orphans.md`** — the holder scan's bound, the load as a holder.
> ✅ **`development/issues/2026-12-28-a-directed-yield-sometimes-waits-for-the-timer.md`** — new. ✅ **`CLAUDE.md`** — the sweep tally.
>
> ### FAE and DUST (2026-12-28, after the 1.58.4 tag)
>
> ✅ **`development/proposals/2026-12-28-fae-executable-format.md`** — new. ✅ **`development/roadmap.md`** — its rows, and the release lines: FAE is 1.59.x, so Intel is 1.60.x, aarch64 1.7x, the radios 1.8x and RISC-V 1.9x. ✅ **`CLAUDE.md`**, **`development/state.md`** — the
> aarch64 line's number; the cyrius pin stays on 6.7.x. ✅ Comments in `kernel/`, `scripts/` and two docs now say "the aarch64 port" where they carried its number. No code changed.
>
> ### 1.58.4 (2026-12-27) — a TLB shootdown waits for a busy CPU
>
> ✅ **`CHANGELOG.md` [1.58.4]** — new. ✅ **`architecture/gpu-lock.md`** — how long a shootdown's sender waits, who answers from a spin, the new phases and
> mutants; it said that a GPU window's write-combining remap sends a shootdown, and none does. ✅ **`development/roadmap.md`**, **`development/state.md`**,
> **`CLAUDE.md`** (the sweep tallies). ⚠ `README.md`: STALE as before, not touched.
>
> ### 1.58.3 (2026-12-26) — one GPU wait per 256 rows
>
> ✅ **`CHANGELOG.md` [1.58.3]** — new. ✅ **`development/agnos-userland-abi.md`** — rows #85 (its `y0` and `h`, there since 1.56.17 and never listed), #86, #91.
> ✅ **`architecture/overview.md`** (the GPU driver's files), **`architecture/gpu-lock.md`** (who reaches `klug_spill`), **`development/planning/gpu.md`** (BYTE_COUNT is
> refused, not masked). ✅ **`development/roadmap.md`** (the iron check), **`development/state.md`**. ⚠ `README.md`: STALE as before, not touched.
>
> ### Roadmap review (2026-12-21, after the 1.58.2 tag)
>
> ✅ **`development/roadmap.md`** rewritten: every row checked against the kernel source and the sibling repos, finished rows removed, the rest grouped by
> subject (74 KB → 18 KB). Rows that had been finished without leaving: the `mmap` low-arena cursor (1.56.36), the user stack (1.56.46), epoll on accepted
> connections and the readiness probe (1.57.17), the `VFS_CHAN` close leak and the 16-process cap (1.58.0). ✅ `state.md` and **`CLAUDE.md`** — pointers and
> two outdated lines (waits that hold their CPU; a "Completed" section the roadmap does not have).
>
> ### 1.58.2 (2026-12-21) — the GPU lock
>
> ✅ **`CHANGELOG.md` [1.58.2]** — new. ✅ New **`architecture/gpu-lock.md`**; amended **overview** (the GPU section). ✅ **`development/agnos-userland-abi.md`** — rows #72 / #73 / #74 / #82.
> ✅ **`development/roadmap.md`** (the GPU lock row is now the iron run), **`development/state.md`**. ⚠ The issue file stays OPEN with its Status rewritten: fixed and gated on QEMU,
> confirmed only by the iron run (`gplk iron`). ⚠ `README.md`: STALE as before, not touched.
>
> ### 1.58.1 (2026-12-21) — FAT and exFAT in place, fd access modes
>
> ✅ **`CHANGELOG.md` [1.58.1]** — new. ✅ New **`architecture/fat-exfat-files.md`**; amended **overview** (the FAT / exFAT paragraph) and **kernel-image-room** (slot 7 is free).
> ✅ **`development/agnos-userland-abi.md`** — rows #1 / #5 / #7 / #58 / #115 and the `AO_RDONLY` / `AO_WRONLY` / `AO_RDWR` / `AO_TRUNC` / `AO_APPEND` rows. ✅ **`development/roadmap.md`** (two rows closed),
> **`development/state.md`**. ✅ **Two issues archived**, each Status rewritten first; the GPU lock is the one left open. ⚠ `README.md`: STALE as before, not touched.
>
> ### 1.58.0 (2026-12-21) — ring-3 threads, appends, epoll on pipes and keys, a hardening sweep
>
> ✅ **`CHANGELOG.md` [1.58.0]** — new. ✅ New **`architecture/threads.md`**; amended `architecture/` **process-lifecycle**,
> **kernel-stacks-and-preemption**, **blocking-waits** (pipe ends, `EP_KEYS`), **net-concurrency** (§ 9: a buffer can no longer be
> assumed unshared), **working-directory**, **kernel-clocks** (the RTC lock), **foreground-exec**, **overview**. ✅
> **`development/agnos-userland-abi.md`** — NEW #117–#120 and § 4.12; rows #0 / #1 / #5 / #6 / #7 / #20 / #21 / #23 / #28 / #42 / #71 / #74 / #97.
> ✅ **`development/roadmap.md`** — highest number #120, next free #121; the held-FIN and `ai-hwaccel` rows; three new rows. ✅
> **`development/state.md`**, **`development/build.md`** (`DEVHARD_SELFTEST`). ✅ **Four issues archived**, each Status rewritten first;
> three filed (the GPU lock; two for 1.58.1: FAT / exFAT writes, fd access modes). ⚠ `README.md` still says "61 syscalls (0-60)" and describes the 1.41 surface: STALE, not touched.
>
> ### 1.57.20 (2026-12-11) — repairs: large ext2 / ext4 files, directories, a UDP queue, epoll's heap, kernels installed from agnos
>
> ✅ **`CHANGELOG.md` [1.57.20]** — new. ✅ New **`architecture/ext2-block-maps.md`** and
> **`architecture/boot-partition-and-trial-kernels.md`**; amended **`architecture/blocking-waits.md`** (a fresh epoll instance
> per wait is fine now). ✅ **`development/agnos-userland-abi.md`** — rows #1 / #7 / #19 / #21 / #30 / #53, the `AO_TRUNC` flag,
> NEW #116. ✅ **`development/roadmap.md`** — the syscall line (highest #116, next free #117; it had stopped at #111), the ext2
> orphan and epoll rows cut to what is left, a row for the ext4 writer's remaining limits and one for ark + the iron run of
> the trial boot. ✅ **`development/state.md`** — the head, `build/agnos` and open-issue rows. ✅ **Five issues archived**, each
> Status rewritten first (`2026-11-09-a-udp-listener-…`, `2026-11-09-an-epoll-instance-…`, `2026-12-10-ext2-writer-…`,
> `2026-12-10-a-directory-with-extents-…`, `2026-12-10-the-boot-partition-…`). `docs/development/issues/` holds only
> `archived/`.
>
>
>
> ### 1.57.19 (2026-11-09) — repairs: the ZFS write row's edgec count, the EXEC + RING3 spawn lanes
>
> ✅ **`CHANGELOG.md` [1.57.19]** — new; [1.57.18]'s issue pointer moved to `archived/`. ✅ **`development/state.md`** —
> the head row (1.57.18 as previous head), the open-issue line (none open). ✅ **Issue archived**:
> `issues/archived/2026-11-08-zfs-write-edgec-empty-bpobj-count-depends-on-the-fixture-build.md`, Status rewritten first
> (the fix, the two fixture builds, the mutant). ✅ **`CLAUDE.md`** Closeout step 1 — the row count (86). No architecture
> doc changed: the slot-reuse rule for boot self-tests lives at its site (`main.cyr`, above the EXEC / FORK launches and
> `ring3_same_incarnation`), and `process-lifecycle.md` § Identity already carries `proc_epoch`.
>
>
>
> ### 1.57.18 (2026-11-08) — repairs: a working directory, a power query, a terminal's back-pressure, the console as a terminal, readlink / readdir / open / fsync
>
> ✅ **`CHANGELOG.md` [1.57.18]** — new (one section per track, § Breaking, the merge's joins under § Gates, § Closeout
> from the full sweep 83/85). ✅ **`development/state.md`** — the head, `build/agnos` (161 flag builds re-measured) and
> pin rows, the open-issue line. ✅ **`development/roadmap.md`** — the `sit` row rewritten (the kernel keeps the cwd; the
> blocker is the cyrius peer) and the AML `_PSR` / `_BST` evaluator row. ✅ **`development/agnos-userland-abi.md`** — rows
> #1 / #7 / #47 / #58 / #70 / #81 / #97 / #101 / #110 and NEW #112–#115; § 3.2 rewritten (the kernel cwd), § 3.3's
> AO_APPEND next-free bit, § 4.2.1 (the readdir record), § 4.10 (power), § 4.11 (console escapes). ✅ New
> **`architecture/working-directory.md`**; amended **`architecture/blocking-waits.md`** (§ Channel writes, epoll on
> channels, `SC_TIMED`), **`architecture/kernel-image-room.md`** (slots 12–13), **`architecture/overview.md`** (the working
> directory), **`architecture/kernel-font-namespace.md`** (`lseek`#58 on directory fds), **`architecture/zfs.md`**
> (`fsync`#115's scope). ✅ **Eight issues archived** (the seven 2026-11-06 thoth / daimon filings and
> `2026-11-08-readdir-cuts-a-long-name-…`), each Status rewritten first. ⚠ **One filed**:
> `issues/2026-11-08-zfs-write-edgec-empty-bpobj-count-depends-on-the-fixture-build.md` (the sweep's row 8; operator:
> "Ship red, fix in 1.57.19"). ✅ **`CLAUDE.md`** Closeout step 1 — the 1.57.18 tallies (85 rows, check.sh 39/40, sweep
> 83/85).
>
>
>
> ### 1.57.17 (2026-11-04) — repairs: ext2 rename-replace, a terminal's window size, closed-state RST, epoll that waits, the ZFS full lane
>
> ✅ **`CHANGELOG.md` [1.57.17]** — new (one section per track + the merge's SIGWINCH × epoll join + § Gates); [1.57.16]
> § Closeout filled from its stopped sweep. ✅ **`development/state.md`** — the head and `build/agnos` rows (161 flag
> builds re-measured). ✅ **`development/roadmap.md`** — the syscall line (no number minted; the new ops / bits; two cyrius
> peers filed) and five carried OPEN rows (the TCP send window, the 8-slot TCP table, in-core ext2 orphans + extent
> truncation, the held-FIN-slot RST, epoll's watch-list lifetime). ✅ **`development/agnos-userland-abi.md`** — #19 / #20 /
> #21 / #30 / #31 / #57 / #59 / #97 rows. ✅ New **`architecture/ext2-rename-replace-and-orphans.md`**; amended
> **`architecture/blocking-waits.md`** (§ epoll_wait, `WK_EPOLL`), **`architecture/socket-ownership-and-loopback.md`**
> (invariants 9 / 12: loopback can no longer model a silent peer), **`architecture/zfs.md`** and the ZFS write proposal
> (k.137). ✅ **Six issues archived** (`issues/archived/2026-10-28-ext2-rename-…`, `2026-10-30-a-terminal-channel-…`,
> `2026-10-31-a-segment-for-no-connection-…`, `2026-10-31-tcp-send-…`, `2026-11-02-ext2-rename-…-descent-save`,
> `2026-11-04-zfs-write-full-lane-…`), each Status rewritten first; 5 pointers moved (gate 36 OK, 68 pointers).
> `docs/development/issues/` now holds only `archived/`.
>
>
>
> ### 1.57.16 (2026-11-04) — the toolchain step, second half: cyrius 6.7.9 → 6.7.18, kashi 1.3.0, rekha 1.1.2, klug 0.3.2
>
> ✅ **`CHANGELOG.md` [1.57.16]** — new: the pin move, the sibling refs (kashi 1.3.0's one font_data bound), sandhi's
> `math` / `unicode` leaves, the 6.7.10–6.7.18 census, the 2x2 (−15,968 B compiler, bisected to 6.7.14 FE-15 / FE-16),
> the `CYRIUS_DCE=1` measurement, § Closeout; [1.57.15] § Closeout filled from its sweep. ✅ **`development/state.md`** —
> the head, `build/agnos` and Cyrius pin rows. ✅ **`development/roadmap.md`** — the syscall line (ABI gate green at the
> pin), § Dead-code audit (DCE measured, refused by the placeholder gate); trailer 6.7.18. ✅ **`scripts/sweep.sh`** row 1's
> KNOWN RED mark dropped. ✅ **`architecture/kernel-image-room.md`**, **`architecture/kernel-font-namespace.md`**,
> **`development/build.md`**, **`scripts/test.sh`**, **`scripts/build.sh`**, **`tests/sandhi/cyrius.cyml`** — pin / ref /
> DCE notes.
>
>
>
> ### 1.57.15 (2026-11-04) — the toolchain step: cyrius 6.6.20 → 6.7.9, kashi 1.2.0, rekha 1.1.0, klug 0.3.0
>
> ✅ **`CHANGELOG.md` [1.57.15]** — new: the pin move, the sibling refs, the stdlib closure + lock record, the 6.7.x
> migration census, the 2x2 attribution (+608 B, all compiler) and § Closeout. ✅ **`development/state.md`** — the head,
> `build/agnos`, Cyrius pin and Bootloader rows (gnoboot read 0.7.1; the smokes boot `../gnoboot` v0.9.0). ✅
> **`development/roadmap.md`** — the syscall line (the cyrius peers RESOLVED in 6.7.11, after this pin; pointers to cyrius's
> `archived/`), § "Recorded by cyrius 6.7.6" closed DONE; trailer 6.7.9 (`version-bump.sh`). ✅ **`.gitignore`** — the
> tests/*/lib note's "no cyrius.lock is written" corrected for 6.7.x. ✅ **`scripts/sweep.sh`** row 1 comment (the mark
> stays until the pin reaches ≥ 6.7.11; cyrius pointers → `archived/`). ✅ **`scripts/build.sh`** kashi / rekha pin notes.
> ✅ This file's 1.57.13 pointer to the cyrius filings → `archived/`.
>
>
>
> ### 1.57.14 (2026-10-13) — the closeout (release phase): the tallies from a real run
>
> ✅ **`CHANGELOG.md` [1.57.14] § Closeout** — new: the full `sweep.sh` **73/74** (4 workers, 5,453 s, the first full
> sweep on cyrius 6.6.20; row 1 `baseline check.sh` KNOWN RED by design on the ABI gate alone; 0 serial retries, no row
> re-run; 19 firmware VOIDs (`gnoboot: fail @ EBS`) relaunched inside 12 rows, named, two of them inside exec-redirect's
> nested agnsh-smoke; the ZFS write row 5,324 s). It compares the run with 1.57.13's closeout row by row: 69 of the 73
> shared rows the same or faster, the timing-sensitive rows green, three rows slower by firmware VOIDs, and the ZFS
> write row +7.4 %, not attributed. It also records `check.sh` 39/40 and `test.sh --all` 8/8, plain and the binding
> flag build re-measured unchanged (400,872 / 259,560 B), the ktest-smoke and agnsh-smoke boot checkpoints, the version
> verify and the leftovers removed. ✅ **`CLAUDE.md`** closeout step 1: `check.sh` 39/40 at 1.57.14 and the sweep tally
> 73/74 (1.57.13's 72/73 kept as history). ✅ **`development/state.md`**: the Last-refresh line, the Kernel-head row's
> sweep tally (it read "the full sweep is the closeout's"), and the flag-build clause (plain + binding re-measured at
> the closeout). The file stays at 120 lines. No other doc changed. No kernel, script or test changed at the closeout.
>
> ### 1.57.14 (2026-10-13) — the merge: pin + fault + hyg, read together
>
> ✅ **`CHANGELOG.md` [1.57.14]** — one section set per track (the pin move; the fault-path reap; smoke / harness
> hygiene) plus § Changed / Fixed / Gates — the merge. ✅ **`development/state.md`** — the kernel-head row (1.57.14 on
> top, 1.57.13 as the previous head), the `build/agnos` row RE-MEASURED on the merged tree (the pin track left it at
> 1.57.13's numbers, marked pre-move), the aarch64 bullet's release ruling, the last-refresh line.
> ✅ **`development/roadmap.md`** aarch64 row + **`CLAUDE.md`** "Compiles is not boots" + **`.github/workflows/release.yml`**
> (comment only) — ⭐ operator ruling 2026-10-13: a failed aarch64 compile does NOT block a release (`aarch64=absent`, the
> x86_64 release continues) until the port is ready and proven, then CI gates it. ✅ **gate counts consistent**:
> `CLAUDE.md` (Quick Start 40-gate, closeout step 1), `README.md` (40-gate), `build.md` (gate 40, gate 39 = the aarch64
> placeholder row), state.md. ✅ **`development/build.md`** § parallel sweep — the `hostport` group is three rows
> (tcp-listen, tcp-inbound, sandhi-async). ✅ **`scripts/harness/README.md`** — sweep-test's uname chain names
> `agnos_version_str()` and its version oracle, and "Running one" names gate 40's rules for a new harness.
> ✅ **`architecture/process-lifecycle.md`**, **`proposals/2026-10-09-zfs-write.md`** k.136 and `syscall.cyr`'s
> `proc_death_release` / `proc_death_in_handler` comments — the covered-console spill now holds `fs_lock` (they said
> "no `fs_lock` on that path"). ✅ **`scripts/burn/burn-prep.sh`** — the staleness loop's comment records the
> duplicate-row fix.
>
> ### 1.57.14 (2026-10-13) — track: the fault-path reap (ring-3 fault deaths reap out of the exception handler)
>
> ✅ **`architecture/process-lifecycle.md`** — the invariant after INV-L2 (`proc_death_in_handler`: the tick and a
> post-scheduler ring-3 fault owe their reaps; the releases stay keyed on `via=tick`), the death-chain paragraph, the
> DYING-done leave, the limits list (owed work has no bound when every CPU runs syscall-free ring-3 work — now including
> every post-scheduler fault of an orphan or a parent of zombies). ✅ **`proposals/2026-10-09-zfs-write.md`** k.136 —
> the decision, the path table, the gate, the negatives (N-FAULT, N-FREAP, N-ZLOOK, N-FLEAVE). ✅ **`CHANGELOG.md`
> [1.57.14]** — Added (`kstack: fault orphan`) / Fixed (the in-handler reap, `zfs_release_pid`'s lock-free look, the
> DYING-done leave and the 1.57.13 hang it also closes).
>
> ### 1.57.14 (2026-10-13) — track: the cyrius 6.6.6 → 6.6.20 pin move (kashi 1.1.1, rekha 1.0.0, klug 0.2.1)
>
> ✅ **`development/state.md`** § Cyrius pin — 6.6.20, 25 manifests, the siblings, the 2×2's attribution, the declared
> closure (472/472, tests/gpu's source-level io included), the late-initializer refusal, 6.6.9's undefined-call refusal. ✅ **`development/roadmap.md`** —
> § "Recorded by cyrius 6.6.16" and § 6.6.17 DONE (what was acted on), § 6.6.19: the sandhi boot test DONE (NEW `sandhi-async-smoke`), the
> readiness probe a forward row (unslotted), § 6.7.6 marked left for the 6.7.x move; the `Built with` trailer (6.6.20).
> ✅ **`development/build.md`** — the pin line, the placeholder gate's 6.6.9 note, NEW § late-initializer refusal and its
> refused-image path. ✅ **`development/agnos-userland-abi.md`** §O5 — the BSD socket names safe on agnos since 6.6.17;
> the agnos CLI answers version/help only. ✅ **`architecture/kernel-image-room.md`** — `CYRIUS_DCE` declined on
> `kernel;` (6.6.20 REVBE-01); the kashi row 101,248 → 12,656 B. ✅ **`CLAUDE.md`** — the compiler-OK rule (6.6.9+ refuses
> the shape; the gate stays as the belt). ✅ **`CHANGELOG.md`** [1.57.14] — the pin track's Changed / Added / Fixed / Gates.
> ✅ **review fixes (same track)**: `agnos-userland-abi.md` §4.3 + **`development/syscall-additions.md`** row 34 — uname's
> nodename / release name `kernel_hostname_str()` / `agnos_version_str()` (the gvars they named were deleted);
> **`architecture/kernel-font-namespace.md`** Inv. 6 — `REKHA_REF` no longer carries a stale literal (`0.3.8`); state.md's
> `build/agnos` row marked PRE-MOVE until the merge re-measures it; the closure history corrected (`syscalls` → `alloc`
> since 6.6.6 CX-only / 6.6.9 unconditional, `fmt` → `vec` already at 6.6.6, `poison` under `#ifdef`).
>
> ### 1.57.14 (2026-10-13) — smoke / harness hygiene track (the 1.57.13 carried repair)
>
> ✅ **`CLAUDE.md`** — Quick Start "40-gate"; closeout step 1 says 39 gates at 1.57.13, **40** since 1.57.14, and
> describes the 40th (`smoke/harness hygiene`, `scripts/check/smoke-hygiene-check.sh`). ✅ **`README.md`** — the tree
> listing called `check.sh` an "11-point" validation; 40-gate. ✅ **`development/build.md`** § parallel sweep — the
> sibling rule is every smoke's and harness's since 1.57.14 (`_siblings.py` for Python), the three sibling-copy builds,
> gate 40, and the harnesses' sockets through `qsock`. ✅ **`scripts/harness/README.md`** — rows for `_siblings.py`
> (new) and `_qsock.py` (never listed), the agnsh row's `agnsh-verb-test.py` RETIRED (it asserted agnoshi 1.4.2's
> removed in-process verbs), and the `SIBLINGS_ROOT` note under "Running one". ✅ **`CHANGELOG.md`
> [1.57.14]** — Added / Changed / Fixed for the track. `state.md` / `roadmap.md` untouched by this track (the release
> tallies are the closeout's). ✅ Review fix: CHANGELOG / `build.md` / `CLAUDE.md` claimed "every harness binds through
> `qsock`" while six QEMU drivers under `scripts/tool` + `scripts/probe` still bound fixed `/tmp/agnos-*.sock` names
> outside gate 40's walk — the drivers are converted, the walk covers both directories, and the wording names the four
> directories; the harness README / CHANGELOG name where the retired verb test's redirect half lives now.
>
> ### 1.57.13 (2026-10-13) — the repair sweep: five tracks (a64, carry, VTD, sock, tty), merged
>
> #### the closeout (release phase): the tallies from a real run
>
> ✅ **`CHANGELOG.md` [1.57.13] § Closeout** — a new bullet for the release phase: the full `sweep.sh` **72/73** (4 workers,
> 5,110 s; row 1 `baseline check.sh` KNOWN RED by design on the ABI gate alone; 0 serial retries, no row re-run; 23
> firmware VOIDs (`gnoboot: fail @ EBS`) relaunched inside 16 rows, named; the ZFS write row 4,957 s). It also records
> `check.sh` 38/39 and `test.sh --all` 8/8 run after the sweep, plain and the binding flag build re-measured unchanged
> (307,480 / 165,448 B), the ktest-smoke and agnsh-smoke boot checkpoints, and the version verify. The Open bullet's
> inbound-TCP A3 note now says the failure did not recur in the release sweep either. ✅ **`CLAUDE.md`** closeout step 1:
> the sweep tally is 1.57.13's 72/73 (1.57.12's 71/71 kept as history). ✅ **`development/state.md`**: the Last-refresh
> line, the Kernel-head row's tallies (test / sweep), and the flag-build clause (re-measured at the closeout). The file
> stays at 120 lines. No other doc changed; no kernel or script change at the closeout.
>
> #### the merge (the tracks read together)
>
> ✅ **`development/roadmap.md`** — the allocation line: 0–111, next free #112, the ABI gate red BY DESIGN with the three
> cyrius filings (`cyrius/docs/development/issues/archived/2026-10-13-agnos-sys-{sock-send-dl-109,console-mode-110,fd-kind-111}-peer.md` — resolved in cyrius 6.7.11, after agnos 1.57.15's 6.7.9 pin);
> the "VT-d queued invalidation" row SHIPPED (it was the VTD track's "left to the merge"). The aarch64 and `tcsetattr` rows
> came from the a64 / tty tracks. ✅ **`development/state.md`** — Kernel head (1.57.13 repairs; 1.57.12 as previous head),
> `build/agnos` on disk + every flag build re-weighed at the merge, the carried-rows bullet, **0 open issues** (five
> archived). ✅ **`CLAUDE.md`** closeout step 1 — `check.sh` **38/39** (the ABI gate red by design), 73 sweep rows and
> what 1.57.13 added, the KNOWN RED mark on row 1 again. ✅ **`development/build.md`** — the row count (73) and row 1's
> KNOWN RED history. ✅ **`CHANGELOG.md` [1.57.13]** — one section: the intro, the tracks' Added / Changed / Fixed
> combined (their two image lines folded into § Closeout), § Fixed — the merge, § Closeout. ✅ Scripts: `sweep.sh` row 1
> KNOWN RED (reason + the ABI gate's FAIL-line signature); `harness/tty-test.py` through `_qsock` / `SIBLINGS_ROOT`;
> `harness/agnsh-type-test.py`'s stale `agnoshi 1.` marker (a regex now). Also `agnos-userland-abi.md` rows #109–#111 and the
> archived `sock_send` issue point at the filed cyrius peers. ✅ **`architecture/process-lifecycle.md`** — a DYING-done slot is
> live to no liveness test (`lc_dying_done`); the archived console-mode issue's Status — the tick death clears the mode.
> Kernel: `proc.cyr` `lc_dying_done` (+ its users in `syscall.cyr`, `sched.cyr`, `vfs.cyr`), `main.cyr`'s `tick orphan`
> phase (the mode / line checks). The tracks' own "left to the merge" / "open" notes below are closed by this block,
> except the cyrius under-count filing (a64) and the peers themselves, which are cyrius's.
>
> #### track tty: `console_mode`#110, `fd_kind`#111, SIGWINCH (the track wrote no doc-health block; recorded here)
>
> ✅ **`agnos-userland-abi.md`** §3.2 — NEW rows `#110 console_mode` (NOECHO a mode, FLUSH an action, the console's mode
> dying with its holder, the review's decoupling from line ownership) and `#111 fd_kind` (the kind enum; `!= -1` is the
> support probe); `#5` (every console fd reads the cooked line); `#18` / § 4.9 (SIGWINCH to bit-28 signalfd watchers
> only, an inherited signalfd makes a watcher, the real `pause` rationale). ✅ **`architecture/blocking-waits.md`** — the
> keyboard section's mode paragraph. ✅ **`development/roadmap.md`** — the `tcsetattr`/`ioctl` row SHIPPED 1.57.13.
> ✅ Issues `2026-10-12-console-line-discipline-has-no-ring3-control`, `-no-way-to-ask-what-an-fd-is`,
> `-console-grid-changes-without-sigwinch` → `issues/archived/` (Status rewritten first, what each broke).
> ✅ `CHANGELOG.md` [1.57.13] Added / Changed / Fixed. ✅ Scripts: NEW `smoke/tty-smoke.sh` + `harness/tty-test.py`,
> `harness/wait-kbd-test.py` (K6), `build.sh` (`TTY_SELFTEST`), `sweep.sh` (its row).
>
> #### track a64: the aarch64 compile debt cleared, and the gate that does not trust the compiler
>
> ✅ **`CLAUDE.md`** — Quick Start: the aarch64 paragraph is the durable rule only (the compiler's OK is not "every call
> resolved"; run `build.sh --aarch64` after adding a shared name; compiles is not boots) — its counts and history moved to
> `state.md` / CHANGELOG (Core rule; it had also mixed the 1.57.2 SITE count into "17–46 variables"); the Verify line,
> "39-gate", closeout step 1's `check.sh` **39/39** and the 39th gate described.
> ✅ **`state.md`** — the Kernel-head row's aarch64 clause (it still said "debt unchanged (32 fns / 17 vars)" under the
> 1.57.13 head); the aarch64 bullet: compiles + links, the count history with sites vs variables separated, the placeholder
> gate, the x86 physical-layout addresses beside the x86 machine code. (The `32 fns / 17 vars` in this file's 1.57.7 block is that
> release's record — left as history.)
> ✅ **`roadmap.md`** — the aarch64 row: CLEARED, the gate WIRED (was "proposal, not wired"), the x86 physical-layout item
> added to the 1.6x starting list, the count history corrected; the 6.6.16 aarch64 row marked cleared; the OPEN intro.
> ✅ **`architecture/kernel-image-room.md`** + **`proposals/2026-10-09-zfs-write.md`** k.74 (h) — "does not link today"
> annotated: it links since 1.57.13, still no `room_init`, so the poison note stands.
> ✅ **`CHANGELOG.md` [1.57.13]** — Changed: `placeholder-check.sh` (wired: build.sh, test.sh, check.sh gate 39,
> release.yml) and the `test.sh` fourth check (its fail-open first version); `release.yml` `compiled`. Fixed: the compile
> debt (72 fns + 17 vars), the cycc under-count, the `proc_slot_release_unborn` stub, the duplicate `sched_active`.
> ✅ **`development/build.md`** — the placeholder gate (after every build; the refused-image paths) and its build outputs.
> ✅ Scripts: NEW `scripts/check/placeholder-check.sh`; `build.sh` (x86 compile stderr captured + replayed; the gate after
> every build), `test.sh`, `check.sh` (gate 39), `.github/workflows/release.yml`. Kernel: `arch/aarch64/stubs.cyr` only
> (+ a comment in `core/room.cyr`); x86_64 images byte-identical to the seed.
> ⚠ Open: the cyrius under-count filing is owed (`cyrius/docs/development/issues/`); the merge must re-run
> `build.sh --aarch64` after other tracks add shared names (the build now refuses a hole by itself).
>
> #### repair sweep, the 1.57.12 carry-overs (track `carry`)
>
> ✅ **`architecture/process-lifecycle.md`** — INV-L2 (the tick path takes no `fs_lock`, no heap lock and reaps
> nothing — pmm only through `shm_free`'s 2 MB release; the owed reaps, their two drain points, the trylock, the
> non-preemptible drain, the DYING pipe-end skip, the gate), the D-31 paragraph (a tick death's zombies become DYING and
> are owed), Limits.
> ✅ **`proposals/2026-10-09-zfs-write.md`** — k.135 (k.132 (3) closed; the doom / naad / `sun_path` harness repairs).
> ✅ **`development/roadmap.md`** — the sync-thread row loses its tick-orphan half (fixed 1.57.13).
> ✅ **`development/build.md`** — worker copies: the sibling roots default through `SIBLINGS_ROOT`, the `sun_path` rule
> (`smoke_qsock` / `_qsock.py`); the `naad` group key no longer marks a sibling write.
> ✅ **`CHANGELOG.md`** — 1.57.13 Added / Changed / Fixed for this track.
>
> #### repair sweep, track VTD: VT-d queued invalidation
>
> ✅ **`architecture/dma-cpu-pointers.md`** § "VT-d: the grant model" — the Bring-up bullet (the drained QIE-off), a NEW
> Invalidation bullet (the queue whenever ECAP.QI is set, its two pages under this doc's rule, IQE / ITE / ICE, the dead
> state, the register fallback, VER ≥ 6 only on the register path), the Reporting lines, and the gate's queue / AR half
> with the measured RED mutants. ✅ **`build.md`** — `VTD_SELFTEST` (arm D, boot AR), NEW `VTD_REGISTER_INV` row.
> ✅ **`CHANGELOG.md` 1.57.13** — Added / Changed / Fixed. ✅ **Issue `2026-09-26-vt-d-queued-invalidation`** — Status
> rewritten (RESOLVED 1.57.13, the evidence, what it broke), archived. ⚠ **Left to the 1.57.13 merge**: `roadmap.md`'s
> "VT-d queued invalidation" Active row, `state.md`'s open-issue count and its "after 1.57.10" carried list.
> ✅ **The track's review** (same cut): `dma-cpu-pointers.md` gains the "own memory is never granted" bullet, the STALLED
> state and lock-free telling in the Invalidation bullet, the own-structures / ` stall=` report lines and the four-boot
> gate with its measured RED; its old "Neither is GRANTED" line is corrected. The archived issue's Status header, its
> Decisions paragraph (the same wrong claim) and a NEW § Review follow-up; `build.md` (arms E / F, boot BR); CHANGELOG.
>
> #### repair sweep, track sock: `sock_send_dl`#109 (a caller ceiling on `#48`)
>
> ✅ **`agnos-userland-abi.md` §3.2** — NEW row `#109 sock_send_dl` (the ceiling's rule, `0` = `#48`, `< 0` = no wait,
> why a ceiling and not a per-progress bound, the probe, the pending cyrius peer); row `#48` points at it. The "next
> free number" line (`roadmap.md` :14) is NOT touched here — the merge moves it with the cyrius peer issue;
> `syscall-additions.md` records no mints (its 0–42 surface is historical). ✅ **`architecture/blocking-waits.md`** § Network waits — `#109` among the canonical waits, its
> ceiling in "Deadlines are computed once", the ABORT line; "the four arms" → "the arms". ✅
> **`architecture/net-concurrency.md`** — `#47/#48/#109` block on `WK_TCP|cid`. ✅
> **`architecture/socket-ownership-and-loopback.md`** — `#109` among the owned arms (its gate named). ✅ Issue
> `2026-10-02-sock-send-ignores-the-caller-deadline.md` → `issues/archived/` (Status rewritten first: resolution,
> version, evidence, what the change was checked against). ✅ `CHANGELOG.md` [1.57.13] Added (three entries) + Fixed
> (#48's D6 after a partial ACK consumed before the wait arms). ✅ **`blocking-waits.md`** (review fix) — `tcp_block`
> takes `una`; a partial ACK is a wake condition the post-arm re-check sees (`tcp: d6part`, `tcp: dlpart`). ✅ Scripts:
> NEW `smoke/sock-send-dl-smoke.sh`, `sweep.sh` (its row); `smoke/tcp-smoke.sh` (+ dlpart, d6part). ⚠ Open: the cyrius peer (`SYS_SOCK_SEND_DL`) — the ABI gate
> reads kernel 109 against cyrius 108 until it lands.
>
> ### 1.57.12 (2026-10-13) — B12, the closeout gates: the tallies filled
>
> ✅ **`proposals/2026-10-09-zfs-write.md`** — status **B0–B12 BUILT, B12 DONE**; § g's B12 re-weigh table (seven flag
> builds, every figure equal to the merge's); § h's B12 row and its new gate record (flag builds, check / test, the
> sweep row by row, the boot checkpoints, the version verify); § i.4's NEW "(B12) the mutation table" (74 rows + the
> M1–M11 map + what stays unproven); NEW **k.134** — the sweep's 1500 s row ceiling against the ≈ 83 min ZFS write row.
> ✅ **`CHANGELOG.md` 1.57.12** — Fixed: k.134 (`sweep.sh` `sweep_row_ceiling`, a smoke's `# sweep-row-timeout:`);
> Closeout: the flag builds re-measured, the sweep 71/71 with what each non-first-attempt row was, the mutation proof's
> summary, CLAUDE.md's dead checkpoint corrected.
> ✅ **`CLAUDE.md`** — closeout step 1's sweep tally (71/71 and how the four non-first-attempt rows passed); step 2 and
> work-loop step 5 no longer name `Memory isolation: PASS` (no kernel has printed it since its test left `main.cyr` on
> 2026-05-15) and name the checkpoints that exist with the gate requiring each.
> ✅ **`state.md`** — the Kernel-head row's sweep tally; the `build/agnos` row's flag builds marked as B12's re-measure
> (no placeholder left). ✅ **`build.md`** — the `SWEEP_ROW_TIMEOUT` row names the per-smoke declaration (k.134).
> ✅ Scripts: `sweep.sh` (k.134), `smoke/zfs-write-smoke.sh` (declares 7200 s). No kernel source changed.
> ⚠ Open, harness: a worker copy's QEMU monitor socket path exceeds `sun_path` for `hid-mouse-deferred` and `pipeline`
> (VOID in parallel, green on the serial retry — as at 1.57.11); `doom` / `naad-ring3` need `DOOM_ROOT` / `NAAD_ROOT`
> from a worktree (`SIBLINGS_ROOT` is not read by either).
>
> ### 1.57.12 (2026-10-13) — B12, the closeout docs: the ZFS write path written up for release
>
> ✅ **`architecture/zfs-read-only.md` → `architecture/zfs.md`** ("ZFS — the invariants", read and write; section
> numbers kept). Title and intro for both halves; § 7 rewritten from the pre-write checklist into the write path's rules
> in one place (G1, the commit order and its two flushes, allocation before any write, the durability points, the
> TXG_DEFER_SIZE window and the ghosts, kills, refusals at admission, bounded logs, the hold, the refusal list's pointer,
> why the block cache needs no invalidation); § 3's "the write path must change this" answered. Every pointer in this
> repo moved (the spec × 19, this ledger × 9, roadmap, state, ABI, the 1.57.11 CHANGELOG entry, two `zfs_write.cyr`
> comments); the B12 row and the rename record keep the old name. Sibling pointers NOT edited (agnosticos
> `prior-art/zfs-write-prior-art.md` :35 and :678 — :35 names the 1.57.11 file as it was).
> ✅ **`CHANGELOG.md` 1.57.12** — title and the operator-rulings preamble; Added: the write path (verbs, the commit,
> space and accounting, kills and the drain, snapshotted datasets, log hygiene, policy B, the deferral release, the
> windowed hold, UTF-8 names, every refusal by name, the OpenZFS oracle and the host audits h1–h9, the gates); Changed:
> the doc rename, the mount line, `statfs`'s `f_bavail`, the two ZFS sweep rows, the aarch64 stubs, `build.md`; Fixed:
> the reader's gang-copy verification (k.120), `sync`#12's unlocked `ext2_sync` (k.129 (a)), and the writer's own
> defects found by its gates and reviews, one line each; the BSP section's "final tree" figures relabelled as the
> tree at bite B2 (the final ones are the Closeout's); NEW Closeout (2,754,592 B, LOAD end `0x3b06c0`, 325,952 B
> under gate 34, every flag build; check.sh 38/38; the sweep tally and the § i.4 mutation proof left for the sweep
> phase; the dead-code audit WAIVED by the standing rule; what stays open).
> ✅ **`agnos-userland-abi.md`** § 3.6 — heading; the pointer to `zfs.md` § 7; `write`#1's hold figures (k.126's, the
> windows, other CPUs wait) and the never-dropped pending txg; `close`#6's answer after a failed release (0) and
> `SEEK_END`'s -1; `stat`#33 commits first and answers -1 on a failed commit; `readlink`#70 / `getdents` / `readdir`
> commit only an aged txg; `statfs`'s -1; `unlink`'s "freed for the boot" → the TXG_DEFER_SIZE window.
> ✅ **`roadmap.md`** — the ZFS section: the write path shipped (row removed, the intro names it), three follow-on rows
> (the ownership lock; the sync thread and the tick-killed orphan; what stays refused), the zstd / snapshots rows
> brought current; the dead-code row WAIVED until the rewrite; the iron-burn row gains 1.57.12's ZFS write + ROOM.
> ✅ **`state.md`** — the Kernel-head row is 1.57.12's (it still described 1.57.11's reader under the 1.57.12 head) and the
> `build/agnos` row the merged tree's measurements (the sweep's re-measure and tally marked to be filled); 120 lines.
> ✅ **`CLAUDE.md`** closeout step 1 — check.sh 38/38 with gate 38 described, gate 37's 2,332 cases, 71 sweep rows and the
> five 1.57.12 added (ktest, gpt-geometry, zfs write, klug spill ×2), the sweep tally left for the sweep; step 3 — the
> dead-code audit WAIVED by the standing rule until the rewrite.
> ✅ **`build.md`** — `ZFS_WRITE_SELFTEST` and `ZFS_WRITE_OPS` rows (they lived only in `build.sh`'s comment, which said
> the op list was B2's ub-only commit — current now too). `sweep.sh`'s ZFS write row label names what it runs.
> ✅ **`proposals/2026-10-09-zfs-write.md`** — status BUILT (B0–B11, B12 docs done; the sweep phase closes it); § h's B12
> row "as built"; k.74 (e) points at the kashi issue below.
> ✅ Sibling (the one write allowed): kashi `docs/development/issues/2026-10-13-font-arrays-declared-u64-for-byte-tables.md`
> (NEW; k.74 (e)).
>
> ### 1.57.12 (2026-10-13) — ZFS write, bites B10 (log hygiene) and B11 (policy B), and the two-track merge
>
> ✅ **`architecture/zfs.md`** — NEW § 16 (B10: the flush's delta before T allocates, U before destroy, how
> many flush, hygiene's own room, the ghosts, the flushed histogram, the 10 MiB writer area, the drain, MOS gangs, a
> gang header copy against DVA[0]'s identity) and NEW § 17 (B11: policy B and its hooks, a continued txg never dropped,
> the deferral window's release, the commit's hold windowed, the crash cut, UTF-8 names); the gates paragraph (B10's
> hygiene checks, B11's ops and cut lanes, the merge's ghost bound). Both tracks wrote "§ 16": B11's is § 17 since the
> merge, its two pointers moved. The merge's own: the ghost bullet (made only inside the window, retired by the
> release, ≤ 3), the hold bullet (the publish's tail), the cut bullet (a flush cut mid-way).
> ✅ **`agnos-userland-abi.md`** § 3.6 — B10's unlink#30 drain; B11's policy B (`write`#1 durable at close / sync / exit
> / an observation), `close`#6 / `sync`#12 answers, UTF-8 names, ring-3 clauses 156–161.
> ✅ **`proposals/2026-10-09-zfs-write.md`** — status; § c.2 / c.5 "(B10, as built)" and B11's § b.2 / b.3 notes; § g's
> table (B10's two rows, B11's, the merge's) and the measurements after B10, its review, B11, its review and the
> MERGE; § h's B10 / B11 rows, gate and review records and the merge record; § i.1 / i.2 (B10, B11); § k: B10
> k.108–k.123, B11 k.124–k.132 (both tracks numbered from 108 — B11's renumbered at the merge, every cross-reference
> with them), the merge's k.133.
> ✅ `zfs-write-smoke.sh` (B10's drains / hygiene checks and B11's ops / cut lanes in one list; every read through
> `slog`; the ghost bound; the cut lanes' hygiene line), `zfs-smoke.sh`, `zfs-fixture.sh` / `zfs-fixture-guest.sh`
> (VERIFY half only: B10's A3y + host log count, B11's `--cut-labels`; RECIPE 8 unchanged, key
> `r8-4ee74703473a-c579a04a`), `zfs-ring3-test.py` and `tests/zfs/zfsx.cyr` (B11's clauses 156–161, `RING3_TXGS` 44),
> the host oracles (`zfs-wms-check.py` B10's replay of flushes / destroys; `zfs-room-check.py` B10's `--log` and B11's
> window, together; `zfs-image-audit.py` `--cut-labels`; `zfs-sa-check.py`, `zfs-hole-check.py`), gate 37's vectors
> (B11's UTF-8 classes). `state.md`'s `build/agnos` row (the merged headroom).
>
> ### 1.57.12 (2026-10-12) — ZFS write, bites B8 (fat ZAP) and B9 (snapshotted datasets), and the three-track merge
>
> ✅ **`architecture/zfs.md`** — NEW § 14 (fat ZAPs: the four resolvers, the kill-list switch, no swallowed
> failure, accounting shaped at admission, the RDRAND salt) and NEW § 15 (snapshotted datasets: never freed, the
> committed deadlist, the per-entry budget and path prediction, branch B's TXG_INITIAL condition, the refusals); § 10's
> refusal bullets; the gates paragraph (h9, the deadlist checks). The two tracks each wrote "§ 14": B9's is § 15 since
> the merge, its references moved.
> ✅ **`agnos-userland-abi.md`** — the ZFS write-path status (B8 directories of any size, B9 snapshotted datasets and
> livelist-free clones), `open`#7's create rules (fat parents, the 2^22-entry switch bound) and the truncation's
> deadlist judgement, the B9 refusals, the ring-3 gate's clauses (B8 124 / 126 / 128 / 148–149, B9 150–155).
> ✅ **`proposals/2026-10-09-zfs-write.md`** — status; § a / § e / § f / § i "(B8, as built)" and "(B9, as built)"; § g's
> measurements after B8, its review, B9, its review and the MERGE; § h's B8 / B9 rows and gate / review records; § j's
> standing rule (ROOM's and B8's notes made one); § k: ROOM k.74, B8 k.75–k.90, B9 k.91–k.106 (each track had numbered
> from 74 — renumbered at the merge, every cross-reference with them), the merge's k.107.
> ✅ `zfs-fixture.sh` / `zfs-fixture-guest.sh` RECIPE 8 = one RECIPE 7 (B8's `fz`, B9's `snap2`, spread, `.snaps`) + B9's
> 8 (`edge` / `edgec`); `zfs-write-smoke.sh`, `zfs-smoke.sh`, `zfs-ring3-test.py` (RING3_TXGS 35, 28 refusals),
> `tests/zfs/zfsx.cyr` (B9's clauses renumbered past B8's), the host oracles (`zfs-fatzap.py`, `zfs-fatzap-check.py`,
> `zfs-fz-ops.py`; `zfs-damage.py`'s `BP.gbirth`, `zfs-uacct-check.py`'s `dl_check`, `zfs-wms-check.py`'s
> `owned_allocated`). The merge's own (k.107): `zfs-image-audit.py` h3's `--min-txgs` capped at the ring's slots, the
> recipe's edgec `touch` (deterministic dnode-block births), `state.md`'s `build/agnos` row (the merged headroom).
>
> ### 1.57.12 (2026-10-12) — ROOM: eleven module arrays leave the image for a boot carve-out (grow before refactor)
>
> ✅ **NEW `architecture/kernel-image-room.md`** — the invariant (moved arrays are poison pointers into one 2 MB direct-map
> carve-out, `core/room.cyr`), the prior art (Linux `setup_log_buf` / memblock / `LIST_POISON`, FreeBSD `msgbufp` via
> `PHYS_TO_DMAP`, seL4, vidya), the mechanism, the klug early ring, the CR3 audit, what moved / what stayed and why, the
> headroom table, how to move one more, the gates, the mutation record.
> ✅ **`CLAUDE.md`** — the image-bound note: grow the room before anything else; where the moved bulk lives; how to add more.
> ✅ **`architecture/dma-cpu-pointers.md`** (the room is CPU-only memory, its `dmash: room` arm) ·
> **`architecture/kernel-stacks-and-preemption.md`** § Region 1 (room is made by moving bulk; no stack in the room).
> ✅ **`proposals/2026-10-09-zfs-write.md`** — § g "ROOM (2026-10-12)" (before / after headroom, every flag build), § j (the
> standing rule supersedes D12's "stops and reports"), k.74 (defects found on the way, the open questions).
> ✅ `image-layout-check.sh` header (10) and the stale pre-shim count in (8); `agnsh-smoke.sh`, `dma-shadow-smoke.sh`,
> `qemu-dwell.sh` (`SMOKE_INVARIANT_DENY`) headers. `CHANGELOG.md` 1.57.12 § Changed (ROOM) and § Fixed (the CPL0 #PF line).
> ✅ **The ROOM review (seven findings, all taken)** — `kernel-image-room.md`: § When (`room_init` after `fb_shadow_init`),
> § Where, mechanism 6 (by name on a CPU dereference only; ext2's `p > 0`), the klug section (QEMU measured, iron
> unmeasured; the klug-spill rows), NEW § The KEEP_GNOBOOT build (booted once; pre-existing no-mount), NEW § ext2's
> direct DMA (no write caller since the room), the gates, headroom after the review. `CLAUDE.md` image-bound note: the
> counts moved out (rule and mechanism stay). `state.md` `build/agnos` row: the ROOM numbers. Spec § g ROOM row and
> § k.74 (i)–(o). `image-layout-check.sh` (10) header (the new order), `klug-spill-smoke.sh` (VOID retry, the moved
> ring), `sweep.sh` (two klug-spill rows). `CHANGELOG.md` 1.57.12 ROOM entry.
> ✅ **The second ROOM review (six findings, all taken)** — `kernel-image-room.md`: § Where (the whole-bitmap fallback),
> mechanism 7 / 8 (the halt's new text; the boot line's declared vs page-rounded bytes), § The KEEP_GNOBOOT build (a
> widened room there), the headroom table (a column after the second review), the gates (build.sh refuses a plain
> contract FAIL; `smoke_require_image`'s `layout=`; the deny list applied by 31 of 67 rows), mutation rows N1a–N6.
> `build.md` (the image guard's plain path, `agnos.flags`' `layout=`). `CLAUDE.md` image-bound note (build.sh refuses a
> plain contract FAIL too). `state.md` `build/agnos` row (the per-build gains, after the second review). Spec § g, § j,
> k.74 (a) (the deny-list claim), k.74 (p)–(v). `CHANGELOG.md` 1.57.12 ROOM entry and § Fixed.
>
> ### 1.57.12 (2026-10-12) — ZFS write, the B7 review (5 findings, all fixed; k.70 found on the way)
>
> ✅ **`agnos-userland-abi.md` §3.6** — `rename`#31 / `link`#32: a NEW name with a NUL byte, or non-ASCII on a `utf8only`
> dataset, is -1; every ZFS path operand is copied once; a directory fd's `getdents` -1 once its directory is on the
> DELETE_QUEUE.
> ✅ **`architecture/zfs.md`** — § 10's refusal bullets current (gang / dedup / clone kills defer since B7);
> § 13: `zfs_fd_live`, `zfs_wname`, `zfs_upath`.
> ✅ **`proposals/2026-10-09-zfs-write.md`** — § a.3 two rows; § e.2, § f.4, § f.5 "(B7 review)"; § g's re-weigh after the
> review; § h's B7 review record; new k.70–k.73.
> ✅ `zfs-fixture.sh` RECIPE 6 (ashift9's `xd.txt`, an xattr directory); the guest's `ds_check` / A5 (k.72); the ring-3
> harness's clauses 146–147.
>
> ### 1.57.12 (2026-10-11) — ZFS write, bite B7: unlink / rmdir / rename / link
>
> ✅ **`agnos-userland-abi.md`** — §3.2 rows 30 / 31 / 32 and §3.1 `rmdir` gain ZFS; §3.6: new rows `unlink`#30,
> `rmdir`#10, `rename`#31, `link`#32 (one txg each, the named refusals: EXDEV, EPERM, ENOTEMPTY, ENOTDIR, EINVAL, the
> grafts and virtual directories, IMMUTABLE / APPENDONLY / NOUNLINK), `read`'s D11 note (an fd across an unlink answers
> -1), gang / dedup writes no longer refused (their kills defer to `free_bpobj`), the refusal-log list.
> ✅ **`architecture/zfs.md`** — NEW § 13 (removals: the kill list frees an object, one `zfs_wd_defer`, object
> numbers come back and the fd notices, PARENT never repaired, grafts judged on the resolver's canonical path, and the
> space map histograms a txg lowers — k.68); § Gates (B7's oracle, h6's histogram rule).
> ✅ **`proposals/2026-10-09-zfs-write.md`** — the status header; § e.2 / f.2 / f.4 / f.5 "(B7, as built)"; § e.4's
> histogram premise CORRECTED (OpenZFS's drift is downward only); § g's B7 re-weigh (RING3_SELFTEST 67,808 B binding);
> § h's B7 row and gate record; k.10 / k.41 / k.50 / k.54 answered, k.64 extended (`full`'s order), new k.62–k.69.
> ✅ Host oracles' headers (`zfs-wms-check.py`, `zfs-image-audit.py` h6) name the histogram rule; `zfs-damage.py`'s
> zero-u header names the three-metaslab fallback (k.69).
>
> ### 1.57.12 (2026-10-11) — ZFS write, the B6 review (7 findings, all fixed)
>
> ✅ **`agnos-userland-abi.md`** — §3.1 `open`#7: a relative name of 255+ bytes is -1 (it was truncated to 254 and
> opened); §3.2 `symlink`#63: a target holding a NUL is -1 (ext2 and ZFS); §3.6 `open`#7 / `symlink`#63 rows: the
> `large_microzap` and grown-objset refusals, object / project quotas only once accounting is COMPLETE, and the
> console's `zfs: <verb> refused (<why>)` line.
> ✅ **`architecture/zfs.md`** § 12 — PROJID vs an objset OpenZFS grows in memory, `acl_trivial_access_masks`,
> `zfs_wc_trivok`, every failed `AO_CREAT` lookup through `zfs_wcreate`, the `large_microzap` pre-check, the refusal log.
> ✅ **`proposals/2026-10-09-zfs-write.md`** — § a.3 three rows + two notes, § e.3, § f.1 (PROJID rule, ACL masks), § g
> (after the B6 review), § h (the B6 review record), § i.1 / § i.5 (the ring-3 form), k.2 / k.51 / k.55 updated, new
> k.57–k.60.
> ✅ **`CHANGELOG.md`** [1.57.12] Fixed — the relative-name truncation, the NUL symlink target, the image-layout gate's
> prologue-anchored frame scan.
>
> ### 1.57.12 (2026-10-11) — ZFS write, bite B6: create / mkdir / symlink
>
> ✅ **`agnos-userland-abi.md` §3.6** — retitled (creates since B6); `open`#7's `AO_CREAT` now creates (mode `0100644`, its
> own txg, never through a final symlink, a new file not truncated, the named refusals) and `AO_TRUNC` without write
> access truncates (design § k.44, DECIDED); new rows `mkdir`#9 and `symlink`#63 (1..144-byte targets, a dataset that
> already holds the symlink layout); `rmdir` / `unlink` / `rename` / `link` B7. §3.1 `mkdir` and §3.2 `symlink`#63 gain ZFS.
> ✅ **`architecture/zfs.md`** — NEW § 12 (creates: the new object accounted by the commit's diff, first-fit
> object reuse and GEN, the dataset's REGISTRY / LAYOUTS decide the bonus, the final component never followed); § Gates.
> ✅ **`proposals/2026-10-09-zfs-write.md`** — the status header; § a.3 three B6 rows; § f.1 / f.2 "(B6, as built)"; § h's
> B6 row and gate record; § k.2 ANSWERED (the fixtures' REGISTRY, LAYOUTS, flags, ACLs, modes), k.44 DECIDED, new B7
> questions.
>
> ### 1.57.12 (2026-10-11) — ZFS write, the B5 review (9 findings, all fixed)
>
> ✅ **`agnos-userland-abi.md` §3.6** — `open`#7's `AO_TRUNC` (several txgs with `fs_lock` released between them; every
> block judged before the first, a later txg's failure leaves the file partly freed, SIZE unchanged); `write`#1 (ENOSPC
> also at the metaslabs agnos allocates in; EDQUOT also at user / group / project quotas; the hold is ONE commit — the
> lock released between txgs, the fd re-checked; the calling CPU IF=0 throughout); `statfs`#103's `f_bavail` (the
> writer's room on an rw pool, OpenZFS's slop on a read-only one — § a.4's delta, finally made).
> ✅ **`architecture/zfs.md` § 11** — the lock held for one commit (the reserved fd slot of a truncating
> open), "nothing may fail inside a commit that an op could have refused" (the extent list, log T's size, user data
> charged before dirtying, the allocator's room, the pre-scan), quotas enforced, h8's new rules.
> ✅ **`proposals/2026-10-09-zfs-write.md`** — § a.3 two rows (the allocator's room, user / group / project quotas); § h
> the B5 review record; § k.8 (the commit hold re-measured without the op list's own console output), k.28 / k.40 /
> k.43 (what failed, the fixes, on disk), k.45–k.49 new.
>
> ### 1.57.12 (2026-10-11) — ZFS write, bite B5: file data
>
> ✅ **`agnos-userland-abi.md` §3.6** — retitled (read-write since 1.57.12); the header names the write gate and what each
> bite adds; `open`#7 (`AO_WRONLY` / `AO_RDWR` / `AO_TRUNC` / `AO_CREAT` on an existing file / `AO_EXCL` before
> `AO_TRUNC`; `AO_APPEND` unhonoured), `read` / `lseek` (the SA size on every op, the generation check), `write`#1 (one txg
> per call, durable at return until B11, short at ENOSPC / EDQUOT, the named -1s), `stat`, the namespace verbs (B6 / B7),
> `sync`#12, the write refusals and the gates rows.
> ✅ **`architecture/zfs.md`** — NEW § 11 (file data: the fd carries the generation, policy A in the syscall,
> deferred kills in the data arena's upper half, read-on-partial only, hole births + h8); § Gates.
> ✅ **`proposals/2026-10-09-zfs-write.md`** — the status header (it still said "pre-code"); § g's B5 re-weigh; § h's B5 row
> and gate record (builds, smokes, hold times, the four negative proofs, the `wr@u0` forge fix); § i.1 / i.2 (h8) / i.5;
> § k.12 / k.28 / k.31 / k.32 / k.36 answered or measured, k.38–k.44 new.
> ⚠ CHANGELOG / roadmap / state carry the 1.57.12 write path at the B12 closeout, as the earlier bites did.
>
> ### 1.57.12 (2026-10-10) — the BSP stacks leave region 1 (operator: make room for the ZFS write path)
>
> ✅ **Region-1 layout, every site** (again — the bound is now `0x400000`, the top of region 1): `CLAUDE.md` (the image-wall
> note; closeout step 1's gate-34 label and grant), `architecture/kernel-stacks-and-preemption.md` (§ Region 1 rewritten:
> the `.bss` boot stack, the RSP0 slot, the alternatives weighed, the depth and the boot evidence; the region-7 table's
> slot 0), `architecture/kernel-font-namespace.md` (a 1.57.12 pointer — its 1.57.7 narrative stays as history),
> `build.md` (`KSTACK_HW` now paints the BSP stack; the image-layout guard), `state.md` (the size row's gate note),
> `roadmap.md` (dead-code and iron-burn rows), the gate/smoke comments (`check.sh`, `sweep.sh`, `test.sh`, `build.sh`,
> `ci.yml`, `release.yml`, `agnsh-smoke.sh`, `ap-stack-smoke.sh`, `qemu-dwell.sh`, `rbp-repro.sh`) and every kernel
> comment that named the old windows or the deleted legacy multiboot1 shim. `CHANGELOG.md` 1.57.12 § Changed.
> ✅ **The review pass** — the boot stack's red zone (`kernel-stacks-and-preemption.md` § Region 1, `build.md`'s
> `KSTACK_HW` row, the `CLAUDE.md` image-wall note), the pre-shim enum stores (the `CLAUDE.md` boot-shim bullet and
> `agnos.cyr`'s include comment said the shim was the first code emitted; the image says otherwise — now gate 34 (8)),
> the iron trade (the image span's allocatability; `roadmap.md`'s iron row) and the KASLR re-derivation list
> (`kernel-stacks-and-preemption.md`, `proposals/2026-05-11-kaslr-scope.md` addendum).
> ✅ **Three pre-existing defects (CHANGELOG 1.57.12 § Fixed)** — `kernel-stacks-and-preemption.md` § Region 7 (no frame
> may step over a guard page; gate 34 (9)), its red-zone paragraph and `proc.cyr`'s (largest frame 2,176 B, not 5,152);
> `build.md`'s `KTEST` row (the rebuilt boot self-tests, the restored NVMe round-trips, `KTEST=1 sh scripts/ktest.sh`
> 372/372); `ktest.sh`'s header (the test initrd exists only in a KTEST build — why plain runs 367/370).
> ✅ **The review follow-ups (CHANGELOG 1.57.12 § Fixed, six bullets)** — `build.md` (`KTEST`, `AHCI_RW_DEMO`, `MSC_RW_DEMO`
> rows: the write self-tests restore and write outside the GPT; the `ktest.sh` row: what it now scores, `KTEST_SMP`),
> `kernel-stacks-and-preemption.md` § Region 7 (kthread pool slots are recycled), `build.sh`'s `AHCI_RW_DEMO` help,
> the new `ktest-smoke.sh` / `gpt-geometry-smoke.sh` headers and their `sweep.sh` rows, `image-layout-check.sh`'s
> Shipped record and the CHANGELOG BSP numbers (re-measured on the final tree; the BSP-step figures kept, labelled).
> ✅ **The second review's five minors (M1–M5)** — `kernel-stacks-and-preemption.md` § Region 7 (a kthread is retired
> by itself or through `kthread_retire`, under `sched_lock`), the GPT and kthread-slot bullets of CHANGELOG 1.57.12
> § Fixed, `gpt-geometry-smoke.sh`'s header (lanes bad-primary / big / many), `gpt-image.py`'s usage (`damage`,
> `--fill`, `expect` now models `gpt_init`), and the size figures (CHANGELOG § Changed table, `image-layout-check.sh`'s
> Shipped record) re-measured.
>
> ### 1.57.11 (2026-10-09) — read-only ZFS (operator: read now, write 1.57.12)
>
> ✅ **`CHANGELOG.md` 1.57.11** — Added (read-only ZFS, the `/mnt/zfs` syscall surface, the OpenZFS fixture oracle, the
> three gates), Changed (the BSP stack move; `mountlist` backend 4; the aarch64 ZFS stubs; sweep row 1's stale known-red
> mark removed), Closeout (2,621,208 B; LOAD end `0x38fdb8`; `check.sh` 37/37, `sweep.sh` 66/66).
>
> ✅ **`CLAUDE.md`** closeout step 1 — 37 gates (gate 37 described), 66 sweep rows, no known-red row; gate 34's bound and
> the weighed-size grant re-stated (`0x3D0000`, `0x260000`).
>
> ✅ **NEW: `architecture/zfs.md`** (then `zfs-read-only.md`; renamed at 1.57.12) — single walker, the 6 MiB area, the block-cache identity key, checksum word
> order, the graft namespace, the refusals, and what the 1.57.12 write path must change first.
>
> ✅ **`agnos-userland-abi.md`** — NEW §3.6 (the ZFS mount contract on existing rows); `#104` backend 4; `#101`'s cursor is
> opaque on ZFS; §3.5's `mountlist` note no longer claims ids > 3 are refused.
>
> ✅ **Region-1 layout, every site**: `CLAUDE.md` (the image-wall note), `architecture/kernel-stacks-and-preemption.md`
> (Region 1 table), `build.md`, `state.md`, `roadmap.md` (new "ZFS" section; rekha / dead-code / iron-burn rows), the
> gate and smoke comments (`check.sh`, `sweep.sh`, `test.sh`, `ci.yml`, `release.yml`, `agnsh-smoke.sh`, `qemu-dwell.sh`).
> ⚠ `architecture/kernel-font-namespace.md` still narrates the 1.57.7 layout as history — accurate for its time, not updated.
>
> ✅ **agnosticos `prior-art/zfs-prior-art.md`** (NEW, + its README row). Sibling: crab
> `2026-10-09-mountlist-backend-4-zfs-shows-unknown` (cosmetic: the VOLUMES label for backend 4).
>
> ### 1.57.10 (2026-09-26) — three issues; three parallel steps, each from a prior-art note
>
> ✅ **`CHANGELOG.md` 1.57.10** — Changed (AHCI bounce; VT-d grant replay + CM invalidation + the seven iommu.cyr fixes; the
> harness backlog), Added (check.sh gate 36, known-red sweep rows, `VTD_SELFTEST` / vtd-smoke, the AHCI `bounce` arm), Closeout
> (2,522,456 B; LOAD end `0x377bf8`), each change with its prior-art citation.
>
> ✅ **`state.md`**, **`roadmap.md`** (section "After 1.57.10": queued invalidation, the grant-model follow-ons, the 21 s recovery
> `run`, doc-health's pointers), **`CLAUDE.md`** (36 gates, gate 36 described, 64 sweep rows, known-red row 1).
>
> ✅ **Issues** — three archived with rewritten Status headers and Resolution blocks; `2026-09-26-vt-d-queued-invalidation` filed
> by the VTD step. Sibling: aethersafha `2026-09-26-agnos-build-fails-kavach-o-nofollow`. agnoshi 2.0.3 / kriya 1.7.1 closed
> 1.57.9's sibling filings.
>
> ⚠ **This ledger is excluded from gate 36** until its five old pointers (lines naming cyrius issues without `cyrius/`, and two
> archived agnos issues) are rewritten.
>
> ### 1.57.9 (2026-09-26) — six issues + two operator asks; every step began with a prior-art note
>
> ✅ **`CHANGELOG.md` 1.57.9** — Breaking (`#44` quiet again; `write`#1 on a pipe blocks — EPIPE partial/−1, `PIPE_BUF` 512, the
> agnsh pipeline consequence), Added (`#108`, the parallel sweep with measured 4,297 → 1,328 s, `AHCI_SELFTEST`, pipeline-smoke,
> weighed-size-check.sh), Changed (the weighed gate as a tripwire at `0x220000`, AHCI budgets + recovery, direct-map buffers, the
> MSC bounce), Fixed, Closeout (2,507,728 B; weighed 2,096,908 B; LOAD end `0x374270`), each with a one-line prior-art citation.
>
> ✅ **`state.md`** — Kernel head, on-disk row (new grant), carried-work bullet, open-issue bullet (three open, six archived), the
> direct-map bullet (fb_shadow/ramdisk/VT-d/MSC done; AHCI PRDT open). Held at the 120-line cap.
>
> ✅ **`roadmap.md`** — section "After 1.57.9"; the six shipped rows removed; rows for AHCI PRDT, VT-d, the harness backlog and
> the 256 MB `pmm_alloc_2mb_run` ceiling; the iron-burn row extended with 1.57.9's classes.
>
> ✅ **Issues** — six archived with rewritten Status headers and Resolution blocks (what shipped, the gate, the prior art, what it
> broke). Filed: `2026-09-26-ahci-puts-the-caller-buffer-in-the-prdt`, `-vt-d-xhci-never-granted-and-iommu-never-booted`,
> `-harness-backlog-after-1-57-9`. Sibling filings: agnoshi (pipeline read end, with the tested patch; poll+`#44` loops), kriya
> (`k_write` bound), cyrius (`#108` peer).
>
> ✅ **Written by the steps:** `docs/architecture/ahci-command-recovery.md` (NEW), `blocking-waits.md` (pipe writes, `#108`, the
> handoff), `dma-cpu-pointers.md` (status), ABI rows 1 / 5 / 44 / 108, `build.md` (`AHCI_SELFTEST`, the parallel sweep, the weighed
> tripwire). Prior-art notes live in the operator's `handoff-1.57.9/steps/*-prior-art.md`.
>
> ### 1.57.8 (2026-09-25) — the five 2026-09-25 issues ship; the release pass adds no code (D24)
>
> ✅ **`CHANGELOG.md` 1.57.8** — Breaking (`read`#5 a4 = 0 blocks on a pipe / channel endpoint, the r10 caveat,
> `#25`/`#97` notes, each with a migration note) · Changed (the `#44` directed kick with its price, the wait
> mechanics, the `dma_kva` rename, lifecycle-smoke on KVM, `hid_reclaim_selftest` placement) · Fixed (KVM+virtio UC
> PD[0], `chan_region_reserve` under gnoboot's CR3, NVMe one-behind, virtio-blk abandoned FLUSH, DMA identity VAs,
> HID mouse slots, cross-CPU tick-bound rounds, ENDFIX PIPE-R1) · gates/flags · closeout with sizes (2,503,272 B;
> weighed 2,092,452 B, 4,700 B headroom; LOAD end `0x373108`) and the iron-only risk list. Gate tallies left as
> `{GATES}` for the final-gates run.
>
> ✅ **`state.md`** — Kernel head row rewritten for 1.57.8 (the bump had stamped 1.57.8 over 1.57.7's text), on-disk
> row, the carried-work bullet, the open-issue bullet (six open, five archived), the direct-map bullet (every driver
> DMA structure; what is still identity), aarch64 no-new-names. Held at the 120-line cap.
>
> ✅ **`roadmap.md`** — the five shipped rows removed; the section is now "After 1.57.8"; new rows for the six
> filings plus the fb console blit (not a defect); reparenting marked carried; the iron-burn row extended with
> 1.57.8's iron-only classes.
>
> ✅ **`CLAUDE.md`** — closeout sweep row count 57 (`grep -c '^run_gate "'`), the six 1.57.8 rows named, tallies as
> `{CHECK}`/`{SWEEP}` for the final-gates run; the `pmm_kva_for_access` note gains `chan_region_reserve` and `dma_kva`.
>
> ✅ **Issues** — five → `archived/` with rewritten Status headers (RESOLVED 1.57.8 + what shipped + the proving gate)
> and a Resolution block naming what the change broke: cross-cpu-poll-and-yield (the spawnx a4 = 0 hang, the
> first-form kick on `#14`), dma-cpu-pointers (virtio-blk FLUSH found and fixed), hid-mouse, kvm-virtio-net-console,
> nvme-poll-timeout. NEW, OPEN: `2026-09-25-any-two-sched-yield-loops-kick-each-other.md` (operator ruling),
> `-pipe-writes-do-not-block.md`, `-ahci-timeout-abandons-an-in-flight-command.md`,
> `-msc-puts-the-caller-buffer-in-a-data-trb.md`, `-cpu-only-pmm-buffers-still-use-identity-vas.md`,
> `-three-smokes-score-void-as-fail-or-skip-smp4.md`. ⚠ **Stale path comments left for a code pass** (this pass may
> not touch `kernel/` or `scripts/`): `scripts/smoke/{ipc-wait,dma-shadow,xhci-shadow,nvme-late,hid-mouse-deferred}-smoke.sh`,
> `tests/ipcw/ipcw.cyr:2`, `kernel/core/{nvme.cyr:795,selftests.cyr:2375}` name `docs/development/issues/2026-09-25-*.md`
> paths that are now under `archived/`.
>
> ✅ **cyrius peer** filed in cyrius `docs/development/issues/2026-09-25-agnos-read-blocks-on-pipes-and-channels-and-the-44-kick.md`
> (`sys_read` must pass a4; the pipe/channel blocking contract; `CH_RECV` unchanged; `#44` kick and `#14` backstop
> semantics). The two earlier filings there are still open.
>
> ✅ **Written by the steps (not re-audited here):** NEW `docs/architecture/dma-cpu-pointers.md`,
> `nvme-io-completion.md`; updated `blocking-waits.md`, `kernel-clocks.md`, `net-concurrency.md`, `overview.md`,
> `agnos-userland-abi.md` (rows 5/14/25/44/97), `build.md` (four flags).
>
> ### 1.57.7 (2026-09-25) — the rest of the 1.57.x plan ships; the release pass itself adds no code (D24)
>
> ✅ **`CHANGELOG.md` 1.57.7** — Breaking (kill#16 acts, wait status `0x100|sig`, `#99` states 4–7, blocking `#37`,
> `#43` −3 on the global-fd fallback, the waits, `#48` D6, `#49` EOF, socket ownership, graceful close, `#56`
> class bits, `#52`/`#54` returns, the PT_LOAD page-sharing refusal, `mmap` no-overwrite, `#40` on the TSC — each
> with a migration note) · Added (`#106`, `#107`, `SPAWN_E_LIMIT` 7, `WAIT_BLOCK`, `KILL_TREE`, listen classes,
> flock −2) · Changed (S3c/S3d/S3b/S1b/S4/S6/S7, IMG) · Fixed (MSC CDB, ring-3 `#GP` wedge, HID key loss, inbound
> SYN, virtio TX, ENDFIX ×3) · gates · closeout with sizes, the red-by-design ABI gate and the iron-only risk list.
> Gate tallies filled by the final-gates run.
>
> ✅ **`state.md`** — Kernel head / on-disk rows re-derived for 1.57.7 (2,497,912 B; LOAD end `0x371c18` under
> `0x390000`); aarch64 32 fns / 17 vars; the 1.57.x plan bullet replaced by the 1.57.8 carried list; the issue
> bullet rewritten (five open, ten archived this release). Held at the 120-line cap.
>
> ✅ **`roadmap.md`** — the "§ 1.57.x — the rest of the 1.57.6 plan" table (all shipped) replaced by "§ 1.57.8":
> the five 2026-09-25 issues, reparenting (OQ-9), the dead-code audit (1.57.x closeout), per-OFD flock
> (unslotted), the foreground keyboard owner (OQ-10, later), retiring the out-of-band exec path (OQ-11, 1.58), and
> the Path 2 iron burn. TRUE lines: syscalls 0–107 (next free #108), "the waits still hold their CPU" (false from
> 1.57.7), the rekha row's boot-stack number; the "Nested exec — #37 re-entry" row removed (shipped); the
> ext2-smoke row notes IMG-fix's classified retries.
>
> ✅ **`CLAUDE.md`** — the image-bound note (`0x390000`, BSP boot stack top `0x3A0000`, the boot-time UEFI-map
> check, the gate on every build); closeout sweep row count by `grep -c '^run_gate "'` (49) and the 34/35
> by-design ABI red; aarch64 counts; check/sweep tallies left for the final-gates run.
>
> ✅ **Issues** — ten → `archived/` with rewritten Status headers (RESOLVED 1.57.7 + what shipped + the gate;
> `tcp-server-cannot-be-loopback-only` RESOLVED-KERNEL) and a Resolution block that names what the change broke,
> before the move: msc-cdb, sleep-ms, flock, inbound-tcp-syn, sock-recv-eof, socket-ids-no-owner,
> tcp-server-loopback-only, sock-send-and-connect, parent-cannot-end-stop-continue, no-per-process-resource-limits.
> Kept OPEN: `2026-09-25-cross-cpu-poll-and-yield-loops-are-tick-bound.md`. NEW for 1.57.8:
> `2026-09-25-dma-cpu-pointers-still-use-identity-vas.md`, `-nvme-poll-timeout-leaves-the-cq-one-behind.md`,
> `-hid-mouse-reports-share-one-buffer.md`, `-kvm-virtio-net-console-lines-take-1-4-s.md`.
> `architecture/socket-ownership-and-loopback.md` and `process-lifecycle.md` now point at `archived/`.
>
> ✅ **cyrius peer** filed in cyrius `docs/development/issues/2026-09-25-agnos-sock-peer-spawn-limits-wait-block-kill-tree-peer.md`
> (`#106`/`#107`, `SPAWN_E_LIMIT`, `WAIT_BLOCK`, `KILL_TREE`, the wait-status helpers, `#99` states, `#56` class
> bits, and every comment 1.57.7 made wrong). The 1.57.6 filing there is still open.
>
> ✅ **Written by the steps (not re-audited here):** NEW `docs/architecture/blocking-waits.md`,
> `foreground-exec.md`, `net-concurrency.md`, `socket-ownership-and-loopback.md`, `process-lifecycle.md`;
> updated `kernel-clocks.md`, `kernel-stacks-and-preemption.md` (Region 1 map), `kernel-font-namespace.md`,
> `spawn-and-fd-lifetime.md`, `overview.md`, `agnos-userland-abi.md` (rows 4/5/14/16/25/27/37/40/41/43/44/47–57/59/
> 62/66/68/96/99/100/106/107, §4.8, §4.9), `build.md`, `security-hardening.md`, `planning/blocking-syscall-concurrency.md`,
> `planning/ipc.md`, `scripts/harness/README.md`.
>
> ### 1.57.6 (2026-09-24) — three steps of a nine-step plan ship; the docs say which three
>
> ✅ **`CHANGELOG.md` 1.57.6** — Breaking (`#43` > 16 tokens refused, `−SPAWN_E_*` codes, per-process spawn
> arms, flagged-form env refusal — each with a migration note) · Added (`SPAWN_F_ARGV`/`SPAWN_F_CLEANFD`,
> `#62` `REDIR_ADD`/`REDIR_CLEAR`, `CH_ENDOW(-1)`) · Fixed (the pipe-buffer UAF and five siblings, a `-smp 4`
> triple fault, three ring-0 frame overruns) · Changed (`#95` on the PM timer; Path 2 S3.1–S3.3) · gates ·
> closeout with the measured tallies and the iron-only risk list. `version-bump.sh` minted the header.
>
> ✅ **`state.md`** — Kernel head / on-disk rows re-derived for 1.57.6; the 1.57.2–1.57.4 heads folded to one
> line each (CHANGELOG carries them); a stale "ktest has 6 real failures … unexplained" bullet (107/3 since
> 1.56.53, and a later bullet in the same file says so) replaced by the 1.57.x plan bullet; `ring3-smoke`
> 10/10; the "ZERO OPEN ISSUE FILES" bullet rewritten (ten open, four archived); aarch64 counts re-measured
> (33 fns / 17 vars at 47 sites). Held at the 120-line cap.
>
> ✅ **`roadmap.md`** — new "§ 1.57.x — the rest of the 1.57.6 plan" table: S3c/S3d/S3b/S1b/S4/S5/S6/S7/S8
> in the binding order, each naming the issue it closes, plus the USB MSC `cdb_buf` repair. Superseded rows
> removed: "Path 2 — per-process syscall kernel stacks" (now the ladder) and "SMP TX/conn-side lock
> residual" (folded into S4). Fully shipped rows removed per the file's own forward-only rule: `fork`#96,
> `lstat`#102, `statfs`#103, `waitpid` wait-any (all cyrius peers landed), the P-1 audit row (residuals
> re-homed at 1.57.2). ⛔ Two TRUE lines were FALSE: "Syscalls 0–103 … next free #104" (a mint behind: #104
> `mountlist` shipped at 1.56.59; #105 is withdrawn; #106/#107 are specced) and "Every process on a CPU enters
> syscalls on ONE shared per-CPU stack" (false from 1.57.6). The aarch64 row said "32 + 46" — re-measured.
>
> ✅ **`planning/blocking-syscall-concurrency.md`** — gains "§ Path 2 plan (1.57.x) — the design record": the
> binding contracts C1–C9 (stack map, frame, two switch paths, INV-11, states, preempt points, lock order,
> the API later steps may use), the S3/S3c/S3d/S3b ladder with what shipped in 1.57.6, and the plan's risk
> list. The full working record is cited as a design record only (the operator's `handoff-1.57.6/design/`).
> The old "Path 2 — DEFERRED" sketch is relabelled as history.
>
> ✅ **`CLAUDE.md`** — closeout tallies from this release's real run; the image-layout note's "region 7 is now
> FULL" replaced by the 1.57.6 map; a new load-bearing note for the per-process-kstack invariants; aarch64 counts.
>
> ✅ **`agnos-userland-abi.md`** — verified the S2 rows (3/25/37/43/62/97/99, §4.6, §4.8) and S1's #40/#95 are
> present; row 4's "the blocking form arrives … in a later step of the same cut" corrected (it is step S3c,
> not in 1.57.6).
>
> ✅ **Issues** — `tsc-calibration-refused-…`, `spawn-path-args-cannot-contain-spaces`,
> `spawn-path-failure-gives-no-reason`, `child-inherits-every-fd-and-spawn-arms-leak` → `archived/`, each with
> its Status header REWRITTEN (RESOLVED 1.57.6 + what shipped + the gate) and a Resolution block that says what
> the change broke (nothing observed) BEFORE the move. The other nine carry a new Status header: OPEN, the step
> that fixes it, and that the Path 2 foundation landed in 1.57.6. NEW: `2026-09-24-msc-cdb-buffer-is-two-bytes.md`
> (found by the spawn review; not fixed here because 1.57.6 does not touch `usb/msc.cyr`).
>
> ✅ **cyrius peer** filed in cyrius `docs/development/issues/2026-09-24-agnos-spawn-flags-redirect-ops-and-uptime-us-peer.md`
> (constants + four wrappers + the `#95` permanence note). No new syscall number, so the ABI gate stays green.
>
> ✅ **Written by the steps and verified here:** `docs/architecture/kernel-clocks.md` (NEW, S1),
> `spawn-and-fd-lifetime.md` (NEW, S2), `kernel-stacks-and-preemption.md` (NEW, S3 — carries the region-7
> map), `overview.md` (pointers), `build.md` (`KSTACK_SELFTEST`, `KSTACK_HW`, `SPAWN_SELFTEST`,
> `PIPE_RC_SELFTEST`, `EXEC_REDIRECT_SELFTEST`, `TSC_SELFTEST` rows), `planning/ipc.md` (#62 note).
>
> **Gates behind these docs:** `sweep.sh` **34/35 + 1 VOID** (`naad-ring3`'s surviving attempt never handed off; standalone re-run VOID, then PASS `run: exit 88`) · `check.sh` **35/35** · `test.sh` **4/4** · `ktest` **107/3** (the three environmental `[initrd]` checks, as at 1.57.5) · `agnsh-smoke` PASS · `build/agnos` 2,431,480 B, LOAD end `0x361898` (59,240 B headroom). Built, gated, NOT burned.
>
> ### 1.57.5 (2026-09-21) — a pin move that changed the binary, and the plan that said it would not
>
> ✅ **`roadmap.md`** — the 68-line "Moving the cyrius pin to 6.6.6" pre-move analysis (uncommitted at the
> start of the cut) is REPLACED by a two-row residual table: the AZ audio re-burn (the duplicate
> `GPU_AZ_IX_AUDIO_DESCRIPTOR0` is collapsed; only iron can prove the endpoint write) and the
> `FS_SYSCALL_SELFTEST` sweep gap. Everything the analysis predicted and everything it got wrong went to
> the CHANGELOG. ⚠ It was wrong TWICE in the safe-sounding direction: "a default kernel build is
> byte-identical to the 6.6.4 one" (FALSE — +736 B, 6.6.5's nested-call `rsp` pad, 372 sites) and "both
> spellings say 0x28, so the value is the same either way" (FALSE — through 6.6.4 the kernel read **0**
> from the duplicate, because the redeclaration's only store sat in the post-`arch_halt()` init replay
> that kernel mode never runs; the 6.6.6 changelog even named the agnos ordinal). A pre-move analysis
> is a hypothesis; the 2x2 build and a disassembly diff are what test it. ⛔ The first cut of THIS
> release's `gpu_regs.cyr` comment and CHANGELOG repeated the second falsehood; both were corrected
> from the binaries before ship. The file is 131 lines against its ~120 guideline; the OPEN tables are
> the bulk.
>
> ✅ **`state.md`** — Kernel head / on-disk size / Cyrius pin rows re-derived: 2,419,952 B, pin 6.6.6,
> klug 0.2.0 / kashi 1.0.10 / rekha 0.9.0, 134/134 vendored files, the size gates' `size − face` =
> 2,009,132 B. The 1.57.4 head text is folded into the "Previous head" chain. Still 120 lines.
>
> ✅ **`CHANGELOG.md` 1.57.5** — Changed (the pin move as a 2x2 with every byte accounted for; the
> duplicate global; siblings; the 6.6.6 language changes checked and found clean) + Fixed (the
> un-buildable `FS_SYSCALL_SELFTEST` gate). `version-bump.sh` minted the header.
>
> ✅ **`scripts/{build,test,bench}.sh` refs** — `KASHI_REF=1.0.10` / `REKHA_REF=0.9.0`; the build.sh
> comments carry the dates; all three refs are existing tags. ⛔ The first draft of this block and of the
> CHANGELOG said kashi's `1.0.10` tag was not cut — false: `git tag | tail` sorts lexically and put `1.0.10`
> between `1.0.1` and `1.0.2`. Use `git tag --sort=v:refname` when checking a sibling's tags.
>
> ✅ **`build.md`** — the `FS_SYSCALL_SELFTEST` row claimed "gated by `scripts/sweep.sh`"; no sweep row, smoke
> or harness sets the flag (grepped). The cell now says so and names the consequence (an un-buildable gate
> for every pin since 6.5.1).
>
> ✅ **`CLAUDE.md` closeout step 1** — tallies re-read from real runs: `check.sh` **35/35** (gate 35 =
> `pp-balance-check`, named with its reason), `sweep.sh` **31 rows** (row 31 = `fssys-smoke`), and the
> lesson that a documented gate nothing runs reads as coverage. The Quick Start comment says 35-gate.
>
> ✅ **`build.md`** — the `FS_SYSCALL_SELFTEST` row now names its runner (`fssys-smoke.sh`, six assertions)
> and keeps the history of the false "gated by sweep.sh" claim; a `DHCP_STATIC_IP` row is added for the arm
> `build.sh` could not reach until this cut.
>
> ✅ **`scripts/build.sh` / `scripts/burn/burn-prep.sh`** — `SCANOUT_MATCHGEOM` tombstoned in both (the
> define never had a `#ifdef`; the burn profile verified a marker no kernel printed), `ATOM_MATH_SELFTEST` /
> `ATOM_INSTR_SELFTEST` refuse without `HDMI_ATOM`, `DHCP_STATIC_IP` emitted. Every one measured
> byte-identical on the default build.
>
> ✅ **`issues/2026-08-11-hid-drain-rearm-and-isr-console-lock.md` → `archived/`**, status header rewritten
> OPEN → **CLOSED BY OPERATOR RULING 2026-09-21** before the move (the rule this folder learned the hard
> way), Resolution block names what shipped and what is not owed. `roadmap.md` loses the expired
> "▶ HID iron burn" heading + table AND its duplicate row (the 1.57.1 comment had flagged both) and gains
> one FALSIFIED/closed line so the item is not re-derived; `state.md` row 100 says ZERO open issue files and
> the 1,261-char "previous text" narrative that still scheduled the burn is retired; row 80 drops the
> `hid_recover_halted` clause. Two comment links (`fb_console.cyr`, `console-line-preserve-test.py`) now
> point at the archived path.
>
> ✅ **`tests/{audio,fault,fork,gpu}/cyrius.cyml`** — `[deps].stdlib` now declares the `alloc`/`atomic`/
> `fnptr` closure, so `cyrius lib sync` vendors what the build actually includes (5 files were stale after
> the first sync at this pin).
>
> ### 1.57.4 (2026-09-14) — a defect turned into history, and a peer that stopped being owed
>
> ✅ **`core/kfont.cyr` header, `architecture/kernel-font-namespace.md`, `agnos-userland-abi.md` §3.5** —
> all three described the cyrius string-literal defect as a LIVE constraint ("cyrius 6.6.3 silently
> corrupts…", "chunks at 4 KB to stay clear of it"). 6.6.4 fixed it (a 16-bit length packed into the
> literal's pool offset — the filing's parity narrative was the pool layout, not the mechanism) and it
> was re-measured here: a single 410,820-byte literal compiles byte-exact. The three now record it as
> the defect the verify CAUGHT, and say why the chunks and the verify stay. ⚠ The first re-measurement
> said "still corrupt" because the scratch manifest still pinned 6.6.3 and the 6.6.4 wrapper honoured it
> — a doc-currency lesson in its own right: measure on the compiler the manifest selects.
>
> ✅ **`agnos-userland-abi.md` §3.3** — `AO_NOFOLLOW`'s row said "the cyrius peer is still owed" since
> 1.56.53; 6.6.4's `lib/syscalls_x86_64_agnos.cyr` declares both it and `AO_EXCL`, and `lib/io.cyr` maps
> the POSIX `O_*` names onto them. Closed with the version that shipped it.
>
> ✅ **`state.md` / `CHANGELOG.md` 1.57.4 / `scripts/{build,test,bench}.sh` refs** — pin rows and the
> `KASHI_REF=1.0.8` / `REKHA_REF=0.3.9` clone fallbacks re-derived; sibling versions named.
>
> ### 1.57.3 (2026-09-13) — the AP stacks left the image, and the accommodation that described them went with them
>
> ✅ **`issues/2026-09-13-ap-stacks-inside-kernel-rodata.md` → `archived/`**, header rewritten OPEN →
> **RESOLVED 1.57.3** (operator decision 2026-09-13 — the filing's first option, taken the day it was
> asked). What moved: the AP1–3 boot/TSS stacks, from region 1 `[0x310000, 0x340000)` — inside `.rodata`
> on rekha's chunk literals since the face embed — to the last 256 KB of the region-7 kstack pool,
> reached through the **direct-map alias** (tops `DIRECTMAP_BASE + 0xFD0000 + cpu*0x10000`; slot 0
> unused, the BSP keeps `0x380000` / `0x3C0000`; **region 7 is now FULL**, `gdt.cyr`'s IST1 note carries
> the five-consumer map). The Resolution block carries the before/after table for the three sites
> (trampoline `add eax, 0xFD0000` + `mov rcx, imm64 DIRECTMAP_BASE` + `add rax, rcx` — the section is
> **92 → 105 B**, and its comment had said "77" since 1.46.x; `tss_get_cpu_stack`; `smp_start_aps`
> allocates nothing and probes BOTH aliases of the window before INIT-SIPI), why direct-map and never
> identity (ark's per-proc CR3 overrides PD[7]; an AP idle's stack outlives the boot CR3), why the BSP
> stays in region 1 (live under gnoboot's CR3 before any kernel table — or the direct map — exists;
> "the shim maps only 0–4 MB" is the LEGACY multiboot1 reason), the one image invariant left
> (**`LOAD end <= 0x370000`**, headroom `0x11750` = 71,504 B at LOAD end `0x35E8B0`), the runtime guard
> and both mutants with their evidence lines. ⛔ **Checked what the change BROKE before archiving**, per
> the folder rule: `agnsh-smoke`, `smp-smoke` (production `-smp 4`, `cpus online: 4`), `kfont-smoke`
> (exit 95) green on the plain kernel rebuilt last; `check.sh` **34 passed, 0 failed**; `fmt-check` and
> `kprint-len-check` (4169 literals) clean. ⚠ And what did NOT catch it: the 1.57.2-placement mutant
> still counted four CPUs and reached kybernet — the corruption is silent, a boot-continuity marker is
> not an oracle for this class, and the record says so. Original filing verbatim above the Resolution.
>
> ✅ **`scripts/check/image-layout-check.sh` (check.sh gate 34) is a different gate now** and its label
> moved with it: *"kernel image vs fixed kernel stacks"* → *"kernel image vs BSP boot stack (LOAD end
> <= 0x370000)"*. The chunk-decode / single-reader branch the 1.57.2 block above describes is **gone**
> (no `../rekha` needed, no `FACE` arg); the gate is one number about the IMAGE and says so — where an AP
> stack IS is `scripts/smoke/ap-stack-smoke.sh`'s job (`SMP_STACK_SELFTEST` kernel, `-smp 4`: the live RSP
> sampled in `ap_entry` in the window, TSS.RSP0 read back equal to the trampoline's top, the chunk
> literals re-hashed **in place** after the wake; sweep.sh row 30). Recorded here because every doc that
> names gate 34 by its old label — CLAUDE.md, state.md, CHANGELOG 1.57.2 — is now naming a gate that no
> longer exists under that name.
>
> ✅ **`architecture/kernel-font-namespace.md`** — Invariant 5 rewritten as the 1.57.2 → 1.57.3 arc (the
> measured 1.57.2 table kept as history; the "`0x300000–0x400000` was not empty" finding; the resolution;
> the direct-map rule; the new invariant under the relabelled gate; the three runtime oracles; both
> mutants). Invariant 2's "do not add a second reader" rule marked **retired** — the only other reader is
> `smp_stack_selftest`, `#ifdef SMP_STACK_SELFTEST` only, and it exists to prove nothing is stacked on
> the literals. The Gates table gained the `ap-stack-smoke.sh` row; the stale `0x3D0000`/`0x3F0000`
> syscall-kstack mention corrected (those left region 1 at 1.46.x/1.51.x); the opening sentence now says
> WHICH shim builds the 0–4 MB tables (the legacy one). Header re-dated; 1.57.3 figures are labelled
> where they appear, everything else is still a 1.57.2 measurement.
>
> ✅ **`agnos-userland-abi.md` §3.5** — read for overlap / reader-lock language: it carries neither (it
> was written as a path contract and never described the layout). **No edit**; recorded so the next
> sweep does not re-read it for this.
>
> ⚠ **`development/smp-arc-plan.md`** sub-bite 4/6 still quotes AP1's trampoline stack at
> `0x310000–0x320000`. It is a dated 1.46.x plan and the numbers are its history — a one-line 1.57.3
> pointer was added to that row, nothing rewritten.
>
> ⚠ **Left for the release doc sync (operator-owned; NOT touched here):** `CLAUDE.md` Closeout step 1
> (the 34th gate's label) and the Architecture-Notes bullet that still states the 1.57.2 layout, the
> `0x310000` bound, the byte-for-byte tolerance and the retired single-reader rule in the present tense
> — the 1.57.3 text to paste is `gdt.cyr`'s `tss_kernel_stack` note / the arch note's Invariant 5;
> `state.md` rows 15/17/100 (LOAD end `0x35E770` "tolerated by gate 34" → `0x35E8B0` under the BSP-only
> invariant; `build/agnos` 2,418,896 → **2,419,216 B**; `sweep.sh` 29 → **30** rows; **ONE** open issue
> file, `hid-drain-rearm`, not two); `roadmap.md`; `CHANGELOG.md`'s 1.57.3 entry (`version-bump.sh` mints
> it — the 1.57.2 entry's "tolerated, not fixed" paragraph stays as the history it is). ⛔ These are the
> cheap fields, and the top of this file records three times that the cheap fields are the ones that rot.
>
> ✅ **`CLAUDE.md`** — the Architecture Notes bullet that stated the 1.57.2 layout as a load-bearing
> invariant ("must end below `0x310000`") rewritten to the 1.57.3 truth (`<= 0x370000`, the BSP boot
> stack; AP stacks in region 7 via the direct map; region 7 full); the closeout's 34th-gate label
> re-read from `check.sh`.
>
> ✅ **`state.md`** — Kernel head / on-disk size / open-issue-count rows re-derived for 1.57.3 (ONE open
> file); the 1.57.2 head text kept inline, marked as previous.
>
> ✅ **`roadmap.md`** — the rekha arc finally has a row (it shipped at 1.57.2 without one): what shipped,
> the layout debt and its 1.57.3 payment, and the four follow-ups still open under it (subset face +
> OFL rename, write-protected `.rodata`, the BSP boot stack as a number, the KEEP_GNOBOOT_CR3 build).
>
> ✅ **`CHANGELOG.md` 1.57.3** — one Fixed section; the trampoline byte count is the TRUE one (92 → 105;
> the source comment had said 77 since 1.46.x), both mutation runs are quoted, and the review finding
> against this cut's own first draft (the wake guard probing the identity PD) is on the record.
>
> ### 1.57.2 (2026-09-13) — the embedded face, and a filing that was answered by a shape it did not anticipate
>
> ✅ **NEW: `architecture/kernel-font-namespace.md`** — the invariants behind `/fonts` that reading
> `core/kfont.cyr` alone will not give you: **verify-before-expose is load-bearing** (cyrius 6.6.3
> silently shifts even-length string literals ≥ 64 KB by one byte — filed in cyrius as
> `issues/2026-09-13-agnos-large-string-literal-loses-first-byte.md`; the FNV-1a-64 of the assembled
> face is what found it), the 4 KB chunking and the read-ONCE rule, the 2 MB region reached through
> the **direct-map alias and only after `cr3_load(0x1000)`** (the design's "beside `fb_shadow_init`"
> slot was MEASURED failing: literals hashed clean in place, buffer read back all zeros under gnoboot's
> CR3), why it is a **prefix intercept and not a mount** (`mlist.cyr:33` refuses backend ids > 3;
> crab's sidebar draws a capacity bar per row), the kashi-style fold-in through `build.sh`/`test.sh`/
> `bench.sh` with `REKHA_REF=0.3.8`, and the fit check that was **wrong**: `LOAD` end `0x35E770` is under
> the 4 MB identity map, but the AP1–3 stacks at `0x310000–0x340000` now sit inside `.rodata` on rekha
> chunks ~52..100 (275 B margin; locked by check.sh gate 34, relocation filed as
> `issues/2026-09-13-ap-stacks-inside-kernel-rodata.md`). ⚠ Every number in it is a 1.57.2 measurement
> and says so; re-measure before copying forward.
>
> ✅ **`agnos-userland-abi.md` §3.5 (new)** — the `/fonts` path contract, placed with the `open`#7
> flags rather than as a syscall row because **no number was minted**: two exact-byte names, the
> `0xB03` refusal mask bit by bit, `read`#5 to EOF = 410,820 then 0 (never -2), **`write`#1 and
> `lseek`#58 are -1** on the memfile fd (one pass, no rewind — a fact a client would otherwise learn
> from a -1), `stat`/`lstat` field values, `statfs`#103 NOT intercepted, `mountlist`#104 absence and
> why, the shadowing caveat stated as contract, the four boot lines and what each closes, provenance
> (Liberation Sans Regular **2.1.5**, unmodified, SIL OFL 1.1, sha256 + FNV recorded, the licence file
> that must travel), the client fallback (bitmap face on -1 — with the warning that the same guard is
> what makes a missing face quiet, so measure on QEMU), and the gate (`kfont-smoke.sh`, exit 95).
> §3.1's `open` bullet gained a one-line pointer.
>
> ✅ **`issues/2026-09-13-no-proportional-face-on-the-target.md` → `archived/`**, header rewritten
> OPEN → **RESOLVED 1.57.2** with what shipped, the two names, what crab needs to do (nothing but the
> load, as it predicted), and the dhancha per-call allocation blocker that is **not ours and remains
> open** — recorded so "face shipped" is not read as "item unblocked". ⛔ **Checked what the change
> BROKE before archiving**, per the folder rule: `mountlist`#104 unchanged (`vfs.cyr`, `mlist.cyr`
> byte-unchanged, `be > 3` rule still passes); the two 2 MiB size gates went red and were re-derived
> (face weighed out), not raised; the AP-stack layout hazard filed; aarch64 no worse (33/46 both
> sides); CI cannot clone rekha 0.3.8 until the tag is cut. Filed and resolved the same day — the
> operator's ruling was on the filing itself.
> ⚠ `core/kfont.cyr`'s header comment named the pre-archive path; repointed (comment only, cyim,
> `fmt-check` clean) so the source does not send the next reader to a file that moved.
>
> ✅ **`issues/2026-08-28-p1-audit-sweep-backlog.md` → `archived/`** — CLOSED with a 1.57.2 STATUS block
> (P0 2/2 · P2 29/29 · P1 23/26 + 1 partial-by-ruling + 2 aarch64-gated). ⛔ **Three of its own carried
> notes were stale in the "worse than it is" direction** and are corrected in place: "31 unguarded walk
> sites" (17 real + 14 exFAT walks guarded since 1.34.x), "stale RWX binaries" (rootfs 0/48 — the RWX
> images were two hand-built selftest ELFs), and "`ring3-smoke` has 4 real failures" (8/8 since the
> 1.56.55 dwell fix). A carried note rots exactly like a status header. The four residuals are re-homed
> to named `roadmap.md` rows (aarch64 pair; raw-disk `BLK_RW_ARM_MAGIC` gate → *Native
> sandbox-confinement primitives*; `#92` op 0x0C SMP → *`#92` ABI table*) and `ext2-smoke`'s non-booting
> recipe got its own row, so nothing lives only in the archive.
>
> ✅ **`roadmap.md`** — the audit row rewritten as shipped; the three rows above gained their residuals;
> the Built-with trailer re-synced to 6.6.3 by `version-bump.sh`.
>
> ✅ **`state.md`** — Kernel head / Previous cut / on-disk size / Cyrius pin rows re-derived (the pin row
> now carries the `lib sync` declares-only trap; the size row carries the `size − face` weighing);
> the aarch64 count corrected **32 → 33** (every doc had copied 32 since 1.56.59); the ring3-smoke
> "4 real failures" and "FIVE OPEN ISSUE FILES" bullets corrected (9/9; TWO open files).
>
> ✅ **`CLAUDE.md`** — Quick Start and Closeout tallies re-read from real runs: `check.sh` **34** gates
> (the 34th is `kernel image vs fixed kernel stacks`), aarch64 **33**/46.
>
> ✅ **`CHANGELOG.md` 1.57.2** — three sections (Added: the face; Fixed: the backlog closed; Changed:
> the 6.6.3 pin + the stale vendored libs); every size, count and exit code is a measurement from this
> cut and the two workflow runs that produced it.
>
> ⚠ **Left for the release doc sync (the operator's, per the kernel-half report):** `CHANGELOG.md`,
> `state.md` (kernel size 1,999,616 → 2,418,896 B; check.sh is **34** gates), `roadmap.md`, and
> CLAUDE.md's "33/33" tallies — now stale by one gate.
>
> ### 1.57.1 (2026-09-08) — the backlog closeout, and four documents that were describing it wrongly
>
> ✅ **`issues/` — SIX FILES TO TWO.** Archived with rewritten RESOLVED headers: the chakshu AP-idle
> filing, `agnoshi-power-builtins` (fixed **in agnoshi**, shipped as 1.9.11 — cross-repo means
> switching repos, which is what was done), `harness-exercisers-never-rebuilt` (**30/30** guards, was
> 1/30), and `vacuous-gates-sweep` (**18/18** host GPU oracles floored, every floor mutation-falsified).
> ⛔ **None was archived on its own header text** — each was re-verified item by item first, which is
> the failure mode CLAUDE.md names.
>
> ✅ **`state.md`** — the kernel-head row said "1.57.1 — OPEN" and described the **6.6.0** pin move
> while the tree was on **6.6.1** and the cut was released. Both corrected, plus the burn result.
> ⚠ The `Cyrius pin` row still read 6.6.0 as well; a pin row that lags the manifests is exactly the
> drift `toolchain-pin-check` exists to catch, and no gate covers the *prose*.
>
> ✅ **`agnos-userland-abi.md` §4.4** — told consumers a length-taking `sysinfo` overload was pending
> upstream. It shipped in **cyrius 6.5.45**; as written it sent the next consumer to hand-roll a raw
> syscall and compute band offsets by hand. Row 79 (`blk_info`) was also filled in — it was **empty**
> while being the row §4.4 tells a consumer to multiply by.
>
> ✅ **`roadmap.md`** carried a `▶ 1.56.58 — item #1` heading four cuts in the past, plus a duplicate
> row with line refs rotted by ~60 lines. **`doc-health.md`** (this file) repeated a stale "UNGATED"
> claim about HID whose oracle had shipped at 1.56.59.
>
> ⛔ **SAFETY-CRITICAL ISSUE CORRECTION.** The agnoshi filing claimed `is_privileged_command` was dead
> code and implied deleting it. **That symbol never existed** — the real classifier is
> `is_admin_command` and it is fully live. Acting on the issue's authority would have downgraded
> `reboot`/`poweroff`/`halt` from ADMIN. Corrected in place. ⚠ An issue file is not evidence; verify
> its symbols against the tree before acting on one.
>
> ⚠ **`host-gpu-oracles.sh` claimed 17 missing floors were "filed as one". Nothing filed them.** A
> comment asserting something is tracked, when nothing tracks it, is worse than silence — it stops the
> next reader from filing it.
>
> ### 1.56.60 (2026-09-03) — the shutdown review, and two docs that described a design nobody built

>
> ✅ **`agnos-userland-abi.md`** row 13 — rewritten. It documented the **pre-1.55.25 stub**
> (`| 13 | reboot | — | — | — | (halts) | serial_println + arch_halt |`) **five minors** after the
> kernel became `power_sys(magic1, magic2, cmd, arg)`. Now carries the magic pair, the cmd values
> (1 halt / 2 power off / 3 reboot), the a4 slot, and the -1 return.
> ⛔ **THIS CLASS OF DRIFT IS STRUCTURALLY INVISIBLE TO `check.sh`.** By its own header,
> `scripts/check/syscall-abi-check.sh` checks (A) number sets, (B) doc==cyrius names, (C) kernel
> dispatch-comment names. **Argument and semantics columns are out of scope by design** — so
> `state.md`'s "syscall ABI GREEN: kernel 105 · abi-doc 105 · cyrius 105" is a *count* passing over
> wrong *content*, and no amount of green there covers this. `roadmap.md:32` had already filed the
> identical sentence as FALSIFIED/STALE and fixed only the roadmap. **Open question: nothing gates
> the argument columns of 105 rows.**
>
> ✅ **`architecture/overview.md`** — the recovery-REPL verb list. This file has said since **1.41.9**
> that the in-kernel shell "owns just enough (`…`/`sync`/`reboot` + non-write diagnostics)". ⛔ **It
> never owned `reboot`.** This was not a doc error inventing a verb: agnosticos
> `docs/development/shell-separation-prior-art.md:95-96` assigns `reboot` to the emergency shell in
> the recorded boundary decision, and :90 assigns `halt` to agnsh — **the shipped tree was the exact
> inverse in both directions**. The doc described a design that was written down and never built, so
> the fix was to the CODE (1.56.60), after which the sentence became true. Now also lists `klug`,
> `poweroff` and `halt`.
> ⚠ Note this is the SECOND named instance of "the doc is right, the code is wrong" in this repo.
> Do not reflexively treat an unmatched doc claim as stale prose — check the boundary record first.
>
> ✅ **`issues/archived/2026-07-19-sys-reboot-nullary-vs-agnos-4arg-abi.md`** — header rewritten
> **OPEN → RESOLVED** with the landing version (**cyrius 6.4.68**) and the still-open agnoshi
> follow-up. It had sat in `archived/` carrying an OPEN header, which is precisely the failure mode
> CLAUDE.md names (`#98` read "DESIGNED, UNBUILT" eleven cuts after shipping). ⚠ Verified against the
> **cyrius repo itself**, not agnoshi's vendored `lib/` — a sibling's vendored copy proves what is
> *installed*, not what cyrius *shipped*.
>
> ✅ **NEW: `issues/2026-09-03-agnoshi-power-builtins-history-audit-archguard.md`** — the agnoshi half
> of the review, filed rather than fixed (cross-repo work means switching repos). Records what is
> **not** wrong first: agnsh's `reboot`/`poweroff` are iron-validated and its `halt` semantics are a
> recorded decision.
>
> ⛔ **GATE-COVERAGE FINDING, recorded here because it is a doc-currency fact too:**
> `scripts/smoke/shutdown-smoke.sh` had **never been run by anything** — absent from `check.sh`,
> `sweep.sh` and CI, with its only tree-wide mention inside a docs issue. It is now a `sweep.sh` gate,
> but only after being given a stop oracle: its halt arm asserted `power: filesystems flushed` and
> `power: storage quiesced`, **both emitted by the broken path**, so it scored PASS on the very defect
> this cut fixes.
>
> ### 1.56.58 (2026-09-02) — the log line becomes contract, and a doc that was wrong in three places
>
> ✅ **`agnos-userland-abi.md`** §4.5 — corrected and extended. ⛔ It said the klug ring was **16 KB**
> in three separate places; it is **64 KB** and has been since the ring was raised, so the written
> contract disagreed with both the kernel (`var klug_buf[8192]`, module scope = N×u64) and the
> userland reader (`KLUG_RING_BYTES = 65536`, pinned in klug's own tests). It also described the
> `[I]`/`[W]`/`[E]` lens as live when **no production build emits a single leveled line**. Now carries
> the 1.56.58 line format, the ring-3 exemption, and the BRE/ERE anchors a consumer must use.
> ⚠ **The log LINE FORMAT is now de-facto ABI with no freeze status.** The doc's legend (:16-27) marks
> syscall ROWS 🔒 FROZEN / ✅ DECIDED but says nothing about line shape — and 110 assertions across 34
> smoke scripts now depend on it. Deciding that status is open work.
>
> ✅ **`state.md`** — kernel-head row rewritten for the cut; `build/agnos` row now says plainly that the
> file is an ordinary dev build and that `burn-verify` says **DO NOT FLASH** (the tag is 1.56.53, and
> was already stale before this cut). Bootloader row corrected **0.6.1 → 0.7.1** (the sibling had moved
> and the row had not). Two `Previous cut` rows consolidated into one to stay under the 120-line cap.
>
> ✅ **`issues/2026-09-02-vacuous-gates-sweep.md`** — filed at 1.56.57 UNFIXED, swept at 1.56.58.
> Status header rewritten in place **before** any move, per the folder's own rule; it **stays OPEN**
> because one finding was declined, two fixes moved the vacuity up a level rather than removing it,
> and `.github/workflows/`, `scripts/burn/` and `tests/*/` were never swept.
>
> ⚠ **Still unswept since 1.44.9**, unchanged by this cut and called out again because the note above
> predicted exactly this: `README.md`, `architecture/overview.md`, `syscall-additions.md`, `build.md`,
> `kybernet-bridge.md`. `architecture/overview.md` additionally still says "Built with cyrius 6.0.56".
>
> ### 1.56.56 (2026-08-31) — two syscalls shipped, a ruling found, and the issues folder 7 → 2
>
> ✅ **`agnos-userland-abi.md`** — two new rows and both are load-bearing, not inventory. `| 103 | statfs |`
> (§4.7 record, ext2-only, record size frozen ABI because the call is 3-arg with no length parameter)
> and `AO_EXCL = 0x2000` in §3.3, whose row states the thing the code comment states: the check is
> evaluated BEFORE `AO_TRUNC`, or it destroys what it refuses.
>
> ✅ **`issues/`** — `open-ao-excl-flag` and `no-statfs-for-volume-capacity` both SHIPPED and archived
> with resolution headers carrying their measured numbers and their mutation results.
> ⚠ **1.57.1 CORRECTION — this block's "UNGATED" reading is wrong and was repeated downstream.** The halting-path oracle shipped at 1.56.59 (`HID_CC_INJECT_HALT=1` + `scripts/harness/hid-halt-oracle-test.py`, mutation-proven). What HID `#3` still lacks is an IRON BURN with a provoked stall, which is a hardware procedure. 13 items in that issue remain genuinely open — see its rewritten header.
> ✅ **`issues/2026-08-11-hid-drain-rearm`** — both defects fixed; header records that the fix ships
> **UNGATED** and why the cheap gate was refused. That is the honest state, not a hedge.
>
> ✅ **`roadmap.md`** — syscall line 0–103 / next free #104; FAT+exFAT `statfs` slotted **1.56.57** with
> its real cost named (two fresh sets of controls, and exFAT`s free count lives in the allocation
> bitmap rather than a superblock field).
>
> ### 1.56.56 (2026-08-31) — a correction, and the issues folder actually shrinking
>
> ⛔ **`CHANGELOG.md` 1.56.55 carried a wrong claim and it is corrected, not rewritten.** That entry
> said `ring3-smoke.sh` had "two red assertions"; it had none. Its 40 s `qemu_dwell` truncated the
> selftest before its last three markers printed, which made `gate held` look deterministic (it never
> printed) and `yield OK` look flaky (it printed only when a boot got far enough) — on HEAD too, so the
> control agreed for the wrong reason. The tagged text is left byte-identical with a `⚠ CORRECTED AT
> 1.56.56` pointer above it; the correction itself lives in the 1.56.56 section.
>
> ✅ **`docs/development/issues/` — 7 open → 3 in this pass** (→ 2 once `AO_EXCL` and `statfs` shipped, see the 1.56.56 block above). `syscall-96-fork`, `open-ao-nofollow`,
> `tri-corner-bound` and `shakti-privilege-model-kernel-gap` archived, each with its Status header
> rewritten to a resolution note first. The first three were being held open for **cyrius** peers,
> which is another repo`s backlog counted in this one. ⛔⛔ **The fourth was asking for a ruling that had
> existed since 2026-05-12** — agnosticos `planning/identity-and-authorization-model.md`, which rejects
> "Account/uid as multi-user primitive" and "Sudo-and-retype-password for privilege" by name. The audit
> missed it by grepping **agnos** for a **cross-repo architectural** question. ⇒ **agnos is not where
> AGNOS architecture is ruled; agnosticos is. Search the genesis repo before recording "no decision".**
> ⛔ **Two findings had been written up as new issue files and should not have been** — the `#92`
> ABI-table gap is fully characterised known work (now a `roadmap.md` OPEN row) and the `ring3-smoke`
> one described defects that do not exist. Both removed. ⇒ **A finding is not automatically a file.**
>
> ✅ **`roadmap.md`** — `#92` ABI-table row added. ✅ **`state.md`** — open-issue rollup and the measured
> gate tallies (`sweep.sh` 25/1 over 26 gates, `check.sh` 31/1). ✅ **`scripts/`** — `ring3-smoke.sh`
> dwell 40 s → 120 s and wired into `sweep.sh`, so `proc_alloc_slot`, the ring-3 preempt gate and
> `sched_yield`#44 are covered by the command that gets run.
>
> ### 1.56.55 (2026-08-31) — the open-issue folder re-audited, and four gates that could not fail
>
> ✅ **`docs/development/issues/` — all 7 open files re-verified against the live tree; THREE ARCHIVED
> (`syscall-96-fork`, `open-ao-nofollow`, `tri-corner-bound`), leaving 4.** Each got its Status header
> rewritten to a resolution note before the move, per the archiving rule. ⛔ **Two findings were briefly
> written up as new issue files and should not have been**: the `#92` ABI-table gap is fully
> characterised known work and belongs in `roadmap.md`s OPEN table (an issues file is for something to
> investigate), and the `ring3-smoke` one described two defects that turned out not to exist. Both
> removed. ⇒ **A finding is not automatically a file.** Fix it, or put it where the work is tracked. Two records that read as finished were not: `fork`#96 was hiding two multi-child defects,
> and the `#92` corner-bound fix has no mutation coverage on **op 0x09**, the burned op the operator
> ruling was actually about. Headers rewritten on `syscall-96-fork` (now 🟠, open on the cyrius peer),
> `open-ao-nofollow` (now tracks its three unswept residuals; `AO_EXCL` handed to its own file),
> `hid-drain-rearm` (two live defects found inside the 1.56.52 rewrite), `open-ao-excl` (the proposed
> flag bit was `AO_APPEND`), and `p1-audit-sweep-backlog` (three disagreeing tallies reconciled to 23/26).
>
> ✅ **`CHANGELOG.md`** — 1.56.55 extended: the two fork defects, the four false-green gates, and the
> three ABI-doc rows that were behind the kernel.
>
> ✅ **`agnos-userland-abi.md`** — `| 96 | fork |` added (a shipped, sweep-gated syscall with no row);
> `#4 waitpid` rewritten (it documented a blocking busy-wait and a two-valued return; it is a
> non-blocking three-valued poll with wait-any); `AO_NOFOLLOW = 0x1000` added to §3.3 two cuts late;
> `AO_APPEND` now carries the bit-collision hazard that nearly cost every append-open on agnos.
>
> ✅ **`roadmap.md`** — `fork` and `waitpid` wait-any moved to shipped; the "next free number is #101"
> line corrected to #103, two mints after it stopped being true; the audit-backlog row re-tallied.
>
> ✅ **`state.md`** — the open-issue rollup was written for six issues and a different set of blockers.
>
> ⚠ **This file itself was wrong about the archive directory.** Six references read `issues/archive/`;
> the directory is `issues/archived/`. Fixed — the same error CLAUDE.md carried until 1.56.54.
> ⛔ **Still stale and NOT swept here** (unchanged since v1.44.9, ~12 minors): `README.md`,
> `architecture/overview.md`, `syscall-additions.md`, `build.md`, `kybernet-bridge.md`. Their syscall
> counts, sizes and subsystem tables should be assumed wrong; the surface is now **0-102**.
>
> ### 1.56.52 (2026-08-29) — both audit P0s closed, plus a finding that was in no backlog
>
> ✅ **`CHANGELOG.md`** — full 1.56.52 arc: the TSS I/O-map escalation, the `sys_munmap` P0, the `#92`
> TOCTOU, the ELF loader leaks, the `kfmt` interlocked pair, the init-stack widening, the device-trust
> batch (virtio ×2, ramdisk, xHCI interval, ACPI S5), and the W+X mapper removal.
> ✅ **`issues/2026-08-28-p1-audit-sweep-backlog.md`** — a 1.56.52 STATUS block recording that a second
> pass RE-GRADED the P2 list and found a P0 in it, that `gdt.cyr:82` was in no backlog at all, and that
> two of the audit's own suggested fixes were wrong (the `blk` reorder is an ABI break; the init-stack
> guard is off by one). Inline ✅ markers extended.
> ✅ **`docs/development/state.md`** — kernel-head row rewritten, gate count (31/31 at that point; 32/32 after the second pass), and the OPEN section
> CONSOLIDATED rather than grown (it had crossed the 120-line cap at 125; now exactly 120). New entries:
> the severity labels are unreliable in both directions; three 1.56.52 fixes are asserted-not-exercised;
> op 0x0C is still not SMP-safe; kernel structures are direct-map addressed now.
> ✅ **`docs/development/roadmap.md`** — backlog row re-counted, both P0s marked closed.
> ✅ **NEW `scripts/check/check-initstack.sh`** — the init-stack extent gate; `check.sh` was 31 gates at this point (32 after the second pass added `check-ci-release-gate.sh`).
>
> **Second pass, same day — the P1 tail, and a P0 found underneath one of them:**
> ✅ **`CHANGELOG.md`** — four further sections: receive-checksum verification at every layer (nothing
> verified one before, at any layer); the stolen-HID-event reclaim plus the keyboard-row decoy it
> exposed; the user-pointer window P0 and the high-arena P1 it was blocking; and the `run_gate` display
> filter that made a failing gate print nothing.
> ✅ **`issues/2026-08-28-p1-audit-sweep-backlog.md`** — three items marked ✅ FIXED 1.56.52 with
> RESOLUTION blocks. ⛔ The `proc.cyr:1781` block records that the item **could not be fixed as filed** —
> its suggested fix would itself have been a ring-3 kernel-write primitive. P1 is now 21 of 26.
> ✅ **`docs/development/state.md`** — five new OPEN entries: "is this a user pointer" is a page-table
> question, not an address-range one; a validator gate must run under a real per-process CR3; a derived
> constant with no observable effect on the test box cannot be gated by behaviour; a sweep gate can fail
> and print nothing; the sweep's boot flake moves between gates. Kernel-head row rewritten.
> ✅ **`docs/development/roadmap.md`** — backlog row re-counted to P1 5/26 remaining, and the HID
> halted-endpoint row updated: the sequence it asks a real stall to validate is **no longer the one
> that was reviewed there**, because `hid_recover_halted` was reading decoy producer state.
> ✅ **NEW smokes** — `net-csum-smoke.sh` (the first gate anywhere in the tree that presents a *corrupt*
> frame), `hid-reclaim-smoke.sh` (hermetic; brings its own event ring, transfer ring and doorbell page),
> `userwin-smoke.sh` (runs under a real per-process CR3 — under the boot CR3 every arm scores a
> meaningless pass). All three mutation-tested; `sweep.sh` is now 23 gates.
>
> ### 1.56.52 (2026-08-30) — the P2 tail, closed
>
> ✅ **`CHANGELOG.md`** — two further sections: "three P2 items that were not P2" (the DHCP option
> read past a ring-0 stack buffer, IPv4 fragments reaching the TCP header path, and a release CI gate
> that has never booted a kernel) and "the rest of the P2 tail (12 items)".
> ✅ **`issues/2026-08-28-p1-audit-sweep-backlog.md`** — the **P2 section is CLOSED at 29 of 29**, every
> item now carrying an inline ✅. ⛔ Its header had said `0 FIXED` while 14 were already done, because
> that section — unlike P0/P1 — carried only a total and no per-item markers. Re-derived by reading
> each site, with every already-fixed claim adversarially refuted before being recorded.
> ✅ **`docs/development/state.md`** — the backlog entry rewritten (P0 2/2, P1 21/26, P2 29/29) and a
> new entry: a status count and an item list that *can* disagree eventually *will* — mark items, not
> totals. ⭐ The `fp-nm-smoke` "~50% coin flip" entry was **corrected, not extended**: it was never an
> FP defect, and the note had been telling future sessions not to bisect against a working gate.
> ✅ **`docs/development/roadmap.md`** — backlog row re-titled to name what remains (5 P1s, two of them
> aarch64-gated) rather than what was done.
> ✅ **NEW gate** `scripts/check/check-ci-release-gate.sh` (check.sh 31 → 32) — the release-CI property
> cannot be tested from a developer machine, so a static re-read is the only form that can fail.
> ✅ **NEW smoke** `scripts/smoke/dhcp-opt-smoke.sh`; `net-csum-smoke.sh` extended with three fragment
> arms. `sweep.sh` is now 24 gates, and **all 7 previously unguarded gates were converted to
> `qemu_dwell_kernel`**, which is what turned the sweep from intermittently-red to green.
>
> ✅ **NEW `issues/2026-08-30-tri-corner-bound-coordinate-frame.md`** — `#92` ops 0x09/0x0A validate the
> frame-skew bound in SCREEN coordinates while the shader samples RECT-LOCAL ones. Filed rather than
> fixed: op 0x09 is shipped and BURNED, so changing what its validator accepts wants an operator
> ruling. Measured that it rejects nothing realistic, and that measurement is a permanent battery case.
> ✅ **`CHANGELOG.md`** — a further section recording that an adversarial review of this cut's own P2
> batch found **15 real defects, all of them in the FIXES rather than the findings**, and what shapes
> they took.
>
> ### 1.56.53 (2026-08-30) — cycle OPEN, staged for the iron validation burn
>
> ✅ **`CHANGELOG.md`** — 1.56.53 opened: the scanout-refusal diagnostic, the `burn-prep` staleness gate
> that covered 4 of the 18 tools it iterates, the `#92` battery count that drifted between its two
> assertion sites, and the corrected iron baseline.
> ✅ **`docs/development/state.md`** — TWO corrections, both of which would have mis-aimed a bisect:
> the **Last artifact on iron** row said 1.56.44 when the iron log records **1.56.46 flashed
> 2026-08-19** (the rollup drifted because b4–b9 were tool-side only and said "kernel unchanged"), and
> the **`build/agnos` on disk** row now carries the stamped burn artifact plus a do-not-rebuild warning.
> ✅ **NEW `agnosticos/.../iron-nuc-zen-log.md` `#tracker-iron-v1`** — the burn card: staged versions,
> the dispositive 60-second test, the kernel→kybernet→agnoshi marker chain, and six falsification
> branches ordered by likelihood, one of which (the IPv4 fragment reject) is flagged as an **intended**
> behaviour change that will look like a regression.
> ⚠ **`kybernet-bridge.md` is STALE and was not swept**: it states the kernel syscall surface as 0-33;
> it is 0-101. Left alone deliberately — this cut did not touch the bridge, and rewriting a design doc
> unprompted while a burn is staged is the wrong order.
>
> ### 1.56.53 second pass (2026-08-30) — the iron burn's own findings
>
> ✅ **`CHANGELOG.md`** — the burn result (all three subjects verified, real network held), `lstat`#102
> + `AO_NOFOLLOW`, the `#99` recycle-scrub leak whose fix was dead code, the `munmap` cursor rollback,
> and two ktest gates that could not pass.
> ✅ **NEW `cyrius/docs/development/issues/2026-08-30-agnos-sys-lstat-102-peer.md`** — ⛔ filed in the
> **cyrius** repo, per the operator ruling that cyrius is never-touch and a cross-repo ask belongs in
> that repo's own issues folder. An agnos-side duplicate was written first and **deleted**; the
> roadmap, CHANGELOG and ABI row now point at the cyrius path.
> ✅ **`docs/development/agnos-userland-abi.md`** — row 102, and the two-sided note now says the gate
> stays red by design until the peer lands.
> ✅ **`docs/development/state.md`** — iron row rewritten to the burn result; the ktest line corrected
> from "97/6, six pre-existing" to **107/3** with *why* the two closed ones were never mysteries; and
> three new entries: cyrius is never-touch, "pre-existing/unexplained" is not a diagnosis, and an iron
> burn is a defect source to be read in full.
> ✅ **`issues/2026-08-27-open-ao-nofollow-flag.md`** — marked FIXED; `AO_EXCL` explicitly still open.
> ⚠ **17 issue files triaged with adversarial verification and NONE came back cleanly archivable** —
> every shipped-syscall record carries a stale contract clause or an unswept caller. That is a finding
> about the folder, not a queue of defects, and it wants its own pass.
>
> ### 1.56.54 (2026-08-30) — the issues folder swept end to end
>
> ✅ **`docs/development/issues/`** — **17 open → 6.** Eleven resolved records got their Status headers
> rewritten with resolution notes and moved to `archived/` (44 files there now). The six that remain
> each state what they are actually waiting on; four of the six are waiting on a **ruling, hardware, or
> a slotting decision**, not on code.
> ✅ **`docs/development/agnos-userland-abi.md`** — four rows corrected to the post-*bites 10/11* kernel:
> `read`#5 (`-2` WOULD_BLOCK), `write`#1 (short write, caller retries), `pipe`#25 (streaming, 4080-byte
> ring, mandatory close), and `exec_redirect`#62, whose two bolded clauses had been **false since
> 1.56.39**.
> ✅ **`CHANGELOG.md`** — 1.56.54: the `BOTE_SELFTEST` boot hang, the four ABI rows, and the sweep table.
> ✅ **`CLAUDE.md`** — the issues pointer said `archive/`; the directory is `archived/`. Corrected, plus
> the two rules this sweep paid for.
> ✅ **`docs/development/state.md`** — two new entries: a stale Status header is this folder's failure
> mode, and *check what a shipped change broke before archiving it* — which caught a boot hang.
>
> ⚠ **Still unswept since 1.44.9**: `README.md`, `architecture/overview.md`, `syscall-additions.md`,
> `build.md`, `kybernet-bridge.md`. Unchanged by this cut and still to be assumed stale.
> 🟠 **Body docs still unswept** — unchanged since 1.44.9; the debt below stands.
>
> ### 2026-08-29 — the audit-backlog first pass (inside the 1.56.51 cut)
>
> ✅ **`CHANGELOG.md`** — four new sections under 1.56.51: the P0 identity-shadowing closure, the P1 batch, the two harness gates that could not fail, and the kmalloc consequence. The "Known — not fixed" bullets were reconciled rather than left to rot (the `blk` gate and `#92` entries now say what actually changed).
> ✅ **`docs/development/issues/2026-08-28-p1-audit-sweep-backlog.md`** — a STATUS block at the top and inline ✅ FIXED / 🟠 PARTIAL markers on 19 entries, so the file reports what remains instead of what was once true. Section headings carry running counts.
> ✅ **`docs/development/state.md`** — kernel-head row, gate counts (now including `ktest.sh` 97/6), and four new OPEN items: the identity-VA belief is now false for kernel structures; the IBRS relocation is emit-order-verified only; two smokes do not build their own kernel; do not run `check.sh` during a sweep. Held at 106 lines, under the 120 cap.
> ✅ **`docs/development/roadmap.md`** — the audit-backlog row now carries real counts and records that the `elf.cyr:312` operator ruling was given and executed.
> 🟠 **Body docs still unswept** — unchanged since 1.44.9; the debt below stands.
>
> ### 1.56.51 — what that cut touched
>
> ✅ **`docs/development/state.md`** — the TRUE table was **five patch releases stale** (kernel head 1.56.45, pin 6.5.21, `check.sh` 23/23) because all three of `version-bump.sh`'s state.md seds matched nothing and the script reported the file "Updated" anyway. Patterns fixed against the file's real shape AND asserted; arc narrative compressed back under the 120-line cap (100 lines).
> ✅ **`docs/development/roadmap.md`** — audit-backlog + aarch64 rows added; ⛔ a **literal `\n` inside a table row** was merging the IPv6 and `fork` entries, so the `fork` row had never rendered. Repaired.
> ✅ **`CHANGELOG.md`** — full 1.56.51 arc. ⛔ `version-bump.sh` had never actually opened a release section (it anchored on a `## [Unreleased]` heading this file does not have); fixed and asserted.
> ✅ **`CLAUDE.md`** — the documented boot command (`qemu -kernel build/agnos`) **does not work** and had not since the ELF64/multiboot2 move; gate counts corrected (`check.sh` is 30 gates, not 11; `test.sh --all` tops out at 5, not 7).
> ✅ **NEW `docs/development/issues/2026-08-28-p1-audit-sweep-backlog.md`** — the 2 P0 / 26 P1 / 29 P2 findings that survived adversarial verification and did NOT land.
> 🟠 **Body docs — untouched, and now the largest doc debt in the repo.** A real catch-up sweep is owed.
>
> *Earlier:* 2026-06-10 (**1.42.x→1.44.x catch-up sweep**, at the v1.44.9 cut). **The multi-minor lag happened AGAIN** — the ledger sat at v1.41.11 across the ENTIRE **1.42.x** (perf + hardening + the `uname`/`sysinfo`/`klog` syscalls), **1.43.x** (graphics path: `fbinfo`/`blit`/`uptime_ms`/`sleep_ms`/`kbscan` + `execwait`, culminating in **DOOM** as the first real userland app, iron-complete burn `1439`), and **1.44.x** (multi-threading / **preemptive ring-3 scheduling**) arcs — three feature arcs, ~30 cuts — with state.md/roadmap/CHANGELOG kept current per-cut but the body docs un-swept. This sweep (a 4-agent parallel doc-update workflow + manual README/roadmap follow-up) brought the body docs current through **v1.44.9**, chiefly the **syscall surface 0-33 (34) → 0-42 (43)** (the 1.42.x group 34-36 + the 1.43.x group 37-42; `waitpid`#4 → non-blocking poll at 1.44.9) and the **cooperative → preemptive ring-3** process-model shift, across **README.md** (Status headline + Syscalls table/count + project map + `waitpid`/`sync` rows), **architecture/overview.md** (count + process-model rewrite + new syscall groups + size 1,123,864 B), **syscall-additions.md** (per-slot rows 34-42), **build.md** (the `THREAD_SELFTEST`/`RING3_SELFTEST`/`DOOM_SELFTEST`/`KLUG_SELFTEST`/… gates), **kybernet-bridge.md** (surface → 0-42); plus **roadmap.md** (the 1.44.x descriptions: "opening bite" → landed-through-1.44.9 + remaining; 1.43.x DOOM iron-complete + first-`mmap` repair reconciled). The **agnosticos front-door README** was also bumped 1.43.2 → 1.44.9 in passing (sibling repo, normally out of this ledger's scope). Honesty bar held: 1.42.x/1.44.x = QEMU-validated / iron-pending; only 1.43.x DOOM is iron-complete. **Process miss logged**: the doc-update agents got RELATIVE paths against a cwd in the *sibling* repo, so the README agent first edited `agnosticos/README.md` instead of `agnos/README.md` — caught + corrected (give doc-update agents ABSOLUTE paths). · **earlier 2026-06-04** (1.41.x shell-separation arc-complete sweep). **The multi-minor lag warned about below happened AGAIN** — the ledger sat at v1.38.8 across the **1.39.x** (VFS generic-write lift), **1.40.x** (exec-from-disk + mount routing), and the entire **1.41.x** (shell separation: agnsh-as-interactive-shell, FAT/exFAT write-syscall, three hardening passes, the shell shrink) arcs — three feature arcs, ~20 cuts — with state.md/roadmap/CHANGELOG kept current per-cut but the body docs un-swept. This sweep brought four stale docs current through **v1.41.11** (driven from the per-cut CHANGELOG): **README.md** (Status line extended to exec-from-disk + the shell-separation headline; `## Syscalls (26)`→`(34, 0-33)` with the 1.41.3 FS group + a4=r10; Subsystems rewritten for the userland agnsh shell + in-kernel recovery REPL + exec-from-disk + FAT/exFAT write-fd; build size → 1,070,720 B; shell.cyr 813 LOC), **architecture/overview.md** (shell-separation boot/process model, exec-from-disk, mount-routed VFS, the VFS_SEC_WFILE write-fd; cyrius 6.0.3→6.0.56; 28→34 syscalls), **syscall-additions.md** (the "still 26" claim corrected → 0-33; full per-slot table with landing versions, derived from the ksyscall dispatcher), **build.md** (added the `EXEC_SELFTEST` / `FS_SYSCALL_SELFTEST` / `SYSCALL_HARDEN_SELFTEST` gates). Done via a 4-agent parallel doc-update workflow, every diff independently verified against the dispatcher (0-33), build size, and shell.cyr LOC — and against the honesty bar (the 1.41.x stack is labelled QEMU/`fsck`-validated, iron burn PENDING, NOT iron-validated). | **Refresh cadence**: when a doc is touched, update its row. Full-tree sweep at minor-version closeouts — **fold a doc-health touch into the cycle-OPEN sweep** (the practical fix below), since cycle-closes keep deferring it.
>
> **Scope**: this repo only (`agnos`) — the `docs/` tree plus root-level files (README, CLAUDE.md, CHANGELOG, CONTRIBUTING, SECURITY, LICENSE, VERSION, cyrius.cyml). Sibling-repo docs (kybernet, agnosys, argonaut, agnostik, daimon, libro) are not audited here — each repo carries its own doc-health.md if its size justifies one. Cross-repo Cyrius pin/version drift lives in [`development/state.md`](development/state.md).
>
> **Location**: `docs/doc-health.md` (whole-tree scope) per [first-party-documentation § Development Docs](https://github.com/MacCracken/agnosticos/blob/main/docs/development/planning/first-party-documentation.md#development-docs-docsdevelopment). **Not** under `docs/development/` — the ledger sweeps the whole tree and the location should match the scope.

This is a **ledger**, not a one-time audit. Rewrite-in-place as docs change. Small repo (13 doc files + 7 root files), so the ledger stays narrow; if `docs/` grows past ~30 files, switch to tier roll-ups like the agnosticos repo's pattern.

---

## At a glance — 2026-05-26 inventory (v1.35.0 cycle open)

**26 tracked files**: 9 root (7 `.md` + `LICENSE` + `VERSION`) + 17 `.md` under `docs/`. Net +1 from the v1.30.7 inventory: `development/build.md` (added at 1.31.0 as part of the production-lean cycle-open; previously unledgered). The 1.31.x → 1.34.x arcs' deliverables are mostly source-side (storage drivers, r8169, ext2/FAT/exFAT modules) — those aren't doc files. Bucket counts after the 2026-05-26 sweep:

| Bucket | Count | What it means |
|---|---|---|
| ✅ **Fresh / refreshed in this sweep** | 10 | Root: README.md (full rewrite to 1.35.0 capability picture), CHANGELOG.md (1.35.0 cycle-open + docs-sweep entry), VERSION (1.35.0), CLAUDE.md (durable-only, no drift), CODE_OF_CONDUCT.md. `docs/`: state.md (body brought forward from frozen 1.31.1), roadmap.md (forward-facing restructure), architecture/overview.md (storage/net/FS + cyrius pin), build.md (flag table completed — all 13 gates), this ledger. |
| 🟡 **Header-refreshed; content confirmed current** | 2 | syscall-additions.md + kybernet-bridge.md — surface (26 syscalls) / design (kybernet 1.2.1 bridge) confirmed unchanged since v1.21.0; headers bumped off the "v1.30.7 cycle" smell. |
| 🟠 **Read-through outstanding** | 1 | `BENCHMARKS.md` (CI-generated; the standing policy decision — checked-in tagged-state reference vs CI-only — never resolved). |
| 🔵 **Probably evergreen** | 3 | `CONTRIBUTING.md`, `SECURITY.md`, `LICENSE` — standard, re-read pass annually. |
| 📦 **Archive — frozen by design** | 5 | `docs/development/issues/archived/` (3 files) + `docs/development/proposals/archive/` (2 files). Verified — nothing misclassified. |
| 🟢 **Live (non-archive)** | 2 | `proposals/2026-05-11-kaslr-scope.md` (Option B shipped v1.28.0; Option A deferred cyrius v6.1.x PIE), `issues/2026-05-15-cyrius-nonzero-gvar-init-not-honored.md` (live upstream cyrius bug; agnos `fn`-wrapper workaround durable). |
| ❓ **Open question** | 0 | No live strategic ambiguity. |
| 📄 **Dated audit** | 1 | `audit/2026-04-13-security-audit.md` — frozen dated artifact; next pass produces a new dated file. |

---

## Tier 1 — Root files

| File | Last touched | Status | Notes |
|---|---|---|---|
| `README.md` | 2026-06-10 | ✅ Fresh | **1.44.9 catch-up sweep (current)**: Status headline (DOOM iron-complete burn 1439 + the 1.44.x preemptive-ring-3 arc), Syscalls heading/table/count 34→43 (0-42) incl. rows 34-42, `waitpid`#4 non-blocking + `sync` made-real, project map + kybernet-init counts, the preemptive-scheduler boot line. **Earlier 1.41.11 sweep**: Status line extended to exec-from-disk (1.40.x, iron-validated) + the shell-separation headline (1.41.x — kybernet execs `/bin/agnsh` in ring 3, the full interactive shell is now userland agnsh, the in-kernel `shell()` is a recovery REPL, FAT/exFAT content-write via the syscall ABI at 1.41.7); `## Syscalls (26)` → `(34, 0-33)` with the 1.41.3 FS group (getdents/unlink/rename/link/stat + open re-route + mkdir/rmdir/sync made-real + a4=r10); Subsystems gained an Exec/process-lifecycle row + rewrote the Shell/kybernet/VFS/FAT-exFAT rows; build size + shell-LOC (813) + Project-Map ext2 range (1.31.x→1.41.x) refreshed. Verified vs the 0-33 dispatcher + the honesty bar (1.41.x = QEMU-validated, iron burn pending). **Earlier 1.38.8 (JBD2 arc-close)**: Status line + capability paragraph rewritten with ext4 extent allocation (1.37.x), JBD2 crash-safe journaling (1.38.x), kashi 1.0.0 vendoring; Subsystems table gained 3 rows (ext2/ext4 ext4-extent-alloc + JBD2 update, new JBD2 row, new Console-font row); architecture diagram + data-flow updated with JBD2 + kashi; Shell verb count 28 → 34 (added `dns`/`ping`/`ntp`/`date` from 1.35.x networking-comms + `jbd2` from 1.38.1); core file count 26 → 35 (net.cyr split into 8 protocol files at 1.36.0/.1 + selftests.cyr extraction at 1.36.2); Size Comparison + capability paragraph mention crash-safe journaling; Project Map's `core/` blurb reflects the split. **Earlier 2026-05-26 (v1.35.0 full rewrite)**: added Status line, Subsystems 36+ → 40+, fixed xHCI/FAT16/VirtIO-Net status, Shell 19 → 28 commands, file counts (core 26 / usb 9). |
| `CHANGELOG.md` | 2026-06-04 | ✅ Fresh | Kept current **per-cut** through `[1.44.9]` (the 1.39.x VFS-lift, 1.40.x exec-from-disk, and the full 1.41.x shell-separation arc each got per-cut entries in-flight). Per-arc history is the at-a-glance ledger the forward-facing roadmap points back to. |
| `CLAUDE.md` | 2026-05-21 | ✅ Fresh | Durable-only structure; volatile state correctly deferred to state.md. SemVer cut at 0.1.0 noted; no rule drift across the 1.31.x → 1.38.x arcs (verified 2026-05-28 incidentally during this sweep — kashi vendoring + jbd2 are all in state.md / CHANGELOG, not CLAUDE.md, which is the intended pattern). |
| `BENCHMARKS.md` | 2026-05-11 (stale) | 🟠 Deferred to 1.42.x | **Resolved as a 1.42.x item (user, 2026-06-04):** not a doc "policy" question — it's a generated artifact, and benchmarks haven't been run because 1.31.x→1.41.x was all *functionality* (storage / net / FS / exec / shell-separation), not perf. Perf is **1.42.x**'s dedicated job, so this stays stale until then. **Finding (2026-06-04): the generator is BROKEN** — `scripts/bench.sh` builds `build/agnos_bench` via `cyrius build -D ARCH_X86_64 kernel/agnos.cyr` WITHOUT prepending `../kashi/src/font_data.cyr`, so it fails on `KASHI_FONT_VGA_8X16` undefined (`fb_console.cyr:485`). It broke at the **1.37.5 kashi fold-in** (when `build.sh`/`test.sh` started prepending the font core) and hasn't run since — hence the 2026-05-11 date. **1.42.x step 1 = fix `bench.sh` to mirror `build.sh`'s kashi prepend, THEN regenerate.** |
| `CONTRIBUTING.md` | (pre-v1.27) | 🔵 Evergreen | Standard contribution guide. Re-read on minor closeout. |
| `SECURITY.md` | (pre-v1.27) | 🔵 Evergreen | Reporting policy. Re-read on minor closeout. |
| `LICENSE` | (genesis) | 🔵 Evergreen | GPL-3.0-only verbatim. |
| `VERSION` | 2026-06-10 | ✅ Fresh | **`1.44.20`**. Bumped by `scripts/version-bump.sh` per-cut; sole source of truth (cyrius.cyml resolves via `${file:VERSION}`). |
| `CODE_OF_CONDUCT.md` | 2026-05-11 | ✅ Fresh | Contributor Covenant v2.1 reference. No drift. |

## Tier 2 — `docs/architecture/`

| File | Last touched | Status | Notes |
|---|---|---|---|
| `architecture/kernel-font-namespace.md` | 2026-09-13 | ✅ Fresh | **1.57.3**: Invariant 5 rewritten as the AP-stack arc — the 1.57.2 measurement kept as history, the region-7 direct-map resolution, the one invariant left (`LOAD end <= 0x370000`, gate 34 relabelled), the `ap-stack-smoke.sh` runtime oracles and both mutants; Invariant 2's single-reader rule retired; Gates table +1 row. **NEW at 1.57.2.** The kernel-owned `/fonts` namespace (`core/kfont.cyr`): verify-before-expose and the cyrius even-length ≥ 64 KB literal defect that makes it load-bearing; 4 KB chunks read once; the 2 MB direct-map region and why it is allocated after `cr3_load(0x1000)`; prefix intercept, not a mount; the kashi-style `build.sh`/`test.sh`/`bench.sh` fold-in + `REKHA_REF`; the measured layout (`LOAD` end `0x35E770`, AP stacks inside `.rodata`, gate 34 — the 1.57.2 state, now history). Companion to ABI §3.5. Numbers are 1.57.2 measurements unless labelled 1.57.3 — re-measure, do not copy forward. |
| `architecture/kernel-stacks-and-preemption.md` | 2026-09-24 | ✅ Fresh | **NEW at 1.57.6** (Path 2 bites S3.1–S3.3, extended by the fix pass). Invariants 1–6: a process's kernel stack is its own for syscalls AND interrupts (the `SCF_*` frame, the stub register contract, fail-STOP tops + the `#DF` COM1 line + `kstack_check_entry`); `on_cpu(old) = −1` only from `sched_frame_iretq` (INV-11); READY-only picks; non-preemptible lock holders and ISR bodies; CPL0 frames switched only on their own CR3; the out-of-band entries. The region-7 map and guard pages. Extends with S3.4+ (the voluntary switch, BLOCKED). |
| `architecture/spawn-and-fd-lifetime.md` | 2026-09-24 | ✅ Fresh | **NEW at 1.57.6** (S2 + fix pass). Per-process spawn arms and when they clear; pipe buffers live until the last reference anywhere (the one-`fs_lock`-hold rule for every dropper); CLEANFD's shape; Invariant 4 — a CPU leaves a dying process's CR3 before `on_cpu` is released and compares against the LOADED CR3 (S7 must keep it). |
| `architecture/kernel-clocks.md` | 2026-09-24 | ✅ Fresh | **NEW at 1.57.6** (S1). The three clocks (`timer_ticks`/#40, the TSC/#95, the klog timebase); the PM-timer reference; −1 from `#95` permanent after the pre-userland retry (Invariant 2: kernel code keyed on `tsc_per_us` must handle 0); the `lapic_calibrate` throttle limitation with measured numbers (step S1b fixes it). |
| `architecture/overview.md` | 2026-06-10 | ✅ Fresh | **1.44.9 catch-up sweep (current)**: 34→43 (0-42) everywhere; the cooperative→**preemptive ring-3** process-model rewrite (kthread_create + preempt gate, per-proc CS/SS, timer-sliced, concurrent exec+exit, ELF spawn); new sysinfo/graphics/timing/input syscall subsections; size 1,123,864 B; SMAP/memory-map notes intact. **Earlier 1.41.11**: header cyrius 6.0.3→6.0.56, 28→34 syscalls (0-33); boot/process model rewritten for the shell-separation (kybernet execs `/bin/agnsh` ring 3, in-kernel `shell()` = recovery REPL), exec-from-disk (`elf_load_from_file`→`exec_and_wait`→`proc_reap`, iron-validated 1.40.x), the mount-routed VFS (ext2 at `/`, FAT/exFAT at `/mnt/*`), and the `VFS_SEC_WFILE` write-fd (1.41.7); load-bearing memory-map + SMAP `stac`/`clac` notes kept intact. **Earlier 2026-05-26 (v1.35.0)**: header to 40+ subsystems + cyrius 6.0.1 + iron-validation status; boot sequence + subsystem diagram + Block-I/O and Networking prose rewritten for the storage stack (5-backend block layer + GPT), the r8169/DHCP networking stack, and read+write filesystems; "FAT16 read-only" retired; shell count 19 → 28. Memory-map table + Process Model SMAP/stac/clac notes left intact (still load-bearing). |

## Tier 3 — `docs/audit/`

| File | Last touched | Status | Notes |
|---|---|---|---|
| `audit/2026-04-13-security-audit.md` | 2026-04-13 | 🔵 Frozen (dated) | Audit report — dated artifact. Findings should be cross-referenced against current code; next audit pass produces a new `YYYY-MM-DD-*.md`, not an edit to this one. |

## Tier 4 — `docs/development/`

| File | Last touched | Status | Notes |
|---|---|---|---|
| `development/roadmap.md` | 2026-06-04 | ✅ Fresh | Kept current **per-cut**: the 1.41.x bite ladder (§ 1.41.x Shell Separation Arc) is maintained through 1.41.11 (arc software-complete, iron burn staged at agnosticos `#tracker-141x-cycle`); the "Current" pointer + arc summary bumped each cut. **Earlier 2026-05-26**: restructured to forward-facing (per user directive): removed the completed "Shipped" arc ledger, the 1.30.x recap, all ✅-closed "Next cycle" rows, and the completed Security-Hardening / Multi-Architecture / Planned tables (history now lives in CHANGELOG). Retained: Current pointer + 1.35.x active theme, the active/near-term table, slotted-future minors (1.37–1.45), deferred items, the platform decade map, and the cyrius-PIE-gated KASLR section. |
| `development/state.md` | 2026-06-10 | ✅ Fresh | Kept current **per-cut** through 1.44.20 (Version table, build size 1,193,072 B, the giant arc-narrative head rolled each cut; the 1.41.x shell-separation arc's per-bite history is in the narrative). **Earlier 2026-05-26**: body un-frozen from its 1.31.1 shape: Build artifacts (475,096 B → 798,936 B; cyrius 5.11.59 → 6.0.1; per-cut trajectory trimmed to a CHANGELOG pointer), source rollup (66 → 71 files, core 22 → 26, usb 8 → 9), subsystem table (added r8169 / DHCP / USB-MS / RAM-disk / ext2-4 / FAT / exFAT / FS-write-guard rows; fixed multiboot label + AHCI iron status + shell count + 5-backend block layer), In-flight + Recently-closed sections, headline to the 1.35.x catchup-tidbits theme. |
| `development/build.md` | 2026-06-10 | ✅ Fresh | **1.44.9 catch-up sweep (current)**: added the gates accreted across 1.42.x-1.44.x — `THREAD_SELFTEST`/`RING3_SELFTEST` (1.44.x), `DOOM_SELFTEST` (1.43.x), `KLUG_SELFTEST` (1.42.x), `FB_ANSI_SELFTEST`, `HARDENING_SELFTEST`. **Earlier 1.41.11**: added the gates `scripts/build.sh` accreted across 1.40.x/1.41.x — `EXEC_SELFTEST` (1.40.x exec-from-disk), `FS_SYSCALL_SELFTEST` (1.41.3 FS-syscall selftest, `fssys: ALL PASS`), `SYSCALL_HARDEN_SELFTEST` (1.41.6 ingress-hardening regression, `shsys: ALL PASS`) — confirmed the documented list now matches build.sh. **Earlier 2026-05-26**: flag table completed: was current through the storage arc (`AHCI_RW_DEMO` / `MSC_RW_DEMO` / `RAMDISK_ENABLE`) but missing the 7 networking/FS gates `scripts/build.sh` accreted since — added `NET_VERBOSE` (1.32.x) + `EXT2_WRITE_SELFTEST` (1.33.x) + `FATFS_SELFTEST` / `FATFS_WRITE_SELFTEST` / `EXFAT_SELFTEST` / `EXFAT_WRITE_SELFTEST` / `FAT_ALLOW_ESP_WRITE` (1.34.x), plus FS-selftest enabling examples. All 13 build.sh gates now documented. |
| `development/agnos-userland-abi.md` | 2026-09-24 | ✅ Fresh | **1.57.6**: rows 3/25/37/43/62/97/99 + §4.6 + a new §4.8 (`#43` flags, `SPAWN_E_*` codes, per-process spawn arms, recipes) from S2; #40/#95 (PM-timer calibration, −1 permanent) from S1; row 4's same-cut claim corrected. **1.57.2**: §3.5 `/fonts` path contract added (no syscall row — no number minted; `syscall-abi-check` unaffected) + a §3.1 `open` pointer. Earlier per-cut corrections are in the dated blocks above (1.57.1 §4.4, 1.56.60 row 13, 1.56.58 §4.5, 1.56.56 rows 103/104, 1.56.55 row 96, 1.56.54 four rows). ⚠ This row did not exist until 1.57.2 although the file is the most-corrected doc in the repo; §2 row 7 (`open`) still carries the pre-1.41.3 "initrd_open ONLY" text and is owed a rewrite. |
| `development/kybernet-bridge.md` | 2026-06-10 | ✅ Fresh | **1.44.9 catch-up sweep**: surface ref 0-33→0-42. **1.41.11 sweep — the stale notes corrected.** The "26-syscall interface" framing now says the kernel surface grew to 0-33 (kybernet's bridge still uses its original 26-call subset). The `open`/`mkdir`/`rmdir`/`sync` "Noop" rows are FIXED — all made real at v1.41.3 (mount-routed). Added a "post-kybernet additions (26-33)" table (mmap/munmap + the v1.41.3 FS group) marked NOT part of the bridge. The bridge *design* (agnosys dual backend) is genuinely unchanged since v1.21.0. |
| `development/security-hardening.md` | 2026-06-04 | ✅ Fresh | **1.41.11 sweep**: the S1-S13 v1.28.0 framework is a HISTORICAL doc (kept verbatim — accurate for what it covers), but it predated the 1.41.x ring-3-ingress hardening. Added a **"Since this was written"** note cross-referencing the second hardening front (1.41.5 type-confusion/ceiling/bounds, 1.41.6 regression net, 1.41.10 write-fd) → agnosticos `kernel-1415-hardening-audit.md`. The S7 Option-A PIE-KASLR deferral still lives in roadmap.md (cyrius v6.1.x). |
| `development/syscall-additions.md` | 2026-06-10 | ✅ Fresh | **1.44.9 catch-up sweep (current)**: surface 38/34 → 0-42 (43); added per-slot rows 34=uname/35=sysinfo/36=klog (1.42.x) + 37=execwait/38=fbinfo/39=blit/40=uptime_ms/41=sleep_ms/42=kbscan (1.43.x); `waitpid`#4 non-blocking note. **Earlier 1.41.11 — the "still 26" claim CORRECTED.** Surface is **0-33 (34)**: mmap(27)/munmap(28) at 1.35.3/.4, then the 1.41.3 FS buildout — getdents(29)/unlink(30)/rename(31)/link(32)/stat(33) + the `open`(7) mount-route + `mkdir`(9)/`rmdir`(10)/`sync`(12) made-real + the **a4=r10** 4th-arg ABI extension (the syscalls userland agnsh needs now that the shell is in ring 3). Full per-slot table with landing versions, derived from the live `ksyscall` dispatcher + cross-checked vs `agnos-userland-abi.md`. (The 2026-05-26 "still 26" was already stale then — mmap/munmap had landed at 1.35.3/.4; the body table is now the canonical-pointer-backed truth.) |

## Tier 5 — `docs/development/issues/`

| File | Last touched | Status | Notes |
|---|---|---|---|
| `issues/2026-05-15-cyrius-nonzero-gvar-init-not-honored.md` | 2026-05-15 | 🟢 Live | **NEW since v1.28.4 sweep**. Upstream cyrius bug surfaced via the v1.30.x Path-C kernel/version.cyr design — kmode `var` globals with non-zero initializers don't honor those initializers because PARSE_PROG runs before EMIT_GVAR_INITS, so the kernel program body executes before globals get their non-zero values. Worked around in agnos by wrapping banner literals in `fn` bodies (rodata pointer baked in at compile time, no runtime init dependency). Upstream fix is a cyrius v5.12.x+ concern; agnos workaround is durable. |
| `issues/2026-09-23-*.md` (nine) + `issues/2026-09-24-msc-cdb-buffer-is-two-bytes.md` | 2026-09-24 | 🟢 Live | The daimon/patra filings of 2026-09-23 still open, each with a **Status** header naming its 1.57.x step (S3c: sleep_ms, flock · S4: inbound SYN, recv EOF · S5: socket owner, loopback-only · S6: send/connect hold the CPU · S7: end/stop/continue · S8: limits) and noting the Path 2 foundation landed in 1.57.6. The MSC file is new at 1.57.6 (arising repair, not fixed in the cut). |
| `issues/archived/2026-09-23-{tsc-calibration-refused-stops-the-us-clock,spawn-path-args-cannot-contain-spaces,spawn-path-failure-gives-no-reason,child-inherits-every-fd-and-spawn-arms-leak}.md` | 2026-09-24 | 📦 Archive | **Closed at 1.57.6.** Status headers rewritten (RESOLVED + what shipped + the gate: `tsc-smoke` / `spawn-smoke` markers) and Resolution blocks appended answering each ask and what the change broke (nothing observed; the pipe UAF and a `-smp 4` triple fault were found and fixed on the way), then moved. |
| `issues/archived/2026-09-13-no-proportional-face-on-the-target.md` | 2026-09-13 | 📦 Archive | **Closed at 1.57.2, same day as filed.** crab's ask for an `open()`-able TrueType face; operator ruling → rekha, kernel-embedded. Resolution header: what shipped (`/fonts/default.ttf` + provenance alias, verify-gated), what crab does (the load only), what the change broke (mountlist unchanged; size gates re-derived; AP-stack hazard filed; aarch64 no worse; rekha tag uncut), and the **dhancha** blocker that remains and is not ours. Original filing verbatim below the rule. |
| `issues/archived/2026-09-13-ap-stacks-inside-kernel-rodata.md` | 2026-09-13 | 📦 Archive | **Closed at 1.57.3, same day as filed** (operator decision: the filing's first option). Filed from the 1.57.2 review: the AP1–3 boot/TSS stacks at `0x310000–0x340000` sat inside kernel `.rodata` since the face embed (rekha chunks ~52..100, 275 B margin), tolerated by the 1.57.2 gate 34. Resolution block: relocated to region-7 direct-map windows (tops `DIRECTMAP_BASE + 0xFD0000 + cpu*0x10000`, region 7 now full), the three sites before/after, why direct-map and why the BSP stays, gate 34 reduced to `LOAD end <= 0x370000`, the `-smp 4` selftest + smoke with both mutants' evidence, what was checked for breakage before archiving (three smokes, check.sh 34/34, fmt + kprint-len). Original filing verbatim above it. |
| `issues/archived/2026-04-27-serial-putc-cc5-regression.md` | 2026-05-11 | 📦 Archive | **Closed at v1.28.1**. Resolution section (matched-conditions re-measurement under cyrius 5.10.44 / QEMU 11.0 / Ryzen 7 5800H / TCG; bench delta table showing cc5 broadly equal-or-better than cc3; `serial_putc` outlier explained by QEMU UART-emulation latency, not codegen) prepended to the original body. Frozen. |
| `issues/archived/2026-04-27-memory-isolation-deep.md` | 2026-05-11 | 📦 Archive | **Closed at v1.27.1**. Resolution section (SMAP root cause + observation-to-mechanism table + process note on the hypothesis class that misled triage) prepended to the original body. Frozen — refer back but do not edit. |
| `issues/archived/2026-04-27-cr3-load-helper.md` | 2026-05-11 | 📦 Archive | Closed alongside the memory-isolation fix at v1.27.1 — the v1.26.0 helper was a real fix, just not the whole one. |
| `issues/archived/2026-04-27-cyrius-fmt-tracks-braces-in-comments.md` | 2026-04-27 | 📦 Archive | Closed at v1.26.1 (cyrius 5.7.22 fmt fix). Frozen. |

## Tier 6 — `docs/development/proposals/`

| File | Last touched | Status | Notes |
|---|---|---|---|
| `proposals/2026-05-11-kaslr-scope.md` | 2026-05-18 | 🟢 Live | Option B (data-only) **shipped at v1.28.0** — `pmm_next_free` randomization, RDRAND-seeded entropy, sign-mask hygiene, memory-isolation phys-move. Option A (full PIE binary KASLR) deferred to cyrius v6.1.x where PIE codegen lands. The proposal stays live (not archived) because Option A is a real future candidate; archival when full KASLR ships or is permanently retired. Status section confirmed via S1 of the 2026-05-18 doc-staleness audit (security-hardening.md S7 deep-dive section now references this proposal explicitly). |
| `proposals/2026-12-28-fae-executable-format.md` | 2026-12-28 | 🟢 Live | FAE and DUST, AGNOS's own executable format and its debug information. Accepted 2026-12-28. Stage 1, the loader, is built in 1.59.0. Cyrius's half is filed in its repo. |
| `proposals/archive/2026-04-27-acpi-identity-map-ceiling.md` | 2026-04-27 | 📦 Archive | Closed at v1.25.0 (`pt_init` extended to cover 0–4 GB). |
| `proposals/archive/2026-04-27-cc5-kernel-boot-shim-regression.md` | 2026-04-27 | 📦 Archive | Closed at v1.24.0 (cyrius 5.7.19 kmode emit-order fix). |

---

## Next sweep targets

**Sweep status (2026-06-04, 1.41.x arc-complete sweep)**: README, architecture/overview.md, syscall-additions.md (the "still 26" → 0-33 correction), build.md (3 new gates) brought current through v1.41.11 via the 4-agent doc-update workflow; this ledger refreshed; VERSION + CHANGELOG + state.md + roadmap confirmed per-cut-current. `kybernet-bridge.md` + `security-hardening.md` ALSO updated this sweep (follow-up pass): kybernet-bridge's stale `open`/`mkdir`/`rmdir`/`sync` noop notes corrected + the surface-growth framing + the 26-33 additions table added; security-hardening.md got a "Since this was written" cross-reference to the 1.41.x ring-3-ingress hardening front. The only Tier-1 carry-forward left is the **BENCHMARKS.md policy decision** (below). Remaining queue:

1. **`BENCHMARKS.md` → RESOLVED as a 1.42.x item** (no longer a doc "policy" carry-forward). It's a generated artifact; it's stale because 1.31.x→1.41.x was functionality, not perf, and perf is 1.42.x's job. **Prerequisite for 1.42.x: `scripts/bench.sh` is BROKEN** — it doesn't prepend kashi `font_data.cyr` (broke at the 1.37.5 fold-in; `KASHI_FONT_VGA_8X16` undefined), so fix the generator's kashi prepend (mirror `build.sh`) before any perf-band regenerate.
2. **`development/build.md` read-through** — confirm its compile-gate flag list matches the current `scripts/build.sh` (the 1.34.x arc added `EXFAT_SELFTEST` / `EXFAT_WRITE_SELFTEST` / `FAT_ALLOW_ESP_WRITE`).
3. **`scripts/build.sh` cosmetic banner** — still prints stale `multiboot2 (ELF64): OK` + `Boot: pending shim rewrite` labels; should reference Path C (also tracked as a roadmap near-term item).

---

## Forward doc-policy commitments

- **`state.md` is bumped by `scripts/version-bump.sh`** — exercised end-to-end at v1.27.2 / v1.28.0 / v1.29.0 / v1.30.0 / v1.30.7 (Kernel row, Last-refresh date, Released date updated by the script with no manual edits). The sed regexes use `#` as delimiter to avoid the ERE-`|`-alternation bug that surfaced at v1.27.1.
- **Doc-health is refreshed at minor-closeout, AT LATEST** — the 2026-05-18 audit named this after the ledger aged out across THREE minor releases. **It happened again**: this ledger sat at v1.30.7 across the 1.31.x / 1.32.x / 1.33.x / 1.34.x arcs (FIVE minors) until the 2026-05-26 sweep. The commitment ("touch doc-health on every minor cut, even just a header bump confirming nothing moved") is sound but was not honored — the cut flow runs `version-bump.sh` (which does *not* touch this ledger) and the manual body sweep keeps getting deferred to the next cycle-open. **Practical fix**: fold a doc-health touch into the cycle-OPEN sweep (when the body sweep happens anyway), not the cycle-close, since cycle-opens reliably trigger a docs pass and closes don't.
- **Script-fresh / body-stale gap is now named**: `scripts/version-bump.sh` refreshes the cheap fields (VERSION, kernel/agnos.cyr banner comment, state.md header date + Version-table row, roadmap.md "Current" line). Body prose drifts independently. Doc-health audits at minor-cut must specifically inspect body prose against header dates, not trust matching headers.
- **Issue-doc archive on resolution** — when an issue doc closes, move it into `issues/archived/` with a prepended **Resolution (vX.Y.Z)** section. Never delete; the resolution narrative is the audit trail.
- **Proposals graduate or die** — a proposal that sits in `proposals/` for more than one minor without progress should be either accepted (promote to a roadmap item with an ADR if the decision is non-obvious) or archived with a `Status: rejected` note.
