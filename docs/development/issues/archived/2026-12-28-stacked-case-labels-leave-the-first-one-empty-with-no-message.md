# `case 6: case 7: return 1;` does nothing for 6, and no message says so — RESOLVED

> ✅ **RESOLVED in v6.8.6** (the user's D2, the second proposal below). The filed program still exits 9, with a warning at 4:9: *'case 6' has no body and does not fall through - write `case 6, 7:` for one body, or `case 6: { }` if it does nothing*; under `--strict` it is refused and nothing is written. `case 6, 7: return 1;` gives both values the body, on every target. In front of `default:` the message says to remove the label; `case 6: { }`, `case 6: break;` and an empty last case are silent; `cyrius lint` does not report it. Beside it, a value that two labels name runs the first body in the jump table too (agent default a9). Rows: `switch_labels.sh`, `switch_value_list.tcyr`. CHANGELOG [6.8.6].

**Status:** ✅ **RESOLVED in v6.8.6** (see the banner). Was: 🟡 **OPEN** — reproduced on 6.8.5, 2026-12-28: a wrong value with no diagnostic, from source that means something else in C.
**Placement:** 6.8.6 (the user, 2026-12-28). Never 7.x.
**Decision (user, 2026-12-28, at the 6.8.6 open):** D2 — warn at the label with no body, refuse it under `--strict`, and take a list,
`case 6, 7: return 1;` (the second proposal below).
**Discovered:** 2026-12-28 during vidya's rewrite of its 80 Cyrius examples to 6.8.5
**Severity:** Low by the guide's word (a case never falls through), and a silent wrong value for whoever writes C's idiom
**Affects:** every cycc tried: 6.6.3, 6.7.15, 6.7.24, 6.8.5; x86_64 and aarch64 (qemu)

## Summary

The guide says it (*Switch*): "No fallthrough — each case is independent." So in `case 6: case 7: return 1;` the first label
has an empty body: the value 6 leaves the `switch` and the program goes on after it. In C, C++, Java and JavaScript the same
line gives both values one body, and it is the usual way to write that. Cyrius compiles it with no word, also under `--strict`,
and `cyrius lint` is silent. This is a request for a diagnostic, not for fallthrough.

## Reproduction

```cyrius
include "lib/syscalls.cyr"
fn is_weekend(day): i64 {
    switch (day) {
        case 6: case 7: return 1;
        default: return 0;
    }
    return 9;
}
fn main(): i64 { return is_weekend(6); }
sys_exit_group(main());
```

`cyrius build --strict` prints nothing about it. Expected: a message at `case 6:`. Actual: exit **9**; `is_weekend(7)` is 1.

The same with an assignment for a body (`case 1: case 2: r = 5;`), with five stacked labels (the jump table), and with
`case 1: default: return 9;`.

There is no short way to give two values one body: `case 6, 7:` is refused (*expected ':', got ','*).

## Root cause (if known)

None: the parser does what the guide says. An empty body is a legal body.

## Proposed fix

One of these, for the user to choose:

1. **Warn** when a case label is followed directly by another label or by `default:`, and refuse it under `--strict`: *'case 6' has
   no body and does not fall through - give it a body, `case 6: { }` if it does nothing*. `case 6: { }` stays silent, so a case
   that does nothing on purpose can say so. Code that compiles today still compiles.
2. The same, and **take a list**: `case 6, 7: return 1;`. The message then has a better line to offer.

Not proposed: fallthrough. A body that runs on into the next one is what the guide's rule is there to prevent.

## Consumer-side workaround (if any)

`if (day == 6 || day == 7)`, or a body for each value. vidya's `languages/pattern_matching/cyrius.cyr` shows the trap, and its
`current_idioms` entry (`content/cyrius/language/agents.cyml`) names it.
