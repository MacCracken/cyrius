# An attribute before a `var` or `const` silently attaches to the next fn — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane dprop, wave 1; commits `e766583a0`, `10c20cfe7`, `cefebd4f0`: the filed repro gives the decided result and its regression rows pin it — the user's D9 (2026-12-12), extended to `impl` by D11 (lane pdecl, wave 2). CHANGELOG [6.7.20] § `#deprecated` on a var / const, stray attributes, escaped messages)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — verified 2026-11-09 against cyrius 6.7.18 (`31c24ca9b`), x86_64.
**Placement:** 6.7.20 — repair release 2 (dprop lane, wave 1, unit D3; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Decision (user, 2026-12-12, at the 6.7.20 open):** D9 — Warn + drop; --strict errors.
**Site:** `src/frontend/parse/fn/def.cyr`. `_tl_directive` (:37-58) arms a pending flag "PARSE_FN_DEF
transfers onto the next fn", and `_tl_deprecated` (:102) does the same for its message. Nothing clears the
pending state when a top-level declaration that is not a fn (`var`, `const`, `struct`, `enum`) comes first.
**Filed:** 2026-11-09 from taar 0.9.1, while deprecating its renamed constants (taar ADR 0002).
**Severity:** Medium.
- **Silent:** the build is `OK`, `cyrius lint` reports 0 warnings, and the
  attribute lands on a function its author never marked.
- **Consumers are misled:** a library that tries to deprecate a constant tells
  every caller of some unrelated function that it is deprecated, with the
  constant's message.
- **`#must_use` does it too:** an unrelated function's dropped result starts
  warning.

**Affects:** every one-token fn attribute and `#deprecated(...)`. The table in
`src/frontend/lex/attr.cyr:88-97` lists `#must_use`, `#deprecated`, `#pure`,
`#io`, `#alloc`, `#naked`, `#inline` and `#regalloc`. Only `#deprecated` and
`#must_use` were reproduced; the rest share the same pending-flag path.

## Repro

[`repros/2026-11-09-an-attribute-before-a-var-attaches-to-the-next-fn.cyr`](../repros/2026-11-09-an-attribute-before-a-var-attaches-to-the-next-fn.cyr)
covers `#deprecated` and `#must_use` together. The shortest form:

```cyrius
#deprecated("use NEW_V")
var OLD_V = 7;
# an unrelated helper
fn helper(): i64 { return 7; }
fn main() { return OLD_V - helper(); }
var r = main();
syscall(60, r);
```

```
$ cyrius build t_next.cyr t_next.out
warning:<source>:5:35: 'helper' is deprecated: use NEW_V
OK (4464 bytes)
$ cyrius lint t_next.cyr
0 warnings
```

- **`OLD_V`** is read on line 5 with no warning.
- **`helper`**, which nothing marked, warns with `OLD_V`'s message.
- **`const` behaves the same:** `#deprecated("…") const OLD_C = 7;` puts the
  warning on the next fn.
- **`#must_use` behaves the same:**
  `#must_use var X = 1; fn f(): i64 { return 1; } fn main() { f(); … }` warns
  "#must_use result of 'f' is discarded".

## Expected

An attribute applies to the declaration directly after it, or is refused there:

- **Now:** a pending fn attribute that meets a non-fn top-level declaration is
  an error at the attribute: "#deprecated applies to a fn; it is followed by a
  `var` (line N)". The rule matches 6.6.10's "report at the directive, not at
  the `fn` after it" for a bare `#deprecated`.
- **Later:** `#deprecated` on a `var` / `const` becomes real; that is the
  proposal `proposals/2026-11-09-deprecated-constants.md`. Until then the error
  is the honest answer.

## Workaround

Do not put an attribute before a `var` or `const`. taar 0.9.1 deprecates its
renamed constants in their doc comment only, and says why
(`taar/src/socket.cyr`, `taar/src/ipv4.cyr`).

## bhava (2026-12-09)

Measured on cyrius 6.7.18, x86_64 Linux, with the script below. Every attribute this issue lists except `#regalloc`
attaches to the next fn, and a `struct` or an `enum` in between does what a `var` or a `const` does. Each row holds
for all four declarations. With no attribute line, the same program builds with no diagnostic.

| Attribute, then a `var`, `const`, `struct` or `enum` | What the build reports (each lands on `nextfn`, line 5) |
|---|---|
| `#must_use` | `#must_use result of 'nextfn' is discarded`, at main's `nextfn(1, 2, 3);` |
| `#deprecated("use NEW")` | `'nextfn' is deprecated: use NEW`, at both calls |
| `#inline` | `warning:<source>:5:62: #inline ignored: fn takes more than 2 parameters` |
| `#naked` | `error:<source>:5:48: return is not allowed in a #naked fn (body must end in asm: iretq/eret)` |
| `#pure` | `#pure fn calls #io fn 'wr'`, at nextfn's call of the `#io` fn `wr` |
| `#io`, `#alloc` | `#pure fn calls #io fn 'nextfn'` (`#alloc fn` for `#alloc`), at the `#pure` caller |

- **`#naked` fails the build.** The error names `nextfn`, which nothing marked. `_tl_arm` does not arm `#naked` on
  cx, so the cx target should not attach it (read, not run).
- **`#inline` on a two-parameter next fn is taken silently.** With `#inline` then `var X_V = 7;` then
  `fn nextfn(a, b): i64 { return a + b; }`, the binary is byte-identical to the one with `#inline` written directly
  before the fn. Both builds note one unreachable fn, the inlined callee, and the build with no `#inline` notes none.
- **`#regalloc` is not measured.** It changed nothing on this probe even when written directly before the fn.
- **The guide's rule:** `docs/guides/cyrius-guide.md:5460` says an attribute "belongs to the **fn definition it
  precedes**, with any statements in between" (6.6.17). A refusal at a non-fn declaration, as Expected proposes, has to
  keep that statement case working.

```sh
mkdir -p build/attr-next-fn && cd build/attr-next-fn || exit 1
for a in '' '#must_use' '#deprecated("use NEW")' '#inline' '#naked' '#pure' '#io' '#alloc'; do
  for d in 'var X_V = 7;' 'const X_C = 7;' 'struct XS { a; }' 'enum XE { XE_A = 1; }'; do
    printf '#io\nfn wr(): i64 { return 0; }\n%s\n%s\n' "$a" "$d" > t.cyr
    printf 'fn nextfn(a, b, c): i64 { wr(); var s = a + b; return s + c; }\n' >> t.cyr
    printf '#pure\nfn caller(): i64 { return nextfn(1, 2, 4); }\n' >> t.cyr
    printf 'fn main(): i64 { nextfn(1, 2, 3); return caller(); }\nvar rc = main();\nsyscall(60, rc);\n' >> t.cyr
    echo "== ${a:-(none)} before ${d%% *}"
    cyrius build t.cyr t 2>&1 | grep -oE '(warning|error):<source>:[0-9:]+ .*'
  done
done
```

**A caller:** bhava's coding rule is never to put an attribute directly before a `var`, `const`, `struct` or `enum`
(`bhava/CLAUDE.md`, the toolchain facts). Its probe P0 pins seven of these forms as warn facts on x86_64 ELF
(`bhava/scripts/probes/p0_lang.compile`, group P0-06): `P0_ATTR_MUST_USE_VAR`, `_CONST`, `_STRUCT` and `_ENUM`,
`P0_ATTR_INLINE_VAR` and `_CONST`, and `P0_ATTR_DEPRECATED_CONST`. bhava's tests must build warning-free, so a stray
`#inline` fails them.
