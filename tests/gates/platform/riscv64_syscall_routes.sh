#!/bin/sh
# riscv64_syscall_routes.sh — 6.8.1. What `syscall()` asks the kernel for on riscv64: src/backend/riscv64/syscalls.cyr.
#
# THE RULE UNDER TEST. A number under 1000 is x86_64's and is translated by the rows aarch64 shares
# (src/backend/common/syscall_rows.cyr); 1000 + N is riscv64's own N; anything else answers -ENOSYS without a trap, and
# a literal one is reported by name. A literal is resolved at compile time and a variable one by a stub all sites share,
# two pieces of code that must agree.
#
# HOW. tests/fixtures/riscv64_syscall_sites.cyr compiles that file with $CYCC, runs it over a list of calls and writes a
# riscv64 program in which every ecall is a call of a routine that records a0-a5, a7, sp and the two words at sp. So
# every number runs, exit and unshare included, and what the kernel would have been given is read, not inferred. The
# expected calls are written here, from the kernel's own tables (tests/data/syscalls) and each call's man page: neither
# side is read off the file under test.
#
#   1. every row, literal and variable, with all six arguments and with the call's own count
#   2. poll's timeout, at its edges: the timespec's two words, in memory at or above sp (a signal frame lands below)
#   3. 1000 + N for every N of riscv64.tbl, literal and variable
#   4. every number under 1000 that no row takes, negative ones and ones past any table: -38, and no trap
#   5. after every call sp is where it was and ra untouched
#   6. what is reported: each unrouted literal once, by x86_64's name, with what to write; no routed one
#   7. a driver that never writes the stub is stopped by name
# 1-5 need qemu-riscv64, and are skipped BY NAME without it.
#
# MUTATIONS (programs/dev/mutate.cyr runs these):
# mutant: rename_flags_left src/backend/riscv64/syscalls.cyr _rvs_body "        return _rvs_li(S, RVS_A0 + 4, 0);\n    }\n    if (shape == SXR_RENAMEAT2)" => "        return 0;\n    }\n    if (shape == SXR_RENAMEAT2)" -> "syscall(82"
# mutant: renameat_keeps_38 src/backend/common/syscall_rows.cyr SYSX_ROWS "SYSX_ROW(S, 264, 276, SXR_RENAMEAT2);" => "SYSX_ROW(S, 264, 38, SXR_RENAMEAT2);" -> "syscall(264"
# mutant: variable_poll_below_sp src/backend/riscv64/syscalls.cyr _rvs_arm "        _rvs_addi(S, RVS_SP, RVS_SP, 0 - 16);\n" => "" -> "syscall(7"
# mutant: poll_reads_64_bits src/backend/riscv64/syscalls.cyr _rvs_ppoll "0x0006061B" => "0x00060613" -> "syscall(7, 101, 102, 4294967295"
# mutant: stub_reach_off_by_a_page src/backend/riscv64/syscalls.cyr ESYSX_STUBS "((rel + 0x800) & 0xFFFFF000)" => "(rel & 0xFFFFF000)" -> "the program did not run to its end"
# mutant: unrouted_number_runs src/backend/riscv64/syscalls.cyr ESCPOPS "        if (nr < 0) {" => "        if (nr < 0) { nr = lit; }\n        if (nr < 0) {" -> "no kernel call was due"
# mutant: stub_hands_on_the_unrouted src/backend/riscv64/syscalls.cyr ESYSX_STUBS "    _rvs_li(S, RVS_A0, 0 - 38);                     # no row: -ENOSYS\n    EW(S, 0x00428067);" => "    EW(S, 0x00028067);" -> "no kernel call was due"
# mutant: literal_leaks_its_slots src/backend/riscv64/syscalls.cyr ESCPOPS "    _rvs_addi(S, RVS_SP, RVS_SP, n * 16);\n    _rvs_body(S, _rvs_shape);" => "    _rvs_addi(S, RVS_SP, RVS_SP, n * 16 - 16);\n    _rvs_body(S, _rvs_shape);" -> "left sp at -16"
# mutant: report_silent src/backend/riscv64/syscalls.cyr ESCPOPS "        _rvs_report(S, lit, nr);\n" => "" -> "are not the ones due"
# mutant: undrained_stub_ships src/backend/riscv64/syscalls.cyr _rvs_stubs_drained "    if (_rvs_ns == 0) { return 0; }" => "    if (_rvs_ns >= 0) { return 0; }" -> "a driver that never writes the stub"
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
. "$ROOT/tests/gates/syscall_rows.inc"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: riscv64_syscall_routes: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: riscv64_syscall_routes: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT

sysx_rows riscv64 > "$D/rows" 2>&1 || { cat "$D/rows"; exit 1; }
"$CC" < tests/fixtures/riscv64_syscall_sites.cyr > "$D/sites" 2> "$D/sites.err" || {
    echo "FAIL: riscv64_syscall_routes: tests/fixtures/riscv64_syscall_sites.cyr does not compile:"; head -5 "$D/sites.err"; exit 1; }
chmod +x "$D/sites"

# ── the calls, and what each should ask for ──
cat > "$D/judge.py" <<'PY'
import re, struct, sys
mode, D = sys.argv[1:3]
def table(arch):
    return {int(l.split()[0]): l.split()[1] for l in open(f'tests/data/syscalls/{arch}.tbl', encoding='utf-8')
            if l.strip() and l[0] != '#'}
x86, rv = table('x86_64'), table('riscv64')
num = {name: n for n, name in rv.items()}
rows = [l.split() for l in open(D + '/rows')]
routed = {int(r[0]): r[3] for r in rows if int(r[0]) < 1000}
CWD = -100
# x86_64's call, its argument count, and riscv64's call for it: the arguments by name, from the two man pages.
RESHAPED = {
    'open':       (3, 'openat',      lambda a: [CWD, a[0], a[1], a[2]]),
    'stat':       (2, 'newfstatat',  lambda a: [CWD, a[0], a[1], 0]),
    'lstat':      (2, 'newfstatat',  lambda a: [CWD, a[0], a[1], 0x100]),
    'mkdir':      (2, 'mkdirat',     lambda a: [CWD, a[0], a[1]]),
    'rmdir':      (1, 'unlinkat',    lambda a: [CWD, a[0], 0x200]),
    'unlink':     (1, 'unlinkat',    lambda a: [CWD, a[0], 0]),
    'symlink':    (2, 'symlinkat',   lambda a: [a[0], CWD, a[1]]),
    'readlink':   (3, 'readlinkat',  lambda a: [CWD, a[0], a[1], a[2]]),
    'rename':     (2, 'renameat2',   lambda a: [CWD, a[0], CWD, a[1], 0]),
    'renameat':   (4, 'renameat2',   lambda a: [a[0], a[1], a[2], a[3], 0]),
    'pipe':       (1, 'pipe2',       lambda a: [a[0], 0]),
    'dup2':       (2, 'dup3',        lambda a: [a[0], a[1], 0]),
    'epoll_wait': (4, 'epoll_pwait', lambda a: [a[0], a[1], a[2], a[3], 0, 0]),
}
calls = []      # (kind, number, args, native call number or None, its arguments as far as they are defined, ms)
def add(n, args, native, want, ms=None):
    for kind in 'LV':
        calls.append((kind, n, args, native, want, ms))
A = [101, 102, 103, 104, 105, 106]
for n, name in sorted(routed.items()):
    if name == 'poll':
        for ms in (-1, -2147483648, 0, 1, 999, 1000, 2500, 2147483647, 4294967295):
            add(n, A[:2] + [ms], num['ppoll'], None, ms)
            add(n, A[:2] + [ms] + A[3:], num['ppoll'], None, ms)
    elif name in RESHAPED:
        argc, native, f = RESHAPED[name]
        add(n, A[:argc], num[native], f(A))
        add(n, A, num[native], f(A))
    else:
        add(n, A, num[name], A)
        add(n, A[:1], num[name], A[:1])
        add(n, [], num[name], [])
for n in sorted(rv):
    add(1000 + n, A, n, A)
bad = [n for n in range(1000) if n not in routed]
for n in bad:
    add(n, A[:n % 7], None, None)
for n in (-1, -5, -1000, 1000 - 2147483648):
    calls.append(('V', n, A[:2], None, None, None))
calls.append(('L', 5000, A, None, None, None))
if mode == 'list':
    for kind, n, args, *_ in calls:
        print(kind, n, *args)
    sys.exit(0)

fails = []
if mode == 'told':      # stderr: axis 6
    peer = dict(re.findall(r'^\s*(SYS_\w+) = (\d+);', open('lib/syscalls_riscv64_linux.cyr', encoding='utf-8').read(), re.M))
    x86peer = {}
    for k, v in re.findall(r'^\s*(SYS_\w+) = (\d+);', open('lib/syscalls_x86_64_linux.cyr', encoding='utf-8').read(), re.M):
        x86peer.setdefault(int(v), k)
    want = []
    for n in bad:
        t = f'warning:site: syscall {n} is '
        if n not in x86:
            t += "no x86_64 system call, which a number under 1000 is on riscv64 too: the call answers -ENOSYS."
        else:
            t += f"x86_64's `{x86[n]}`, which is not translated for riscv64: the call answers -ENOSYS."
            if x86peer.get(n) in peer: t += f' Use {x86peer[n]} from lib/syscalls.cyr.'
            elif x86[n] in num: t += f" Write {1000 + num[x86[n]]}, riscv64's own `{x86[n]}`."
            else: t += ' riscv64 has no such call.'
        if n in rv: t += f" (riscv64's own {n}, `{rv[n]}`, is written {1000 + n}.)"
        want.append(t)
    want.append("warning:site: syscall 5000 is riscv64's own number 4000, which is no system call there: the call answers -ENOSYS")
    got = open(D + '/told', encoding='utf-8').read().splitlines()
    for w, g in zip(want + [''] * len(got), got + [''] * len(want)):
        if w != g: fails.append(f'due  {w or "(nothing)"}\n    told {g or "(nothing)"}')
    if fails:
        print(f'FAIL: riscv64_syscall_routes: axis 6: {len(fails)} of the reports are not the ones due; the first:\n    {fails[0]}')
        sys.exit(1)
    print(f'  ok: axis 6: {len(want)} literal numbers that run nothing are reported, each by name with what to write; '
          f'none of the {len(calls) - 2 * len(bad)} calls that run is')
    sys.exit(0)

raw = open(D + '/log', 'rb').read()
rec = [struct.unpack_from('<11q', raw, i) for i in range(0, len(raw) - 87, 88)]
i, base = 0, None
for kind, n, args, native, want, ms in calls:
    what = f"syscall({n}{''.join(', %d' % a for a in args)}) [{'literal' if kind == 'L' else 'variable'}]"
    trap = None
    if i < len(rec) and rec[i][6] != -1:
        trap = rec[i]; i += 1
    if i >= len(rec):
        print(f'FAIL: riscv64_syscall_routes: the program did not run to its end: no record of {what}'); sys.exit(1)
    done = rec[i]; i += 1
    if base is None: base = done[7]
    if native is None:
        if trap: fails.append(f'{what} ran {rv.get(trap[6], trap[6])}: no kernel call was due')
        elif done[0] != -38: fails.append(f'{what} answered {done[0]}, not -38: no kernel call was due')
    elif not trap: fails.append(f'{what} made no kernel call, {rv[native]} was due')
    else:
        a = list(trap[:6])
        if trap[6] != native: fails.append(f'{what} ran {trap[6]} ({rv.get(trap[6], "no call")}), {rv[native]} ({native}) was due')
        elif ms is None:
            if a[:len(want)] != want: fails.append(f'{what} ran {rv[native]} with {a[:len(want)]}, {want} was due')
            if trap[7] != base: fails.append(f'{what}: sp at the call is {trap[7] - base:+d}')
        else:
            t = ms & 0xFFFFFFFF
            if t >= 1 << 31:
                if a[:5] != args[:2] + [0, 0, 0]: fails.append(f'{what} ran ppoll with {a[:5]}: a NULL timeout and mask were due')
            else:
                if a[:2] + a[3:5] != args[:2] + [0, 0]: fails.append(f'{what} ran ppoll with {a[:5]}')
                if a[2] != trap[7]: fails.append(f'{what}: the timespec is at sp{a[2] - trap[7]:+d}, a signal frame lands below sp')
                elif trap[8:10] != (t // 1000, t % 1000 * 1000000): fails.append(f'{what}: the timespec is {trap[8:10]}')
        if done[0] != 291: fails.append(f'{what} lost the kernel\'s answer: {done[0]}')
    if done[7] != base: fails.append(f'{what} left sp at {done[7] - base:+d}')
    if done[10] != 1911: fails.append(f'{what} wrote ra')
if i != len(rec): fails.append(f'{len(rec) - i} records after the last call')
if fails:
    print(f'FAIL: riscv64_syscall_routes: {len(fails)} finding(s) over {len(calls)} calls:')
    for f in fails[:12]: print('  FAIL ' + f)
    sys.exit(1)
print(f'  ok: axes 1-5: {len(calls)} calls ({len(routed)} translated numbers, {len(rv)} of riscv64\'s own, {len(bad)} that run '
      'nothing), literal and variable: each asked the kernel for the call and arguments due, and left sp and ra as they were')
PY
python3 "$D/judge.py" list "$D" > "$D/calls" || { echo "FAIL: riscv64_syscall_routes: the list of calls was not made"; exit 1; }
[ "$(wc -l < "$D/calls")" -gt 2500 ] || { echo "FAIL: riscv64_syscall_routes: only $(wc -l < "$D/calls") calls listed (floor 2500)"; exit 1; }
"$D/sites" < "$D/calls" > "$D/prog" 2> "$D/told" || { echo "FAIL: riscv64_syscall_routes: the sites were not written:"; tail -2 "$D/told"; exit 1; }
FAIL=0
python3 "$D/judge.py" told "$D" || FAIL=1

if command -v qemu-riscv64 > /dev/null 2>&1; then
    chmod +x "$D/prog"
    rc=0; timeout 60 qemu-riscv64 "$D/prog" > "$D/log" 2> "$D/run.err" || rc=$?
    if [ "$rc" -ne 0 ]; then
        echo "FAIL: riscv64_syscall_routes: the program did not run to its end (rc $rc): $(head -1 "$D/run.err")"; FAIL=1
    else
        python3 "$D/judge.py" ran "$D" || FAIL=1
    fi
else
    echo "  SKIP: axes 1-5: qemu-riscv64 is not installed, so nothing ran the calls"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

# ── 7. `!` tells the fixture to leave ESYSX_STUBS out ──
rc=0; printf '!\nV 39\nV 39\n' | "$D/sites" > "$D/un" 2> "$D/un.err" || rc=$?
if [ "$rc" -eq 0 ] || [ -s "$D/un" ] || ! grep -q 'error: internal: 2 variable-number syscall site(s) reached FIXUP unpatched' "$D/un.err"; then
    echo "FAIL: riscv64_syscall_routes: axis 7: a driver that never writes the stub got an image, not a refusal (rc $rc): $(head -1 "$D/un.err")"; FAIL=1
else
    echo "  ok: axis 7: a driver that never writes the stub is stopped by name"
fi
[ "$FAIL" = 0 ] || exit 1
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: riscv64_syscall_routes — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS riscv64_syscall_routes"
