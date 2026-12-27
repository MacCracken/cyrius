# A program's own `struct cstring` crashes as a parameter's type — RESOLVED

> ✅ **RESOLVED in v6.8.5** (the user's D1). The filed program exits 42 on every target; so do a struct of 8, 16 and 24 bytes, a method's parameter, a generic's argument and a `*cstring`, and a union and an enum of the name. In a file of `lib/` the name is what that file shows, the built-in string or the struct (an agent default), so `strlen(s: cstring)` stays what it is beside such a program. A program without such a type keeps its bytes. Rows: `struct_named_cstring.sh`, `struct_named_cstring.tcyr`, `struct_named_cstring_8b.tcyr`. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN**: a wrong program from valid source, no diagnostic. Reproduced on 6.8.4, x86_64 Linux.
**Placement:** 6.8.5 (the user, 2026-12-25) — never 7.x.
**Discovered:** 2026-12-25, by the 6.8.4 lane lang; 6.8.3 does the same
**Severity:** Medium: a crash at run time, compile rc 0
**Affects:** a by-value parameter whose type is a struct of the program's own named `cstring`

## Reproduction

```cyrius
struct cstring { a; b; c; }
fn f(s: cstring): i64 { return s.b; }
fn main(): i64 { var s = cstring { 1, 42, 3 }; return f(s); }
syscall(60, main());
```

Expected: exit 42, as with any other name (`struct cstringx` gives it). It exits 139.

| the same struct, named | as a parameter | as a local's type | as a result |
|---|---|---|---|
| `cstring` | **139** | 42 | 42 |
| `Vec`, `Result`, `bool` | 42 | 42 | 42 |

So the program's own struct wins over the built-in name everywhere but in a parameter's type, and there for the other
names. The cause was not looked for.

## Acceptance

The program exits 42 on every target; so do a struct of 8 bytes and one of 24, a method's parameter, a generic's argument
and a `*cstring`. A program without such a struct keeps its bytes.
