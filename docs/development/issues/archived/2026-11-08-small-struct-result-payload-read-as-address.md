# A ≤ 8-byte struct goes into a value-form `Result` as its bytes, but binding the payload back to a struct reads it as an address — silent, then SIGSEGV — RESOLVED

> ✅ **RESOLVED in v6.7.21** (the user's D6, 2026-12-14: refuse at every size; lane fe, wave 1, unit F2, commit `ec63c2194`. The boxed-variant carrier was finished by lane fe2, wave 2, commit `8259ca478`: a19, the agent default extending D6 to every enum variant's constructor. The filed repro is refused at compile time, rc 1, no binary, at 29:15: *a struct value cannot be a variant's payload - 'n' is the struct 'Nuc', passed to 'Ok' - carry a pointer to a record that outlives the call, or pack its bytes into an integer*. It was rc 0, `payload word 380000001a`, exit 139. bhava's 16-byte block is refused at 8:68; it printed 1a / 222 / 222 and exited 0. Both hold on x86_64, aarch64, Mach-O arm64, Mach-O x86_64, cx and PE, and natively on ecb, ach, cass and pi. A struct value of any size is no `Ok` / `Err` / `Some` / `: stack` variant's payload, and since a19 no boxed variant's either. That covers a local, a by-value parameter, a captured copy, a global, a struct-typed field, `*p`, and a struct-returning call, method or operator. A `*T`, a handle, a `Str`, a field (`Ok(n.a)`) and packed bytes (`Ok(load64(&n))`) carry as before, and an ordinary untyped parameter (`ok_via`, 6.7.13's D5 (a)) keeps the word. The read-back side is unchanged, as D6 decided: `var n: Nuc = v;` still declares a handle, so the refusal sits at the payload, not at the binding (the issue's fix 1 named both). Rows: `tests/gates/diagnostics/stack_payload_struct_refused.sh` (R1 the repro file verbatim, R2 bhava's block verbatim, every size and spelling, B0 a19's staged repro) and `tests/tcyr/crossos/stack_payload_struct_carried.tcyr` (the carriers' values). Met beside it and fixed in the lane: FE-10, FE-12, FE-13. CHANGELOG [6.7.21] § Front end — `return` of a dyn field, a struct value refused as a variant payload (D6), the derive reader's refused allocation (lane fe, wave 1), FE-11, and lane fe2's a19)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — verified on 6.7.18 (x86_64), 2026-11-08.
**Placement:** 6.7.21 — the frontend repairs (fe lane, wave 1, unit F2; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Decision (user, 2026-12-14, at the 6.7.21 open):** D6 — Refuse at every size.
**Discovered:** 2026-11-08, by tanmatra's Rust → Cyrius port (M1), probing `Nucleus { z: u32; a: u32 }` as a `Result` payload for M2
**Reporter:** tanmatra 2.0.0 port
**Cyrius version at time of report:** 6.7.18
**Severity:** **Medium.** It compiles with no diagnostic and crashes at the first field read. A program could equally read
whatever lies at that "address".

## Summary

```cyrius
struct Nuc { z: u32; a: u32; }
fn nuc_new(z, a): Result { var n: Nuc; n.z = z; n.a = a; return Ok(n); }
```

- `Ok(n)` puts the struct's **bytes** in the payload word: `nuc_new(26, 56)` gives `0x380000001a`, which is
  `(56 << 32) | 26`.
- Binding that word to a struct-typed local reads it as the struct's **address**. That happens with
  `var n: Nuc = v;` after `var t, v = nuc_new(..)`, and with `var n: Nuc = nuc_new(..)?;`. Then `n.a` dereferences
  `0x380000001a`.

Neither direction warns. The two halves disagree about what a struct in a word is: its bytes on the way in, an
address on the way out.

## Reproduction

[`repros/2026-11-08-small-struct-result-payload-read-as-address.cyr`](../repros/2026-11-08-small-struct-result-payload-read-as-address.cyr):

```sh
cyrius build docs/development/issues/repros/2026-11-08-small-struct-result-payload-read-as-address.cyr /tmp/srp
/tmp/srp; echo "exit=$?"      # payload word 380000001a, then exit=139 on 6.7.18
```

## Proposed fix

Either of these closes it. The second is the more useful one.
1. **Refuse the binding.** `var s: Struct = <untyped word>` and `var s: Struct = f()?` (where `f` returns `Result`)
   become compile errors naming the struct. `Ok(<struct>)` could be refused the same way, as a struct is no payload
   word.
2. **Carry small structs by value.** A struct of 8 bytes or less already round-trips as its bytes, so binding a payload
   word to such a struct copies those bytes into the local's frame storage. A struct over 8 bytes in `Ok(..)` stays
   refused (it can't fit one word), or keeps today's pointer meaning *and says so*.

## Consumer-side workaround

tanmatra will represent `Nucleus` as a packed `u64` word, `z | (a << 32)` (the struct's own bytes), with accessor
functions. That rides a value-form `Result` and `?` as a plain integer.

## bhava (2026-12-09)

On cyrius 6.7.18 the same silence reaches past 8 bytes, identically on x86_64 ELF, aarch64 and PE. A struct of 16 or
24 bytes in `Ok(..)` is not refused: it compiles with no diagnostic, its payload word is its first field alone (the
other fields are dropped), and a struct bound to that word is a handle on whatever address the first field holds.
Proposed fix 2 above takes that refusal as given ("A struct over 8 bytes in `Ok(..)` stays refused"); there is none
today, so either fix needs it added for every size over 8 bytes.

```cyrius
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/alloc.cyr"
include "lib/result.cyr"
struct Two { a; b; }
var SENT: i64[2];
fn two_new(a, b): Result { var s: Two; s.a = a; s.b = b; return Ok(s); }
fn via_q(a, b): Result { var s: Two = two_new(a, b)?; return Ok(s.b); }
fn main() {
    var t1, v1 = two_new(26, 56);
    fmt_hex(v1); println("");          # 1a: the payload is the first field alone
    SENT[0] = 111; SENT[1] = 222;
    var t2, v2 = two_new(&SENT, 56);
    var b: Two = v2;
    fmt_int(b.b); println("");         # 222, SENT[1]: b reads through the word as an address
    var t3, v3 = via_q(&SENT, 56);
    fmt_int(v3); println("");          # 222 through ? as well
    return 0;
}
var r = main();
sys_exit_group(r);
```

Saved as `build/sp16.cyr`, `cyrius build build/sp16.cyr build/sp16 && build/sp16` prints `1a`, `222`, `222` and
exits 0, with no warning from the build. Once fixed: a compile error at `Ok(s)`, or `Two`'s two words carried and 56
printed twice.

- A `Two` holding 26 and 56 (16 bytes) and a three-field struct holding 26, 56 and 3 (24 bytes) both give the payload
  word `0x1a`.
- With the first field set to a sentinel's address, the bound struct reads the sentinel's words (111, 222, 333, not 56
  and 3), and sees a later store to the sentinel (444). Binding through `?` reads the same words.
- Each half follows a documented rule. As a plain value a struct is its first word
  (`docs/guides/cyrius-guide.md:1965`), and a struct variable declared from an untyped value is a handle (the handle
  line, `docs/guides/cyrius-guide.md:1770`); `Ok(v)`'s payload is untyped (`lib/result.cyr:56`). So at 8 bytes or less
  the payload carries every field, and past 8 bytes it carries one.

bhava pins these facts with its probe P0 (`scripts/probes/p0_lang.cyr`, checked on the three targets by its gate):
P0-10.04 and .05 are the payload words, P0-10.07 to .12 the bound reads and the later store, and P0-10.01 to .03
re-measure this issue's 8-byte case. bhava's workaround is a record's pointer in the payload, `Ok(p)`, read back
through a `*T` (P0-10.06), for records of every size.
