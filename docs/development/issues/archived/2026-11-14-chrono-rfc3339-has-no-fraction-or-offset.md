# `lib/chrono.cyr` writes and reads RFC 3339 in whole seconds only, and reads no offset other than `Z` — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane sys, wave 1; commit `9a78ed022` and the review fix `4d2d56fa6`. `rfc3339_fmt(sb, secs, nanos, digits = -1)` writes the shortest exact fraction or the digit count given, and `rfc3339_parse(p, n, secs_out, nanos_out, relaxed = 0)` reads strict RFC 3339, or with `relaxed` every form the filing lists. `iso8601_parse` is that strict reading with the fraction dropped: the filed repro printed eleven lines WRONG at 6.7.18 and six at 6.7.21; it prints none and exits 0 on x86_64, qemu-aarch64, wine and cx. `+01:00` and `-05:00` give 1775043296 and 1775064896, and a wrong separator, a missing `Z` and `Zjunk` are -1. Agent default a1 (2026-12-18), not the user's decision. A leap second stays -1 in `iso8601_parse`, and a space for the `T` is refused there; `rfc3339_parse` reads the first, and the second with `relaxed`. `relaxed` is the filing's list, not all chrono reads: a one-digit field, U+2212 or more than one colon in an offset, a blank outside ASCII, and a signed year of under 4 or over 12 digits are refused. Compared with chrono 0.4.45 on 400,000 generated texts, no instant differs. Rows: tests/tcyr/crossos/chrono_rfc3339.tcyr (304 assertions). CHANGELOG [6.7.22] § Clocks, the at-family, the set-id start and RFC 3339, SY-6, SY-6r)

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** (feature request) — verified on 6.7.18 (x86_64), 2026-11-14.
**Placement:** 6.7.22 — clocks, syscall wrappers, start-up, RFC 3339 (picked at the open, 2026-12-18; wave 1, lane sys, unit S2) — never 7.x.
**Discovered:** 2026-11-14, by selah's Rust → Cyrius port (M1, its history timestamps).
**Reporter:** selah 1.0.0 port (`selah/docs/development/selah-port-plan.md` §6, ledger row L5).
**Cyrius version at time of report:** 6.7.18
**Severity:** Low. Nothing is wrong in what chrono does; a port of a Rust program that stores `chrono` timestamps carries
its own RFC 3339 code meanwhile.

## Summary

`iso8601(epoch)` writes `YYYY-MM-DDTHH:MM:SSZ` and `iso8601_parse(s)` reads exactly that shape, both in whole seconds.
A Rust program that keeps `chrono::DateTime<Utc>` through serde writes and reads more than that:

- **Writing** (chrono's `Serialize`, `SecondsFormat::AutoSi`): the nanoseconds as the shortest of 0, 3, 6 or 9
  fraction digits — `2026-11-14T10:00:00.123Z`, `…00.000001Z`, `…00.000000001Z`.
- **Reading** (chrono's `DateTime<FixedOffset>::from_str`, `parse_rfc3339_relaxed`): a fraction of any length (the first
  nine digits count), an offset `±HH:MM` / `±HHMM` / `Z` / `z` / `UTC`, `T`, `t` or a space between date and time,
  whitespace around the fields, and a leap second (`:60`).

So a history file such a program wrote (`"timestamp":"2026-11-14T10:00:00.123456789Z"`) is refused by
`iso8601_parse`, and a timestamp written back through `iso8601` loses its fraction.

## What selah carries meanwhile

`selah/src/rfc3339.cyr` (about 300 lines): the AutoSi writer and an item-by-item transcription of chrono 0.4.45's
relaxed parser, pinned against chrono by 1,169 golden rows (`selah/tests/golden/rfc3339.tsv`, every row equal on
x86_64, aarch64 and x86_64 PE). It is there to be taken whole if it helps.

## Proposed shape

- `rfc3339_fmt(sb, secs, nanos)` — the AutoSi form above (and an explicit digit count, if wanted).
- `rfc3339_parse(p, n, secs_out, nanos_out)` — returns 1 / 0; strict RFC 3339 by default, with chrono's relaxed form
  behind a flag, since that is what a port of chrono-written data needs.
- Both on the proleptic Gregorian calendar for any year (see `2026-11-09-chrono-dates-before-1970-silently-wrong`).

## Consumer-side workaround

`selah/src/rfc3339.cyr`, under its `UPSTREAM(L5)` marker; it leaves when the stdlib has the two functions.

## Also measured: bhava (2026-12-09, cyrius 6.7.18): `iso8601_parse` refuses neither a fraction nor an offset

bhava 3.0, the Cyrius port of bhava 2.1.0, is a second consumer. bhava 2.1.0 stores six `chrono::DateTime<Utc>` fields
in five serde structs, written in chrono's AutoSi form (bhava `docs/adr/009-port-api-divergences.md`, row 16). Like
selah, bhava will carry selah's `src/rfc3339.cyr` in the meantime, as its own `time.cyr` (bhava
`docs/development/bhava-port-plan.md` §10, row L2).

**A correction to the Summary.** `iso8601_parse` does not read exactly the `YYYY-MM-DDTHH:MM:SSZ` shape, and it refuses
neither a fraction nor an offset. Past a length check, it reads only the digit positions of bytes 0–18:
- The Summary's own example, `2026-11-14T10:00:00.123456789Z`, gives 1,794,650,400 (10:00:00Z) with no error. The
  fraction is dropped, and the whole seconds are right.
- An offset is read as `Z`, which gives a wrong instant with no error. `2026-04-01T12:34:56+01:00` gives
  1,775,046,896, an hour after the instant (1,775,043,296). `2026-04-01T12:34:56-05:00` gives the same 1,775,046,896,
  five hours before the instant (1,775,064,896).

So the offset half of this issue is also a wrong value that looks valid, like the dates in
`2026-11-09-chrono-dates-before-1970-silently-wrong`, and not only a missing feature.

**Text that is not a timestamp is read as one.** Each of these texts gives a valid-looking epoch, never −1. chrono
0.4.45's reader refuses each of them, with the kind shown (bhava's model of that reader,
`scripts/oracle/rfc3339_ref.py`):

| Text | `iso8601_parse` | Read as | chrono |
|---|---|---|---|
| `2026-02-31T00:00:00Z` | 1,772,496,000 | 2026-03-03T00:00:00Z | OutOfRange |
| `2026-04-99T00:00:00Z` | 1,783,468,800 | 2026-07-08T00:00:00Z | OutOfRange |
| `2026x04-01T12:34:56Z` | 1,775,046,896 | 2026-04-01T12:34:56Z | Invalid |
| `2026-04-01x12:34:56Z` | 1,775,046,896 | 2026-04-01T12:34:56Z | Invalid |
| `2026-04-01T12:34:56` | 1,775,046,896 | 2026-04-01T12:34:56Z | TooShort |
| `2026-04-01T0/:34:56Z` | 1,775,000,096 | hour −1, so 2026-03-31T23:34:56Z | Invalid |
| `2026-04-01T12:3/:56Z` | 1,775,046,596 | minute 29 | Invalid |
| `2026-04-01T12:34:5/Z` | 1,775,046,889 | second 49 | Invalid |
| `2026-04-01T12:34:56Zjunk` | 1,775,046,896 | 2026-04-01T12:34:56Z | TooLong |

A lowercase `t` or `z`, or a space before the time, is accepted as chrono accepts it, but only because those bytes are
never read. A leap second (`2016-12-31T23:59:60Z`) is refused with −1, where chrono reads it.

**Reproduction.** The [repro](../repros/2026-11-14-chrono-rfc3339-has-no-fraction-or-offset.cyr) prints one line for
each case of the two lists above, and one control:

```sh
cyrius build docs/development/issues/repros/2026-11-14-chrono-rfc3339-has-no-fraction-or-offset.cyr build/crfc
./build/crfc; echo "exit=$?"      # eleven lines marked WRONG, exit=11 on 6.7.18
```

It prints the same thirteen lines and exits 11 on x86_64 ELF, aarch64 under qemu-aarch64 and x86_64 PE under wine.
bhava's probe P4-06 (`scripts/probes/p4_json.cyr`, `docs/development/port-parity.md` §14.11) holds the fraction, the
`+01:00` offset, February 31, the `2026x04` separator and the missing `Z` against chrono's answers on the same three
targets (P4-06.09, .11, .14, .15, .18 and .20).

**Root cause.** `iso8601_parse` (`lib/chrono.cyr:470–503`) checks only that `strlen(s)` is at least 19. Then it
computes each field as `(load8(s + i) - 48) * 10 + …` at fixed positions. It never reads bytes 4, 7, 10, 13 and 16 (the
separators), byte 19 (the `Z`) or anything after it. It never checks that a byte is `0`–`9`. It checks the hour, minute
and second against their upper bounds only, and the day against 1 only, never against its month.

**Proposed fix for the existing function.** Until `rfc3339_parse` exists, `iso8601_parse` can refuse with −1 what it
cannot read:
- a text that is not exactly 20 bytes;
- a byte other than `-`, `-`, `T`, `:`, `:` and `Z` at 4, 7, 10, 13, 16 and 19 (also `t`, `z` and a space, if the
  relaxed spellings are wanted);
- any other byte outside `0`–`9`;
- a day outside its month.

A text with a fraction or an offset then gives −1 instead of a wrong instant, which is what the Summary says happens
today. `_chrono_rd` in the same file, the digit reader `dt_strptime` uses, already checks the digits.

**Consumer-side workaround, short of selah's file.** `dt_strptime(s, "%Y-%m-%dT%H:%M:%SZ")` refuses with −1 the
fraction, both offsets and the separator, non-digit and missing-`Z` rows above. It still accepts
`2026-02-31T00:00:00Z`, `2026-04-99T00:00:00Z` and `2026-04-01T12:34:56Zjunk`, as `iso8601_parse` does. Measured on
6.7.18, the same on the three targets.
