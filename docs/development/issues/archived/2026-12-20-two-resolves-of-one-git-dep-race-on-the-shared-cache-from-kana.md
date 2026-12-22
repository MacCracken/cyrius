# Two resolves of one git dependency race on `~/.cyrius/deps`, and the second calls the first's clone tampered — open (from kana) — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane deps, wave 1; DP-1 and the review fixes DP-1r – DP-1r4, commits `d5c98e138`, `58b090679`, `6af86cc7b`, `89aff344f` and `467d6dedc`, with DP-3 `fcb3bcd41`, the layout of two of its rows. Two resolves of one git dependency at once on a cold cache now both exit 0. The filing's first proposed fix is in: a clone is built in a private `<name>/.<key>.tmp-<n>` beside its entry (created exclusively, its name 62 bits of the CSPRNG, held with `flock` while git runs) and renamed into place whole. The resolve that loses the race drops its copy and verifies the winner's, so `refusing tampered cache` means only a complete checkout that is damaged, in the same words. A directory a killed resolve left is removed by the next resolve of that dep and never read as an entry; on a filesystem without `flock` it stays until removed by hand. `cyrius update`'s re-fetch of an untagged dep builds aside and swaps under a lock that its readers hold shared, so a resolve that meets the swap finishes on the checkout it began with. The filed repro itself needs kana's `[deps.hisab]` over the network and was not run. The coordinator's stand-in, the filing's loop with `[deps.sakshi]` tag 2.7.1, failed one of two resolves in 5 tries of 5 on 6.7.24 and in 0 of 5 on the lane's final CLI. Locally, 6 resolves at once went from 15 of 18 failed to 0 of 60. The workaround (one `cyrius deps --locked` alone first) is no longer needed. No decision applied: a single resolve's answer is unchanged. Rows: tests/gates/toolchain/deps_cache_concurrent_resolve.sh R1 – R11 (R1, R3b – R3d and R5 – R8 RED on 6.7.24's code, R9 – R11 RED on DP-1 alone; R2a, R2b, R3a and R4 regression rows) with 10 mutants, each killed by its row, and cli_temp_dir_no_leak.sh's real-clone SIGTERM row with the mutant `clone_dir_left`. Measured on anshan, ecb, ach, pi, wine and cass. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — filed by kana's agent; reproduced 2026-12-20 on anshan with the installed 6.7.24 CLI, a scratch `HOME` as
in the repro and a project whose `[deps.sakshi]` (a fold, tag 2.7.1) stands in for kana's hisab: one of two resolves failed in 5 tries of 5. Twice
the loser's own `git clone` failed first (`git clone failed for dep 'sakshi'`: the winner's clone already filled the directory), then
the tampered-cache refusal; three times the refusal alone.
**Placement:** 6.8.0 — the git-dep cache race (the user, 2026-12-20: "kana found another dep issue and filed it"; deps lane, wave 1,
unit G1, placed at the 6.8.0 open, 2026-12-20) — never 7.x.
**Discovered:** 2026-12-20, kana's CI (GitHub Actions, ubuntu-26.04, a cold `~/.cyrius`), the first run with a `[deps.hisab]`.
**Severity:** Medium — a hard failure of a shipping consumer's CI, with a workaround (one resolve first, alone).
**Affects:** cyrius 6.7.24.

## Summary

The git-dep cache is `<CYRIUS_HOME or ~/.cyrius>/deps/<name>/<tag>`, one for every project on the machine. Two `cyrius` commands that
resolve the same dependency at once, from two trees, both find it absent and clone into the same directory. The one that looks while the
other is still cloning sees a directory with no `.git` yet and stops with `refusing tampered cache`; its build or test fails. kana's
`scripts/gates.sh` runs its lanes in copies of the tree, nine at a time, each with its own `cyrius test` / `cyrius build`, which is how
the toolchain's own rule ("two cyrius commands never share a tree") is kept: on CI's cold cache, 3 of its 9 lanes failed this way.

## Reproduction

Any project with a `[deps.X]` git dependency, a cold cache, and two resolves at once:

```sh
real=$HOME/.cyrius
export HOME=$(mktemp -d)                       # a cold deps cache: everything else linked from the real toolchain home
mkdir -p $HOME/.cyrius/deps
for f in bin lib versions current; do ln -s $real/$f $HOME/.cyrius/$f; done
export PATH=$HOME/.cyrius/bin:$PATH
cp -a project /tmp/a; cp -a project /tmp/b      # kana at 3d49cad (MacCracken/kana), which has [deps.hisab] tag 3.5.0
(cd /tmp/a && cyrius deps) & (cd /tmp/b && cyrius deps) & wait
```

On the filer's machine (x86_64 Linux, cyrius 6.7.24, 2026-12-20), five tries of five with the cache emptied before each: one of the two
resolves exited 0 and the other 1, four times `a` and once `b`, ending:

```
error: cached checkout for dep 'hisab' tag '3.5.0' does not match its source — refusing tampered cache: its .git is missing, is not a real directory, or git cannot read it.
  cache: /home/runner/.cyrius/deps/hisab/3.5.0
  or: rm -rf /home/runner/.cyrius/deps/hisab/3.5.0   (re-clones from the remote on the next resolve).
0 deps resolved, 1 errors
```

The text above is CI's. kana's gate reproduced it on a cold cache (a scratch `HOME`) and never on a warm one: a complete cache is
re-verified by nine lanes at once without trouble.

## Root cause (if known)

`cbt/deps/names.cyr` `_dep_clone_dir` gives every resolve the same final path, and the clone writes there in place; the tampered-cache
check (`cbt/deps/git_cache.cyr`, around line 914) cannot tell a clone in progress from a damaged one.

## Proposed fix

Clone into a private directory beside the final one and `rename(2)` it into place when it is whole (a loser of the race finds the
winner's complete clone and verifies it), or hold a lock file on `<name>/<tag>` while cloning. Either way a reader never sees a half-made
checkout, and "tampered" keeps meaning tampered.

## Consumer-side workaround (if any)

kana's `scripts/gates.sh` runs `cyrius deps --locked` once, alone, before its lanes: it fills the cache and writes nothing in the tree.
Cold-cache gate runs pass with it (two of two).
