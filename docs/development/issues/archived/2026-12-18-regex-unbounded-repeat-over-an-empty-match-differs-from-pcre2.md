# `lib/regex.cyr`: an unbounded repeat over a group that can match empty differs from PCRE2 — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lane uni, wave 2; UN-4, commit `b59d42c9e`, with the review fixes `0e6c27a26`, `52ae1d9e0`, `8f0bccbb3`. The user picked PCRE2's answers (D8, 2026-12-19): an iteration of `*`, `+` or `{n,}` that matches nothing ends the repeat there and keeps its groups. Both filed rows give PCRE2's answer: `(a*)*` over "" has group 1 at 0-0, and `(a??)*` over "a" matches 0-0. A pattern with no such repeat compiles to the same program. The random comparison was repeated with bodies that can match empty: 340,000 cases against PCRE2 10.50, 0 differences. Agent defaults: such repeats nested more than 250 deep are refused (6.7.22 compiled them), and `(?:)*`, `(?:)+` and `(?:){n,}` compile; a bounded repeat of nothing at all, such as `(?:)?`, is still refused. Rows: tests/tcyr/crossos/regex_empty_iteration.tcyr (3,411), three golden rows of regex_one_pass.tcyr re-derived from PCRE2, and the nine mutants of tests/data/mutants/regex.txt. CHANGELOG [6.7.23])

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-18 on 6.7.22's finds lane (`fa09b6f7b`); 6.7.21 gives the same.
**Placement:** 6.7.23 — the regex engine (uni lane, wave 2, unit U2; placed at the 6.7.23 open, 2026-12-19) — never 7.x.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D8 — Yes, PCRE2's answers.
**Discovered:** 2026-12-18, by 6.7.22's lane finds (f6, a repeated group's number), comparing 24,000 random patterns
with PCRE2 10.50 and Python 3.14.10. The 20,683 in which no repeated body can match empty agree, every one.
**Severity:** Low. A different match or group for a pattern few programs write.
**The user's decision was needed** because a change alters what programs that work today compute: D8.

## Reproduction

| pattern | text | `lib/regex.cyr` through 6.7.22 | PCRE2 |
|---|---|---|---|
| `(a*)*` | `""` | matches 0-0, group 1 unset | matches 0-0, group 1 is 0-0 |
| `(a??)*` | `"a"` | matches 0-1 | matches 0-0 |

`*`, `+` and `{n,}` did not agree with each other either: `(a??)+` over `"a"` gave 0-0, `(a??)*` and `(a??){2,}` 0-1.
Golden rows of `tests/tcyr/crossos/regex_one_pass.tcyr` pinned the old answers of `(a*)*`, `(\b|a)+` and `(a*)+b`; they pin PCRE2's since 6.7.23.

## Acceptance

The user picks the rule. If it is PCRE2's: the two rows above, the golden row re-derived, and the random comparison
repeated with bodies that can match empty. If it stays: `docs/stdlib-reference.md`'s regex section says what an
iteration that matches empty does.
