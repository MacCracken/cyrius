# `**(&pa)` with `pa: *S[2]` crashes: the address of an array of pointers has no type — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.8** (commits dae8e69fe and a851d0b81): A exits 56, B 162, C 6, D 65 with no warning. `*(&pa) + n` steps by the
struct (agent default b1). The array's NAME too: `*pa` is the struct (b30), and `pa` is no pointer to another one (b31). Rows AP, AF and AN of
spelling_twins.sh, APj to APv of refused_in_every_spelling.sh. CHANGELOG [6.8.8].
Was: 🟡 **OPEN** — each program below was run with 6.8.6 and with 6.8.7, 2026-12-30: both have each defect.
**Placement:** 6.8.8 (the user, 2026-12-30: "Next release picksup the issues").
**Discovered:** 2026-12-29, by the reviews of 6.8.7's lanes U and V
**Severity:** Medium: a crash with no message and compile rc 0 (A), a generic that runs at the wrong type (B); C and D refuse or warn at a right program
**Affects:** cycc 6.8.6 and 6.8.7 on x86_64; 6.8.7 gives A, B and C on aarch64 and riscv64 too, under qemu. The cause is in the front end

6.8.7 gives the address of an array of STRUCTS its type: `*(&az)` is the first element, a generic's `T` is bound by it, and a pointer to another struct
refuses it. An array of POINTERS was left as it was. `&pa` is an untyped word where `&p`, with `p: *S`, is a `**S`.

## Reproduction

**A.** SIGSEGV, with no message; want 56. With `var p: *S = &g; var o: S = **(&p);` it is 56:

```cyrius
struct S { a: i64; b: i64; }
var g: S = S { 5, 6 };
fn m(): i64 { var pa: *S[2]; store64(&pa, &g); store64(&pa + 8, &g); var o: S = **(&pa); return o.a * 10 + o.b; }
syscall(60, m());
```

**B.** Exits **82**, want 162: `wpp(&pa)` runs at an `i64` and `wpp(&p)` at `S`, with no message:

```cyrius
struct S { a: i64; b: i64; }
var g: S = S { 5, 6 };
fn wpp<T>(p: **T): i64 { return sizeof(T); }
fn m(): i64 { var pa: *S[2]; store64(&pa, &g); var p: *S = &g; return wpp(&pa) * 10 + wpp(&p) / 8; }
syscall(60, m());
```

**C.** *a field is read only from a struct value - the value in these parentheses is not a struct (or a pointer to one)*, at `(*(&pa)).b`; want 6:

```cyrius
struct S { a: i64; b: i64; }
var g: S = S { 5, 6 };
fn m(): i64 { var pa: *S[2]; store64(&pa, &g); return (*(&pa)).b; }
syscall(60, m());
```

**D.** Right (65), with the false warning *assigning non-pointer to typed pointer*: `var p: *S = *(&pa); return p.b * 10 + (*p).a;` with the same `pa`.

## What is known

- For B two lines bind `T` right. Then a forwarder of a `: stack` pair that stands below its caller, `return gpp(&gpa).rg(3);`, crashes where it was
  refused: the token walks of `src/frontend/parse/pair_scan.cyr` need the same knowledge.
- C is about 15 lines. ⚠ `*(&pa) + 8` would step by structs from then on, with no message, for it is an untyped word today. That is a change of what a
  program does, so it is the user's.

## Acceptance

A exits 56, B 162, C 6, D 65 with no warning, on every target, for a local, a global, a captured array and one of a module. Each line is compared with its
twin with `p: *S` in the array's place. The rows go into `tests/gates/frontend/spelling_twins.sh`.
