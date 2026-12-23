# sibci renders `${{ github.workspace }}` as empty, so a fold's CI step that uses it fails here and passes on GitHub — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane tool, commit `e26f33407`, and `d96819f66`. A workflow step gets `github.workspace` and the other values its runner knows, and what earlier steps wrote to `$GITHUB_ENV`, `$GITHUB_PATH` and `$GITHUB_OUTPUT`; a program the box does not have is a SKIP by name. Rows: tests/gates/toolchain/dev_helpers_match_golden.sh). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-22 on main 027a18af4 (6.8.0).
**Placement:** 6.8.1 — tool lane, wave 1, unit L2 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22, by sakshi 2.7.2 (the 6.8.0 fold wave).
**Severity:** Low — a dev tool's false FAIL; no fold's release is wrong.
**Affects:** `programs/folds/ci_steps.cyr`, `_ci_drop_exprs` and `_ci_env_apply`.

## Summary

Every `${{ .. }}` but `github.event.repository.name` renders as nothing. That is right for an unset context value, but
`github.workspace` is always set on GitHub: it is the checkout, which the runner knows (its copy). sakshi's
`WINEPREFIX: ${{ github.workspace }}/.winepfx` became `/.winepfx`, and two steps failed. By reading, `GITHUB_WORKSPACE`
is not set for the steps either.

## Reproduction

```sh
mkdir -p $D/demo/.github/workflows && cd $D/demo
printf '[package]\nname = "demo"\nversion = "0.1.0"\ncyrius = "6.8.0"\n' > cyrius.cyml
cat > .github/workflows/ci.yml <<'YML'
name: CI
on: [push]
jobs:
  build:
    runs-on: ubuntu-latest
    env:
      PREFIX: ${{ github.workspace }}/.prefix
    steps:
      - name: The workspace path is the checkout
        run: |
          echo "PREFIX=$PREFIX"
          [ "$PREFIX" = "$PWD/.prefix" ]
YML
git init -q . && git add . && git commit -q -m demo
cd <cyrius> && CYRIUS_FOLDS_ROOT=$D cyrius run programs/folds/sibci.cyr demo HEAD $D/out
```

Got: `rc=1 ok=0 fail=1 skip=0`. Expected: `ok=1 fail=0`.

## Proposed fix

Render `github.workspace` as the copy's path in the env and in the scripts, set `GITHUB_WORKSPACE` to it, and a row in
the runner's gate. Beside it: a step skipped for `sudo` can set a variable through `$GITHUB_ENV` that later steps read,
so name the skipped step in the later FAIL line. And two finds of the same wave: a step whose program is not on the box
(`make`, a browser) is counted FAIL, not SKIP, so mabda and yantra can never read `fail=0` here.
