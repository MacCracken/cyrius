# programs/folds/

Release helpers for the **folded stdlibs** — the language's own stdlib repos that `lib/` vendors
(the list is [`docs/ecosystem.md`](../../docs/ecosystem.md)). Development tools, not shipped: no
tarball or installer copies this folder. They are cyrius programs (6.7.17: they replaced
`scripts/folds`' shell and Python, each with the same output on the same input —
[`tests/gates/toolchain/dev_helpers_match_golden.sh`](../../tests/gates/toolchain/dev_helpers_match_golden.sh)),
run from the cyrius checkout's root with `cyrius run` (their includes resolve from there), over
[`../dev/helper_common.cyr`](../dev/helper_common.cyr).

| File | What it does |
|---|---|
| `sibci.cyr` | runs one fold release's full GitHub CI locally, isolated, and prints one summary line |
| `run_ci.cyr` | runs a repo copy's `.github/workflows/*.yml` `run:` steps with GitHub's shell semantics (the runner sibci uses, `ci_steps.cyr`) |
| `ci_steps.cyr`, `ci_context.cyr` | the runner itself, included by both: the workflow's YAML and the steps; the `${{ }}` values, and why a step could not run here |
| `cymlcheck.cyr` | TOML-checks each part of a `.cyml` file (a manifest, or vidya's `[[entries]]` files) and counts the errors — tomllib's verdicts and messages (`tomlcheck.cyr`) |

## When it is used

**Every fold release, before it is handed to the user for tagging**: run `sibci.cyr` on the fold at
the release commit and read the summary. CLAUDE.md § *Ecosystem & stdlib*: a fold's CI runs
isolated — a clean `git archive` copy, a throwaway `HOME` + `CYRIUS_HOME`, GitHub's shell
semantics — never by hand-extracted steps. Folds only: a consumer's CI is never run from here.

`cymlcheck.cyr` is used whenever a `.cyml` file is edited by hand — vidya's entry files at each
release close, a fold's or this repo's `cyrius.cyml` — to compare the error count before and after.

## Usage

```sh
cyrius run programs/folds/sibci.cyr <fold> <commit-or-tag> [workdir]
#   e.g.  cyrius run programs/folds/sibci.cyr sankoch <release-commit>
#   several at once (one "<fold> <commit>" per line in list):
awk '{print $1, $2}' list | xargs -P4 -n2 cyrius run programs/folds/sibci.cyr

cyrius run programs/folds/run_ci.cyr <copy> --list          # the steps and shells it would run
cyrius run programs/folds/cymlcheck.cyr <root> [<file>...]  # <file>s relative to <root>
#   e.g.  cyrius run programs/folds/cymlcheck.cyr . cyrius.cyml
#         cyrius run programs/folds/cymlcheck.cyr ../vidya      # every tracked content/**.cyml
```

The summary line is `<fold> @ <commit> (pin <v>): rc=N ok=N fail=N skip=N`, followed by
` (N need a program not on this box: make, xxd)` when some of the skipped steps do (6.8.1); the step
log is `<workdir>/<fold>/ci.log`. `<fold>` is the fold's NAME under `$CYRIUS_FOLDS_ROOT`, never a path:
a path exits 2 before anything is removed, and a bad fold or commit (no pin read from the
archive's `cyrius.cyml`) exits 2 before the store is copied, each with a named message. **Read
`ok=N`, never `rc=0` alone**: a copy with no runnable step still reads `rc=0 ok=0`. Exit 1 means
an argument is missing or the run could not set up its shim or enter the copy; otherwise the exit
status is 0 and the summary line is the verdict.

| Variable | Default | Meaning |
|---|---|---|
| `CYRIUS_FOLDS_ROOT` | `$HOME/Repos` | where the fold checkouts live |
| `CYRIUS_STORE` | `$HOME/.cyrius/versions` | the installed toolchain store; the fold's pin must be a slot in it (exit 2 otherwise) |
| `CYRIUS_SCRATCH` | `${XDG_CACHE_HOME:-$HOME/.cache}/c6` | scratch root: the workdir is `$CYRIUS_SCRATCH/sibci`. A `[workdir]` argument beats it |
| `CI_JOB`, `CI_TIMEOUT` | all jobs, 1500 s | read by the step runner: one job only, the per-step timeout |

## What the isolation is

- **The copy** is `git archive <commit>` — committed files only — with every `path = "../X"` dep
  line in its `cyrius.cyml` commented out (a path dep beats a tag and would read the local
  worktree, not the release).
- **`CYRIUS_HOME`** is a throwaway holding a COPY of the store's slot for the fold's pin and an
  EMPTY `deps/`, so every dep tag is fetched from GitHub; **`HOME`** is a throwaway too, so a CI
  "Install Cyrius toolchain" step can never reach the live `~/.cyrius`.
- **`PATH`** is reset to the slot's `bin/`, a per-run shim and `/usr/local/bin:/usr/bin:/bin`.
  The shim, made at run time in a `mktemp -d` under the workdir, links `qemu-aarch64-static` (the
  name CI images use) to the caller's `qemu-aarch64`, and `cargo`, `rustc` and `rustup` each to the
  caller's — the first on its `PATH`, else in `$HOME/.cargo/bin` — under their own names (a rustup
  proxy reads which tool it is from its name); a tool the caller has none of is left out (6.7.20).
  GitHub's runner has Rust installed by rustup, its `RUSTUP_HOME` and `CARGO_HOME` set.
- **The steps** run under the step runner (`ci_steps.cyr`): a step's own `shell:`, else the job's, else the
  workflow's; `bash` is `bash --noprofile --norc -eo pipefail`, unspecified is `bash -e` (no
  pipefail), `sh` is `sh -e`. `uses:` steps, and the steps whose NAME starts with the
  Cyrius-toolchain install (`Install Cyrius`, `Install cyrius`), `Checkout`, `Upload`, `Cache`,
  `Set up` or `Setup `, are skipped (the throwaway `CYRIUS_HOME` stands in for them); every other
  install step runs. Release workflows are skipped unless `--include-release`. A step that fails
  because `sudo` cannot run here is a named `SKIP`, never a pass, and so is one that needs a program
  the box does not have (below); a `continue-on-error: true` step that fails is a NON-GATING `FAIL`
  line. The workflow, job and step `env:` apply (each over the one before), and a step runs
  in its `working-directory` (else the job's or the workflow's `defaults.run` one). Values are read
  as YAML reads them — quoted, commented, and block scalars with their folding and chomping (since
  6.7.17; run-ci.py misread each). `if:` is **not** evaluated: every step runs. `--list`'s
  `(N lines)` is a step's own script lines: run-ci.py also counted the blank line before the next
  key, so a block step on a real fold reads one lower than it did.
- **What a step hands to the next ones** (6.8.1; until then it was written and never read): each step
  gets empty `$GITHUB_ENV`, `$GITHUB_PATH` and `$GITHUB_OUTPUT` files, and what it wrote reaches the
  job's later steps — the variables (`NAME=value` and `NAME<<EOF` blocks), the directories in front of
  `PATH`, the outputs as `${{ steps.<id>.outputs.<name> }}` and, through the job's `outputs:`, as
  `${{ needs.<job>.outputs.<name> }}` in the jobs after it. A line that is neither form fails the step,
  as on GitHub.
- **`${{ }}`** is rendered in the `env:` values, the scripts and `working-directory` (6.8.1; until then
  everything but the repository's name rendered empty): `github.workspace` is the copy,
  `github.event.repository.name` the fold, `github.job` the job's id, `runner.temp` the run's own
  directory, `env.X` what the workflow's, job's and step's `env:` and `$GITHUB_ENV` set.
  `GITHUB_WORKSPACE`, `GITHUB_JOB` and `RUNNER_TEMP` say the same to every step. **Any other
  expression renders empty** (`github.ref`, `matrix.*`, `secrets.*`, a function or an operator), which
  on GitHub it may not be: a step that fails after reading one names it —
  `— rendered empty here: ${{ github.ref }}`.
- **Not isolated:** `/tmp`, network ports, background processes and the caller's other
  environment variables (an exported `CYRIUS_BOUNDS` / `CYRIUS_POISON` / `CYRIUS_COVERAGE`
  reaches every step's compile, which GitHub never sees). The caller's Rust homes are passed on
  by name: `RUSTUP_HOME` and `CARGO_HOME` — the caller's own, else `$HOME/.rustup` and
  `$HOME/.cargo`, each when it is a directory — so the shim's proxy finds its toolchain under the
  throwaway `HOME`, and a cargo step reads and writes the caller's toolchains and crate cache (a
  step's `cargo install` lands in the caller's `CARGO_HOME/bin`). yantra's browser jobs write fixed
  `/tmp` names (`/tmp/yc-ci`, `/tmp/chromium.log`, `/tmp/chromedriver.log`,
  `/tmp/geckodriver.log`, `/tmp/wkd.log`) and bind ports 9222 / 9515 / 4444; its Android / iOS
  jobs, where Appium installs, write `/tmp/appium.log` and `/tmp/ios-ci.tcyr` and bind 4723.
  Never run two yantra runs at once (the `xargs -P` form included), and remove those names
  afterwards.
  Nor two runs of any one fold, whatever their workdirs: sakshi's tests write `/tmp/sakshi_*`, and two
  runs at once fail its trace and thread tests.

## Known local-vs-GitHub differences

**A program the box does not have** (`make`, `xxd`) makes a step a `SKIP` that names it, and the
summary line counts them (6.8.1). It is decided from the step's own shell alone: the step ended 127,
and the last thing it printed is that shell's not-found message (`make: command not found`). It stays a
`FAIL` when the message is another shell's or program's (a script the step runs, `env`, a `make`
recipe), when it says something else (an unset variable: `V: not set`, `V: unbound variable`), when the
step names a file (`./x`), when what the shell looked for is no program's name or is the word after an
empty variable or `${{ }}` (`$CC -o x`, `${{ matrix.cc }} build`), and when the program is one the
workflow should have provided: the toolchain's, one a script of the workflow installs (`… install … x`)
or writes (`-o x`, `> x`, a path ending in `/x`), one whose source the repo holds, one an install left
under the throwaway `HOME`. So a missing program is never an excuse for a step whose own build or
install did not work.

**A skipped step can take a later one down with it.** When a step skipped for `sudo`, for a missing
program or by its name sets a variable through `$GITHUB_ENV`, or installs the program a later step
does not find, that job's later `FAIL` lines say so: `— after the skipped step 'Install qemu-user',
which sets variables through $GITHUB_ENV`. A step skipped by its name is left out when the run already
supplies every variable it sets (`CYRIUS_HOME`). Read such a `FAIL` as unknown, not as a defect.

A job that needs a browser driver, an emulator or a Mac the dev box does not have fails here and
not on GitHub — read which job a `FAIL` line names before calling it a release defect. (Its launch steps
start the driver in the background and end 1 when it does not answer, not 127, so they are no `SKIP`.) yantra's
`e2e-firefox` (geckodriver), `e2e-webkit` (WebKitGTK's WebKitWebDriver), `e2e-android` (Appium +
UiAutomator2) and `e2e-ios` jobs are the standing case; its Chromium jobs run where Chromium and
chromedriver are installed. The browser jobs leave their driver processes running after the step
(the workflow backgrounds them): stop them by PID afterwards.

A step that needs a tool outside `/usr/local/bin:/usr/bin:/bin` and the shim fails here though
the dev box has it: the reset `PATH` does not reach it. For Rust the shim carries the caller's
`cargo`, `rustc` and `rustup` (6.7.20 — until then a rustup `cargo` under `~/.cargo/bin` was not
found, and with the throwaway `HOME` could not have found its toolchain: bayan 1.11.4's `fmtf
vectors regenerate identically` step read `cargo: command not found`); on a box with no Rust at all
that step is a `SKIP`. The `FAIL` line of a tool only the reset `PATH` hides says where the caller has
it (6.8.1). Never run such a step by hand to call the run green — the run is the verdict; teach the
shim the tool.
