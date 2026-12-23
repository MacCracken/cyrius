# A typed struct declaration initialised by a free call reads its own, not-yet-written name: `var l: P3 = mk2(l);` reads the new l — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane bind, commit `0aa2fa107`, by the user's D3. `var l: P3 = mk2(l);` passes the outer `l`: the filed case is 11, where it was 10. So does every call whose result is written straight into the local; with no outer `l` it is *undefined variable 'l'*. Rows: tests/tcyr/crossos/own_initialiser_reads_outer.tcyr and tests/gates/frontend/own_initialiser_reads_outer.sh). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-21 on main 5d558852d and on the dstub lane's tip (identical), x86_64.
**Placement:** 6.8.1 — bind lane, wave 1, unit B1 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Decision (user, 2026-12-22, at the 6.8.1 open):** D3 — it reads the outer `l`, as every other form does; with no outer `l` it is refused, `undefined variable 'l'`.
**Discovered:** 2026-12-21, by the review of 6.8.0's lane dstub (AGENT DEFAULT a36), checking the claim of commit
2a0e3e3fb that a use inside a `var` redeclaring the name reads the outer one "as the parser does". Older than 6.8.0.
**Severity:** Medium (a silent wrong value: the uninitialised new slot is read).
**Why filed, not fixed in 6.8.0:** the fix changes which binding a use means in one declaration form, which CLAUDE.md
names a language change; the fix itself (register the local after its initialiser's arguments are read, while the call
still writes into its slot) touches the struct-result destination path every struct declaration takes.
**Needs the user's decision:** which binding a use inside its own declaration's initialiser means. Every other
initialiser form reads the OUTER name (a copy, a method, an operator, a literal, an untyped initialiser), so reading the
outer one here looks like the rule, but the fix changes what a program that compiles today computes (`mk2(l)` gives 11,
not 10), and the guide does not say which binding is meant.

## Reproduction

```cyrius
struct P3 { x; y; z; }
fn mk2(a: P3): P3 { var r: P3 = P3 { a.x + 10, 0, 0 }; return r; }
fn idv<U>(u: U): U { return u; }
fn P3_add(a: P3, b: P3): P3 { var r: P3 = P3 { a.x + b.x + 10, 0, 0 }; return r; }
impl P3 { fn dup(self): P3 { var r: P3 = P3 { self.x + 10, 0, 0 }; return r; } }
fn f(c: i64): i64 { var l: P3 = P3 { 1, 2, 3 }; if (c) { var l: P3 = mk2(l); return l.x; } return 0; }
fn main(): i64 { return f(1); }
syscall(60, main());
```

rc 0, no diagnostic, exit **10**: `mk2` was passed the NEW l, whose slot is not yet written (x = 0). With the inner
initialiser replaced (each the same file otherwise; identical on 5d558852d and on the dstub lane's tip):

| inner initialiser | exit | l read |
|---|---|---|
| `mk2(l)` | 10 | the new l |
| `idv(l)` | 0 | the new l |
| `l.dup()` | 11 | the outer l |
| `l + l` | 12 | the outer l |
| `P3 { l.x + 10, 0, 0 }` | 11 | the outer l |

The untyped `var l = ad(l);` with `fn ad(a: i64): i64 { return a + 10; }` and an outer `var l = 5;` reads the outer l
(exit 15). With an outer WORD and an inner typed struct declaration, `var l = 5; if (c) { var l: P3 = mk1(l); .. }`
(`mk1(a: i64): P3`) is refused *a struct value cannot be passed to an integer parameter - 'l' is the struct 'P3',
passed to parameter 'a' of 'mk1'*: the inner l was registered before the call's arguments were read.

## Cause

A typed struct declaration whose initialiser is a free call registers the local before the call's arguments are parsed
(the struct-result destination path), so a name in the arguments resolves to the declaration being written. The
token scans (`_tok_name_decl`, 6.8.0 commit 2a0e3e3fb) read the outer name for every form, so the D1 reader and the
parser disagree on this one shape.

## Acceptance

With the user's answer applied, `var l: P3 = mk2(l);`, `= idv(l);` and `= mk1(l);` read the same binding as `l.dup()`,
`l + l` and the literal do — if the outer one is meant, `mk2(l)` exits 11 and `idv(l)` 1 in the table above, and the
`mk1(l)` shape compiles and gives l.x = 5 — on x86_64, aarch64, cx and PE; the guide says which binding a use inside
its own declaration's initialiser reads; the corpus differential names every file that changes.
