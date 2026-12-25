#!/bin/sh
# tests/gates/toolchain/dev_helpers_match_golden.sh — 6.7.17
#
# THE DEVELOPER, FOLD AND RELEASE HELPERS ARE CYRIUS PROGRAMS, AND EACH ANSWERS WHAT THE SCRIPT IT
# REPLACED ANSWERED.
#
# WHY. scripts/dev, scripts/folds and scripts/release held Python and shell helpers (moved into
# the tree 2026-10-19); CLAUDE.md's sovereignty rule — no Python / bash / C as a shipped
# deliverable — read long term means the toolchain's own tooling is cyrius (the user: "scripts
# worth keeping will need to be converted at some point"). 6.7.17 converted them into
# programs/dev, programs/folds and programs/release
# (docs/development/issues/archived/2026-10-19-dev-helper-scripts-converted-to-cyrius.md). A conversion is
# only as good as its sameness: each golden under tests/fixtures/helpers/golden/ is the REPLACED
# script's own output on the fixture input, captured before the script was removed, and each axis
# runs the cyrius program on the same input and compares byte for byte. Three exceptions are named
# where they stand: run_ci's YAML axis checks a repair of the old runner against an oracle, place's
# goldens are its own 6.8.0 output (below), and xb's have the riscv64 column the script never had
# (6.8.2; its figures worked out by hand from the stand-ins). stdlib_inventory (6.8.1) replaced no script.
#
# Hermetic: every external the helpers drive is a stand-in from tests/fixtures/helpers/stub/ (a
# compiler that writes shell scripts, qemu-aarch64, wine, cxvm, curl), the checkouts are scratch
# directories, and CYRIUS_SCRATCH / CYRIUS_REPO / HOME point into this gate's temp dir — no
# network, no sibling checkout, no live store.
#
# It reaches its verdict under `sh` (check.sh) and under `bash -eo pipefail` (GitHub's run:
# shell), red rows included: a helper's expected non-zero exit is read as `… && rc=0 || rc=$?`,
# and a pipeline whose status means nothing (a diff tail, a grep that may match nothing) ends
# `|| true`.
#
# AXES (one per converted helper; a helper's axis passes when every case of it matches)
#   regen_issue_index  two issue sets (every group shape: hand labels kept at (0), an automatic
#                      label inserted in release order and one dropped empty, Unicode digits, a
#                      four-part release, CR LF, a README without group lines) and the missing-section
#                      error
#   keepboth           seven conflict files, each plain and --sep (rc, stdout, stderr, the file)
#   probe split        a `== name` file into probes (stale *.bin removed, other files kept)
#   probe run          the split probes run: default, OLD_CC before / after, a timeout, the errors
#   xb                 four programs on the five targets (stand-in compilers and runners)
#   envprobe           the line keys (the values are the machine's; a value's continuation line
#                      is not a key)
#   ab                 two refs of a scratch repository, times masked: a refusal (rc 4) and a
#                      signal death (rc -11, Python's spelling), and the usage errors
#   run_ci             the step list (with and without --include-release), a run of every step
#                      shape, and a run of one job (CI_JOB)
#   run_ci (YAML)      the YAML shapes run-ci.py misread — the 6.7.17 repair, whose goldens are a
#                      PyYAML oracle's output, not the old script's; and (6.8.1) a block scalar in an
#                      env:, whose expected values are PyYAML's too
#   sibci              an isolated run of a stand-in fold against a stand-in store slot (the summary,
#                      the step log, the path-commented manifest, the throwaway home's links) and the
#                      refusals (a path, no pin, a pin not in the store, a missing argument)
#   sibci Rust         (6.7.20, no golden: sibci.sh hid them) the caller's cargo / rustc / rustup
#                      reach a step from its PATH, else $HOME/.cargo/bin, with RUSTUP_HOME and
#                      CARGO_HOME the caller's, else $HOME/.rustup and $HOME/.cargo
#   sibci values       (6.8.1, no golden: run-ci.py rendered every value but the repository's name
#                      empty) github.workspace in every spelling and place, GITHUB_WORKSPACE, the env
#                      context, runner.temp, github.job; an expression rendered empty is named in the
#                      FAIL line of the step that read it
#   sibci absent       (6.8.1) a step whose own shell did not find a program the box does not have is a
#                      SKIP naming it, counted in the summary line; every other 127 stays a FAIL (an
#                      unset variable, an option or an argument where an empty one left it first)
#   sibci skipped      (6.8.1) a skipped step that sets a variable through $GITHUB_ENV, or installs the
#                      program a step did not find, is named in the job's later FAIL lines
#   sibci files        (6.8.1) what a step writes to $GITHUB_ENV, $GITHUB_PATH and $GITHUB_OUTPUT reaches
#                      the job's later steps and no other job's, outputs through `steps.` and `needs.`;
#                      a line GitHub refuses fails the step
#   cymlcheck          116 TOML cases in [[entries]] blocks (every tomllib error class, mutated
#                      documents, nesting either side of Python's recursion limit), CR LF, the
#                      `---` terminator, and the git-tracked content/**.cyml walk
#   place              Placement / Decision lines, a special re-placement, --dry, the refusal; a
#                      missing input and a missing key end it with exit 1 (as place.py's exceptions)
#   briefs             every brief shape (notes, extra decisions, cross-lane, a group-less lane), --dry
#   archive            banners, titles, Status lines, git mv, every repointed link, --dry, a missing file
#   assemble           the CHANGELOG entry and the migration section, --dry, both refusals
#   roadmap_state      --derive, every template operation dry and real (a Python regex, a Python
#                      format string, difflib's diff), the refusals
#   stdlib_inventory   (6.8.1, replaced no script: the goldens are its own output, each figure of the small tree
#                      counted by hand) the printed blocks, --write (the prose kept, a second run changes
#                      nothing), --cov before the floors file, --gaps, and the refusals: a module in no family, in
#                      two, unknown, a fold, a block no key or no end closes. (6.8.3) --kept over a second small
#                      tree: every k_ variable of it is named, once for each place, and no n_ variable is
#   no Python          `find scripts -name '*.py'` is empty, and no file under scripts/ has a
#                      python #! line (the issue's acceptance: scripts/ holds no Python); and no
#                      string in programs/{dev,folds,release} names a script they replaced (a
#                      message pointing at a file that is gone)
#   fixpoint           --fixpoint and --install (scripts/build-cycc-verify.sh's two modes until
#                      6.7.17) over stand-in compilers: a fixpoint, a divergence, a failure at each
#                      stage, an empty stage, an install that replaces and one that finds it equal
#   default checkout   with no CYRIUS_REPO / --repo: a project named someapp (src/main.cyr and a
#                      cyrius.cyml, as `cyrius init` makes) is never the cyrius checkout — the
#                      resolver walks past it, and regen_issue_index, ab, place, fixpoint, xb,
#                      probe and stdlib_inventory refuse it and write nothing; one named cyrius is found from a subdir
#   stat fields        every stat buffer the helpers read goes through lib's STAT_* constants (the
#                      macOS layouts differ), never a numeric offset
# FLOOR: the axis count is at least 20.
#
# MUTATION LEDGER (each measured RED, then restored):
#   regen_issue_index's automatic label inserted after the first LATER release   -> RED regen
#   keepboth's --sep fold dropped (the first side kept as it is)                   -> RED keepboth
#   probe run's error lines cut at 120 bytes, not 170                             -> RED probe run
#   xb's cx leg reporting its BUILD rc one high                                    -> RED xb
#   envprobe's ulimit line keyed `ulimit-n` (a key the script never printed)       -> RED envprobe
#   envprobe's key filter dropped (every line head compared, as first committed)   -> RED envprobe
#   ab's "same input (<new> src)" row given the wrong pair                         -> RED ab
#   fixpoint's c2 == c3 compare made a byte count compare                          -> RED fixpoint
#   run_ci's step tail cut at 100 code points, not 110                             -> RED run_ci, sibci
#   sibci without _rust_shim (as through 6.7.19)                                   -> RED sibci Rust
#   ci_steps' sudo SKIP back to the password line only (as through 6.7.24)          -> RED run_ci, sibci
#   ci_steps' sudo SKIP taking any "should be 0"                                    -> RED run_ci, sibci
#   run_ci's `- run: |-` header kept as the script's first line (run-ci.py's bug) -> RED run_ci (YAML)
#   run_ci's step env: not applied                                                 -> RED run_ci (YAML)
#   place's Decision lines put before the placement's continuation lines           -> RED place
#   briefs' cross-lane note taken from the lane itself, not the `from` lane        -> RED briefs
#   archive's bare-name rule applied in archived/ too                              -> RED archive
#   assemble's migration parts joined without the blank line                       -> RED assemble
#   pyre's lazy repeat made greedy                                                 -> RED roadmap_state
#   a scripts/x.py planted (and, apart, an extension-less #!/usr/bin/env python3)  -> RED no Python
#   roadmap_state's refusals back to "roadmap-state.py: …" (as first committed)    -> RED no Python
#   tomlcheck's "Unclosed array" raised one position early                         -> RED cymlcheck
#   tomlcheck's frame limit 1001, not 1000                                         -> RED cymlcheck
#   _hc_is_cyrius_checkout back to the filename probe (src/main.cyr + cyrius.cyml) -> RED default checkout
#   release/common.cyr's prefix back to `hc_ccat(RC_PROG, ": ")` (a C string as a Str) -> RED place
# 6.8.0's three, run by programs/dev/mutate.cyr: place keeps the old parenthetical, names every unit, replaces a re-run
# mutant: inner_dropped programs/release/place.cyr _sub_place_units "        hc_sba(sb, inner);" => "" -> "place/run differs"
# mutant: last_unit_wins programs/release/place.cyr _place_unit "vec_push(vec_get(e, 2), u); return 0; }" => "vec_set(e, 2, vec_new()); vec_push(vec_get(e, 2), u); return 0; }" -> "place/run differs"
# mutant: rerun_appended programs/release/place.cyr _sub_place_units "hc_n(inner) > 0 && hc_find(inner, opened, 0) < 0" => "hc_n(inner) > 0" -> "place/run differs"
# 6.8.2's: xb's riscv64 leg runs its own binary, and its failed compile is said as one
# mutant: rv_runs_a64 programs/dev/xb.cyr main "hc_argv(\"qemu-riscv64\", bv, " => "hc_argv(\"qemu-riscv64\", ba, " -> "xb/four_programs differs"
# mutant: rv_build_as_rc programs/dev/xb.cyr main "_put(sb, \"rv\", 0, rv)" => "_put(sb, \"rv\", 1, rv)" -> "xb/four_programs differs"
# 6.8.1's, run by programs/dev/mutate.cyr too: a ladder with no arm read as x86's, a call in a file that declares the
# name itself, the Families table read on into the tables --write put after it; then a rule of the figures each
# mutant: gap_is_an_arm programs/dev/stdlib_inventory.cyr _si_third "var a = _si_arm(g);" => "var a = _si_arm(g); if (a == 0) { a = 1; }" -> "stdlib_inventory/print differs"
# mutant: own_name_is_a_call programs/dev/stdlib_inventory.cyr _si_uses "if (_src_ids_has(mine, b + p, e - p) == 0) { _si_count(v, id, add, self); }" => "_si_count(v, id, add, self);" -> "stdlib_inventory/print differs"
# mutant: table_never_ends programs/dev/stdlib_inventory.cyr _si_families "if (vec_len(_si_fams) > 0) { break; }" => "" -> "stdlib_inventory/write differs"
# mutant: var_hides_a_call programs/dev/stdlib_inventory.cyr _si_uses "var mine = own.fns;" => "var mine = own.any;" -> "stdlib_inventory/print differs"
# mutant: var_address_is_a_use programs/dev/stdlib_inventory.cyr _si_uses "{ mine = own.any; }" => "{ mine = own.fns; }" -> "stdlib_inventory/print differs"
# mutant: bench_name_literal programs/dev/stdlib_inventory.cyr _si_bench "hc_s(\"_row(all, \")" => "hc_s(\"_row(all,  \")" -> "stdlib_inventory/print differs"
# mutant: bench_run_dropped programs/dev/stdlib_inventory.cyr _si_bench "{ k = 1; }" => "{ }" -> "stdlib_inventory/print differs"
# mutant: bench_helper_is_a_row programs/dev/stdlib_inventory.cyr _si_bench "if (q < 0 || q >= end) { continue; }" => "if (q < 0) { continue; }" -> "stdlib_inventory/print differs"
# mutant: fn_never_ends programs/dev/stdlib_inventory.cyr _si_fn_at " && line <= vec_get(decls, i + 1)" => "" -> "stdlib_inventory/print differs"
# mutant: arm_of_another_fn programs/dev/stdlib_inventory.cyr _si_fn_lines "else { off = 1; }" => "" -> "stdlib_inventory/print differs"
# mutant: first_arm_ends_it programs/dev/stdlib_inventory.cyr _si_fn_lines "shut = 1; if (vec_len(at) == 0) { return r; }" => "return r;" -> "stdlib_inventory/print differs"
# mutant: includes_dropped programs/dev/stdlib_inventory.cyr _si_by "return m.by[SI_INC + k];" => "return 0;" -> "stdlib_inventory/print differs"
# mutant: includes_for_calls programs/dev/stdlib_inventory.cyr _si_by "m.fns > 0 || m.by[i] > 0" => "m.fns > 0" -> "stdlib_inventory/print differs"
# mutant: dot_is_a_call programs/dev/stdlib_inventory.cyr _si_is_use "if (c == 46) { return 0; }" => "" -> "stdlib_inventory/print differs"
# mutant: amp_dropped programs/dev/stdlib_inventory.cyr _si_is_use "if (c == 38) { return SI_ADDR; }" => "" -> "stdlib_inventory/print differs"
# mutant: peer_file_reached programs/dev/stdlib_inventory.cyr _si_is_peer "{ return 1; }" => "{ return 0; }" -> "stdlib_inventory/print differs"
# mutant: other_ladder programs/dev/stdlib_inventory.cyr _si_third "{ return 4; }" => "{ return 0; }" -> "stdlib_inventory/print differs"
# mutant: same_ladder programs/dev/stdlib_inventory.cyr _si_scan "if (last.at == at) { same = 1; }" => "same = 1;" -> "stdlib_inventory/print differs"
# mutant: len_suffix_dropped programs/dev/stdlib_inventory.cyr _si_is_len "if (hc_suf_s(s, vec_get(w, i)) == 1) { return 1; }" => "if (hc_eq(s, vec_get(w, i)) == 1) { return 1; }" -> "stdlib_inventory/print differs"
# mutant: len_n_prefix_dropped programs/dev/stdlib_inventory.cyr _si_is_len "if (hc_pre(s, \"n_\") == 1) { return 1; }" => "" -> "stdlib_inventory/print differs"
# mutant: fold_in_the_totals programs/dev/stdlib_inventory.cyr _si_total_row "if (m.fold == 1 || (fam >= 0 && m.fam != fam)) { continue; }" => "if (fam >= 0 && m.fam != fam) { continue; }" -> "stdlib_inventory/print differs"
# mutant: unmeasured_dropped programs/dev/stdlib_inventory.cyr _si_total_row "elif (m.fns > 0) { t[5] = t[5] + m.fns; }" => "" -> "stdlib_inventory/print differs"
# mutant: private_fns_dropped programs/dev/stdlib_inventory.cyr _si_fns "{ if (w.kind == SRC_DECL_FN) { _si_name(_src_sym(w), i); } }" => "{ }" -> "stdlib_inventory/print differs"
# mutant: private_call_counts programs/dev/stdlib_inventory.cyr _si_fns "if (m.fns > 0) { return 0; }" => "" -> "stdlib_inventory/print differs"
# mutant: len_word_ends_any_name programs/dev/stdlib_inventory.cyr _si_is_len "hc_eq(s, x) == 1 || hc_suf_s(s, hc_ccat(\"_\", x)) == 1" => "hc_suf_s(s, x) == 1" -> "stdlib_inventory/print differs"
# mutant: len_word_suffix_dropped programs/dev/stdlib_inventory.cyr _si_is_len " || hc_suf_s(s, hc_ccat(\"_\", x)) == 1" => "" -> "stdlib_inventory/print differs"
# mutant: default_is_a_param programs/dev/stdlib_inventory.cyr _si_takes_len "            want = 0;\n" => "" -> "stdlib_inventory/print differs"
# mutant: nested_comma programs/dev/stdlib_inventory.cyr _si_takes_len "c == 44 && dep == 1" => "c == 44" -> "stdlib_inventory/print differs"
# mutant: first_param_dropped programs/dev/stdlib_inventory.cyr _si_takes_len "var want = 1;" => "var want = 0;" -> "stdlib_inventory/print differs"
# mutant: third_is_not_named programs/dev/stdlib_inventory.cyr _si_arch "{ return SI_NAMED; }" => "{ return 0; }" -> "stdlib_inventory/print differs"
# mutant: ifplat_dropped programs/dev/stdlib_inventory.cyr _si_arch " || hc_eqc(name, \"x86\") == 1" => "" -> "stdlib_inventory/print differs"
# mutant: not_linux_reached programs/dev/stdlib_inventory.cyr _si_cond "{ c.linux_alt = 0; }" => "{ }" -> "stdlib_inventory/print differs"
# mutant: other_target_reached programs/dev/stdlib_inventory.cyr _si_cond "        c.linux = 0;\n" => "" -> "stdlib_inventory/print differs"
# mutant: dash_d_arm_is_own programs/dev/stdlib_inventory.cyr _si_cond "    else { c.own = 0; }" => "" -> "stdlib_inventory/print differs"
# mutant: if_arm_dropped programs/dev/stdlib_inventory.cyr _si_cond "if (hc_eqc(kw, \"#if\") == 1) { return c; }" => "" -> "stdlib_inventory/print differs"
# mutant: tab_after_directive programs/dev/stdlib_inventory.cyr _si_split "hc_split(hc_replace(l, hc_s(\"\\t\"), hc_s(\" \")), 32)" => "hc_split(l, 32)" -> "stdlib_inventory/print differs"
# mutant: refusal_is_nothing programs/dev/stdlib_inventory.cyr _si_arm "if (g.refused == 1) { return 5; }" => "" -> "stdlib_inventory/print differs"
# mutant: reason_is_nothing programs/dev/stdlib_inventory.cyr _si_arm "if ((g.says & (own | arm)) != 0) { return 6; }" => "" -> "stdlib_inventory/print differs"
# mutant: reason_x86_shares programs/dev/stdlib_inventory.cyr _si_scan "top.said = 1 << ans;" => "top.said = 1 << SI_THIRD;" -> "stdlib_inventory/print differs"
# mutant: reason_for_another_arm programs/dev/stdlib_inventory.cyr _si_arm_ends " && c.more == 0" => "" -> "stdlib_inventory/print differs"
# mutant: bytecode_answers_linux programs/dev/stdlib_inventory.cyr _si_scan "            if (last != 0 && linux == 1) {\n" => "            if (last != 0) {\n" -> "stdlib_inventory/print differs"
# mutant: second_arm_unseen programs/dev/stdlib_inventory.cyr _si_arm " && (g.ret & arm) == 0" => "" -> "stdlib_inventory/print differs"
# mutant: second_arm_always programs/dev/stdlib_inventory.cyr _si_arm "(g.ret & arm) == 0" => "g.ret == 0" -> "stdlib_inventory/print differs"
# mutant: half_an_answer programs/dev/stdlib_inventory.cyr _si_third "if (o.refused == 0 && (o.ret & _si_sets(0, SI_X86 | SI_ARM)) == 0) { continue; }" => "" -> "stdlib_inventory/print differs"
# mutant: other_names_fewer programs/dev/stdlib_inventory.cyr _si_third " || (o.tested & g.tested) != g.tested" => "" -> "stdlib_inventory/print differs"
# mutant: riscv64_is_every_port programs/dev/stdlib_inventory.cyr _si_arch "{ return SI_NAMED; }" => "{ return SI_THIRD; }" -> "stdlib_inventory/print differs"
# mutant: hint_is_code programs/dev/stdlib_inventory.cyr _si_scan " || hc_eqc(t, \"#inline\") == 1" => "" -> "stdlib_inventory/print differs"
# mutant: include_is_no_code programs/dev/stdlib_inventory.cyr _si_scan "{ t = l; named" => "{ named" -> "stdlib_inventory/print differs"
# mutant: x86_arm_is_an_answer programs/dev/stdlib_inventory.cyr _si_gap "t <= 1" => "t < 1" -> "stdlib_inventory/print differs"
# mutant: asm_is_an_answer programs/dev/stdlib_inventory.cyr _si_arm "    if ((g.named & (own | arm)) != 0 && ((g.seen | g.says) & (own | arm)) != 0) { return 8; }\n" => "" -> "stdlib_inventory/print differs"
# mutant: asm_is_no_gap programs/dev/stdlib_inventory.cyr _si_gap " || t == 8" => "" -> "stdlib_inventory/print differs"
# mutant: asm_body_unseen programs/dev/stdlib_inventory.cyr _si_asm "    var r = open >> 1;" => "    var r = 0;" -> "stdlib_inventory/print differs"
# mutant: asm_never_ends programs/dev/stdlib_inventory.cyr _si_asm "{ open = 0; }" => "{ }" -> "stdlib_inventory/print differs"
# mutant: asm_brace_below programs/dev/stdlib_inventory.cyr _si_asm "{ open = 2; r = 1; }" => "{ if (hc_has(t, \"{\") == 1) { open = 2; } r = 1; }" -> "stdlib_inventory/print differs"
# mutant: peer_is_an_answer programs/dev/stdlib_inventory.cyr _si_scan "named = _si_is_arch_peer(l);" => "" -> "stdlib_inventory/print differs"
# mutant: elif_is_else programs/dev/stdlib_inventory.cyr _si_next_arm "if (hc_pre(l, \"#elif\") == 0) {" => "if (1 == 1) {" -> "stdlib_inventory/print differs"
# mutant: elif_is_an_answer programs/dev/stdlib_inventory.cyr _si_scan "        if (some == 1) { ans = 0; }\n" => "" -> "stdlib_inventory/print differs"
# mutant: elif_takes_the_else programs/dev/stdlib_inventory.cyr _si_next_arm "    c.some = 0;\n" => "" -> "stdlib_inventory/print differs"
# mutant: elif_asm_unseen programs/dev/stdlib_inventory.cyr _si_next_arm "    c.now = c.alt;\n" => "" -> "stdlib_inventory/print differs"
# mutant: elif_target_kept programs/dev/stdlib_inventory.cyr _si_next_arm "    c.linux = c.linux_alt;\n" => "" -> "stdlib_inventory/print differs"
# mutant: elif_names_dropped programs/dev/stdlib_inventory.cyr _si_next_arm "last.tested | _si_arch(vec_get(ws, 1))" => "last.tested" -> "stdlib_inventory/print differs"
# mutant: gaps_exit_0 programs/dev/stdlib_inventory.cyr _si_gaps "if (bad > 0) { return 1; }" => "" -> "stdlib_inventory/gaps differs"
# mutant: else_ignored programs/dev/stdlib_inventory.cyr _si_scan "if (top != 0) { _si_next_arm(top, l, last); }" => "" -> "stdlib_inventory/print differs"
# mutant: ladder_never_ends programs/dev/stdlib_inventory.cyr _si_scan "        last = 0;\n" => "" -> "stdlib_inventory/print differs"
# mutant: then_from_another_target programs/dev/stdlib_inventory.cyr _si_scan "        if (linux == 0) { continue; }\n" => "" -> "stdlib_inventory/print differs"
# mutant: other_fns_arm programs/dev/stdlib_inventory.cyr _si_third " && hc_eq(o.fun, g.fun) == 1" => "" -> "stdlib_inventory/print differs"
# mutant: other_files_arm programs/dev/stdlib_inventory.cyr _si_third "hc_eq(o.path, g.path) == 1 && " => "" -> "stdlib_inventory/print differs"
# mutant: compiler_includes_of_includes programs/dev/stdlib_inventory.cyr _si_compilers "{ vec_push(todo, hc_dup(vec_get(inc, j))); j = j + 1; }" => "{ map_set(seen, hc_dup(vec_get(inc, j)), 1); j = j + 1; }" -> "stdlib_inventory/print differs"
# mutant: any_src_is_a_compiler programs/dev/stdlib_inventory.cyr _si_compilers "hc_pre(vec_get(ns, i), \"main\") == 1" => "1 == 1" -> "stdlib_inventory/print differs"
# mutant: own_module_counts programs/dev/stdlib_inventory.cyr _si_count "k == self || " => "" -> "stdlib_inventory/print differs"
# mutant: each_call_counts programs/dev/stdlib_inventory.cyr _si_count " || load64(_si_mark + k * 8) == id" => "" -> "stdlib_inventory/print differs"
# mutant: fuzz_name_ignored programs/dev/stdlib_inventory.cyr _si_fuzz "vec_push(m.fuzz, stem); said = 1;" => "" -> "stdlib_inventory/print differs"
# mutant: fuzz_body_names programs/dev/stdlib_inventory.cyr _si_fuzz "var head = hc_sub(t, 0, e);" => "var head = t;" -> "stdlib_inventory/print differs"
# mutant: bench_recursion programs/dev/stdlib_inventory.cyr _si_bench_fn "_src_ids_add(done, b + p, e - p);" => "" -> "stdlib_inventory/print differs"
# mutant: bench_first_fn_only programs/dev/stdlib_inventory.cyr _si_bench "q = hc_findb(code, 38, q + 1);" => "q = 0 - 1;" -> "stdlib_inventory/print differs"
# mutant: comment_is_code programs/dev/stdlib_inventory.cyr _si_code "    _src_blank_noncode(hc_d(c), hc_n(c));\n" => "" -> "stdlib_inventory/print differs"
# mutant: any_file_is_a_test programs/dev/stdlib_inventory.cyr _si_tree "if (hc_suf(f, ext) == 0) { continue; }" => "" -> "stdlib_inventory/print differs"
# mutant: include_in_a_comment programs/dev/stdlib_inventory.cyr _si_includes "if (_src_include_line(hc_d(raw), p, hc_n(raw)) == 1) {" => "if (1 == 1) {" -> "stdlib_inventory/print differs"
# mutant: method_is_own programs/dev/stdlib_inventory.cyr _si_declared "if (w.kind == SRC_DECL_FN) {" => "if (w.kind == SRC_DECL_FN || w.kind == SRC_DECL_METHOD) {" -> "stdlib_inventory/print differs"
# mutant: then_uncut programs/dev/stdlib_inventory.cyr _si_ladders_block "hc_uhead(g.then, 60)" => "g.then" -> "stdlib_inventory/print differs"
# mutant: bar_unescaped programs/dev/stdlib_inventory.cyr _si_ladders_block "hc_replace(hc_uhead(g.then, 60), hc_s(\"|\"), hc_s(\"\\\\|\"))" => "hc_uhead(g.then, 60)" -> "stdlib_inventory/print differs"
# 6.8.1's, run by programs/dev/mutate.cyr:
# mutant: workspace_empty programs/folds/ci_context.cyr _ci_value "return cx.repo; }" => "return 0; }" -> "sibci on the filed workflow"
# mutant: workspace_env_unset programs/folds/ci_steps.cyr _ci_step_env "    hc_env_set(senv, \"GITHUB_WORKSPACE\", cx.repo);\n" => "" -> "sibci values: 'workspace in the script'"
# mutant: workdir_unrendered programs/folds/ci_steps.cyr _ci_step_dir "ci_render(cx, wd)" => "wd" -> "sibci values: 'workspace in working-directory'"
# mutant: env_context_dropped programs/folds/ci_context.cyr _ci_value "return v;" => "return 0;" -> "sibci values: 'env context'"
# mutant: literal_brace_ends programs/folds/ci_context.cyr _ci_expr_end "q = 1 - q;" => "q = 0;" -> "sibci values: 'rendered empty'"
# mutant: lost_unnamed programs/folds/ci_context.cyr ci_render "_ci_push_once(cx.lost, " => "_ci_push_once(vec_new(), " -> "sibci values: 'rendered empty'"
# mutant: absent_is_fail programs/folds/ci_steps.cyr ci_run "if (rc == 127) {" => "if (rc == 1270) {" -> "sibci absent: 'plain'"
# mutant: absent_any_shell programs/folds/ci_context.cyr _ci_not_found " || hc_eqc(vec_get(f, 0), CI_SH0) == 0" => "" -> "sibci absent: 'a nested shell'"
# mutant: absent_stderr_only programs/folds/ci_steps.cyr ci_run "x = _ci_not_found(so);" => "" -> "sibci absent: 'in a pipe'"
# mutant: absent_any_words programs/folds/ci_context.cyr _ci_not_found "    if (hc_eqc(vec_get(f, k + 1), said) == 0) { return 0; }\n" => "" -> "sibci absent: 'an unset variable'"
# mutant: absent_any_name programs/folds/ci_context.cyr _ci_not_found "    if (_ci_prog_name(x) == 0) { return 0; }\n" => "" -> "sibci absent: 'a name with a blank'"
# mutant: absent_argument programs/folds/ci_steps.cyr ci_run "if (_ci_argument(run, x) == 1) { x = 0; }" => "" -> "sibci absent: 'an empty variable before a word'"
# mutant: own_never programs/folds/ci_steps.cyr ci_run "_ci_own_program(&cx, jobs, senv, x) == 0" => "1 == 1" -> "sibci absent: 'installed by the workflow'"
# mutant: own_source_unread programs/folds/ci_context.cyr _ci_own_program "return _ci_holds(cx.repo, x, 0);" => "return 0;" -> "sibci absent: 'source in the repo'"
# mutant: absent_on_caller_path programs/folds/ci_steps.cyr ci_run "hc_which(hc_cstr(x)) == 0 && " => "" -> "sibci absent: 'on the caller's PATH'"
# mutant: path_note_always programs/folds/ci_context.cyr ci_fail_notes " && hc_which_in(hc_cstr(x), senv) == 0" => "" -> "sibci absent: 'a PATH of its own'"
# mutant: lost_on_two_lines programs/folds/ci_context.cyr ci_render "hc_replace(hc_sub(s, k, e + 2), hc_s(\"\\n\"), hc_s(\" \"))" => "hc_sub(s, k, e + 2)" -> "sibci values: 'rendered empty over two lines'"
# mutant: absent_uncounted programs/folds/ci_steps.cyr ci_run "ci_absent_n = ci_absent_n + 1;" => "" -> "sibci absent: the summary"
# mutant: sudo_setter_unnamed programs/folds/ci_steps.cyr ci_run "_ci_put(out_fd, hc_sbend(lsb));\n                    _ci_skip_note(skipped, name, run, 0);" => "_ci_put(out_fd, hc_sbend(lsb));" -> "sibci skipped: 'after the sudo step'"
# mutant: supplied_still_named programs/folds/ci_context.cyr _ci_all_set "return 1;" => "return 0;" -> "sibci skipped: 'before the sudo step'"
# mutant: env_file_unread programs/folds/ci_context.cyr ci_files_take "_ci_file_lines(cx, \"github_env\")" => "vec_new()" -> "sibci files: 'a variable'"
# mutant: env_file_kept programs/folds/ci_context.cyr ci_files_clear "    hc_write_new(hc_cstr(hc_joinc(cx.temp, \"github_env\")), hc_s(\"\"));\n" => "" -> "sibci files: 'each step's own files'"
# mutant: path_oldest_first programs/folds/ci_steps.cyr _ci_step_env "vec_get(cx.paths, i), hc_s" => "vec_get(cx.paths, vec_len(cx.paths) - 1 - i), hc_s" -> "sibci files: 'a directory'"
# mutant: env_crosses_jobs programs/folds/ci_steps.cyr ci_run "            cx.set = vec_new();\n" => "            if (cx.set == 0) { cx.set = vec_new(); }\n" -> "sibci files: 'not in another job'"
# mutant: refused_passes programs/folds/ci_steps.cyr ci_run "ok = 0; tail = refused;" => "" -> "sibci files: 'a refused line'"
# mutant: needs_unknown programs/folds/ci_steps.cyr ci_run "            ci_job_ended(&cx, vec_get(job, 5));\n" => "" -> "sibci files: 'an output of another job'"
# mutant: skipped_output_empty programs/folds/ci_context.cyr _ci_step_output "v == 0 && vec_get(s, 2) == 1" => "v == 0" -> "sibci files: 'an output of a skipped step'"
# mutant: env_block_header programs/folds/ci_steps.cyr _ci_opens_block "return _ci_block_header(_ci_scalar(val), out);" => "return 0;" -> "run_ci env block: 'values'"
# mutant: env_block_newline programs/folds/ci_steps.cyr _ci_block_text " || chomp == 1" => " || chomp >= 0" -> "run_ci env block: 'values'"
# mutant: written_still_named programs/folds/ci_context.cyr _ci_all_set "if (_ci_get(cx.set, name) != 0) { continue; }" => "" -> "sibci files: 'what a skipped step did write'"
# mutant: kept_returned_local_unseen programs/dev/stdlib_inventory.cyr _sk_follow "                _sk_put(o.heap, m.to, m.n);\n                more = 1;\n" => "" -> "stdlib_inventory/kept differs"
# mutant: kept_one_fn_deep programs/dev/stdlib_inventory.cyr _sk_follow "                _sk_nfns = _sk_nfns + 1;\n                more = 1;\n" => "                _sk_nfns = _sk_nfns + 1;\n" -> "stdlib_inventory/kept differs"
# mutant: kept_follows_io_keep programs/dev/stdlib_inventory.cyr _sk_follow " _io_keep mmap_anon " => " mmap_anon " -> "stdlib_inventory/kept differs"
# mutant: kept_local_is_global programs/dev/stdlib_inventory.cyr _sk_follow "if (_sk_in(o.own, m.to, m.n) == 1) {" => "if (_sk_in(o.own, m.to, m.n) == 1 && _src_ids_has(_sk_vars, m.to, m.n) == 0) {" -> "stdlib_inventory/kept differs"
# mutant: kept_element_taints programs/dev/stdlib_inventory.cyr _sk_follow "m.part == 1 || " => "" -> "stdlib_inventory/kept differs"
# mutant: kept_no_params programs/dev/stdlib_inventory.cyr _sk_bodies "            if (want == 1) { _sk_put(o.own, b + p, q - p); }\n" => "" -> "stdlib_inventory/kept differs"
# mutant: kept_store_unseen programs/dev/stdlib_inventory.cyr _sk_stmt "    _sk_stores(path, line, body, b, from, e);\n" => "" -> "stdlib_inventory/kept differs"
# mutant: kept_store_through programs/dev/stdlib_inventory.cyr _sk_store "if (a >= e || load8(b + a) != 38) { return 0; }" => "if (a >= e) { return 0; }\n    if (load8(b + a) != 38) { a = a - 1; }" -> "stdlib_inventory/kept differs"
# mutant: kept_cas_expected programs/dev/stdlib_inventory.cyr _sk_store "{ skip = 1; }" => "{ skip = 0; }" -> "stdlib_inventory/kept differs"
# mutant: kept_element_unseen programs/dev/stdlib_inventory.cyr _sk_stmt "(load8(b + p) == 91 || load8(b + p) == 46)" => "load8(b + p) == 46" -> "stdlib_inventory/kept differs"
# mutant: kept_field_unseen programs/dev/stdlib_inventory.cyr _sk_stmt "(load8(b + p) == 91 || load8(b + p) == 46)" => "load8(b + p) == 91" -> "stdlib_inventory/kept differs"
# mutant: kept_type_ends_it programs/dev/stdlib_inventory.cyr _sk_stmt "    if (p >= e) { return 0; }\n    var part = 0;" => "    if (p >= e || body.name == 0) { return 0; }\n    var part = 0;" -> "stdlib_inventory/kept differs"
# mutant: kept_truth programs/dev/stdlib_inventory.cyr _sk_addrs "        if (c == 60 || c == 62 || c == 33 || c == 61) { return 0; }" => "" -> "stdlib_inventory/kept differs"
# mutant: kept_size programs/dev/stdlib_inventory.cyr _sk_addrs "if (c == 45) { sign = 0 - 1; }" => "if (c == 45) { sign = 1; }" -> "stdlib_inventory/kept differs"
# mutant: kept_word_read programs/dev/stdlib_inventory.cyr _sk_addrs "elif (nx != 91 && nx != 46) {" => "else {" -> "stdlib_inventory/kept differs"
# mutant: kept_address programs/dev/stdlib_inventory.cyr _sk_addrs "if (c == 38 && unary == 1) {" => "if (c == 38 && unary == 2) {" -> "stdlib_inventory/kept differs"
# mutant: kept_argument programs/dev/stdlib_inventory.cyr _sk_addrs "(nx == 40 || nx == 91 || nx == 46)" => "(nx == 91 || nx == 46)" -> "stdlib_inventory/kept differs"
# mutant: kept_scaled_unseen programs/dev/stdlib_inventory.cyr _sk_addrs "{ sum = sum - last; factor = 1; }" => "{ return 0; }" -> "stdlib_inventory/kept differs"
# mutant: kept_product programs/dev/stdlib_inventory.cyr _sk_addrs "{ sum = sum - last; factor = 1; }" => "{ }" -> "stdlib_inventory/kept differs"
# mutant: kept_right_factor programs/dev/stdlib_inventory.cyr _sk_addrs "if (factor == 0) { last = sign * hit; }" => "last = sign * hit;" -> "stdlib_inventory/kept differs"
# mutant: kept_operand_before programs/dev/stdlib_inventory.cyr _sk_addrs "        last = 0;\n        sign = 1;\n" => "        sign = 1;\n" -> "stdlib_inventory/kept differs"
# mutant: kept_group_unread programs/dev/stdlib_inventory.cyr _sk_addrs "hit = _sk_addrs(body, p + 1, q - 1);" => "" -> "stdlib_inventory/kept differs"
# mutant: kept_wrapping_operator programs/dev/stdlib_inventory.cyr _sk_addrs "            if (c == 37 || c == 124 || c == 63) { p = p + 1; }\n" => "" -> "stdlib_inventory/kept differs"
# mutant: kept_reads_folds programs/dev/stdlib_inventory.cyr _si_kept "        if (m.fold == 1) { continue; }\n" => "" -> "stdlib_inventory/kept differs"
# mutant: kept_line_of_the_end programs/dev/stdlib_inventory.cyr _sk_module "_sk_stmt(m.path, bs, b, from, p, line);" => "_sk_stmt(m.path, bs, b, from, p, here);" -> "stdlib_inventory/kept differs"
# mutant: kept_root_dropped programs/dev/stdlib_inventory.cyr _si_kept " realloc_via arena_alloc" => " arena_alloc" -> "stdlib_inventory/kept differs"
#   xb's mtime read back at `&st + 88` / `&st + 96`                                -> RED stat fields
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: dev_helpers_match_golden: cannot cd to $ROOT"; exit 1; }
NAME=dev_helpers_match_golden
CC=${CYCC:-"$ROOT/build/cycc"}
F="$ROOT/tests/fixtures/helpers"
G="$F/golden"
[ -x "$CC" ] || { echo "FAIL: $NAME: $CC missing"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
FAILS=0
AXES=0
AXIS_BAD=0
_fail() { echo "  FAIL: $NAME: $1"; FAILS=$((FAILS + 1)); AXIS_BAD=1; }

# ── the tools under test ─────────────────────────────────────────────────────────────────
BIN="$T/bin"
mkdir -p "$BIN"
# _build <name> <source>: the helper, compiled from the checkout root (its includes resolve there).
_build() {
    if "$CC" < "$2" > "$BIN/$1" 2> "$T/$1.build.err" && [ -s "$BIN/$1" ]; then
        chmod +x "$BIN/$1"
    else
        echo "FAIL: $NAME: $2 does not build:"; grep -v '^note' "$T/$1.build.err" | head -5 || true
        exit 1
    fi
}
_build regen_issue_index programs/dev/regen_issue_index.cyr
_build keepboth programs/dev/keepboth.cyr
_build probe programs/dev/probe.cyr
_build xb programs/dev/xb.cyr
_build envprobe programs/dev/envprobe.cyr
_build ab programs/dev/ab.cyr
_build fixpoint programs/dev/fixpoint.cyr
_build stdlib_inventory programs/dev/stdlib_inventory.cyr
_build run_ci programs/folds/run_ci.cyr
_build sibci programs/folds/sibci.cyr
_build cymlcheck programs/folds/cymlcheck.cyr
_build place programs/release/place.cyr
_build briefs programs/release/briefs.cyr
_build archive programs/release/archive.cyr
_build assemble programs/release/assemble.cyr
_build roadmap_state programs/release/roadmap_state.cyr

# _golden <golden path under $G> <actual file>: one case of the current axis.
_golden() {
    if [ ! -f "$G/$1" ]; then _fail "$1: no golden"; return; fi
    if ! cmp -s "$G/$1" "$2"; then
        _fail "$1 differs from the replaced script's output:"
        diff "$G/$1" "$2" | head -12 | sed 's/^/      /' || true
    fi
}
# _golden_as <golden path> <actual file> <old text> <new text>: as _golden, the golden read with
# <old text> spelled <new text> — the one deliberate difference, a replaced script's own file name
# in a message (sibci.sh: names no file once the script is gone).
_golden_as() {
    if [ ! -f "$G/$1" ]; then _fail "$1: no golden"; return; fi
    sed "s|$3|$4|g" "$G/$1" > "$T/golden_as"
    if ! cmp -s "$T/golden_as" "$2"; then
        _fail "$1 differs from the replaced script's output (with $3 read as $4):"
        diff "$T/golden_as" "$2" | head -12 | sed 's/^/      /' || true
    fi
}
_axis_begin() { AXIS_BAD=0; }
_axis_end() { AXES=$((AXES + 1)); if [ "$AXIS_BAD" = 0 ]; then echo "  ok: $1"; fi; }

# _rep <out> <rc> <stdout> <stderr> [<label> <file>]...: one report of a run, the scratch dir
# spelled @T@.
_rep() {
    o=$1; shift
    { echo "rc=$1"; echo "--- stdout"; cat "$2"; echo "--- stderr"; cat "$3"; } > "$o.raw"
    shift 3
    while [ $# -ge 2 ]; do
        { echo "--- $1"; cat "$2"; } >> "$o.raw"
        shift 2
    done
    sed "s|$T|@T@|g" "$o.raw" > "$o"
}

# stand-ins on PATH: qemu-aarch64 and wine run the stub's shell-script "binaries"; curl answers 200
FB="$T/fakebin"
mkdir -p "$FB"
cp "$F/stub/run_sh.sh" "$FB/qemu-aarch64"
cp "$F/stub/run_sh.sh" "$FB/qemu-riscv64"
cp "$F/stub/run_sh.sh" "$FB/wine"
cp "$F/stub/curl.sh" "$FB/curl"
chmod +x "$FB/qemu-aarch64" "$FB/qemu-riscv64" "$FB/wine" "$FB/curl"

# ── regen_issue_index ────────────────────────────────────────────────────────────────────
_axis_begin
for c in case1 case2; do
    R="$T/regen_$c"
    mkdir -p "$R/docs/development/issues"
    cp -a "$F/regen_issue_index/$c/." "$R/docs/development/issues/"
    "$BIN/regen_issue_index" --repo "$R" > "$T/o" 2> "$T/e" && rc=0 || rc=$?
    _rep "$T/rep" "$rc" "$T/o" "$T/e" README.md "$R/docs/development/issues/README.md"
    _golden "regen_issue_index/$c" "$T/rep"
done
R="$T/regen_err"
mkdir -p "$R/docs/development/issues"
printf '# Issues\n\n## Not the queue\n' > "$R/docs/development/issues/README.md"
(cd "$T" && "$BIN/regen_issue_index" regen_err > "$T/o" 2> "$T/e") && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "regen_issue_index/no_section" "$T/rep"
_axis_end "regen_issue_index: two issue sets and the missing-section error match the replaced script"

# ── keepboth ─────────────────────────────────────────────────────────────────────────────
_axis_begin
for c in c1 c2 c3 c4 c5 c6 c7; do
    for m in plain sep; do
        K="$T/kb_${c}_$m"
        mkdir -p "$K"
        cp "$F/keepboth/$c" "$K/f"
        if [ "$m" = sep ]; then (cd "$K" && "$BIN/keepboth" --sep f > "$T/o" 2> "$T/e") && rc=0 || rc=$?
        else (cd "$K" && "$BIN/keepboth" f > "$T/o" 2> "$T/e") && rc=0 || rc=$?; fi
        _rep "$T/rep" "$rc" "$T/o" "$T/e" file "$K/f"
        _golden "keepboth/$c.$m" "$T/rep"
    done
done
_axis_end "keepboth: seven conflict files, plain and --sep, match the replaced script"

# ── stdlib_inventory (6.8.1; replaced no script) ─────────────────────────────────────────
# tree.txt is a small checkout, one `== path` block a file: under its own names a reader of tests/ would take
# its .cyr / .tcyr files for the repo's.
_axis_begin
# _si_tree <dir> [<tree>]: the fixture checkout, fresh
_si_tree() {
    rm -rf "$1"
    t="$F/stdlib_inventory/${2:-tree}.txt"
    sed -n 's/^== //p' "$t" | while read -r f; do mkdir -p "$1/$(dirname "$f")"; done
    awk -v r="$1" '/^== /{ if (f != "") close(f); f = r "/" $2; printf "" > f; next } { print > f }' "$t"
}
# _si_run <golden> <option>...: a run over $R, its document after it in the report when <golden> is a --write case
_si_run() {
    c=$1; shift
    "$BIN/stdlib_inventory" --repo "$R" "$@" > "$T/o" 2> "$T/e" && rc=0 || rc=$?
    case $c in
        write*) _rep "$T/rep" "$rc" "$T/o" "$T/e" stdlib-review.md "$R/$SID" ;;
        *) _rep "$T/rep" "$rc" "$T/o" "$T/e" ;;
    esac
    _golden "stdlib_inventory/$c" "$T/rep"
}
SID=docs/development/stdlib-review.md
R="$T/si"
_si_tree "$R"
_si_run print
_si_run cov --cov "$R/cov.txt"
_si_run gaps --gaps
_si_run write --write
cp "$R/$SID" "$T/si_once"
_si_run write --write
cmp -s "$T/si_once" "$R/$SID" || _fail "stdlib_inventory --write a second time changed the document"
# the refusals: <case> <sed over the document>, and nothing written
_si_bad() {
    _si_tree "$R"
    sed "$2" "$R/$SID" > "$T/si_doc" && cp "$T/si_doc" "$R/$SID"
    _si_run "$1" --write
    cmp -s "$T/si_doc" "$R/$SID" || _fail "stdlib_inventory: the refused case $1 wrote the document"
}
_si_bad unplaced 's/, `beta_win` (kernel)//'
_si_bad twice 's/^| rest | /&`alpha`, /'
_si_bad unknown 's/^| rest | /&`delta`, /'
_si_bad fold 's/^| rest | /&`foldy`, /'
_si_bad no_block '/inventory: rest/,/\/inventory/d'
_si_bad bad_key 's/inventory: ladders/inventory: steps/'
_si_bad unclosed '/inventory: ladders/,$s/^<!-- .inventory -->$//'
_si_tree "$R" kept
_si_run kept --kept
_axis_end "stdlib_inventory: the figures of a small checkout, --write (twice the same), --cov, --gaps, seven refusals that write nothing, and --kept"

# ── probe ────────────────────────────────────────────────────────────────────────────────
PR="$T/probe_repo"
mkdir -p "$PR/build" "$PR/src"
cp "$F/stub/cycc.sh" "$PR/build/cycc"
cp "$F/stub/cycc_old.sh" "$T/old_cc"
chmod +x "$PR/build/cycc" "$T/old_cc"
: > "$PR/src/main.cyr"
printf '[package]\n' > "$PR/cyrius.cyml"
_axis_begin
PD="$T/probes"
mkdir -p "$PD"
: > "$PD/stale.bin"; : > "$PD/stale.cyr"; : > "$PD/stale.err"; echo keep > "$PD/keep.txt"
"$BIN/probe" split "$PD" "$F/probe/probes.txt" > "$T/o" 2> "$T/e" && rc=0 || rc=$?
{ for p in $(ls "$PD" | LC_ALL=C sort); do echo "== $p"; cat "$PD/$p"; done; } > "$T/listing"
_rep "$T/rep" "$rc" "$T/o" "$T/e" files "$T/listing"
_golden "probe/split" "$T/rep"
_axis_end "probe split: a \`== name\` file splits into the probes the replaced script wrote"
_axis_begin
(cd "$PR" && CYRIUS_REPO="$PR" PROBE_TIMEOUT=1 "$BIN/probe" run "$PD" > "$T/o" 2> "$T/e") && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "probe/run" "$T/rep"
(cd "$PR" && CYRIUS_REPO="$PR" PROBE_TIMEOUT=1 OLD_CC="$T/old_cc" "$BIN/probe" run "$PD" > "$T/o" 2> "$T/e") && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "probe/run_old_cc" "$T/rep"
mkdir -p "$T/noprobes"
(cd "$T" && CYRIUS_REPO="$PR" "$BIN/probe" run noprobes > "$T/o" 2> "$T/e") && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "probe/run_none" "$T/rep"
(cd "$T" && CYRIUS_REPO="$PR" "$BIN/probe" run nosuchdir > "$T/o" 2> "$T/e") && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "probe/run_nodir" "$T/rep"
(cd "$T" && CYRIUS_REPO="$PR" OLD_CC=no/such/cc "$BIN/probe" run "$PD" > "$T/o" 2> "$T/e") && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "probe/run_bad_old_cc" "$T/rep"
_axis_end "probe run: the probes' lines (default, OLD_CC, a timeout) and the setup errors match the replaced script"

# ── xb ───────────────────────────────────────────────────────────────────────────────────
XR="$T/xb_repo"
mkdir -p "$XR/build" "$XR/src" "$XR/programs"
cp "$F/stub/cycc.sh" "$XR/build/cycc"
chmod +x "$XR/build/cycc"
cp "$F/stub/main_cx.sh" "$XR/src/main_cx.cyr"
cp "$F/stub/main_aarch64.sh" "$XR/src/main_aarch64.cyr"
cp "$F/stub/main_riscv64.sh" "$XR/src/main_riscv64.cyr"
cp "$F/stub/cxvm.sh" "$XR/programs/cxvm.cyr"
: > "$XR/src/main.cyr"
printf '[package]\n' > "$XR/cyrius.cyml"
_axis_begin
: > "$T/xb.out"
for p in p1.prog p2.prog p3.prog p4.prog; do
    (cd "$XR" && PATH="$FB:$PATH" CYRIUS_REPO="$XR" CYRIUS_SCRATCH="$T/xbs" "$BIN/xb" "$F/xb/$p" >> "$T/xb.out" 2> "$T/e") && r=0 || r=$?; echo "rc=$r" >> "$T/xb.out"
done
_golden "xb/four_programs" "$T/xb.out"
_axis_end "xb: four programs' five-target lines match the replaced script's, the riscv64 column added"

# ── envprobe ─────────────────────────────────────────────────────────────────────────────
# The values are the machine's; the keys — the line heads the script printed, in its order — are
# compared. A value printed verbatim may run over lines (an /etc/locale.conf of two settings,
# findmnt naming two /tmp mounts), and a continuation line's head is no key: only heads that ARE
# the golden's keys are kept, so a missing, renamed or reordered key is RED on any box and a
# two-line value is not. The filter itself is checked on the output with such a line planted.
_axis_begin
PATH="$FB:$PATH" "$BIN/envprobe" > "$T/o" 2> "$T/e" && rc=0 || rc=$?
sed '1d' "$G/envprobe/keys" > "$T/envkeys"
nk=$(wc -l < "$T/envkeys" | tr -d ' ')
[ "$nk" -ge 25 ] || _fail "envprobe's golden names $nk keys (floor 25)"
_envkeys() { { echo "rc=$rc"; sed 's/[:=].*//' "$1" | grep -xF -f "$T/envkeys" || true; } > "$2"; }
_envkeys "$T/o" "$T/keys"
_golden "envprobe/keys" "$T/keys"
sed '/^localectl-conf:/a\
LC_TIME=en_GB.UTF-8' "$T/o" > "$T/o2"
_envkeys "$T/o2" "$T/keys2"
cmp -s "$T/keys" "$T/keys2" || _fail "envprobe's key filter read a value's continuation line as a key"
_axis_end "envprobe: the inventory's lines are the replaced script's (keys; the values are the machine's)"

# ── ab ───────────────────────────────────────────────────────────────────────────────────
AR="$T/ab_repo"
mkdir -p "$AR"
_gitc() { git -C "$AR" -c user.email=gate@local -c user.name=gate -c commit.gpgsign=false "$@"; }
git init -q "$AR"
mkdir -p "$AR/build" "$AR/src" "$AR/lib"
# each ref's tree: its "compiler", src/main.cyr and a lib/ file (stored under other names, so no
# reader of tests/ takes them for cyrius sources); copied fresh, so git sees the new mtimes
for v in v1 v2; do
    cp "$F/ab/$v/cycc.sh" "$AR/build/cycc"
    cp "$F/ab/$v/main.txt" "$AR/src/main.cyr"
    cp "$F/ab/$v/lib.txt" "$AR/lib/x.cyr"
    chmod +x "$AR/build/cycc"
    _gitc add -A && _gitc commit -q -m "$v"
done
# the times masked: every number in a time, a delta or a run list, and the column padding
_abmask() { sed -e 's/[0-9][0-9]* ms/N ms/g' -e 's/delta [-+][0-9.]*%/delta D/' -e ':a' -e 's/\(: \[[N, ]*\)[0-9][0-9]*/\1N/' -e 'ta' "$1" | tr -s ' '; }
_axis_begin
CYRIUS_SCRATCH="$T/abs" "$BIN/ab" HEAD~1 HEAD --runs 2 --repo "$AR" > "$T/o" 2> "$T/e" && rc=0 || rc=$?
_abmask "$T/o" > "$T/om"
_rep "$T/rep" "$rc" "$T/om" "$T/e"
_golden "ab/two_refs" "$T/rep"
(cd "$T" && CYRIUS_SCRATCH="$T/abs" "$BIN/ab" nosuchref HEAD --repo ab_repo > "$T/o" 2> "$T/e") && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "ab/not_a_commit" "$T/rep"
CYRIUS_SCRATCH="$T/abs" "$BIN/ab" HEAD HEAD --runs 0 --repo "$AR" > "$T/o" 2> "$T/e" && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "ab/runs_zero" "$T/rep"
left=$(ls -A "$T/abs" 2>/dev/null | wc -l)
[ "$left" = 0 ] || _fail "ab left $left temp dir(s) in its scratch"
_axis_end "ab: the A/B table (times masked), a refusal, a signal death and the errors match the replaced script"

# ── the release steps (scripts/release/*.py until 6.7.17) ───────────────────────────────────
RF="$F/release"
C6="$T/c6"
mkdir -p "$C6"
# _tree <dir>: every file under <dir> (no .git), sorted, each named then shown
_tree() { (cd "$1" && find . -path ./.git -prune -o -type f -print | LC_ALL=C sort | while IFS= read -r f; do echo "== $f"; cat "$f"; done); }

# place: the units' and the plan's Placement and Decision lines (a wrapped parenthetical, text after
# `never 7.x.`, decision_ids, a special re-placement after an earlier Decision line), --dry, and an
# issue with no Placement line for the release.
# 6.8.0 — a deliberate difference from place.py, so place/run and place/dry are place.cyr's own output
# since: a placement from the units KEEPS the old parenthetical and appends to it (place.py replaced
# it, which dropped the provenance it carried: a user's quoted words, who placed the issue and why), it
# names EVERY lane and unit an issue is placed in (place.py named the last), and a parenthetical that
# already names this release's open is replaced (a re-run). Fixture: c.md in three units of two lanes,
# f.md placed once already. CHANGELOG [6.8.0]
_axis_begin
PL="$T/place_repo"
for m in dry run; do
    rm -rf "$PL"
    mkdir -p "$PL/docs/development/issues"
    cp "$RF/place/issues/"*.md "$PL/docs/development/issues/"
    d=""
    [ "$m" = dry ] && d=--dry
    "$BIN/place" --repo "$PL" --c6 "$C6" --ver 9.8.7 --date 2026-10-22 --units "$RF/place/units.json" \
        --decisions "$RF/place/decisions.json" --plan "$RF/place/place.json" $d > "$T/o" 2> "$T/e" && rc=0 || rc=$?
    _tree "$PL" > "$T/tree"
    _rep "$T/rep" "$rc" "$T/o" "$T/e" tree "$T/tree"
    _golden "place/$m" "$T/rep"
done
"$BIN/place" --repo "$PL" --c6 "$C6" --ver 9.8.7 --date 2026-10-22 --units "$RF/place/units_bad.json" \
    --decisions "$RF/place/decisions.json" --plan "$RF/place/none.json" > "$T/o" 2> "$T/e" && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "place/no_line" "$T/rep"
# A missing input and a decision with no "id": place.py's FileNotFoundError and KeyError ended it
# with exit 1; the step's own refusal does the same, in its words (no Python traceback to match).
# Until 6.7.17's review fix both were a SIGSEGV: release/common.cyr built the "place: " prefix by
# handing a C string to a Str slot.
printf '{}' > "$T/units_empty.json"
printf '[{"issue": "a.md"}]' > "$T/dec_noid.json"
"$BIN/place" --repo "$PL" --c6 "$C6" --ver 9.8.7 --date 2026-10-22 --units "$T/no_units.json" \
    --decisions "$RF/place/decisions.json" > "$T/o" 2> "$T/e" && rc=0 || rc=$?
if [ "$rc" != 1 ] || [ "$(cat "$T/e")" != "place: $T/no_units.json: cannot read (no such file?)" ]; then
    _fail "place with a units file that does not exist: rc $rc (place.py: 1), stderr: $(head -2 "$T/e" | tr '\n' ' ')"
fi
"$BIN/place" --repo "$PL" --c6 "$C6" --ver 9.8.7 --date 2026-10-22 --units "$T/units_empty.json" \
    --decisions "$T/dec_noid.json" > "$T/o" 2> "$T/e" && rc=0 || rc=$?
if [ "$rc" != 1 ] || [ "$(cat "$T/e")" != "place: KeyError: 'id'" ]; then
    _fail "place with a decision that has no id: rc $rc (place.py: 1), stderr: $(head -2 "$T/e" | tr '\n' ' ')"
fi
_axis_end "place: Placement and Decision lines, a special re-placement, --dry and the refusal match place.py, but for 6.8.0's kept parenthetical and every unit named"

# briefs: every brief shape (a preamble, unit notes, an extra decision, a cross-lane note, a lane
# with no triage group of its own, an issue triaged in another lane, list / str / null fields)
_axis_begin
for m in dry run; do
    BO="$T/briefs_$m"
    d=""
    [ "$m" = dry ] && d=--dry
    "$BIN/briefs" --repo "$T" --c6 "$C6" --ver 9.8.7 --date 2026-10-22 --units "$RF/briefs/units.json" \
        --triage "$RF/briefs/triage.json" --decisions "$RF/briefs/decisions.json" \
        --notes "$RF/briefs/brief_notes.json" --out "$BO" $d > "$T/o" 2> "$T/e" && rc=0 || rc=$?
    : > "$T/tree"
    [ -d "$BO" ] && _tree "$BO" > "$T/tree"
    _rep "$T/rep" "$rc" "$T/o" "$T/e" briefs "$T/tree"
    _golden "briefs/$m" "$T/rep"
done
_axis_end "briefs: every brief shape, --dry included, matches briefs.py"

# archive: titles (OPEN, PARTIAL, none), banners (two lanes for one file, NOT A CYRIUS BUG), the
# Status line (none, two), and the repointing (bare names in the index, ../ in archived/, issues/
# paths elsewhere, build/ skipped, a non-UTF-8 file skipped, CR LF), --dry, and a banner naming a
# file that is not open. Two deliberate differences from archive.py (6.7.21; the goldens were
# regenerated with them): a title filed "— open" (lower case) is the same state as "— OPEN" (f), and
# a generated `cyrius distlib` bundle (lib/fold.cyr) is never repointed, where lib/plain.cyr is
_axis_begin
for m in dry run; do
    AV="$T/archive_$m"
    mkdir -p "$AV"
    cp -R "$RF/archive/tree/." "$AV/"
    git init -q "$AV"
    git -C "$AV" -c user.email=gate@local -c user.name=gate add -A
    git -C "$AV" -c user.email=gate@local -c user.name=gate -c commit.gpgsign=false commit -q -m t
    d=""
    [ "$m" = dry ] && d=--dry
    "$BIN/archive" --repo "$AV" --c6 "$C6" --ver 9.8.7 --docs "$RF/archive/docs" $d > "$T/o" 2> "$T/e" && rc=0 || rc=$?
    git -C "$AV" status --porcelain > "$T/st"
    _tree "$AV" > "$T/tree"
    _rep "$T/rep" "$rc" "$T/o" "$T/e" status "$T/st" tree "$T/tree"
    _golden "archive/$m" "$T/rep"
done
"$BIN/archive" --repo "$T/archive_dry" --c6 "$C6" --ver 9.8.7 --docs "$RF/archive/docs_missing" > "$T/o" 2> "$T/e" && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "archive/missing" "$T/rep"
_axis_end "archive: the banners, titles, Status lines, the git mv and every repointed link match archive.py (but a lower-case \"— open\" title is retitled and a generated distlib bundle is left alone, 6.7.21)"

# assemble: the head's placeholders, the lane and extra parts, the migration intro and parts,
# --dry, the real run, a second run (refused), a head placeholder with no value
_axis_begin
AS="$T/assemble_repo"
mkdir -p "$AS"
cp -R "$RF/assemble/repo/." "$AS/"
for m in dry run again; do
    d=""
    [ "$m" = dry ] && d=--dry
    "$BIN/assemble" --repo "$AS" --c6 "$C6" --docs "$RF/assemble/docs" --ver 9.8.7 --prev 9.8.6 \
        --date 2026-10-22 --lanes l1,l2 --mig-extra extra --gatehead abc1234 --driver '1 / 1' \
        --shell '2 / 2' --bench 99 $d > "$T/o" 2> "$T/e" && rc=0 || rc=$?
    _tree "$AS" > "$T/tree"
    _rep "$T/rep" "$rc" "$T/o" "$T/e" tree "$T/tree"
    _golden "assemble/$m" "$T/rep"
done
AS2="$T/assemble_repo2"
mkdir -p "$AS2"
cp -R "$RF/assemble/repo/." "$AS2/"
"$BIN/assemble" --repo "$AS2" --c6 "$C6" --docs "$RF/assemble/docs" --ver 9.8.7 --prev 9.8.6 \
    --date 2026-10-22 --lanes l1 --gatehead abc1234 --driver x --shell y > "$T/o" 2> "$T/e" && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "assemble/no_bench" "$T/rep"
_axis_end "assemble: the CHANGELOG entry and the migration section, --dry and both refusals match assemble.py"

# roadmap_state: --derive over a scratch tree (dirs named like files, hidden files, a section
# table from a stand-in ELF), the template's every operation (sub with flags and groups, replace,
# cut, row, row keep_from, insert_after_row; format specs, placed[...] and --set values) dry and
# real, a placeholder with no value, a missing row, an issue still placed in the release
_axis_begin
RS="$T/rs_repo"
mkdir -p "$RS/tests/tcyr/crossos" "$RS/tests/tcyr/sub" "$RS/tests/tcyr/dir.tcyr" "$RS/tests/gates/a" \
    "$RS/tests/gates/b" "$RS/lib/sub.cyr" "$RS/build" "$RS/docs/development"
: > "$RS/tests/tcyr/a.tcyr"; : > "$RS/tests/tcyr/b.tcyr"; : > "$RS/tests/tcyr/sub/c.tcyr"
: > "$RS/tests/tcyr/crossos/d.tcyr"; : > "$RS/tests/tcyr/.e.tcyr"; : > "$RS/tests/tcyr/f.txt"
: > "$RS/tests/gates/a/x.sh"; : > "$RS/tests/gates/b/y.sh"; : > "$RS/tests/gates/z.sh"
: > "$RS/lib/a.cyr"; : > "$RS/lib/b.cyr"; : > "$RS/lib/.hidden.cyr"
cp "$RF/roadmap_state/cycc.elf" "$RS/build/cycc"
cp "$RF/roadmap_state/arm.bin" "$RS/build/cycc-native-aarch64"
cp "$RF/roadmap_state/api-surface.snapshot" "$RS/docs/api-surface.snapshot"
cp -R "$RF/roadmap_state/docs/." "$RS/docs/development/"
cp -R "$RS/docs/development/." "$T/rs_docs_orig/" 2>/dev/null || { mkdir -p "$T/rs_docs_orig"; cp -R "$RS/docs/development/." "$T/rs_docs_orig/"; }
"$BIN/roadmap_state" --repo "$RS" --ver 9.8.7 --derive > "$T/o" 2> "$T/e" && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "roadmap_state/derive" "$T/rep"
for m in dry run; do
    d=""
    [ "$m" = dry ] && d=--dry
    "$BIN/roadmap_state" --repo "$RS" --c6 "$C6" --ver 9.8.7 --template "$RF/roadmap_state/template.json" \
        --date 2026-10-22 --set gatehead=abc1234 --set driver='1 / 1' --set bench=99 --set archived=3 $d \
        > "$T/o" 2> "$T/e" && rc=0 || rc=$?
    _tree "$RS/docs/development" > "$T/tree"
    _rep "$T/rep" "$rc" "$T/o" "$T/e" docs "$T/tree"
    _golden "roadmap_state/$m" "$T/rep"
done
for c in missing norow; do
    "$BIN/roadmap_state" --repo "$RS" --c6 "$C6" --ver 9.8.7 --template "$RF/roadmap_state/template_$c.json" \
        > "$T/o" 2> "$T/e" && rc=0 || rc=$?
    _rep "$T/rep" "$rc" "$T/o" "$T/e"
    _golden "roadmap_state/$c" "$T/rep"
done
"$BIN/roadmap_state" --repo "$RS" --c6 "$C6" --ver 9.9.0 --template "$RF/roadmap_state/template.json" \
    > "$T/o" 2> "$T/e" && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "roadmap_state/still_placed" "$T/rep"
_axis_end "roadmap_state: --derive, a template of every operation dry and real, and the refusals match roadmap-state.py"

# ── fixpoint (build-cycc-verify.sh's --fixpoint / --install until 6.7.17) ──────────────────
# Each stand-in build/cycc is a shell "compiler" whose output is itself a compiler script: one that
# reproduces itself (a fixpoint at c1; installed: "already byte-identical"), one that grows each
# stage (c2 != c3), one that flips one byte each stage (c2 != c3 at the same size), one that fails
# at c1, one that writes nothing, one whose c1 fails at c2, and one whose c1 differs from build/cycc
# but is a fixpoint (installed: "replaced").
_axis_begin
for c in selfrep diverge flip fail1 empty1 fail2 lag; do
    for m in fixpoint install; do
        FR="$T/fp_${c}_$m"
        mkdir -p "$FR/build" "$FR/src"
        cp "$F/fixpoint/$c.sh" "$FR/build/cycc"
        chmod +x "$FR/build/cycc"
        printf 'var x = 1;\n' > "$FR/src/main.cyr"
        printf '[package]\n' > "$FR/cyrius.cyml"
        (cd "$FR" && CYRIUS_REPO="$FR" "$BIN/fixpoint" --$m "../st_${c}_$m" > "$T/o" 2> "$T/e") && rc=0 || rc=$?
        ls -A "$FR/build" > "$T/buildls"
        _rep "$T/rep" "$rc" "$T/o" "$T/e" build/ "$T/buildls" build/cycc "$FR/build/cycc"
        _golden "fixpoint/$c.$m" "$T/rep"
    done
done
_axis_end "fixpoint: --fixpoint and --install over seven stand-in compilers match build-cycc-verify.sh's modes"

# ── run_ci and sibci (scripts/folds' run-ci.py and sibci.sh until 6.7.17) ─────────────────
# A stand-in fold: every step shape the runner reads (a workflow default shell, a job default, a
# step's own, block and one-line runs, the dash form, a skipped name, a `uses:` with a run,
# continue-on-error, a sudo refusal (a password asked; and, 6.8.0, sudo not setuid inside a user
# namespace, beside a failure whose message only reads "should be 0"), an empty failure, a timeout,
# CR LF output, a long Unicode name, ${{ }} expressions), a .yaml workflow, a release workflow and
# a hidden one; a store slot holding a stand-in `cyrius`.
FOLDS="$T/folds"
mkdir -p "$FOLDS"
_mkfold() {  # <name> <fixture dir>: a fold checkout, committed and tagged v1
    mkdir -p "$FOLDS/$1"
    cp -R "$2/." "$FOLDS/$1/"
    if [ -d "$FOLDS/$1/dot-github" ]; then mv "$FOLDS/$1/dot-github" "$FOLDS/$1/.github"; fi
    git init -q "$FOLDS/$1"
    git -C "$FOLDS/$1" -c user.email=gate@local -c user.name=gate add -A
    git -C "$FOLDS/$1" -c user.email=gate@local -c user.name=gate -c commit.gpgsign=false commit -q -m v1
    git -C "$FOLDS/$1" tag v1
}
_mkfold foldx "$F/sibci/fold"
_mkfold nopin "$F/sibci/nopin"
mkdir -p "$T/badpin_src"
printf '[package]\ncyrius = "0.0.1"\n' > "$T/badpin_src/cyrius.cyml"
_mkfold badpin "$T/badpin_src"
STORE="$T/store"
mkdir -p "$STORE"
cp -R "$F/sibci/store/." "$STORE/"
chmod +x "$STORE/9.9.9/bin/cyrius"
_axis_begin
RC="$T/rc_copy"
mkdir -p "$RC"
cp -R "$FOLDS/foldx/." "$RC/"
rm -rf "$RC/.git"
"$BIN/run_ci" "$RC" --list > "$T/o" 2> "$T/e" && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "run_ci/list" "$T/rep"
"$BIN/run_ci" "$RC" --list --include-release > "$T/o" 2> "$T/e" && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "run_ci/list_release" "$T/rep"
(cd "$T" && PATH="$STORE/9.9.9/bin:$PATH" HOME="$T/fh" CYRIUS_HOME="$T/fakehome" CI_TIMEOUT=3 CI_VERBOSE=1 \
    REPO_NAME=foldx RUNNER_TEMP="$T/rc_rt" "$BIN/run_ci" "$RC" > "$T/o" 2> "$T/e") && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "run_ci/run" "$T/rep"
(cd "$T" && PATH="$STORE/9.9.9/bin:$PATH" HOME="$T/fh" CYRIUS_HOME="$T/fakehome" CI_JOB=other \
    RUNNER_TEMP="$T/rc_rt" "$BIN/run_ci" "$RC" > "$T/o" 2> "$T/e") && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "run_ci/run_one_job" "$T/rep"
_axis_end "run_ci: the step list and a run of every step shape match run-ci.py"
_axis_begin
SW="$T/sibw"
(cd "$T" && PATH="$FB:$PATH" CYRIUS_FOLDS_ROOT="$FOLDS" CYRIUS_STORE="$STORE" CI_TIMEOUT=3 \
    "$BIN/sibci" foldx v1 "$SW" > "$T/o" 2> "$T/e") && rc=0 || rc=$?
{ echo "home/bin -> $(readlink "$SW/foldx/home/bin")"; echo "home/lib -> $(readlink "$SW/foldx/home/lib")"
  echo "home/current: $(cat "$SW/foldx/home/current")"; echo "fh/.cyrius -> $(readlink "$SW/foldx/fh/.cyrius")"
  ls "$SW/foldx/home/versions"; ls "$SW/foldx/home/deps" | wc -l; } > "$T/layout"
_rep "$T/rep" "$rc" "$T/o" "$T/e" ci.log "$SW/foldx/ci.log" copy/cyrius.cyml "$SW/foldx/copy/cyrius.cyml" layout "$T/layout"
_golden "sibci/run" "$T/rep"
for bad in "a/b" nopin badpin; do
    (cd "$T" && CYRIUS_FOLDS_ROOT="$FOLDS" CYRIUS_STORE="$STORE" "$BIN/sibci" "$bad" v1 "$SW" > "$T/o" 2> /dev/null) && rc=0 || rc=$?
    : > "$T/e"   # stderr dropped: git's and tar's own complaints; the verdict is stdout and the status
    _rep "$T/rep" "$rc" "$T/o" "$T/e"
    _golden_as "sibci/bad_$(echo "$bad" | tr / _)" "$T/rep" "sibci.sh: " "sibci: "
done
(cd "$T" && "$BIN/sibci" onlyone > "$T/o" 2> /dev/null) && rc=0 || rc=$?
[ "$rc" = 1 ] || _fail "sibci with a missing argument exited $rc (the script: 1)"
_axis_end "sibci: an isolated run (summary, step log, manifest, the throwaway home) and the refusals match sibci.sh"

# ── sibci's Rust tools (6.7.20; no golden — sibci.sh hid them, the repair is checked directly) ──
# The caller's cargo / rustc / rustup reach a step under their own names (from the caller's PATH,
# else $HOME/.cargo/bin), with RUSTUP_HOME / CARGO_HOME the caller's (else $HOME/.rustup, .cargo).
# Stand-in tools print where they were found, a step compares each home with the value the caller
# expects (CY_WANT_*; the caller's other variables reach a step), and RUSTUP_HOME / CARGO_HOME are
# unset first, so a runner that exports them (GitHub's does) reads the same.
_axis_begin
RH="$T/rusthome"
mkdir -p "$RH/.rustup" "$RH/.cargo/bin" "$T/rbin" "$T/rh_caller" "$T/rustfold_src/dot-github/workflows"
for t in cargo rustc rustup; do
    printf '#!/bin/sh\necho "path-%s"\n' "$t" > "$T/rbin/$t"
    printf '#!/bin/sh\necho "home-%s"\n' "$t" > "$RH/.cargo/bin/$t"
    chmod +x "$T/rbin/$t" "$RH/.cargo/bin/$t"
done
printf '[package]\nname = "rustfold"\ncyrius = "9.9.9"\n' > "$T/rustfold_src/cyrius.cyml"
cat > "$T/rustfold_src/dot-github/workflows/ci.yml" <<'EOF'
name: CI
on: [push]
jobs:
  rust:
    runs-on: ubuntu-latest
    steps:
      - name: cargo from the shim
        run: case "$(command -v cargo)" in */shim.*/cargo) cargo ;; *) echo "cargo at $(command -v cargo)"; exit 1 ;; esac
      - name: rustc from the shim
        run: case "$(command -v rustc)" in */shim.*/rustc) rustc ;; *) echo "rustc at $(command -v rustc)"; exit 1 ;; esac
      - name: rustup from the shim
        run: case "$(command -v rustup)" in */shim.*/rustup) rustup ;; *) echo "rustup at $(command -v rustup)"; exit 1 ;; esac
      - name: RUSTUP_HOME
        run: if [ "$RUSTUP_HOME" = "$CY_WANT_RH" ]; then echo "rustup-home-ok"; else echo "RUSTUP_HOME=$RUSTUP_HOME"; exit 1; fi
      - name: CARGO_HOME
        run: if [ "$CARGO_HOME" = "$CY_WANT_CH" ]; then echo "cargo-home-ok"; else echo "CARGO_HOME=$CARGO_HOME"; exit 1; fi
EOF
_mkfold rustfold "$T/rustfold_src"
# _rustrun <tag> <expected tool prefix> <expected RUSTUP_HOME> <expected CARGO_HOME> <env…>
_rustrun() {
    _tag=$1; _want=$2; _wrh=$3; _wch=$4; shift 4
    (cd "$T" && env -u RUSTUP_HOME -u CARGO_HOME "$@" CY_WANT_RH="$_wrh" CY_WANT_CH="$_wch" \
        CYRIUS_FOLDS_ROOT="$FOLDS" CYRIUS_STORE="$STORE" CI_TIMEOUT=10 \
        "$BIN/sibci" rustfold v1 "$T/sibr_$_tag" > "$T/o" 2> "$T/e") && rc=0 || rc=$?
    _sum=$(cat "$T/o")
    case "$_sum" in *"rc=0 ok=5 fail=0 skip=0"*) ;; *) _fail "sibci Rust ($_tag): '$_sum' (rc $rc), want rc=0 ok=5 fail=0 skip=0"; grep '^FAIL' "$T/sibr_$_tag/rustfold/ci.log" | head -3 | sed 's/^/      /' || true; return 0 ;; esac
    for t in cargo rustc rustup; do
        grep -q "| $_want-$t\$" "$T/sibr_$_tag/rustfold/ci.log" || _fail "sibci Rust ($_tag): the step's $t is not the caller's $_want-$t"
    done
    grep -q '| rustup-home-ok$' "$T/sibr_$_tag/rustfold/ci.log" || _fail "sibci Rust ($_tag): the step's RUSTUP_HOME is not $_wrh"
    grep -q '| cargo-home-ok$' "$T/sibr_$_tag/rustfold/ci.log" || _fail "sibci Rust ($_tag): the step's CARGO_HOME is not $_wch"
    return 0
}
# A: the tools on the caller's PATH; RUSTUP_HOME the caller's own, CARGO_HOME defaulted from HOME.
_rustrun path path "$T/rh_caller" "$RH/.cargo" PATH="$T/rbin:$FB:/usr/local/bin:/usr/bin:/bin" HOME="$RH" RUSTUP_HOME="$T/rh_caller"
# B: none on the caller's PATH — $HOME/.cargo/bin's, both homes defaulted (rustup's own install shape). The PATH is a
# directory of links to the box's programs without its Rust: with one in /usr/bin the case was a SKIP, at every run here.
mkdir "$T/norust"
ln -s /usr/local/bin/* /usr/bin/* /bin/* "$T/norust/" 2> /dev/null || true   # a name in two of them is taken once
rm -f "$T/norust/cargo" "$T/norust/rustc" "$T/norust/rustup"
_rustrun home home "$RH/.rustup" "$RH/.cargo" PATH="$FB:$T/norust" HOME="$RH"
_axis_end "sibci Rust: the caller's cargo / rustc / rustup reach a step (its PATH, else \$HOME/.cargo/bin), with its RUSTUP_HOME and CARGO_HOME"

# ── sibci: GitHub's values, a program not on the box, a skipped step (6.8.1; no golden) ─────────
# _cirow <label> <step name> <want>: the step's line in $CILOG, read as `<TAG> <text after the |>`.
_cirow() {
    _got=$(sed -e "s|$T|@T@|g" "$CILOG" | sed -n "s/^\(....\) \[.*\] $2  *| /\1 /p" || true)
    [ "$_got" = "$3" ] || _fail "$1: '$2' reads '$_got', want '$3'"
}
# _cirun <fold>: sibci on $FOLDS/<fold>; its summary to $CISUM, its step log to $CILOG
_cirun() {
    (cd "$T" && PATH="$T/callerbin:$FB:$PATH" CYRIUS_FOLDS_ROOT="$FOLDS" CYRIUS_STORE="$STORE" CI_TIMEOUT=20 \
        "$BIN/sibci" "$1" v1 "$T/siv" > "$T/o" 2> "$T/e") || true
    CISUM=$(cat "$T/o")
    CILOG="$T/siv/$1/ci.log"
}
mkdir -p "$T/callerbin"
printf '#!/bin/sh\necho caller\n' > "$T/callerbin/zz-caller-tool"
chmod +x "$T/callerbin/zz-caller-tool"

_axis_begin
# the filed workflow, as filed (its pin is the stand-in store's)
mkdir -p "$T/demo_src/dot-github/workflows"
printf '[package]\nname = "demo"\nversion = "0.1.0"\ncyrius = "9.9.9"\n' > "$T/demo_src/cyrius.cyml"
cat > "$T/demo_src/dot-github/workflows/ci.yml" <<'YML'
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
_mkfold demo "$T/demo_src"
_cirun demo
[ "$CISUM" = "demo @ v1 (pin 9.9.9): rc=0 ok=1 fail=0 skip=0" ] || _fail "sibci on the filed workflow: '$CISUM', want rc=0 ok=1 fail=0 skip=0"
mkdir -p "$T/values_src/dot-github/workflows" "$T/values_src/sub"
: > "$T/values_src/sub/here.txt"
printf '[package]\nname = "values"\ncyrius = "9.9.9"\n' > "$T/values_src/cyrius.cyml"
cat > "$T/values_src/dot-github/workflows/ci.yml" <<'YML'
name: CI
on: [push]
env:
  WF: ${{ github.workspace }}/wf
jobs:
  values:
    runs-on: ubuntu-latest
    env: {JOB: "${{github.workspace}}/job"}
    steps:
      - name: workspace in the script
        run: '[ "${{ github.workspace }}" = "$PWD" ] && [ "$GITHUB_WORKSPACE" = "$PWD" ] && echo ok'
      - name: workspace in every env
        env:
          STEP: ${{ github['workspace'] }}/step
          CASE: ${{  GitHub.Workspace  }}
        run: '[ "$WF $JOB $STEP $CASE" = "$PWD/wf $PWD/job $PWD/step $PWD" ] && echo ok'
      - name: workspace in working-directory
        working-directory: ${{ github.workspace }}/sub
        run: '[ -f here.txt ] && [ "$PWD" = "$GITHUB_WORKSPACE/sub" ] && echo ok'
      - name: no env overrides it
        env:
          GITHUB_WORKSPACE: /elsewhere
        run: '[ "$GITHUB_WORKSPACE" = "$PWD" ] && echo ok'
      - name: env context
        env:
          OWN: own
        run: '[ "${{ env.JOB }}|${{ env.OWN }}|${{ env.NOT_SET }}|" = "$PWD/job|own||" ] && echo ok'
      - name: runner and job
        run: '[ "${{ runner.temp }}|${{ github.job }}" = "$RUNNER_TEMP|values" ] && [ "$GITHUB_JOB" = values ] && echo ok'
      - name: rendered empty
        env:
          REF: ${{ github.ref }}
        run: echo "[$REF][${{ github.ref }}][${{ format('{{{0}}}', github.workspace) }}]"; exit 1
      - name: rendered empty over two lines
        run: |
          exit ${{ github.run_id ||
            1 }}1
      - name: rendered empty and passing
        run: echo "[${{ secrets.TOKEN }}]"
      - name: no such directory
        working-directory: ${{ github.workspace }}/nowhere
        run: echo ran
  default_dir:
    defaults:
      run:
        working-directory: ${{ github.workspace }}/sub
    steps:
      - name: workspace in a default
        run: '[ -f here.txt ] && echo ok'
YML
_mkfold values "$T/values_src"
_cirun values
for r in "workspace in the script" "workspace in every env" "workspace in working-directory" \
    "no env overrides it" "env context" "runner and job" "workspace in a default"; do
    _cirow "sibci values" "$r" "OK   ok"
done
_cirow "sibci values" "rendered empty" "FAIL [][][] — rendered empty here: \${{ github.ref }}, \${{ format('{{{0}}}', github.workspace) }}"
_cirow "sibci values" "rendered empty over two lines" "FAIL  — rendered empty here: \${{ github.run_id ||   1 }}"
_cirow "sibci values" "rendered empty and passing" "OK   []"
_cirow "sibci values" "no such directory" "FAIL no such working-directory: @T@/siv/values/copy/nowhere"
_axis_end "sibci: the filed workflow passes; github.workspace, GITHUB_WORKSPACE, the env context, runner.temp and github.job read as on GitHub, and a value it does not know is named in the FAIL line"

_axis_begin
mkdir -p "$T/absent_src/dot-github/workflows" "$T/absent_src/tools"
printf '[package]\nname = "absent"\ncyrius = "9.9.9"\n' > "$T/absent_src/cyrius.cyml"
: > "$T/absent_src/tools/zz-source.cyr"
printf 'zz-nested --x\n' > "$T/absent_src/tools/nested.sh"
cat > "$T/absent_src/dot-github/workflows/ci.yml" <<'YML'
name: CI
on: [push]
jobs:
  absent:
    runs-on: ubuntu-latest
    steps:
      - name: plain
        run: |
          echo before
          zz-plain test
      - name: again
        run: zz-plain another
      - name: exec
        run: exec zz-exec
      - name: under sh
        shell: sh
        run: zz-sh
      - name: in a pipe
        shell: bash
        run: zz-pipe 2>&1 | cat
      - name: under continue-on-error
        continue-on-error: true
        run: zz-coe
      - name: dash's message
        run: |
          echo "$0: 1: zz-dash: not found" >&2
          exit 127
      - name: dash's eval
        run: |
          echo "$0: 1: eval: zz-eval: not found" >&2
          exit 127
      - name: after an assignment, a name with a dot
        run: ZZ_A=1 zz-c++3.x_y
      - name: a nested shell
        run: sh -c zz-inner
      - name: a script of the repo
        run: sh tools/nested.sh
      - name: a file the step names
        run: ./zz-file
      - name: exit 127
        run: exit 127
      - name: a toolchain program
        run: cyrius-zz
      - name: the repo's own program
        run: absent --version
      - name: installed by the workflow
        run: zz-pkg --version
      - name: built by the workflow
        run: zz-built
      - name: source in the repo
        run: zz-source
      - name: installed under HOME
        run: mkdir -p "$HOME/.local/bin" && touch "$HOME/.local/bin/zz-home" && zz-home
      - name: on the caller's PATH
        run: zz-caller-tool
      - name: a PATH of its own
        run: PATH=/nonexistent; cat x
      - name: not the last word
        run: zz-early || { echo "zz-early failed" >&2; exit 127; }
      - name: an unset variable
        run: |
          set +e
          echo "${ZZ_UNSET:?not set}"
      - name: an unset variable under set -u
        run: |
          set +e -u
          echo $ZZ_UNSET
      - name: a wait for no child
        run: set +e; wait 999999999
      - name: an option first
        run: $ZZ_UNSET --version
      - name: a name with a blank
        run: ZZ="printf x y"; "$ZZ"
      - name: a blank and a name
        run: >-
          "$ZZ_UNSET zz-word"
      - name: a tag alone
        run: ${ZZ_UNSET}:latest
      - name: an empty expression before an option
        run: ${{ matrix.cc }} -o out x.c
      - name: an empty expression before a word
        run: |
          echo building
          if ${{ matrix.cc }}$ZZ_UNSET zz-word x.c; then echo built; fi
          ZZ_A=1 ${{ matrix.cc }} zz-word x.c
      - name: an empty variable before a word
        run: ${ZZ_UNSET}$ZZ_UNSET zz-word x
      - name: an empty command before a word
        run: $(command -v zz-one || (command -v zz-two) || true) zz-word x
  other:
    steps:
      - name: Set up the package
        run: |
          pkg install -y zz-pkg@2
          cc -o out/zz-built x.c
YML
_mkfold absent "$T/absent_src"
_cirun absent
for r in "plain:zz-plain" "again:zz-plain" "exec:zz-exec" "under sh:zz-sh" "in a pipe:zz-pipe" \
    "under continue-on-error:zz-coe" "dash's message:zz-dash" "dash's eval:zz-eval" \
    "after an assignment, a name with a dot:zz-c++3.x_y"; do
    _cirow "sibci absent" "${r%%:*}" "SKIP needs ${r#*:}, which is not on this box — cannot run here"
done
_cifail() {  # <step name>...: each is a FAIL, whatever its text
    for r; do
        grep -q "^FAIL \[ci.yml\] \[absent\] \[[a-z -]*\] $r  *| " "$CILOG" || _fail "sibci absent: '$r' is not a FAIL: $(grep -F "] $r " "$CILOG" || echo 'no line')"
    done
}
_cifail "a nested shell" "a script of the repo" "a file the step names" "exit 127" "a toolchain program" \
    "the repo's own program" "installed by the workflow" "built by the workflow" "source in the repo" \
    "installed under HOME" "not the last word"
# The step's own failure on GitHub too: its shell ends 127 on more than a missing program, and an empty first word
# leaves an argument in the program's place.
_cifail "an unset variable" "an unset variable under set -u" "a wait for no child" "an option first" \
    "a name with a blank" "a blank and a name" "a tag alone" "an empty variable before a word" \
    "an empty command before a word"
_cirow "sibci absent" "an empty expression before an option" "FAIL ci-step: line 1: -o: command not found — rendered empty here: \${{ matrix.cc }}"
_cirow "sibci absent" "an empty expression before a word" "FAIL ci-step: line 3: zz-word: command not found — rendered empty here: \${{ matrix.cc }}"
_cirow "sibci absent" "on the caller's PATH" "FAIL ci-step: line 1: zz-caller-tool: command not found — the caller has @T@/callerbin/zz-caller-tool, which the steps' PATH does not reach"
_cirow "sibci absent" "a PATH of its own" "FAIL ci-step: line 1: cat: command not found"
[ "$CISUM" = "absent @ v1 (pin 9.9.9): rc=1 ok=0 fail=24 skip=9 (9 need a program not on this box: zz-plain, zz-exec, zz-sh, zz-pipe, zz-coe, zz-dash, zz-eval, zz-c++3.x_y)" ] \
    || _fail "sibci absent: the summary reads '$CISUM'"
_axis_end "sibci: a program the step's own shell did not find and the box does not have is a SKIP by name, counted in the summary; every other 127 is a FAIL"

_axis_begin
mkdir -p "$T/skipped_src/dot-github/workflows"
printf '[package]\nname = "skipped"\ncyrius = "9.9.9"\n' > "$T/skipped_src/cyrius.cyml"
cat > "$T/skipped_src/dot-github/workflows/ci.yml" <<'YML'
name: CI
on: [push]
jobs:
  one:
    runs-on: ubuntu-latest
    steps:
      - name: Install Cyrius toolchain
        run: echo "CYRIUS_HOME=$HOME/.cyrius" >> "$GITHUB_ENV"
      - name: before the sudo step
        run: exit 1
      - name: Install a runner
        run: |
          echo "sudo: a password is required" >&2; exit 1
          sudo apt-get install -y zz-runner
          for arch in a b; do
            echo "RUN_$(echo "$arch" | tr a-z A-Z)=1" >> "$GITHUB_ENV"
          done
      - name: after the sudo step
        run: '[ -n "$RUN_A" ]'
      - name: the program it installs
        run: zz-runner x
      - name: passing after it
        run: echo fine
      - name: Setup the display
        run: |
          # GITHUB_ENV > a comment is no write
          echo "ZZ_DISPLAY=:9" >> $GITHUB_ENV
          printf 'ZZ_AUTH=%s\n' x | tee -a "$GITHUB_ENV"
      - name: after both, not gating
        continue-on-error: true
        run: echo tail; exit 1
  two:
    steps:
      - name: another job
        run: exit 1
YML
_mkfold skipped "$T/skipped_src"
_cirun skipped
_sudo="'Install a runner', which"
_cirow "sibci skipped" "before the sudo step" "FAIL "
_cirow "sibci skipped" "after the sudo step" "FAIL  — after the skipped step $_sudo sets variables through \$GITHUB_ENV"
_cirow "sibci skipped" "the program it installs" "FAIL ci-step: line 1: zz-runner: command not found — after the skipped step $_sudo installs zz-runner and sets variables through \$GITHUB_ENV"
_cirow "sibci skipped" "passing after it" "OK   fine"
_cirow "sibci skipped" "after both, not gating" "FAIL NON-GATING (continue-on-error: true) — tail — after the skipped step $_sudo sets variables through \$GITHUB_ENV, and 'Setup the display', which sets ZZ_DISPLAY, ZZ_AUTH through \$GITHUB_ENV"
_cirow "sibci skipped" "another job" "FAIL "
_axis_end "sibci: a skipped step that sets a variable or installs the missing program is named in the job's later FAIL lines, and in no other"

_axis_begin
mkdir -p "$T/files_src/dot-github/workflows" "$T/files_src/one" "$T/files_src/two"
printf '[package]\nname = "files"\ncyrius = "9.9.9"\n' > "$T/files_src/cyrius.cyml"
for d in one two; do
    printf '#!/bin/sh\necho from-%s\n' "$d" > "$T/files_src/$d/zz-which"
    chmod +x "$T/files_src/$d/zz-which"
done
cat > "$T/files_src/dot-github/workflows/ci.yml" <<'YML'
name: CI
on: [push]
env:
  OVER: workflow
jobs:
  setup:
    runs-on: ubuntu-latest
    env:
      OVER_JOB: job
    outputs:
      version: v${{ steps.pin.outputs.version }}
      unknown: ${{ steps.nosuch.outputs.version }}
    steps:
      - name: Write them all
        id: pin
        run: |
          [ -f "$GITHUB_ENV" ] && [ -f "$GITHUB_PATH" ] && [ -f "$GITHUB_OUTPUT" ] && [ -f "$GITHUB_STEP_SUMMARY" ]
          echo "PLAIN=a=b c" >> "$GITHUB_ENV"
          echo "OVER=file" >> "$GITHUB_ENV"
          echo "OVER_JOB=file" >> "$GITHUB_ENV"
          { echo "LINES<<EOF_1"; echo "x=1"; echo; echo "y"; echo "EOF_1"; echo "LAST=z"; } >> "$GITHUB_ENV"
          echo "$PWD/one" >> "$GITHUB_PATH"
          echo "$PWD/two" >> "$GITHUB_PATH"
          echo "version=1.2" >> "$GITHUB_OUTPUT"
          [ -z "${PLAIN:-}" ]
          echo ok
      - name: a variable
        run: '[ "$PLAIN|$LAST" = "a=b c|z" ] && [ "${{ env.PLAIN }}" = "$PLAIN" ] && echo ok'
      - name: a block of lines
        run: '[ "$LINES" = "$(printf "x=1\n\ny")" ] && echo ok'
      - name: over the env of the job, under the step's
        env:
          PLAIN: step
        run: '[ "$OVER|$OVER_JOB|$PLAIN" = "file|file|step" ] && echo ok'
      - name: a directory
        run: '[ "$(zz-which)" = from-two ] && echo ok'
      - name: an output
        run: '[ "${{ steps.pin.outputs.version }}|${{ steps.PIN.outputs.Version }}|${{ steps.pin.outputs.none }}" = "1.2|1.2|" ] && echo ok'
      - name: each step's own files
        run: '[ ! -s "$GITHUB_ENV" ] && [ ! -s "$GITHUB_PATH" ] && [ ! -s "$GITHUB_OUTPUT" ] && echo ok'
      - name: a refused line
        run: echo "no value" >> "$GITHUB_ENV"
      - name: a block with no end
        run: echo "A<<EOF" >> "$GITHUB_OUTPUT"
      - name: Stopped halfway
        id: half
        run: |
          echo "ZZ_EARLY=1" >> "$GITHUB_ENV"
          echo "sudo: a password is required" >&2; exit 1
      - name: what a skipped step did write
        run: '[ "$ZZ_EARLY" = 1 ] && exit 1'
      - name: an output of a skipped step
        run: 'echo "[${{ steps.half.outputs.x }}]"; exit 1'
  use:
    needs: setup
    steps:
      - name: not in another job
        run: '[ -z "${PLAIN:-}" ] && [ "$OVER" = workflow ] && ! command -v zz-which && echo ok'
      - name: an output of another job
        run: '[ "${{ needs.setup.outputs.version }}" = v1.2 ] && echo ok'
      - name: an unknown output of another job
        run: 'echo "[${{ needs.setup.outputs.unknown }}]"; exit 1'
YML
_mkfold files "$T/files_src"
_cirun files
for r in "Write them all" "a variable" "a block of lines" "over the env of the job, under the step's" "a directory" \
    "an output" "each step's own files" "not in another job" "an output of another job"; do
    _cirow "sibci files" "$r" "OK   ok"
done
_cirow "sibci files" "a refused line" "FAIL Unable to process file command 'env' successfully. Invalid format 'no value'"
_cirow "sibci files" "a block with no end" "FAIL Unable to process file command 'output' successfully. Invalid value. Matching delimiter not found 'EOF'"
_cirow "sibci files" "what a skipped step did write" "FAIL "
_cirow "sibci files" "an output of a skipped step" "FAIL [] — rendered empty here: \${{ steps.half.outputs.x }}"
_cirow "sibci files" "an unknown output of another job" "FAIL [] — rendered empty here: \${{ needs.setup.outputs.unknown }}"
_axis_end "sibci: what a step writes to \$GITHUB_ENV, \$GITHUB_PATH and \$GITHUB_OUTPUT reaches the job's later steps, and its outputs the jobs after it; a line GitHub refuses fails the step"

# ── run_ci's YAML (6.7.17's repair of what run-ci.py misread) ─────────────────────────────
# Block scalar headers (`|-` / `|+` / `>` / `>-` / an indentation digit / a header comment) and
# folding, quoted and commented scalars, env: at the workflow, job and step (block and flow), the
# working-directory defaults and the step's, a nested mapping under a step. These goldens are NOT
# the old script's (it misread every one): they are PyYAML's reading of the same workflow run
# through run-ci.py's own loop and line format — an independent oracle, taken 2026-10-22.
_axis_begin
YC="$T/yc"
mkdir -p "$YC"
cp -R "$F/run_ci_yaml/." "$YC/"
mv "$YC/dot-github" "$YC/.github"
"$BIN/run_ci" "$YC" --list > "$T/o" 2> "$T/e" && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "run_ci_yaml/list" "$T/rep"
(cd "$T" && RUNNER_TEMP="$T/yc_rt" "$BIN/run_ci" "$YC" > "$T/o" 2> "$T/e") && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "run_ci_yaml/run" "$T/rep"
# a block scalar as an env: value (6.8.1), at the three levels, each header; the key after one is read
YB="$T/yb"
mkdir -p "$YB/.github/workflows"
cat > "$YB/.github/workflows/env.yml" <<'YML'
env:
  FOLD: >-
    one
    two
jobs:
  block:
    env:
      CLIP: |
        line1
          line2: x

      KEEP: |+
        k

      AFTER: after
    steps:
      - name: values
        env:
          STRIP: |-
            s1

            s2
          DIGIT: >2
              d
          LAST: "|"
        run: |
          printf '%s;' "$FOLD" "$CLIP" "$KEEP" "$AFTER" "$STRIP" "$DIGIT" "$LAST" | tr '\n' '/'
      - name: next
        run: echo next
YML
(cd "$T" && RUNNER_TEMP="$T/yb_rt" "$BIN/run_ci" "$YB" > "$T/yb.log" 2>&1) || true
CILOG="$T/yb.log"
_cirow "run_ci env block" "values" "OK   one two;line1/  line2: x/;k//;after;s1//s2;  d/;|;"
_cirow "run_ci env block" "next" "OK   next"
_axis_end "run_ci: the YAML shapes run-ci.py misread now read as YAML reads them (a PyYAML oracle's output)"

# ── cymlcheck (scripts/folds/cymlcheck.py until 6.7.17) ────────────────────────────────────
# One hundred and sixteen TOML cases (tomllib's grammar and namespace rules, each error class and
# a run of mutated documents), one [[entries]] block each; nesting at Python's recursion limit
# either side; CR LF; `---` terminators with and without blanks; then the same tree tracked in git
# (no <file> arguments: content/**.cyml).
_axis_begin
CM="$T/cyml"
mkdir -p "$CM"
cp -R "$F/cymlcheck/." "$CM/"
"$BIN/cymlcheck" "$CM" content/cases.cyml content/sub/deep.cyml content/crlf.cyml content/valid.cyml > "$T/o" 2> "$T/e" && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "cymlcheck/named" "$T/rep"
git init -q "$CM"
git -C "$CM" -c user.email=gate@local -c user.name=gate add -A
git -C "$CM" -c user.email=gate@local -c user.name=gate -c commit.gpgsign=false commit -q -m cases
"$BIN/cymlcheck" "$CM" > "$T/o" 2> "$T/e" && rc=0 || rc=$?
_rep "$T/rep" "$rc" "$T/o" "$T/e"
_golden "cymlcheck/tracked" "$T/rep"
_axis_end "cymlcheck: 116 TOML cases, the recursion limit, CR LF and the tracked-tree walk match cymlcheck.py (tomllib)"

# ── cymlcheck's entry marker is an EXACT line, as bayan's cyml reader has it (6.7.22) ──────
# vidya's loader reads `.cyml` through bayan, where a marker is a line that is exactly
# `[[entries]]`: an indented `[[entries]]` in an entry's body (vidya's own format examples, in
# language/tooling.cyml and field_notes/language/stdlib_format.cyml) is text. cymlcheck.py stripped
# the line first and split there, so the example's next lines read as a TOML header with no `=`:
# four false errors that stood in every vidya count and hid a real one (an invalid `\.` escape in
# resolved_traps.cyml). No golden — the replaced script was the one that was wrong. Two files: the
# indented marker is one valid entry; the same marker at column 0 is still a boundary (control).
_axis_begin
CX="$T/cymlx"
mkdir -p "$CX/content"
printf '[[entries]]\nname = "a"\n---\nAn example of the format:\n\n    [[entries]]\n    name x\n    ---\n    body\n' > "$CX/content/ind.cyml"
printf '[[entries]]\nname = "a"\n---\nbody\n[[entries]]\nname x\n---\nbody\n' > "$CX/content/col0.cyml"
"$BIN/cymlcheck" "$CX" content/ind.cyml > "$T/o" 2> "$T/e" || true
grep -q 'TOTAL errors: 0 (1 entries, 1 files)' "$T/o" \
  || _fail "cymlcheck: an indented [[entries]] in a body split the entry ($(grep TOTAL "$T/o" || echo 'no TOTAL line'))"
"$BIN/cymlcheck" "$CX" content/col0.cyml > "$T/o" 2> "$T/e" || true
grep -q 'TOTAL errors: 1 (2 entries, 1 files)' "$T/o" \
  || _fail "cymlcheck: a column-0 [[entries]] is no longer a boundary ($(grep TOTAL "$T/o" || echo 'no TOTAL line'))"
_axis_end "cymlcheck: an entry marker is a line that is exactly [[entries]] (bayan's rule) — an indented one in a body is text; a column-0 one still splits"

# ── the default checkout (6.7.17's review) ───────────────────────────────────────────────
# With no CYRIUS_REPO / --repo a helper works on the cyrius checkout around the current
# directory: the nearest directory holding src/main.cyr whose manifest's `[package] name` is
# exactly "cyrius" — cbt's _dep_is_cyrius_source_repo rule, never a filename probe. src/main.cyr
# beside a cyrius.cyml is every `cyrius init` project, and the probe took one for the cyrius
# checkout: regen_issue_index rewrote its issue index, fixpoint asked for its build/cycc. A resolver
# probe over helper_common.cyr prints hc_repo_root's and hc_repo_root_sh's answers (the Python-
# and the shell-replacing helpers' defaults); then every helper that resolves a default checkout
# runs from a consumer project and must refuse it and write nothing. The paths are physical
# (pwd -P), so getcwd and $PWD spell them alike. No golden: the scripts used their own location,
# so there is no old output to match.
_axis_begin
cat > "$T/rootprobe.cyr" <<'EOF'
include "programs/dev/helper_common.cyr"
fn _say(r): i64 {
    if (r == 0) { hc_outc("NONE\n"); return 0; }
    hc_out(r);
    hc_outc("\n");
    return 0;
}
fn main(): i64 {
    args_init();
    _say(hc_repo_root(0));
    _say(hc_repo_root_sh());
    return 0;
}
EOF
_build rootprobe "$T/rootprobe.cyr"
TP=$(cd "$T" && pwd -P)
# _ckproj <dir> <package name>: a `cyrius init`-shaped project with an issue index to regenerate
_ckproj() {
    mkdir -p "$1/src" "$1/docs/development/issues"
    : > "$1/src/main.cyr"
    printf '[package]\nname = "%s"\nversion = "0.1.0"\n' "$2" > "$1/cyrius.cyml"
    printf '# Issues\n\n## Open queue\n\nstale\n\n## Proposals\n' > "$1/docs/development/issues/README.md"
    printf '# An issue\n\n**Placement:** 9.9.9 — a slot\n' > "$1/docs/development/issues/2026-01-01-a.md"
}
# _where <dir>: the probe's two answers from <dir>, on one line
_where() { (cd "$1" && env -u CYRIUS_REPO "$BIN/rootprobe" 2>&1) | tr '\n' ' ' || true; }
ENC=$(_where "$TP")
CA="$TP/ck_app"
CK="$TP/ck_cyrius"
_ckproj "$CA" someapp
_ckproj "$CK" cyrius
_ckproj "$CK/sub/app" someapp
got=$(_where "$CA/docs/development")
[ "$got" = "$ENC" ] || _fail "from a project named someapp the default checkout is '$got' (the walk must pass it: '$ENC')"
got=$(_where "$CK/docs")
[ "$got" = "$CK $CK " ] || _fail "from inside a project named cyrius the default checkout is '$got' (want '$CK' twice)"
got=$(_where "$CK/sub/app/src")
[ "$got" = "$CK $CK " ] || _fail "from a someapp project inside a cyrius checkout the default is '$got' (want the enclosing '$CK' twice)"
# the cyrius-named project is found end to end: regen_issue_index from its docs/ rewrites its index
cp "$CK/docs/development/issues/README.md" "$T/ck_readme"
(cd "$CK/docs" && env -u CYRIUS_REPO "$BIN/regen_issue_index" > "$T/o" 2> "$T/e") && rc=0 || rc=$?
[ "$rc" = 0 ] || _fail "regen_issue_index in a project named cyrius exited $rc: $(head -2 "$T/e")"
if cmp -s "$T/ck_readme" "$CK/docs/development/issues/README.md"; then
    _fail "regen_issue_index in a project named cyrius left its issue index as it was"
fi
# every helper with a default checkout, from the someapp project: refused by name, nothing written
if [ "$ENC" = "NONE NONE " ]; then
    _tree "$CA" > "$T/ck_before"
    for h in "regen_issue_index" "ab HEAD HEAD" "place --ver 9.9.9 --date 2026-10-22 --dry" \
        "fixpoint --fixpoint st" "xb x.cyr" "probe run ." "stdlib_inventory --write"; do
        set -- $h
        b=$1
        shift
        (cd "$CA" && env -u CYRIUS_REPO CYRIUS_SCRATCH="$T/cks" "$BIN/$b" "$@" > "$T/o" 2> "$T/e") && rc=0 || rc=$?
        if [ "$rc" = 0 ] || ! grep -q "no cyrius checkout here" "$T/e"; then
            _fail "$b from a project named someapp: rc $rc, not the no-checkout refusal: $(head -2 "$T/e" | tr '\n' ' ')"
        fi
    done
    _tree "$CA" > "$T/ck_after"
    cmp -s "$T/ck_before" "$T/ck_after" || _fail "a helper run from a project named someapp wrote into it"
else
    echo "  SKIP: the helper runs from a someapp project — this gate's temp dir is inside the cyrius checkout $ENC, which each of them would act on (set TMPDIR outside it); the resolver rows above ran"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi
_axis_end "the default checkout: a project named someapp is never taken for the cyrius checkout (seven helpers refuse it, nothing written); one named cyrius is found from a subdirectory"

# ── no Python under scripts/ ─────────────────────────────────────────────────────────────
# The conversion's acceptance (the issue): scripts/ holds no Python. Every file is looked at — by
# name (*.py) and by its #! line (a python interpreter) — so a renamed or extension-less Python
# helper is seen too. The anti-vacuous floor: the scan read at least the shell scripts it knows.
_axis_begin
PYF=$(find scripts -type f -name '*.py' | LC_ALL=C sort)
[ -z "$PYF" ] || _fail "scripts/ holds Python: $(echo "$PYF" | tr '\n' ' ')"
nscan=0
for f in $(find scripts -type f | LC_ALL=C sort); do
    nscan=$((nscan + 1))
    l1=$(head -1 "$f" 2>/dev/null || true)
    case $l1 in '#!'*python*) _fail "$f is a Python script (its #! line)" ;; esac
done
[ "$nscan" -ge 30 ] || _fail "the scripts/ scan read only $nscan files (floor 30)"
# A program's message naming the script it replaced points its reader at a file that is gone:
# no string on a code line (comments, which say what each one replaced, are skipped) names one.
GONE='regen-issue-index\.py|ab\.py|keepboth\.py|probe-split\.py|probe\.sh|xb\.sh|envprobe\.sh|sibci\.sh'
GONE="$GONE|run-ci\\.py|cymlcheck\\.py|place\\.py|briefs\\.py|archive\\.py|assemble\\.py|roadmap-state\\.py"
GONE="$GONE|release_common\\.py"
ncyr=0
for f in $(find programs/dev programs/folds programs/release -type f -name '*.cyr' | LC_ALL=C sort); do
    ncyr=$((ncyr + 1))
    hits=$(grep -nE "^[[:space:]]*[^#[:space:]].*\"[^\"]*($GONE)" "$f" | cut -d: -f1 | tr '\n' ' ' || true)
    [ -z "$hits" ] || _fail "$f names a replaced script in a string (line(s) $hits)"
done
[ "$ncyr" -ge 15 ] || _fail "the programs/ scan read only $ncyr .cyr files (floor 15)"
_axis_end "scripts/ holds no Python ($nscan files read: no *.py, no python #! line); no string in $ncyr helper sources names a replaced script"

# ── stat fields through lib's layout (6.7.17's review) ───────────────────────────────────
# A stat buffer's fields sit at other offsets on other targets (st_mtime: 88 on Linux x86_64 and
# aarch64, 40 on macOS x86_64, 48 on macOS arm64), and lib/syscalls_*.cyr names each one STAT_*.
# hc_mtime_ns and xb's freshness walk read st_mtime at 88 / 96 and roadmap_state st_size at 48 —
# right on Linux only, byte-identical once spelled STAT_*. Every buffer a helper hands to sys_stat /
# sys_lstat / sys_fstat is read through STAT_*, never at a number; the one exception is hc_pwd's
# "same directory?" compare, whole words at 0 and 8 (dev and inode on every layout).
_axis_begin
nst=0
for f in $(find programs/dev programs/folds programs/release -type f -name '*.cyr' | LC_ALL=C sort); do
    for b in $(grep -oE 'sys_[lf]?stat\([^;&]*&[A-Za-z_][A-Za-z0-9_]*' "$f" | sed 's/.*&//' | LC_ALL=C sort -u || true); do
        nst=$((nst + 1))
        hits=$(grep -nE "load(8|16|32|64)\(&$b \+ [0-9]" "$f" | grep -vF 'load64(&a + 8) == load64(&b + 8)' | cut -d: -f1 | tr '\n' ' ' || true)
        [ -z "$hits" ] || _fail "$f reads stat buffer $b at a numeric offset (line(s) $hits): lib's STAT_* names each field"
    done
done
[ "$nst" -ge 5 ] || _fail "the stat-buffer census found only $nst buffers (floor 5)"
_axis_end "stat fields: the $nst stat buffers in the helpers are read through lib's STAT_* layout, never at a number"

# ── verdict ──────────────────────────────────────────────────────────────────────────────
[ "$AXES" -ge 20 ] || _fail "only $AXES axes ran (floor 20)"
if [ "$FAILS" -ne 0 ]; then
    echo "FAIL: $NAME: $FAILS case(s) differ from the replaced scripts' output"
    exit 1
fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $NAME — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS $NAME: $AXES axes — each helper byte-identical to the script it replaced on its fixture input (run_ci's YAML repair: to its oracle; stdlib_inventory: to its counted goldens; the default checkout: to cbt's cyrius-checkout rule)"
