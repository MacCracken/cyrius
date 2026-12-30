# programs/release — the release steps

The steps of a cyrius release that edit the checkout: `place` and `briefs` when it opens, `assemble`, `archive` and `roadmap_state` when
it closes. Run each from the checkout's root with `cyrius run programs/release/<step>.cyr` (the includes resolve from there).
Development tools: nothing ships them. `--repo` defaults to `$CYRIUS_REPO`, else the cyrius checkout around the current directory.

The flow, every step's options, inputs and outputs, and the form of the input files are in
[`scripts/release/README.md`](../../scripts/release/README.md), beside the Workflow scripts (`triage.js`, `lanes.js`, `docs.js`) that run
the work between the steps. [`tests/gates/toolchain/dev_helpers_match_golden.sh`](../../tests/gates/toolchain/dev_helpers_match_golden.sh)
holds the output of each step.

| File | What it is |
|---|---|
| `place.cyr`, `briefs.cyr`, `assemble.cyr`, `archive.cyr`, `roadmap_state.cyr` | the steps |
| `common.cyr` | the options and helpers that the steps share |
| `pyre.cyr` | Python's `re`: `roadmap_state`'s `sub` patterns and templates are Python regular expressions |
| `pyfmt.cyr` | Python's `string.Formatter`: every template `to` is a Python format string |
| `pydiff.cyr` | Python's `difflib.unified_diff`, for `roadmap_state --dry` |
