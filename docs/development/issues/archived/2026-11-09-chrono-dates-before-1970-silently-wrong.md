# `lib/chrono.cyr` gets every date before 1970-01-01 wrong, with no error — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane chrono, wave 1; commit `4ef79f198`, with `02567034d` and `237984eed` for the two `%j` month-table reads it met and `40d5cbbb6` for the writers' leak: the filed repro, built verbatim, prints all six lines right and exits 0 on x86_64, aarch64 (qemu-aarch64, pi), x86_64 PE (wine, cass), Mach-O arm64 (ecb), Mach-O x86_64 (ach) and cx (cxvm); on 6.7.20 it exited 5. The calendar is proleptic Gregorian for every year an i64 epoch reaches, the issue's fix 1. The verbatim repro accepts only that fix, so no user decision was needed (placed by a1 under D1, 2026-12-14). bhava's writer table now reads chrono's bytes: `1969-12-31T23:59:59Z`, `1969-12-31T00:00:00Z`, `1968-09-07T00:00:00Z`, `0001-01-01T00:00:00Z`, and `+10000-01-01T00:00:00Z` in the expanded form. The -1 ambiguity the issue names is answered by the new `iso8601_parse_ok(s, out) -> 1/0`. `dt_strptime` answers -1 outside 1677-09-21T00:12:44Z – 2262-04-11T23:47:16Z, and `iso8601_parse` costs O(1) in the year. The rows that pin it: crossos/chrono_datetime.tcyr (the repro's six lines, dt_format and DateTimes before 1970, both i64-ns bounds; 29 → 64, 82 at the release with a25's rows), stdlib/chrono.tcyr (the writer bytes at the issue's epochs, every midnight 0001-01-01 – 9999-12-31 swept with a round trip, a differential against the 6.7.20 decoder; 21 → 64, 84 at the release with a25's rows), and stdlib/bench_chrono_refused_alloc.tcyr (the parsers and `%j` with no month table, rc 139 before; 42 → 47). CHANGELOG [6.7.21] § chrono — dates before 1970)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — verified on 6.7.18 (x86_64), 2026-11-09.
**Placement:** 6.7.21 — the stdlib repairs (chrono lane, wave 1, unit C1; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-11-09, by tanmatra's chrono bridge (2.0.1), whose TAI epoch is 1958-01-01
**Reporter:** tanmatra 2.0.1
**Cyrius version at time of report:** 6.7.18
**Severity:** **Medium.** No crash, but a wrong date or epoch that looks valid. Nothing in `docs/stdlib-reference.md`
or the header says the calendar starts at 1970, and `iso8601_parse` documents −1 as its only failure.

## Summary

Each calendar routine counts forward from 1970 and has no backward path:
- **`iso8601_parse` and `_chrono_ymd_to_epoch_secs`** run `while (y < yr)` from `y = 1970`. For a year before 1970
  the loop never runs, so the date is read as if it were in 1970.
  - `1958-01-01T00:00:00Z` gives **0**, which is 1970-01-01; the right value is −378,691,200.
  - `1969-12-31T23:59:59Z` gives **31,535,999**, which is 1970-12-31T23:59:59.
- **`_epoch_to_date_into`**, which backs `epoch_to_date`, `dt_year`, `dt_month`, `dt_day` and the rest, does
  `days = secs / 86400` and `rem = secs % 86400` with truncating division. Then `while (days >= yd)` never runs for
  negative days.
  - Epoch −1 decodes as **1970-01-01**, hour 0. `rem` is −1, so the hour, minute and second are 0, 0 and −1. The right
    answer is 1969-12-31T23:59:59.
  - Epoch −378,691,200 decodes as **1970-01, day −4,382**.
- **`dt_strptime`** shares `_chrono_ymd_to_epoch_secs`, and so has the same parse error. Its own validation doesn't
  catch it, because it only refuses negative fields.

The control, 1972-01-01, is right: 63,072,000.

## Reproduction

[`repros/2026-11-09-chrono-dates-before-1970-silently-wrong.cyr`](../repros/2026-11-09-chrono-dates-before-1970-silently-wrong.cyr):

```sh
cyrius build docs/development/issues/repros/2026-11-09-chrono-dates-before-1970-silently-wrong.cyr /tmp/cpre
/tmp/cpre; echo "exit=$?"      # five lines marked WRONG, exit=5 on 6.7.18
```

## Proposed fix

Either of these closes it.
1. **Support dates before 1970.** In the parser, subtract the days of each year from `yr` up to 1969 when `yr < 1970`.
   In the decoder, use floor division and modulo (`days = floor(secs / 86400)`, `rem` in [0, 86400)), then walk
   years back from 1970 while `days < 0`. A days-from-civil formula (Hinnant's `days_from_civil`) replaces both loops
   and handles any year.
   - ⚠ `iso8601_parse`'s −1 sentinel is then ambiguous: −1 is 1969-12-31T23:59:59. It needs another error channel, a
     `Result` or an `err_out` word, at least for a new entry point.
2. **Declare a 1970 floor.** Document it in the header and in `docs/stdlib-reference.md`. Make `iso8601_parse` and
   `dt_strptime` return −1 for a year before 1970, and the decoder refuse a negative epoch. `dt_year` and the other
   accessors already answer −1 for an allocation failure, which is distinguishable from a year, so they could reuse it.

Either way, `tests/tcyr/stdlib/chrono.tcyr` needs cases before the epoch: −1 s, −86,400 s, 1969-12-31T23:59:59 and
1958-01-01. It has none today.

## Consumer-side workaround

tanmatra's chrono bridge (`src/bridge.cyr`) takes plain year, month and seconds values, as the Rust bridge does. It
never calls `lib/chrono.cyr`. Its header documents the `lib/chrono.cyr` recipe (year = `dt_year(dt)`,
month = `dt_month(dt)`, seconds since 1958 = `dt_epoch_secs(dt)` + 378,691,200) as holding from 1970 on only.
Before 1972 the bridge's ΔAT is 0 anyway. tanmatra's tests check the recipe from 1972 to 2035, and check the
1958 → 1970 shift through modified Julian dates instead of through `lib/chrono.cyr`.

## Also measured: bhava (2026-12-09, cyrius 6.7.18): what `iso8601` writes outside 1970–9999

bhava 3.0, the Cyrius port of bhava 2.1.0, stores six `chrono::DateTime<Utc>` fields in five serde structs (bhava
`docs/adr/009-port-api-divergences.md`, row 16). One of them, `BiorhythmSet.epoch`, is an entity's birth or spawn time,
so a date before 1970 is an ordinary value for it.

The sections above cover the parser and the decoder. The two writers that print the decoder's fields, `iso8601` and
`dt_format`, fail in a way of their own. Before 1970 they write bytes that are not digits, and sometimes a NUL that ends
the string early. From 10000 on, `iso8601` writes a year that is not a number. The bytes are the same on x86_64 ELF,
aarch64 under qemu-aarch64 and x86_64 PE under wine:

| Epoch | Instant | `iso8601` writes | chrono 0.4.45 writes |
|---|---|---|---|
| −1 | 1969-12-31T23:59:59Z | `1970-01-01T00:00:0/Z` | `1969-12-31T23:59:59Z` |
| −86,400 | 1969-12-31T00:00:00Z | `1970-01-00T00:00:00Z` | `1969-12-31T00:00:00Z` |
| −41,558,400 | 1968-09-07T00:00:00Z | `1970-01-` and a NUL: `strlen` is 8 | `1968-09-07T00:00:00Z` |
| −62,135,596,800 | 0001-01-01T00:00:00Z | `1970-01-D/T00:00:00Z` | `0001-01-01T00:00:00Z` |
| 253,402,300,799 | 9999-12-31T23:59:59Z | `9999-12-31T23:59:59Z` | the same |
| 253,402,300,800 | 10000-01-01T00:00:00Z | `:000-01-01T00:00:00Z` | `+10000-01-01T00:00:00Z` |

The first instants of 10999, 11000 and 12345 give `:999-01-01T00:00:00Z`, `;000-01-01T00:00:00Z` and
`<345-01-01T00:00:00Z`. `dt_format` uses the same digit writers. For the epoch −1, the format `%Y-%m-%d %H:%M:%S`
gives `1970-01-01 00:00:0/`. For −41,558,400, the format `%Y-%m-%d|%e` gives `1970-01-`, because the NUL ends it
before the `|`. A `dt_*` handle cannot reach the year 10000, because its nanoseconds overflow in 2262.

A sweep of every midnight from 0001-01-01 to 1969-12-31 (719,162 instants) gave the same counts on the three targets:
- 716,361 texts hold a byte outside `0`–`9` in a digit field. The other 2,801 are all digits, and wrong.
- 359,680 hold a byte above 0x7F followed by an ASCII byte, so they are not UTF-8.
- 2,810 end at a NUL before byte 20.
- None parses back to its instant through `iso8601_parse`.

bhava's probe P4-06 (`scripts/probes/p4_json.cyr`, `docs/development/port-parity.md` §14.11) finds the same at 5,000
random whole seconds in 0001–1969 (P4-06.27 and .28). All 5,000 differ from chrono's text, 13 end at a NUL, and all
5,000 parse back wrong. It finds `iso8601` and `iso8601_parse` right at 20,500 instants in 1970–9999 (P4-06.23–.26).

To reproduce, add these lines to a program with this issue's repro's includes:

```cyrius
var s = iso8601(0 - 1);          print(s, strlen(s));   # 1970-01-01T00:00:0/Z
s = iso8601(0 - 41558400);       fmt_int(strlen(s));    # 8: a NUL at byte 8
s = iso8601(0 - 62135596800);    print(s, strlen(s));   # 1970-01-D/T00:00:00Z
s = iso8601(253402300800);       print(s, strlen(s));   # :000-01-01T00:00:00Z
```

**Root cause.** `_chrono_w2` and `_chrono_w4` (`lib/chrono.cyr:425–437`) store `48 + val / 10`, `48 + val % 10` and
the like with no range check, and `store8` keeps the low byte. Before 1970, `_epoch_to_date_into` hands them a
negative day, hour, minute or second:
- A second of −1 gives `48 + 0` and `48 + (−1)`, which is `0/`.
- A day of −719,161 (0001-01-01) gives the low byte of `48 − 71,916` (`D`) and `48 − 1` (`/`).
- A day whose `48 + day / 10` is a multiple of 256 gives a NUL. The first such days are −480 to −489.

From 10000 on, `48 + val / 1000` is 58 (`:`) or more.

**Proposed fix, in addition to the two above.** Either way, the writers need a range of their own.
- With fix 1 (dates before 1970), `iso8601` also needs chrono's form for a year outside 0000–9999, or a refusal. chrono
  writes a sign and at least four digits: `+10000-01-01T00:00:00Z`, `-0001-01-01T00:00:00Z`.
- With fix 2 (a 1970 floor), the declared range needs a ceiling too: 9999-12-31T23:59:59Z, epoch 253,402,300,799.
  Outside [0, 253,402,300,799], `iso8601` returns 0, as it already does when an allocation is refused.
- `tests/tcyr/stdlib/chrono.tcyr` then needs writer cases at −1, −86,400, −41,558,400 (the NUL) and 253,402,300,800.

**Consumer-side workaround.** bhava's own `time.cyr` will write and read its timestamps. It takes selah's
`src/rfc3339.cyr` writer and Hinnant's civil-date algorithms, which hold for any year, and calls none of
`lib/chrono.cyr`'s calendar code (bhava `docs/development/bhava-port-plan.md` §10, row L2).
