# A program built from many libraries reaches the 24 MiB source limit, and nothing warns before it — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.9** (commits dc79f2894 the source, eb71433df the tokens, 3e4b22a30 the tables, 4e16c1c8d the meter and the warning, 0578fa68c and
b085baad0 the memory, 7f176cfc0 the comment lines): a program may have 64 MiB of source with its includes, 33,554,432 tokens, 8 MiB of string literals, 4,095 enums,
2,047 structs with 32,768 fields, and 65,536 consts at top level. Float literals and files have no limit of their own. A refusal names the size that the program has,
`cyrius capacity` lists 20 tables (7 before), and an ordinary compile warns at 85 % of each. A compile asks the system for about 510 MiB at its start, where it
asked for 1,810.
Two numbers are not as filed (the user, 2027-01-01, Q10): 2,047 structs, not 4,096, for from 2,048 on a struct's number reads as a vector type; and `code 16` and `code 60` of the
repro are refused for their functions of one line each, 11,000 in a MiB, by the limit of 131,072 functions, which stays. 60 MiB of functions with 35 lines each compile and run. Every other
line of *Done when* holds. Comment lines are left out as a file is taken in, with the line numbers kept.
Gates memory/source_limits.sh, tables_behind_the_first_thousand.sh, blocks_of_their_own.sh, capacity_meter_denominators.sh and compiler_arena_refused.sh, and frontend/included_comments_left_out.sh.
CHANGELOG [6.8.9].
Was: 🟡 **OPEN** — measured on 6.8.7 and on 6.8.8's tree, 2026-12-31: the same limits in both.
**Placement:** 6.8.9 (the user, 2026-12-31: "lets schedule the warning update and fixes to source limitations lets get it to 64MB for time being", and "yeah makes sense to get it in before closeout"). The first repair release after 6.8.8, before the v6.8.x closeout. It moves the compiler's memory layout, so it is a two-step bootstrap (`docs/adr/005-two-step-bootstrap.md`) and does not ride along with 6.8.8.
**Reported by:** kiran's agent, by way of the user, 2026-12-31.
**Severity:** Medium: a valid program is refused, and its author can only take libraries out. No limit compiles anything wrong: each ends the build with a message.
**Affects:** every compiler: the limits are in the shared front end.

## What was reported

A game with every engine feature is 26.9 MB of source with its libraries and is refused; 24.4 MB compiles, with 0.8 MB left. 7.1 MB of the 26.9 are
comments. Two other sets of libraries, of 16.5 and 19.5 MB, are refused for their float literals. (6.7.24; the limits are today's.)

## The limits

| What | Limit | Where | What reaches it | In `cyrius capacity` / warned at 85 % |
|---|--:|---|---|---|
| source, every include unfolded, comments counted | 24 MiB | `_SRC_CAP` (`common/util.cyr`), and `25165824` by hand in `lex/pp/pass.cyr` | the report | no / no |
| tokens | 4,194,304 | `ADDTOK` (`lex/lex.cyr`) | plain code without comments between 10 and 16 MiB | no / no |
| float literals | 16,384 | `_FLIT_CAP` (`common/util.cyr`), asked in `lex/number.cyr` | the report. ⚠ It counts every literal: `a = 1.5;` 17,000 times is *too many distinct float literals* | no / no |
| string data | 2 MiB | `lex/lex.cyr` | about 42 MiB of the folds' kind of source | yes / yes |
| enums | 1,024 | `SENUMC` (`common/util.cyr`) | about 30 MiB of the folds' kind | no / no |
| structs, a generic's instances among them | 1,024 | `REGSTRUCT` (`parse/types/struct.cyr`) | a program of many small types | no / no |
| identifiers | 262,144 | `lex/lex.cyr` | 150,000 to 190,000 at 64 MiB | no (the pool of their names is) / no |
| files taken in | 256 | `PP_MARK_INCLUDED` (`lex/pp/include.cyr`) | a project of many files | no / no |

**What real source uses, for each MiB** (6.8.7's tree; a copy of the compiler that prints its counters):

| Source | MiB | tokens | identifiers | bytes of names | bytes of strings |
|---|--:|--:|--:|--:|--:|
| 23 modules, all twelve folds among them, in one program | 12.5 | 119,780 | 2,304 | 34,113 | 49,761 |
| sigil / mabda / sandhi | 2.7 / 3.2 / 4.9 | 109,000 to 117,000 | 2,500 to 2,700 | 33,000 to 44,000 | 7,000 to 14,000 |
| bayan / sankoch | 1.3 / 1.9 | 126,000 to 131,000 | 2,500 to 2,800 | 27,000 to 31,000 | 38,000 to 65,000 |
| the compiler | 7.2 | 143,279 | 1,807 | 19,042 | 18,387 |

The program of 23 modules has 431 enums, 30 structs and 11,835 fns, and compiles in 0.63 s.

So 64 MiB of such source is 7.7 to 9.2 million tokens, about 3.2 MiB of strings and 2,200 enums. Raising the source limit alone would stop at the token table, as
the step from 8 to 24 MB did in 6.5.39.

**The message does not say how far over a program is.** It ends the build at the first file that does not fit: three files of 8 MiB are *(25165864 bytes)*,
twelve are *(25166249 bytes)*.

## What 6.8.9 does

1. **64 MiB (67,108,864) of source**, raw and unfolded. The two buffers have one size: `PP_REF_PASS` copies one into the other
   (`tests/gates/memory/preprocess_arena_caps.sh`). `preprocess_out` is written as `S + 0x459D000` in 115 lines of `src/`, the raw buffer as `_SRCB` in 121.
2. **The tables that would be next**, so that 64 MiB can be used: 16,777,216 tokens (three arrays, `0x8C00000`, `0xAC00000`, `0xCC00000`, 54 lines); 8 MiB of string
   data; 4,096 enums and structs. Float literals have no limit of their own: `_flit_grow` doubles the table already, and only the lexer's question stops it. Their
   message goes with it, and so does the word "distinct".
3. **The warning.** `cyrius capacity` lists every limit of the table above, `--check` fails at 85 % of any, and an ordinary build warns there, as it does for the
   tables that have it (`_capacity_warnings`). A refusal for the source's size names the size that the program needs, not the limit's.
4. **The memory.** The compiler asks for 246 MiB in one piece at its start. With the sizes above that is about 700 MiB, which a machine with little memory, a
   container's limit or Windows (which counts what is asked for, not what is used) may refuse. So the source and the token tables move out of the arena and are asked
   for as they fill, as the code buffer is (`_codebuf_grow`). A small program asks for no more than today.

To be decided in the scoping, with numbers: whether an included file's comments are left out as it is taken in, with its lines kept. That gives back a quarter of the
reported program's size, and also the time to walk over them. What it must not touch: the words behind `#` that mean something, `#` in a string or a character, the
source line that a message shows, and the tools that read a unit's text.

## Repro

```sh
# prints one refusal for each limit
gen() { python3 -I - "$1" "$2" 2> /dev/null <<'PY'
import sys
k, n = sys.argv[1], int(sys.argv[2])
w = sys.stdout.write
if k == "comment":
    for _ in range(n * 8192): w("# " + "x" * 125 + "\n")
if k == "code":
    for i in range(n * 11000): w("fn f%07d(aa, bb): i64 { var cc = aa * 3 + bb; if (cc > 100) { return cc - 1; } return cc + %d; }\n" % (i, i % 97))
if k == "float": w("var a: f64 = 0.0;\nfn g(): i64 {\n" + "a = 1.5;\n" * n + "return 0; }\n")
if k == "struct":
    for i in range(n): w("struct S%d { a: i64; }\n" % i)
if k == "enum":
    for i in range(n): w("enum E%d { V%d_A; }\n" % (i, i))
if k == "string":
    for i in range(n): w('var s%d = "%07d%s";\n' % (i, i, "y" * 1016))
w("syscall(60, 42);\n")
PY
}
for t in "comment 25" "code 16" "float 17000" "struct 1100" "enum 1100" "string 2100"; do
  set -- $t; gen "$1" "$2" | build/cycc 2>&1 > /dev/null | grep -am1 '^error'
done
```

## Done when

- Each line of the repro compiles, and `comment 63` and `code 60` do; `comment 65` is refused with the size that it needs.
- A program of 27 MiB that takes in all twelve folds and as much again compiles, runs, and gives the same on the five machines.
- `cyrius capacity` names each limit, and a gate derives each figure from the live limit (`capacity_meter_denominators.sh`). A program at 86 % of each one is
  warned, one at 84 % is not.
- The bytes of every program that compiled before are the same. A self-compile takes no more instructions than 0.5 % over the release before, and no more
  memory: `/usr/bin/time -v`, the largest resident size.
- `ulimit -v` at today's need still compiles what it did (`compiler_arena_refused.sh`).
- What else knows the number follows: `cbt/commands/distlib/{distlib,modular}.cyr`, `programs/checks/heap_audit.cyr`, the heap map in `src/main.cyr`, the guide.
