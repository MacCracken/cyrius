#!/bin/sh
# err_msg_lengths_match.sh — every `ERR_MSG(S, "text", N)` must declare N == strlen(text).
#
# v6.5.24. The audit that prompted this found **49 of 104 sites wrong — 47 %**. Both
# directions are real defects, and neither is visible by reading the output:
#   * N too SMALL  -> the message is TRUNCATED. Measured: "multi-value destructure needs a
#     call on the right-hand side" printed as "...right-hand sid", silently losing its last
#     character. A truncated diagnostic still looks like a diagnostic.
#   * N too LARGE  -> `sys_write` reads PAST the literal into whatever bytes follow it.
#
# ⛔ WHY A GATE AND NOT JUST THE SWEEP. This is a hand-maintained value that duplicates a
# fact the compiler already has (the string's own length), so it drifts every time anyone
# edits a message — and it had drifted to nearly half the corpus with nothing detecting it.
# Four of the 49 were introduced in v6.5.23, days before the audit, by the same author who
# then wrote the sweep. A one-off correction of a self-drifting value is not a fix.
#
# This is the third value of that shape found in one cycle: heap-map sizes vs actual
# regions, gate-script counts vs files on disk, and now string lengths vs strings. All
# three are mechanically derivable and all three were wrong. Derive, never restate.
#
# ⛔ v6.5.25 — THE GATE ITSELF HAD THE SAME DISEASE IT WAS BUILT TO CURE: it was scoped to
# `ERR_MSG` under `src/` only, so the entire CLI (`cbt/`, which does all its diagnostics via
# `sys_write`) was invisible to it — and it compared CHARACTERS where `sys_write` counts
# BYTES. Widening to both trees, both call forms and byte-length comparison turned up
# **16 more wrong sites**, 13 of them in `cbt/` and 3 in `src/` that only the byte
# comparison can see (a `—` em-dash is 3 bytes, so a visually-correct count is short by 2).
# Two of the 16 were added by v6.5.24 itself and shipped truncated: `cbt/deps.cyr` printed
# `(looked in./lib)` with its trailing space eaten, measured on the real bote tree.
# Scanning only the directory where a class was first found is how it returns next door.
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"

python3 - "$ROOT" <<'PY'
import glob, re, sys, os
root = sys.argv[1]
# SIX literal-with-declared-length forms. The first three have shipped truncating messages, and
# each was found only after the previous one was gated -- so the scan covers all of them and
# every tree that has them.
#   ERR_MSG(S, "text", N)                the compiler's diagnostic helper
#   sys_write(FD, "text", N)             the CLI's writes to a file (cbt/; stdout / stderr go through _ew / _ow)
#   syscall(SYS_WRITE, FD, "text", N)    the drivers' and programs' named write
#   _ew("text", N)                       src's diagnostic writer (util.cyr) -- the DOMINANT form since 6.7.17
#   syscall(1, FD, "text", N)            the numeric write (cxvm, the check programs)
#   _cx_put("text", N)                   cxvm's stderr writer
#
# SCANNED WHOLE-FILE, NOT LINE-BY-LINE. Every long message in this tree is wrapped across
# source lines, so a per-line regex silently skips exactly the messages most likely to have a
# miscounted length. That blind spot hid the biggest one in the tree: the PE syscall routes
# warning declared 617 bytes for a 1233-byte string, i.e. it had been printing HALF of itself
# and cutting off mid-word at "0xF01F-0xF021 (IOCP: Create" -- visible in every Windows
# build's output for releases, and read past by everyone, including the author of the first
# two versions of this gate.
#
# History of this one check, which is the argument for scanning broadly the first time:
#   v6.5.24   ERR_MSG under src/, per line                     -> found 49 of 104
#   v6.5.25a  + sys_write, + cbt/, byte-accurate               -> found 16 more
#   v6.5.25b  + syscall(SYS_WRITE,..), + programs/, whole-file -> found 12 more
#   6.7.20    + _ew(.., N), syscall(1, ..), _cx_put(.., N)     -> 942 more sites, all consistent; the
#             three forms alone had fallen under their floor (454 < 460). Mutation (measured): an
#             `_ew` literal declared one byte short and a cxvm `syscall(1, 2, ..)` one byte long -> RED,
#             both named; the three-form scanner saw neither (454 sites, RED by its floor only)
PATS = [
    re.compile(r'ERR_MSG\(\s*S\s*,\s*"((?:[^"\\]|\\.)*)"\s*,\s*(\d+)\s*\)', re.S),
    re.compile(r'sys_write\(\s*[A-Za-z0-9_]+\s*,\s*"((?:[^"\\]|\\.)*)"\s*,\s*(\d+)\s*\)', re.S),
    re.compile(r'syscall\(\s*SYS_WRITE\s*,\s*[A-Za-z0-9_]+\s*,\s*"((?:[^"\\]|\\.)*)"\s*,\s*(\d+)\s*\)', re.S),
    # 6.7.20: the three forms the scanner was blind to — src's diagnostic writer `_ew("...", N)` (util.cyr;
    # every diagnostic byte since 6.7.17, diagnostic_writer_census.sh), the numeric write `syscall(1, fd,
    # "...", N)` (cxvm, the check programs, the drivers' raw writes) and cxvm's `_cx_put("...", N)`. cbt's
    # `_ew(s)` takes no length (it measures), so the two-argument pattern never matches it.
    re.compile(r'(?<![A-Za-z0-9_])_ew\(\s*"((?:[^"\\]|\\.)*)"\s*,\s*(\d+)\s*\)', re.S),
    re.compile(r'syscall\(\s*1\s*,\s*[A-Za-z0-9_]+\s*,\s*"((?:[^"\\]|\\.)*)"\s*,\s*(\d+)\s*\)', re.S),
    re.compile(r'(?<![A-Za-z0-9_])_cx_put\(\s*"((?:[^"\\]|\\.)*)"\s*,\s*(\d+)\s*\)', re.S),
]
TREES = ['src/**/*.cyr', 'cbt/**/*.cyr', 'programs/**/*.cyr']
bad, tot = [], 0
files = []
for t in TREES:
    files += glob.glob(os.path.join(root, t), recursive=True)
for path in sorted(set(files)):
    rel = os.path.relpath(path, root)
    txt = open(path).read()
    for pat in PATS:
        for m in pat.finditer(txt):
            tot += 1
            lit = (m.group(1).replace('\\n', '\n').replace('\\t', '\t')
                             .replace('\\"', '"').replace('\\\\', '\\'))
            # BYTES, not characters: an em-dash is 3 bytes and sys_write counts bytes.
            if len(lit.encode('utf-8')) != int(m.group(2)):
                ln = txt[:m.start()].count('\n') + 1
                bad.append((rel, ln, len(lit.encode('utf-8')), int(m.group(2)), lit[:50]))

# axis 0 -- anti-vacuous: a regex that matches nothing reports nothing wrong and PASSES.
# 6.7.20: 950 -> 900. Consolidation removes sites legitimately: the CYRIUS_STATS meter written once in
# util.cyr instead of in each of the 7 drivers, and cbt's one environment reader, took 963 to 941. A
# blind regex reads near 0, so 900 still trips on it. 6.7.20 again: 900 -> 460 — cbt's 454 literal
# writes to stdout / stderr went through `_ew` / `_ow` (cbt/core.cyr), which measure the literal, so
# cbt declares no length beside one any more (axis C below holds it there); 487 remain in src/,
# cbt/ and programs/. 6.7.20 again: 460 -> 1300 — the three forms read so far had fallen to 454 sites
# (RED at wave 2's integration, f1864725b: the floor stood above what they hold), while src's diagnostic
# writer `_ew("...", N)` (664 sites), the numeric `syscall(1, fd, "...", N)` (271) and cxvm's `_cx_put`
# (7) declared lengths no scanner read; 1,396 across the six forms. CHANGELOG [6.7.20]
FLOOR = 1300
if tot < FLOOR:
    print("  FAIL: only %d declared-length sites parsed (floor %d) - the scanner is blind, not the source clean" % (tot, FLOOR))
    sys.exit(1)
print("  ok: scanner sees %d declared-length sites across 6 call forms in src/ cbt/ programs/ (floor %d)" % (tot, FLOOR))

# axis C -- the CLI writes a literal to stdout / stderr through `_ew` / `_ow` (cbt/core.cyr),
# which measure it, so no count is written by hand beside one: a `sys_write(STDOUT_FD|STDERR_FD,
# "...", N)` in cbt/ is the retired shape coming back (6.7.20 routed all 454). A write to any other
# fd (a file) keeps its declared length, checked above. CHANGELOG [6.7.20]
CBT_LIT = re.compile(r'sys_write\(\s*(?:STDOUT_FD|STDERR_FD|1|2)\s*,\s*"((?:[^"\\]|\\.)*)"\s*,\s*(\d+)\s*\)', re.S)
cbt_hand = []
for path in sorted(glob.glob(os.path.join(root, 'cbt/**/*.cyr'), recursive=True)):
    txt = open(path).read()
    for m in CBT_LIT.finditer(txt):
        cbt_hand.append((os.path.relpath(path, root), txt[:m.start()].count('\n') + 1, m.group(1)[:50]))
if cbt_hand:
    for rel, ln, t in cbt_hand:
        print('  FAIL: %s:%d writes a literal to stdout/stderr with a hand-written length: _ew("%s") / _ow(...) measure it' % (rel, ln, t))
    print("FAIL: err-msg-lengths-match - %d hand-counted literal write(s) in cbt/" % len(cbt_hand))
    sys.exit(1)
print("  ok: cbt/ writes every stdout/stderr literal through _ew / _ow (0 hand-counted lengths)")

if bad:
    for rel, ln, act, dec, txt2 in bad:
        kind = "TRUNCATES" if dec < act else "OVER-READS"
        print('  FAIL: %s:%d declared=%d actual=%d (%s) "%s"' % (rel, ln, dec, act, kind, txt2))
    print("FAIL: err-msg-lengths-match - %d of %d declared lengths wrong" % (len(bad), tot))
    sys.exit(1)
print("  ok: all %d declared lengths equal their byte length" % tot)
print("PASS: err-msg-lengths-match - %d/%d sites consistent" % (tot, tot))
PY
