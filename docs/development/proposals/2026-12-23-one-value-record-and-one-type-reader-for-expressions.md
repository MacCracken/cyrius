# An expression's type is described once: one value record, one token-span reader, one judge per position

**Filed:** 2026-12-23, from the review of the language the user asked for while 6.8.1 closed.
**Status:** 🟡 **PROPOSED — scoped, not started.**
**Placement:** [roadmap.md](../roadmap.md) § *The line after 6.8.1*, item 7: v6.9.x (the user, 2026-12-27), scoped
on the user's word (2026-12-23: "Yes, scope it"), after
[the stage-1 rung](2026-12-23-the-compiler-written-in-full-cyrius-through-a-stage-1-rung.md), so its record can be a
struct. Never 7.x.
**Decision owed at its open:** one round, built from the lists phases A2 and A3 produce (below). The rule in A5 is a
separate, later decision: it changes what yesterday's program computes.
**Affects:** `src/frontend/parse/` only (89,714 lines, 4,853 fns at `l681-int` `7fed2e305`). No backend, IR or stdlib
change, so every driver gets it at once. The guide's sections that enumerate shapes shrink as positions move.
**Measured on:** a read-only export of `l681-int` at `7fed2e305` (6.8.1 before its tag) and the installed 6.8.0, on
anshan, 2026-12-23. The probes are `p1.cyr` – `p6.cyr` in `~/.cache/c6/plan_6x/probes/`, with a table of their results.

## Summary

The parser emits code as it parses. What kind of value an expression is reaches its consumer two ways, and neither is
one description:

1. **After the fact**, as words the last factor left: `PSC` (pointer step), `ESTYPE` (struct, vector or float type),
   `ESVAR` with `_esv_name` (the variable behind a struct value), `EXW` (a narrow width), the float stamp `_fbr_k`
   (`_FBR_MARK` / `_FBR_KIND` / `_FBR_ST`, valid only while the code position and token still match) and the
   constant stamp `_cfo`. `_PARSE_FACTOR_IMPL` resets six of them by hand at its entry (`expr/factor.cyr:848–855`).
2. **Before the fact**, by reading tokens: a position that must choose its code before the operand is parsed (where a
   struct result is built, whether a declaration is inline or a handle, which register an argument travels in,
   whether `?` reads a pair) asks a reader written for that position.

So every pairing of a value kind with a position is decided, repaired and documented on its own. The arc gives the
parser ONE record of what an expression is, ONE reader that predicts it from tokens, a gate that proves the two agree,
and ONE judge per position.

## What a program sees today (6.8.0, measured)

```cyrius
var x1 = f() * 2.0;   # f64       (f is declared : f64)
var x2 = h * 2.0;     # raw bits  (h is declared : f64)
var x3 = p.y * 2.0;   # raw bits  (the field is declared : f64)
var x4 = 2.0 * f();   # raw bits
```

`x + x` is a float add for `x1` and an integer add of bit patterns for the other three; the build prints nothing
(`p6.cyr`, exit 1 of 15). `dbl(h)` binds `T = f64` and `dbl(h * 2.0)` binds `i64` (`p1.cyr`). All of it is what the
guide says (*Number Literals*, *Generic Functions*): the rules are written per initialiser shape.

## What exists (the inventory)

| | Count | Where |
|---|--:|---|
| writes / reads of `PSC`, `ESTYPE`, `ESVAR`, `EXW` | 172 / 57 | `SPSC` 67, `SESTYPE` 75, `SESVAR` 11, `SEXW` 19; `GPSC` 26, `GESTYPE` 25, `GESVAR` 3, `GEXW` 3 |
| the float stamp | 31 calls | `_FBR_MARK` 9, `_FBR_ST` 11, `_FBR_KIND` 11; `_fbr_k` named 11 times |
| the constant stamp `_cfo` | 142 uses | with `_cfv`, `_cfp` |
| token-span type readers (a sample by name) | 45 fns, 373 call sites | below |
| refusal call sites in `parse/` | 507 | `ERR_MSG` and its family |
| module-level state variables in `parse/` | 1,038 | 113 of them in `expr/` |

⚠ The review of 2026-12-23 first counted "nine global words, 272 set sites, 249 read sites". That was wrong: it took
`FLC` (the fn's local count), `NPOS` (the name pool's position) and three per-variable tables for expression state. The
table above is the corrected count.

The readers, each mirroring part of the factor grammar for one position (call sites in brackets):

- handle declarations: `_hl_psid` [24], `_hl_dpsid` [23], `_hl_amp_sid` [15], `_hl_name_ty` [10], `_hl_dref_psid` [4]
- operators and postfix: `_gz_ty` [9] ("as the parser types it for an operator's …"), `_pf_ty` [13], `_sfv_ty` [7]
- arguments: `_sarg_name_sid` [8], `_sarg_gv_sid` [6], `_expr_struct_sid` [4], `_infer_conc_at` [1]
- pass 1's top level: `_tok_gen_tp_sid` [19], `_tok_type_sid` [6], `_tok_init_sid` [6], `_tok_name_sid` [4]
- generic stubs: `_gs_recv_sid` [9], `_gs_dx_sid` [8], `_gs_sval_sid` [6], `_gs_dref_at` [6], `_gs_vkind` [5]
- methods and chains: `_meth_fn_at` [25], `_mchain_at` [25], `_recv_sid` [9]
- indirect calls: `_icall_rs_at` [8], `_icall_sid_at` [7]
- vectors, `Str`, pairs, tuples: `_vval_at` [11], `_istr_at` [16], `_callee_returns_pair_at` [11], `_tup_lit_at` [20]
- stores: `_ssv_at` [4], `_tpv_peel` [2]

The 45 entry points are 712 lines; their helper trees are larger (`decl/handle.cyr` alone is 4,336 lines).

**The cost in compile time.** One self-compile adds 939,930 tokens and calls `TOKTYP` 28,525,408 times and `PEEKT`
7,733,696 times: 38.6 type reads a token. `TOKTYP` is the hottest fn in the compiler (8.8 % of cycles; with `PEEKT`
13.6 %). Hardware breakpoints and `perf record`, three runs pinned to the fast cores.

**Why the readers cannot simply go.** A struct call over 16 bytes needs its destination before the call is emitted;
`var q: S = <expr>;` is an inline struct or a handle by what `<expr>` is; `?` must know a pair before the factor is
emitted. Prediction stays. What changes is that there is one of it, and that it is checked.

## The design

1. **The value record.** One block describing the expression just parsed: its kind (word, `f64`, `f32`, narrow
   integer, `bool`, pointer, struct value by size class, struct handle, vector, multi-value, tuple, `dyn`, `u128`,
   inline `Str`), its type id (what `ESTYPE` holds), step (`PSC`), width (`EXW`), the variable behind it (`ESVAR` /
   `_esv_name`), whether it is one name, one call, one field chain, a literal or holds an operator (what "only a whole
   argument binds `T`" and "a pure copy" ask today), the constant stamp, and the code position and token it describes.
   One reset, one validity test, one save and restore for a nested expression. With the stage-1 rung in place it is a
   `struct`; without it, words behind accessors, as the compiler's state is today.
2. **The one reader, `xpre(S, a, e)`.** Fills a record of the same shape from the tokens `[a, e)` and emits nothing.
   It is built by moving the existing readers behind it, family by family, not by writing a second parser: each old
   entry point becomes `xpre` and a projection (`_hl_psid` is "a pointer to a struct: its id").
3. **The cross-check.** An internal mode, `CYRIUS_XCHECK=1`: each answer of `xpre` is kept with its token span, and
   when the parser has parsed that span the record it left is compared with it. A difference prints
   `xcheck: <position>: the reader said <A>, the parser made <B>` at `file:line:col`. It runs over `tests/tcyr`,
   `lib/`, `programs/`, `cbt/` and `src/` on every driver. A difference is a position that prepared for one kind of
   value and received another, which is the shape of the silent wrong values of the last eleven weeks. This is a gate's
   output, not a hunt: zero is the gate, and the first run's list is the arc's worklist.
4. **One judge per position.** A table from (position, the value's record, the destination's type) to an action
   (copy n bytes, store a word, convert, pass an address) or a refusal by message id. The 507 refusal sites keep their
   texts, so diagnostics stay byte-identical.

## Phases, and what proves each

| Phase | What lands | Proof |
|---|---|---|
| A0 census | three ratchet gates: raw uses of the state words outside the record's file; the list of token-span readers; `TOKTYP` calls a token in a self-compile (30.3 today) | each can only fall; a mutant that adds a raw read is red |
| A1 the record | the state words and stamps become the record; the factor entry's six resets become one | every driver's output byte-identical on the corpus (`scripts/differential.sh`, widened to the seven drivers); fixpoint, seed derive; self-compile no slower beyond its spread |
| A2 the reader | `xpre`, with the readers moved behind it one family a bite; `CYRIUS_XCHECK` | output byte-identical; where two old readers answer one span differently, each caller keeps its old answer behind a NAMED exception, and the list is recorded |
| A3 the judges | one position a bite | output and diagnostics byte-identical; the position's ad hoc code is gone |
| A4 the round | the exception list of A2 and the cross-check's list, each entry as "this program computes X today; under one rule, Y" | ONE decision round; what is a reader's misprediction is a bug and is fixed |
| A5 the rule (the user's, optional) | a declared view survives an expression: `var x = h * 2.0` is an `f64` | a warning one release earlier (`the f64 result of 'h * 2.0' is bound untyped`), counted over the corpus and the folds, before anything changes meaning |

The differential must also compare stderr: typing drives refusals, and `tests/gates/diagnostics/` pins texts but not
every one. `programs/dev/cccov.cyr` says which reader fns the corpus enters; a reader no test enters gets a row before
it moves (an all-identical differential on an unentered fn proves nothing).

**Lanes.** `parse/` is one subsystem and at most two `src/` lanes run at a time. A1 runs alone (it touches most files
of `parse/`). A2's families split by file: `decl/handle.cyr` + `decl/struct_copy.cyr`; `pair_scan.cyr` +
`pair_check.cyr`; `fn/call_args.cyr` + `fn/call_agg.cyr`; `expr/callee.cyr`; `fn/generic.cyr` + `fn/def.cyr`;
`decl/vector.cyr`. A3 follows the same ownership.

## What it buys

- **Later value features are rows, not sites.** u128 carriage, tuple element types, typed fn pointers, the enum
  proposal's stage 3 and a Future that carries more than one word each add a kind or a position to one table.
- **The silent wrong value becomes a gate's failure.** The cross-check holds from then on.
- **Compile time.** The readers stop re-walking tokens each for itself. The target is set after A2 from the A0 gate's
  figure; no figure is promised here.
- With one snapshot-and-take-back of emit state (6.8.1 has four private ones: `_gk_*` in `fn/stub_check.cyr`,
  `_gvs_snap` / `_gvs_undo`, `_jt_snapshot`, `_dsc_snap`), the constant-`if` fold, open by design since 2026-10-08,
  has what it waits for. That consolidation is not part of this arc; it is named so it is not built a fifth time.

## Risks

- **A consumer that reads a word an earlier factor left.** The record's validity rule turns it into a cross-check
  line or an output difference. Each is kept behind a named exception until A4.
- **Filling the record costs time.** 258,863 factors in a self-compile, a few stores each. Measured in A1.
- **The compiler's own source.** Without the rung the new code must stay inside what cybs compiles (no unary minus,
  no `x[i]`, no `const`, no field access).
- **It is a refactor of the most repaired code in the tree.** Hence no behaviour change before A4, a differential on
  seven drivers at every bite, and one family or position a bite.

## Open questions (for the round at its open)

1. Does A5 get asked at all, and if so as a warning first? (Recommended: the warning ships with A3.)
2. May the cross-check become a default-on internal assertion in debug builds of the compiler, or stay a gate-only mode?
3. The snapshot-and-take-back consolidation: before this arc, inside it, or with the constant-`if` fold?
