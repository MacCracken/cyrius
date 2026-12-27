# `cyrius deps` vendors a thin profile beside its fold when its `[deps.*]` table comes first — RESOLVED

> ✅ **RESOLVED in v6.8.5** (the user's D1). The filed script, run as it is, builds all ten apps, each compile with one copy of `ct`: `ct-first`, `nested`, `requires` and `modular` print 9 (they were exit 1), and `same` has no second copy and no warning. The test of `testscope` passes with the library's file alone, while `cyrius build` keeps the profile, so `lib/` holds both there. `full-first` stays the stdlib's file and says so in a note. `modular`, the test scope and the note are an agent default (a8). A program that uses a name only the profile has is refused now (`undefined function`). Rows: `deps_stdlib_profile_not_vendored.sh` axes 7 to 9, `distlib_named_dep_transitive.sh` K10. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN** — filed 2026-12-25; reproduced that day on the released 6.7.24 and 6.8.3, and the cause read
in the 6.8.3 source. No project we know of is hit. Its prototype applies to 6.8.4 as it is.
**Placement:** 6.8.5 (the user, 2026-12-25) — never 7.x.
**Discovered:** 2026-12-25 while looking at kavach for yeo-cy-test (secureyeoman's Cyrius probe)
**Severity:** Medium — the build fails, and there is a workaround
**Affects:** `cyrius deps` / `cyrius build` 6.7.24 and 6.8.3 (tested on x86_64 Linux); other versions not tested

## Summary

A `[deps.<pkg>]` table can pin a thin profile (`dist/ct-mini.cyr`) of a package the stdlib ships whole (`lib/ct.cyr`).
The resolver leaves the profile out if the same run has already copied the stdlib's file. If that file comes later,
through the `.deps` list of a dependency further down, both copies stay in `lib/` and both are compiled. So the same
tables build in one order and fail in the other. The bad order can also sit in a dependency's own manifest, where the
consumer cannot swap it.

The build stops when the copies disagree on a function's parameter count or types or on a global's type or size, or when
both declare the same `const` or trait (measured by declaring each twice in one file). Two copies with equal signatures
build: exit 0, both in the binary, a `duplicate fn` warning. No message mentions order.

Found on a real pair: on 6.7.24, `dist/sandhi-server.cyr` (sandhi 1.14.10) before kavach 3.14.9 fails with 314 duplicate
functions, and swapped it builds and runs. On 6.8.3 kavach 3.14.9 builds in neither order, for a reason of its own (it
calls `_proc_read_pipe` with 4 arguments, 6.8.3's takes 5).

Nobody is hit today, as far as we can tell; yeo-cy-test does not use kavach. A script that follows the resolver's order
through 165 local manifests of the ecosystem (no builds; optional dependencies on or off) found no project that would
get two copies. 14 of them pin a thin `bayan`, `sigil` or `sankoch` without naming the package in `[deps] stdlib`; a
later table whose `.deps` names it is enough.

## Reproduction

Run in an empty directory. `ct` stands in for a folded package such as sandhi: its thin profile has a `ct_select` with
two parameters, the stdlib's has three. `user` needs the stdlib's `ct` and says so in its `.deps`. Only `path`
dependencies were run, not `git` ones.

```sh
V=$(cyrius --version | cut -d' ' -f2)
lib() { mkdir -p $1/dist; printf '[package]\nname = "%s"\nversion = "1.0.0"\n' $1 > $1/cyrius.cyml; }
tables() { for t; do printf '\n[deps.%s]\npath = "../%s"\nmodules = ["dist/%s"]\n' ${t%%/*} ${t%%/*} ${t#*/}; done; }
app() {
  d=$1; more=$2; shift 2; mkdir -p $d
  printf '[package]\nname = "app"\nversion = "0.1.0"\ncyrius = "%s"\n\n' $V > $d/cyrius.cyml
  printf '[build]\nentry = "main.cyr"\noutput = "app"\n\n[deps]\n' >> $d/cyrius.cyml
  printf 'stdlib = ["string", "fmt", "alloc", "io", "syscalls"%s]\n' "$more" >> $d/cyrius.cyml
  tables "$@" >> $d/cyrius.cyml
  printf 'fn main() { print_num(user_pick(7, 9)); println(""); return 0; }\n' > $d/main.cyr
  printf 'var r = main();\nsys_exit_group(r);\n' >> $d/main.cyr
}
build() { echo "== $1"; (cd $1; cyrius build; echo "exit $?"; ls lib | grep '^ct'; test ! -x app || ./app); }
lib ct; echo 'fn ct_select(a, b): i64 { return a; }' > ct/dist/ct-mini.cyr
lib user; echo 'fn user_pick(a, b): i64 { return ct_select(1, a, b); }' > user/dist/user.cyr
echo ct > user/dist/user.deps
app ct-first '' ct/ct-mini.cyr user/user.cyr
app user-first '' user/user.cyr ct/ct-mini.cyr
build ct-first; build user-first
```

Output on 6.8.3. 6.7.24 differs only in the counts of locked files and of unreachable functions and their bytes.

```
== ct-first
2 deps resolved
cyrius.lock: 29 deps locked
compile main.cyr -> app [x86_64] (src+output from cyrius.cyml) warning:lib/ct.cyr:19:1: duplicate fn 'ct_select' (last definition wins; first defined in lib/ct-mini.cyr)
error:lib/ct.cyr:19:1: duplicate fn 'ct_select' disagrees about arity: this one takes 3, the one in lib/ct-mini.cyr takes 2 (last definition wins, so calls to the other arity would silently mis-bind)
FAILED (compiler exit 1)
  the compiler's diagnostics are above; re-run with -v for the resolved compiler, source and include set
exit 1
ct-mini.cyr
ct.cyr
== user-first
note: [deps.ct] dist/ct-mini.cyr not vendored — 'ct' is a stdlib leaf here, and its fold lib/ct.cyr is the package
2 deps resolved
cyrius.lock: 28 deps locked
compile main.cyr -> app [x86_64] (src+output from cyrius.cyml) note: 428 unreachable fns (69141 bytes — set CYRIUS_DCE=1 to eliminate, CYRIUS_DCE_VERBOSE=1 to list)
OK (79720 bytes)
exit 0
ct.cyr
9
```

More cases, in the same shell and directory:

```sh
echo 'fn ct_select(cond, a, b): i64 { return 1234; }' | tee ct/dist/ct-same.cyr > ct/dist/ct.cyr
lib top; echo 'fn top_id(a): i64 { return a; }' > top/dist/top.cyr
tables ct/ct-mini.cyr user/user.cyr >> top/cyrius.cyml
app nested '' top/top.cyr
app nested-leaf ', "ct"' top/top.cyr
app same '' ct/ct-same.cyr user/user.cyr
app full-first '' ct/ct.cyr user/user.cyr
app full-last '' user/user.cyr ct/ct.cyr
lib bare; cp user/dist/user.cyr bare/dist/bare.cyr
app requires '' ct/ct-mini.cyr bare/bare.cyr; echo 'requires = ["ct"]' >> requires/cyrius.cyml
mkdir ct/dist/ct; cp ct/dist/ct-mini.cyr ct/dist/ct/mini.cyr; echo 'mini = []' > ct/dist/ct/index.cyml
app modular ''; printf '\n[deps.ct]\npath = "../ct"\nmodular = ["mini"]\n' >> modular/cyrius.cyml
tables user/user.cyr >> modular/cyrius.cyml
app testscope '' ct/ct-mini.cyr; printf '\n[test]\nstdlib = ["ct"]\n' >> testscope/cyrius.cyml
echo 'println("built"); sys_exit_group(0);' > testscope/main.cyr
mkdir testscope/tests; echo 'sys_exit_group(ct_select(1, 9, 0));' > testscope/tests/a.tcyr
for a in nested nested-leaf same full-first full-last requires modular testscope; do build $a; done
(cd testscope; cyrius test; echo "exit $?")
```

6.7.24 and 6.8.3 give the same results. The last column is the prototype below, on 6.8.3. "Fails" is exit 1 with both
copies in `lib/` and the arity error above; "builds" is exit 0 with one copy, and the program prints 9.

| app | what it is | released | prototype |
|---|---|---|---|
| `ct-first` | thin profile, then `user` | fails | builds |
| `user-first` | `user`, then thin profile | builds | builds |
| `nested` | the tables of `ct-first` inside a dependency | fails | builds |
| `nested-leaf` | `nested`, with `ct` in `[deps] stdlib` | builds | builds |
| `same` | thin copy with the stdlib's signature | exit 0, two copies, warning, prints 9 | builds |
| `full-first` | `ct`'s full bundle, then `user` | builds, no message | same |
| `full-last` | `user`, then `ct`'s full bundle | builds, `refusing to overwrite` | same |
| `requires` | `requires = ["ct"]` in the later table, no `.deps` | fails | builds |
| `modular` | `modular = ["mini"]` for the thin copy | fails | fails |
| `testscope` | thin profile, `ct` in `[test] stdlib` | `build` exits 0, `cyrius test` fails | same |

`full-first` is a separate symptom in the same area: the pinned bundle returns 1234 and the program prints 9, so the
stdlib's file replaced it without a message. By the script above, dhvani (sakshi, patra, yukti) and crab through daimon
(sakshi, bayan, sigil) are in this case. The bundles they pin are byte-identical to the files of their toolchain pin,
6.7.18, so nothing changes for them today.

## Root cause

Read in the source. Line numbers are those of 6.8.3, main at `03eecad0c`.

`_dep_keep_fold_over_profile` (`cbt/deps/stdlib.cyr:327`) decides whether the fold replaces a profile. Its test at line
335, `_dep_stdlib_seen_has(dep)`, knows only the stdlib files copied so far. `cbt/deps/named.cyr:729` calls it once per
module, just before the copy at line 756; `cbt/deps/submodule.cyr:97` does so for `modular`. A later table then adds
leaves to that set (its `.deps` at `named.cyr:690`, its `requires` at line 183), and nothing looks again at what is
already vendored.

The comment at `stdlib.cyr:243-244` calls the set "fully populated and order-insensitive for this purpose" once Phase 1
is done. That holds for leaves in `[deps] stdlib`, not for those a `.deps` file or `requires` brings. The comment at
`stdlib.cyr:384-388` describes an earlier case, "the SAME declared module set builds or fails on which entry comes
first", which 6.5.28 fixed as a defect. For `full-first`, `_dep_copy_stdlib_recursive` copies over `lib/<name>.cyr`
(`stdlib.cyr:493`) without asking whether a named dependency put the file there.

## Proposed fix

A suggestion: after the dependency walk, when the set is complete, judge every vendored module once more with the same
function, and drop those the fold replaces from `lib/` and from the include list.

The prototype below adds 33 lines to 6.8.3 and was built with `cyrius build cbt/cyrius.cyr`. Besides the table: each
repaired case prints the usual `not vendored` note; `cyrius deps --verify` passes and a second `cyrius deps` leaves
`cyrius.lock` unchanged (`ct-first`, `nested`, `same`, `user-first`); a `lib/` and lock that already held both copies
lose the extra one; sandhi before kavach leaves one sandhi and stops only on kavach's own error.

What is left:

- `modular` (`submodule.cyr:111-114` does not record what it vendors) and `testscope` (`[test]` is resolved after the
  new step, `resolve.cyr:195`).
- `full-first`. Whether it should warn or keep the pinned bundle is for you to decide.
- `_dep_closure`, the list of what the run vendored, still holds the dropped file (`vendor.cyr:490`, read in the
  source). The runs above showed no effect.
- The pin-move dry pass and `cyrius distlib` were not tried, and cyrius's own gates were not run.
- `tests/gates/toolchain/deps_stdlib_profile_not_vendored.sh` needs rows for the order. No case in it brings the fold in
  through a `.deps` file or `requires` (read at `03eecad0c`).

```diff
--- a/cbt/deps/named.cyr
+++ b/cbt/deps/named.cyr
@@ -757,6 +757,8 @@
                     if (cr2 == 0 || cr2 == 2) {
                         vec_push(_dep_includes, dst);
                         vec_push(_dep_nd_modules, dst);   # 6.6.9: a named dep's module (distlib verify)
+                        vec_push(_dep_vend, dep_name); vec_push(_dep_vend, dst);
+                        vec_push(_dep_vend, wdst); vec_push(_dep_vend, mod_path);
                         dep_had_success = 1;
                         if (cr2 == 0) {
                             if (_verbose == 1) {
--- a/cbt/deps/resolve.cyr
+++ b/cbt/deps/resolve.cyr
@@ -189,6 +189,7 @@
     # terminate naturally because re-encountered names are skipped.
     _dep_qi = 0;
     errors = errors + _deps_drain();
+    errors = errors + _dep_drop_late_profiles();
 
     # === Phase 4 (6.7.6, part T): the TEST SCOPE ===
     # After every production dependency, so a leaf or a dep both sides name is the production one.
@@ -204,6 +205,7 @@
 # copied at all). CHANGELOG [6.7.13]
 fn _deps_pass_reset(): i64 {
     _dep_includes = vec_new();
+    _dep_vend = vec_new();
     _dep_nd_modules = vec_new();     # 6.6.9: named-dep modules, for distlib's verify unit
     _dep_nd_leaves = vec_new();      # 6.6.9: stdlib leaves pulled for named deps (same)
     _dep_nd_stood_in = vec_new();    # 6.7.22: named deps a stdlib file stood in for (same)
--- a/cbt/deps/stdlib.cyr
+++ b/cbt/deps/stdlib.cyr
@@ -619,3 +619,32 @@
     }
     return 0;
 }
+
+# PROTOTYPE: named-dep modules this pass vendored: 4 words each, dep name, dst, wdst, manifest path.
+var _dep_vend = 0;
+
+fn _dep_vec_drop(v, want): i64 {
+    var i = vec_len(v) - 1;
+    while (i >= 0) {
+        if (streq(vec_get(v, i), want) == 1) { vec_remove(v, i); }
+        i = i - 1;
+    }
+    return 0;
+}
+
+# A sidecar brought in the fold `lib/<dep>.cyr` after a thin profile of <dep> was vendored: judge every vendored
+# module again, now that the set of copied leaves is complete. The count of errors.
+fn _dep_drop_late_profiles(): i64 {
+    var i = 0;
+    while (i < vec_len(_dep_vend)) {
+        var dst = vec_get(_dep_vend, i + 1);
+        var kf = _dep_keep_fold_over_profile(vec_get(_dep_vend, i), dst, vec_get(_dep_vend, i + 2), vec_get(_dep_vend, i + 3));
+        if (kf < 0) { return 1; }
+        if (kf == 1) {
+            _dep_vec_drop(_dep_includes, dst);
+            _dep_vec_drop(_dep_nd_modules, dst);
+        }
+        i = i + 4;
+    }
+    return 0;
+}
```

## Consumer-side workaround

Both were run on 6.7.24 and 6.8.3, also over a `lib/` that already held both copies; the extra one is removed.

- Put the table whose `.deps` names the package before the one that pins its thin profile.
- Name the package in `[deps] stdlib`. This also works for `nested`, `requires`, `modular` and `testscope`.
