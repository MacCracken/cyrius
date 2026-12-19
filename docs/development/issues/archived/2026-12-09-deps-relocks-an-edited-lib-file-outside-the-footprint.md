# A lock-writing resolve re-hashes an edited `lib/` file outside its footprint, and says the lock keeps it — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane cbt, wave 1; commits `a9822e8e8`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § The cyrius CLI — lint, deps, features, port, the environment reader)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-09: the
[repro](../repros/2026-12-09-deps-relocks-an-edited-lib-file-outside-the-footprint.sh) exits 1.
**Placement:** 6.7.20 — repair release 2 (cbt lane, wave 1, unit B2; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-12-09, bhava's Rust → Cyrius port (M0 part 3b; the dependency-bundle probe P12,
`bhava/docs/development/port-parity.md` §14.6, rounds r2 and r3v). A line appended to `lib/jantu.cyr` to test P12's
name check was stamped into `cyrius.lock` by `cyrius build --features store`, whose footprint does not hold jantu.
**Severity:** Medium. Nothing fails, which is the problem. Before the resolve, `cyrius deps --verify` and
`cyrius deps --locked` both name the edited file; after it, both pass, while the run's own note says the lock kept the
file. The guide calls the lock "a contract, not a cache" (§ `cyrius.lock` is a contract), and the archived hisab
filing that made it one (6.6.4) was High for the same outcome on a file inside the closure.
**Affects:** cyrius 6.7.18 (the repro, x86_64 Linux): `cyrius deps`, `cyrius build` and every resolving verb, whenever
the resolve owes a lock write; `deps --verify` and `deps --locked` afterwards. Earlier releases were not run.

## Summary

A resolve that owes a lock write (a named dependency resolved, `--relock`, or a trailer to stamp) rewrites
`cyrius.lock` by hashing every `.cyr` under `lib/`. That includes the files this resolve did not vendor: the module of
an optional dependency whose feature is off, a stdlib leaf dropped from `[deps] stdlib`, the module of a dependency
dropped from the manifest. When such a file was edited by hand, its edited bytes become its lock row.

The same run then prints the 6.7.12 note for that file, `note: 1 file in lib/ is outside the declared footprint — this
resolve did not vendor it, and lib/ and cyrius.lock keep it:`, and names it. `lib/` keeps the file, but the lock does
not keep its row: the row now holds the edit. The guide says of the note "Nothing is written or deleted for it".
`deps --verify` then reports every file verified, and `deps --locked` passes unless it names the edited file's own
feature. Nothing tells the user that a row moved.

`cyrius lib sync` already does the right thing for the same case: since 6.6.17 it re-locks only the files it wrote and
keeps every other file's row as loaded, so a local edit still fails `--verify`
(`tests/gates/toolchain/lib_sync_relocks.sh` axis 4). The resolve has no such rule. Under an unchanged pin nothing
compares an out-of-footprint file with its row before re-hashing it: the 6.6.4 guard covers stdlib leaves the resolve
vendors, and D19's refusal (6.7.12) covers out-of-footprint files only at a moved pin. Gate axis 2e covers an
out-of-footprint file off the snapshot under an unchanged pin, but only through the explicit `deps --relock`.

## Reproduction

[The repro](../repros/2026-12-09-deps-relocks-an-edited-lib-file-outside-the-footprint.sh) builds a throwaway
`CYRIUS_HOME` (a copy of the installed 6.7.18 `lib/`, its `bin/` linked) and two `file://` git origins under
`build/upstream-repros/`, and writes nothing under `~/.cyrius`:

```sh
sh docs/development/issues/repros/2026-12-09-deps-relocks-an-edited-lib-file-outside-the-footprint.sh; echo $?
```

Output on cyrius 6.7.18, x86_64 Linux (the note's first line shortened with `…`; the Summary quotes it whole):

```
== A: cyrius deps --features fa,fb, then an edit of lib/bb.cyr (outside fa's footprint)
   lock row lib/bb.cyr: 26165ceafe181165   lib/bb.cyr now hashes: c0c42b5d15abc6ba
   deps --verify: 16 verified, 1 failed
   deps --locked --features fa: rc 1
     differs: lib/bb.cyr: its bytes do not match cyrius.lock
-- cyrius build --features fa
   1 deps resolved
   cyrius.lock: 17 deps locked, 2 commit-pinned (1 re-verified)
   note: 1 file in lib/ is outside the declared footprint — … and lib/ and cyrius.lock keep it:
     lib/bb.cyr
     `rm <file> && cyrius deps --lock` drops one from lib/ and cyrius.lock
   OK (35536 bytes)
   lock row lib/bb.cyr: c0c42b5d15abc6ba   lib/bb.cyr last line: # edited
   deps --verify: 17 verified, 0 failed
   deps --locked --features fa: rc 0
     --locked: lib/ and cyrius.lock are exactly what the tags resolve
   deps --locked --features fa,fb: rc 1
     differs: lib/bb.cyr: cyrius.lock records c0c42b5d15abc6ba..., the tags resolve 26165ceafe181165...
== B (control): a default build, no named dep resolved, with lib/aa.cyr edited
   cyrius.lock unchanged
   deps --verify: 16 verified, 1 failed
== C: no features; vec dropped from [deps] stdlib, kept in lib/ and edited; aa and bb plain named deps
   lock row lib/vec.cyr: 0566d0b778ac0e41   lib/vec.cyr now hashes: 94c80c66e8302bbc
   deps --verify: 17 verified, 1 failed
   deps --locked: rc 1
     differs: lib/vec.cyr: its bytes do not match cyrius.lock
-- cyrius build
   2 deps resolved
   cyrius.lock: 18 deps locked, 2 commit-pinned (2 re-verified)
   note: 1 file in lib/ is outside the declared footprint — … and lib/ and cyrius.lock keep it:
     lib/vec.cyr
     `rm <file> && cyrius deps --lock` drops one from lib/ and cyrius.lock
   OK (43880 bytes)
   build/main exits 42 (42: it compiled the edited lib/vec.cyr)
   lock row lib/vec.cyr: 94c80c66e8302bbc
   deps --verify: 18 verified, 0 failed
   deps --locked: rc 0
     --locked: lib/ and cyrius.lock are exactly what the tags resolve
A re-stamped: 1; C re-stamped: 1
repro: DEFECT PRESENT (an edited lib/ file outside the footprint was re-hashed into cyrius.lock)
```

- Row A is a feature subset. After the build, only a `--locked` that also names `fb` still sees the edit.
- Row B is the control: a resolve that owes no write leaves the lock alone, and `--verify` keeps failing.
- Row C needs no feature. The program includes `lib/vec.cyr`, which is no longer declared, so the build compiles the
  project's edited copy (include resolution is CWD-first), and afterwards the lock, `--verify` and `--locked` all
  vouch for it. That is the shape of the
  [open unlisted-include issue](2026-11-16-unlisted-stdlib-include-resolves-from-the-toolchain.md), met from the
  other side: there the undeclared module is absent from `lib/` and compiles from the toolchain; here it is present,
  edited, and locked by the resolve.

Expected: in rows A and C the edited file keeps its old row, so `--verify` and `--locked` still name it after the
build, and the note is true.

## Root cause

- `_deps_finish` (`cbt/deps/resolve.cyr:427–439`) owes a lock write when `copied > 0`, under `--relock` or for a
  trailer to stamp, and then calls `cmd_deps_lock` (`cbt/deps/lock.cyr:677`).
- `cmd_deps_lock` writes every row through `_deps_lock_dir("lib", …)` (`cbt/deps/lock.cyr:756`, defined at `:313`),
  which hashes each `.cyr` the lib/ walker lists. Only `lib sync` keeps other rows: the `_dep_lock_only` branch
  (`cbt/deps/lock.cyr:323–334`, 6.6.17) writes a file's loaded row, through `_lock_file_hash_lookup`, instead of its
  hash.
- The resolve already knows its footprint: `_dep_closure` (`cbt/core.cyr:118`, 6.7.12) holds every path
  `_dep_copy_file` vendored, and `_dep_out_of_closure` (`cbt/deps/resolve.cyr:517`) lists the rest. Nothing passes it
  to the lock writer.
- The note, `_dep_say_out_of_closure` (`cbt/deps/resolve.cyr:632`, called at `:445`), runs after the write, and its
  text is fixed whatever the write did.
- `--locked` checks each file the tags do not produce against the committed lock row only
  (`cbt/deps/dry_run.cyr:288–311`, commented "a default resolve keeps them and re-hashes them"), so it passes once the
  row has been re-stamped.

## Proposed fix

1. Give the resolve `lib sync`'s rule. When `cmd_deps_lock` runs after a resolve (`_dep_closure != 0`) and not under
   `--relock`, write each `lib/` file outside `_dep_closure` with its loaded row, as the `_dep_lock_only` branch does.
   A file with no loaded row can be hashed as today, or left unlocked so that `--verify` names it; that choice is
   triage's. The note then becomes true, and `--verify` and `--locked` keep naming the edit until the user runs
   `deps --relock`, `rm <file> && cyrius deps --lock`, or the resolve that vendors the file.
2. Or refuse, as the 6.6.4 leaf guard does: when an out-of-footprint file's bytes differ from its row, name it with
   both hashes, write no lock and exit 1, with `--relock` the explicit accept.
3. At least, make the note say what happened: name a file whose row this resolve moved as re-locked, not kept.

Option 1 changes no exit status and keeps every unedited file's row byte for byte. Gate shape: rows A and C of the
repro as axes beside `lib_sync_relocks.sh` axis 4, each asserting the old row, `--verify` failing by name and
`--locked` failing by name after the build.

## Consumer-side workaround

Run `cyrius deps --locked` before any build, naming every feature, and fail on its exit status. bhava's gate does
this as its first step (`bhava/scripts/gates.sh`: `cyrius deps --locked --features "$ALL_FEATURES"`), so an edit
outside a build's footprint fails CI before a build can re-stamp it. With `lib/` and `cyrius.lock` committed,
`git status` also shows both the edit and the moved row.
