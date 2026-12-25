#!/bin/sh
# Gate: a REFUSED alloc() in the first-party stdlib returns the fn's error sentinel — it is never
# written through (6.6.10, bite 14).
#
# ⛔ THE DEFECT. About 80 first-party `var x = alloc(..)` sites in files no other 6.6.10 lane owns
# (chrono, http, regex, sha1, str, string, sync*, thread*, trait, tls, unicode, ws*, the Linux
# syscall peers' *_new helpers, boxed, cffi, dynlib) stored through the result with no zero check,
# so an exhausted or refused heap became a SIGSEGV at a small address inside the stdlib instead of
# the 0 / -1 the caller's `== 0` guard is written for. Same class as the io.cyr refused-alloc work
# (6.6.7 / 6.6.8). Lane T's static census (stdlib_alloc_checked_census.sh) finds the SHAPE; this
# gate proves the checks WORK, at run time, one allocation at a time.
#
# HOW. The probe compiles against a copy of lib/ whose `alloc` is wrapped (derived from the live
# lib/alloc.cyr by renaming its Linux `fn alloc`, exactly as alloc_failure_returns_zero.sh axis 5
# does): armed with k, the k-th alloc from now returns 0 and every other call is served. Each fn
# is driven for every k over its allocation count and must (a) return its sentinel, (b) have
# REACHED the k-th call (anti-vacuous: a fn that never allocated would pass without testing
# anything), and (c) SUCCEED at k = count + 1, so the count is exact.
#
# MUTATION LEDGER (6.6.10, measured — ONE check removed from the live lib/ each time):
#   * boxed_new's check                         -> rc 139 (stored through the refused alloc)
#   * sha1's `w` check (k=2)                    -> rc 139 (6.7.19: sha1 allocates nothing; its rows
#     pin that — restoring a heap buffer there fails them "allocated MORE")
#   * sigset_new's check (in _lc_sigset_new, lib/syscalls_linux_common.cyr, since 6.8.4) -> rc 139
#   * chan_new's check (6.7.22: one lib/freelist.cyr block, refused through fl_fail_after; it was
#     three alloc()s, the `buf` one's check removed -> rc 1)   -> rc 139; its block back on alloc()
#     -> rc 1, "allocated MORE"
#   * casefold (6.7.21): str_lower_unicode's code-point slot back on an unchecked alloc() -> rc 139 (the
#     k=2 refusal lands on it); the 6.7.20 file (checked) -> rc 1, "allocated MORE" at its k=3 row
#   * normalize (6.7.21: the walk allocates nothing — no step buffer, no code-point slot): the
#     canonical step buffer, or the code-point slot, back on an unchecked alloc() -> rc 139 (the
#     k=2 refusal lands on it and is written through); the 6.7.20 file (both on alloc(), checked)
#     -> rc 1, "allocated MORE than its stated count" at the first served row (k=4). (6.6.10 pinned
#     each step buffer's refusal — a SHORTER string returned as success; the buffers are gone.)
#   * normalize (6.7.22: the text and the header, and a block for a segment past 32 code points): the
#     segment block's check removed -> rc 139 at "str_normalize long segment" k=1; the 6.7.21 file
#     (a decomposition buffer first) -> rc 1, "allocated MORE" at its first served row
#   * 6.7.22: str_eq_normalized without its two checks (6.7.21's) -> rc 139 (str_eq read the refused Str)
#   * each of lib/ws.cyr's three checks (ws_new, the handshake buffer, CYRIUS-2026-0011's ws_recv_frame
#     payload) and lib/ws_server.cyr's five (ws_server_new, concat, digest, ws_server_send_close,
#     the recv message — 6.7.18 folded the recv buffer and its copy into it) -> rc 139 in its probe.
#     (6.7.19: the handshake's concat and digest are stack buffers and its one allocation is the
#     handle; sending the 101 before taking it fails the "sent the 101 with no handle" row, and
#     restoring a header copy fails the allocates-nothing row "allocated MORE". send_close's
#     payload is gone too: restoring it fails its allocates-nothing row.) (lib/ws.cyr's sender had a fourth,
#     its masked copy; 6.6.20 removed that allocation, and its two rows now pin that the sender
#     allocates nothing — restoring an alloc there fails them "allocated MORE".)
#   * 6.7.21: str_builder_putc_a / add_byte_a / add_json_str_a / add_json_cstr_a ignoring their grow's
#     -1 (writing into the full builder anyway) -> rc 1, "did not return its sentinel" at k=1 (and the
#     6.7.20 lib/, which has none of the four, does not compile: four reachable undefined fns)
#   * 6.7.21: str_join without its result-bytes check -> rc 139 at "str_join bytes" k=1 (the 6.7.20
#     str_join, through a builder it never checked, faults the same way: tests/tcyr/stdlib/
#     str_join_sized.tcyr exits 139 on that lib)
#   * every lib/ file at its pre-6.6.10 state   -> rc 139 at the first row
#   * 6.7.21: lib/chrono.cyr's iso8601 back to decoding through epoch_to_date (6.7.20's chrono.cyr)
#     -> rc 1, "iso8601 k=2: allocated MORE than its stated count" (the leaked alloc(48) is back)
#   * 6.7.19: lib/thread.cyr's thread_create back to an alloc()'d handle -> "allocated MORE" (its
#     row pins that it allocates nothing; the handle and slot block live in the stack mapping)
#   * 6.7.19: lib/regex.cyr's lazy-init memo back to three alloc()s (9bbe2b32f's regex.cyr) -> rc 1,
#     "regex_match k=3: allocated MORE than its stated count" (the first match takes the memo's
#     three allocations from the heap again; regex_survives_alloc_reset.tcyr is why it must not)
#   * 6.7.22: lib/regex.cyr's two save arrays back on alloc() (6.7.21's regex.cyr) -> rc 1,
#     "regex_match allocates nothing k=1: allocated MORE than its stated count"
# Linux x86_64 only (the harness is host-built); the static census covers the other targets.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: stdlib_alloc_refusal_sentinels: $CC missing"; exit 1; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: stdlib_alloc_refusal_sentinels: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT INT TERM
fail() { echo "FAIL: stdlib_alloc_refusal_sentinels: $*"; exit 1; }

mkdir -p "$W/fi"
cp -R "$ROOT/lib" "$W/fi/lib"
[ "$(grep -c '^fn alloc(size): i64 {$' "$ROOT/lib/alloc.cyr")" = "1" ] \
    || fail "lib/alloc.cyr no longer has exactly one 'fn alloc(size): i64 {' to wrap — update the fault-injection harness"
sed 's/^fn alloc(size): i64 {$/fn _fi_real_alloc(size): i64 {/' "$ROOT/lib/alloc.cyr" > "$W/fi/lib/alloc.cyr"
cat >> "$W/fi/lib/alloc.cyr" <<'CYR'

# ── gate-only fault injection (tests/gates/memory/stdlib_alloc_refusal_sentinels.sh) ──
var _fi_at = 0;      # armed: the _fi_at-th alloc from now returns 0; 0 = disarmed
var _fi_seen = 0;
fn alloc(size): i64 {
    if (_fi_at > 0) {
        _fi_seen = _fi_seen + 1;
        if (_fi_seen == _fi_at) { _fi_at = 0; return 0; }
    }
    return _fi_real_alloc(size);
}
fn _fi_arm(k): i64 { _fi_at = k; _fi_seen = 0; return 0; }
CYR

# The row helpers, shared by every probe (the ws client and server probes are separate
# translation units: the two stdlibs each declared the WS_* names until 6.7.12).
cat > "$W/fi/rows.cyr" <<'CYR'
var _rows = 0;

fn _bad(site, k, what): i64 {
    _fi_at = 0;
    syscall(1, 2, site, strlen(site));
    syscall(1, 2, " k=", 3);
    var d[8];
    store8(&d, 48 + k);
    syscall(1, 2, &d, 1);
    syscall(1, 2, ": ", 2);
    syscall(1, 2, what, strlen(what));
    syscall(1, 2, "\n", 1);
    syscall(60, 1);
    return 1;
}

# After a call under arm(k): `got` must be the sentinel AND the k-th alloc must have fired.
fn _refused(site, k, got, want): i64 {
    if (_fi_at != 0) { return _bad(site, k, "the k-th alloc was never reached (count is wrong)"); }
    if (got != want) { return _bad(site, k, "did not return its sentinel"); }
    _rows = _rows + 1;
    return 0;
}

# After a call under arm(count + 1): it must succeed and never reach the armed call.
fn _served(site, k, ok): i64 {
    if (_fi_at == 0) { return _bad(site, k, "allocated MORE than its stated count"); }
    _fi_at = 0;
    if (ok != 1) { return _bad(site, k, "failed with every allocation served"); }
    _rows = _rows + 1;
    return 0;
}

# Emit the probe's row count and exit 0 (the runner below parses "<n> rows").
fn _rows_done(): i64 {
    fmt_int(_rows);
    syscall(1, 1, " rows\n", 6);
    return 0;
}
CYR

cat > "$W/fi/probe.cyr" <<'CYR'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/fmt.cyr"
include "lib/chrono.cyr"
include "lib/boxed.cyr"
include "lib/cffi.cyr"
include "lib/trait.cyr"
include "lib/regex.cyr"
include "lib/sha1.cyr"
include "lib/thread.cyr"
include "lib/unicode/casefold.cyr"
include "lib/unicode/normalize.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
include "lib/http.cyr"
include "rows.cyr"

# A 200-byte message for sha1's multi-block row (static: arming must see sha1's allocations only).
var _fi_big[200];
# A thread body that does nothing (the thread_create row).
fn _fi_thr_body(a): i64 { return 0; }

# A builder whose 64-byte inline buffer is full, made before arming: its next grow is the next
# alloc (6.7.21's four non-aborting builder verbs).
fn _fi_full_sb(): i64 {
    var b = str_builder_new();
    str_builder_add_cstr(b, "0123456789012345678901234567890123456789012345678901234567890123");
    return b;
}

# 1 when the builder holds `n` bytes.
fn _fi_sb_len(b, n): i64 {
    if (load64(b + 8) == n) { return 1; }
    return 0;
}

# str_len, or -1 for a refused (0) result — a served row must not dereference a refusal.
fn _norm_len(s): i64 {
    if (s == 0) { return 0 - 1; }
    return str_len(s);
}

fn main(): i64 {
    alloc_init();
    var sb[64];

    _fi_arm(1); _refused("boxed_new", 1, boxed_new(1, 2), 0);
    _fi_arm(2); _served("boxed_new", 2, boxed_new(1, 2) != 0);
    _fi_arm(1); _refused("cffi_struct_new", 1, cffi_struct_new(), 0);
    _fi_arm(2); _served("cffi_struct_new", 2, cffi_struct_new() != 0);
    _fi_arm(1); _refused("dur_new", 1, dur_new(1, 2), 0);
    _fi_arm(2); _served("dur_new", 2, dur_new(1, 2) != 0);

    # epoch_to_date: the month table (first use only), then the result.
    _fi_arm(1); _refused("epoch_to_date/_chrono_init_mdays", 1, epoch_to_date(86400), 0);
    _fi_arm(2); _refused("epoch_to_date", 2, epoch_to_date(86400), 0);
    _fi_arm(3); _served("epoch_to_date", 3, epoch_to_date(86400) != 0);
    # iso8601 / dt_format: the result is their one allocation (the date decodes on the stack;
    # through 6.7.20 an epoch_to_date alloc(48) came first and leaked). CHANGELOG [6.7.21]
    _fi_arm(1); _refused("iso8601", 1, iso8601(86400), 0);
    _fi_arm(2); _served("iso8601", 2, iso8601(86400) != 0);
    _fi_arm(1); _refused("dt_format", 1, dt_format(86400000000000, "%Y"), 0);
    _fi_arm(2); _served("dt_format", 2, dt_format(86400000000000, "%Y") != 0);
    # The two parsers allocate nothing at all (an arm(1) they never reach).
    _fi_arm(1); _served("iso8601_parse", 1, iso8601_parse("1970-01-02T00:00:00Z") == 86400);
    _fi_arm(1); _served("dt_strptime", 1, dt_strptime("1970-01-02", "%Y-%m-%d") == 86400000000000);

    _fi_arm(1); _refused("trait_obj_new", 1, trait_obj_new(1, 2), 0);
    _fi_arm(2); _served("trait_obj_new", 2, trait_obj_new(1, 2) != 0);
    _fi_arm(1); _refused("display_vtable", 1, display_vtable(1, 2), 0);
    _fi_arm(1); _refused("default_vtable", 1, default_vtable(1), 0);
    _fi_arm(1); _refused("eq_vtable", 1, eq_vtable(1), 0);
    _fi_arm(1); _refused("from_vtable", 1, from_vtable(1), 0);
    _fi_arm(1); _refused("_int_to_string", 1, _int_to_string(42), 0);

    _fi_arm(1); _refused("str_lower_cstr", 1, str_lower_cstr("AbC"), 0);
    _fi_arm(2); _served("str_lower_cstr", 2, str_lower_cstr("AbC") != 0);
    _fi_arm(1); _refused("str_upper_cstr", 1, str_upper_cstr("AbC"), 0);
    var s = str_from("hello world");
    _fi_arm(1); _refused("str_cstr", 1, str_cstr(s), 0);
    _fi_arm(1); _refused("str_from_buf", 1, str_from_buf("abc", 3), 0);
    _fi_arm(1); _refused("str_cstr_from_buf", 1, str_cstr_from_buf("abc", 3), 0);
    _fi_arm(2); _served("str_cstr_from_buf", 2, str_cstr_from_buf("abc", 3) != 0);
    _fi_arm(1); _refused("str_glob", 1, str_glob(s, "h*"), 0);
    var wo = str_from("world");
    var th = str_from("there");
    _fi_arm(1); _refused("str_replace", 1, str_replace(s, wo, th), 0);
    # The four non-aborting builder verbs (6.7.21's a3): a full builder's grow refused returns -1
    # with the builder unchanged; served, the grow takes exactly one block.
    var da = default_alloc();
    var fb1 = _fi_full_sb();
    _fi_arm(1); _refused("str_builder_putc_a", 1, str_builder_putc_a(da, fb1, 120), 0 - 1);
    _fi_arm(2); _served("str_builder_putc_a", 2, _fi_sb_len(fb1, 64) + str_builder_putc_a(da, fb1, 120) == 1);
    var fb2 = _fi_full_sb();
    _fi_arm(1); _refused("str_builder_add_byte_a", 1, str_builder_add_byte_a(da, fb2, 120), 0 - 1);
    _fi_arm(2); _served("str_builder_add_byte_a", 2, _fi_sb_len(fb2, 64) + str_builder_add_byte_a(da, fb2, 120) == 1);
    var fb3 = _fi_full_sb();
    _fi_arm(1); _refused("str_builder_add_json_str_a", 1, str_builder_add_json_str_a(da, fb3, wo), 0 - 1);
    _fi_arm(2); _served("str_builder_add_json_str_a", 2, _fi_sb_len(fb3, 64) + str_builder_add_json_str_a(da, fb3, wo) == 1);
    var fb4 = _fi_full_sb();
    _fi_arm(1); _refused("str_builder_add_json_cstr_a", 1, str_builder_add_json_cstr_a(da, fb4, "x"), 0 - 1);
    _fi_arm(2); _served("str_builder_add_json_cstr_a", 2, _fi_sb_len(fb4, 64) + str_builder_add_json_cstr_a(da, fb4, "x") == 1);
    # str_join (6.7.21): exactly two blocks, the result's bytes and its header — it faulted on a
    # refused builder (garjan's case 4) before it was sized.
    var jp = vec_new();
    vec_push(jp, wo);
    vec_push(jp, th);
    _fi_arm(1); _refused("str_join bytes", 1, str_join(jp, s), 0);
    _fi_arm(2); _refused("str_join header", 2, str_join(jp, s), 0);
    _fi_arm(3); _served("str_join", 3, _norm_len(str_join(jp, s)) == 21);

    _fi_arm(1); _refused("regex_compile", 1, regex_compile("a+b"), 0);
    var re = regex_compile("a+b");
    if (re == 0) { return _bad("regex_compile", 0, "no NFA with every allocation served"); }
    # A match and a search allocate NOTHING (6.7.22): each run took two 160-byte save arrays, and a
    # search ran once from every start offset (bote's filing). They are on the stack.
    _fi_arm(1); _served("regex_match allocates nothing", 1, regex_match(re, "aab") == 1);
    _fi_arm(1); _served("regex_search allocates nothing", 1, regex_search(re, "xxaab") == 2);
    # The caller's-Allocator calls (6.7.22): a compile takes the program, and first a block for the
    # open groups of a pattern with more than 30 `(`; a search or match takes its scratch, -2 refused.
    var rda = default_alloc();
    var rcaps: i64[20];
    _fi_arm(1); _refused("regex_compile_a", 1, regex_compile_a(rda, "a+b", 0), 0);
    _fi_arm(2); _served("regex_compile_a", 2, regex_compile_a(rda, "a+b", 0) != 0);
    var rdeep = "(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:(?:a)))))))))))))))))))))))))))))))";
    _fi_arm(1); _refused("regex_compile_a deep groups", 1, regex_compile_a(rda, rdeep, 0), 0);
    _fi_arm(2); _refused("regex_compile_a deep program", 2, regex_compile_a(rda, rdeep, 0), 0);
    _fi_arm(3); _served("regex_compile_a deep", 3, regex_compile_a(rda, rdeep, 0) != 0);
    _fi_arm(1); _refused("regex_search_a", 1, regex_search_a(rda, re, "xxaab", 5, 0, &rcaps), 0 - 2);
    _fi_arm(2); _served("regex_search_a", 2, regex_search_a(rda, re, "xxaab", 5, 0, &rcaps) == 2);
    _fi_arm(1); _refused("regex_match_a", 1, regex_match_a(rda, re, "aab", 3, &rcaps), 0 - 2);
    _fi_arm(2); _served("regex_match_a", 2, regex_match_a(rda, re, "aab", 3, &rcaps) == 1);

    # sha1 allocates NOTHING (6.7.19): its padded copy and its schedule were heap buffers no
    # call freed; both are stack buffers now, so an armed first alloc must never be reached —
    # for a one-block and a multi-block message alike.
    var dig[24];
    _fi_arm(1); _served("sha1 allocates nothing (3 bytes)", 1, sha1("abc", 3, &dig) == 0);
    _fi_arm(1); _served("sha1 allocates nothing (200 bytes)", 1, sha1(&_fi_big, 200, &dig) == 0);

    _fi_arm(1); _refused("mutex_new", 1, mutex_new(), 0);
    _fi_arm(2); _served("mutex_new", 2, mutex_new() != 0);
    # chan_new takes nothing from the heap since 6.7.22: its one block is the freelist's, which
    # fl_fail_after refuses.
    _fi_arm(1);
    var ch1 = chan_new(4);
    _served("chan_new allocates nothing", 1, ch1 != 0);
    chan_free(ch1);
    fl_fail_after(0);
    var ch0 = chan_new(4);
    fl_fail_after(0 - 1);
    if (ch0 != 0) { return _bad("chan_new", 1, "did not return its sentinel for a refused block"); }
    _rows = _rows + 1;
    # thread_create allocates NOTHING (6.7.19): its handle and slot block are in the thread's own
    # stack mapping, out of alloc_reset()'s way. It had one alloc (the handle, k=1) and a second
    # (the slot block); restoring either fails this row "allocated MORE".
    _fi_arm(1);
    var thr = thread_create(&_fi_thr_body, 0);
    _served("thread_create allocates nothing", 1, thr != 0);
    if (thr != 0) { thread_join(thr); }
    _fi_arm(1); _refused("sigset_new", 1, sigset_new(), 0);
    _fi_arm(1); _refused("epoll_event_new", 1, epoll_event_new(1, 2), 0);
    _fi_arm(1); _refused("timerspec_new", 1, timerspec_new(1, 2), 0);

    var u = str_from("Hello");
    # The case maps allocate the output and its Str header — the decoded code point is a stack
    # word since 6.7.21 (it was an alloc(8) per call, the k=2 refusal here until then).
    _fi_arm(1); _refused("str_lower_unicode buf", 1, str_lower_unicode(u), 0);
    _fi_arm(2); _refused("str_lower_unicode str_new", 2, str_lower_unicode(u), 0);
    _fi_arm(3); _served("str_lower_unicode allocates no code-point slot", 3, _norm_len(str_lower_unicode(u)) == 5);
    _fi_arm(1); _refused("str_upper_unicode buf", 1, str_upper_unicode(u), 0);
    _fi_arm(2); _refused("str_upper_unicode str_new", 2, str_upper_unicode(u), 0);
    _fi_arm(3); _served("str_upper_unicode allocates no code-point slot", 3, _norm_len(str_upper_unicode(u)) == 5);
    # str_normalize allocates exactly two blocks — the text and the Str header — for every form,
    # however deep a decomposition nests: the walk's step buffer, the decoded code point and a
    # segment of up to 32 code points are on the stack (6.7.21 / 6.7.22; it took a decomposition
    # buffer, and before 6.7.21 a heap step buffer per code point and per nested step). 'H' does
    # not decompose; U+00E9 nests (e, U+0301) in both forms.
    _fi_arm(1); _refused("str_normalize text", 1, str_normalize(u, NFC), 0);
    _fi_arm(2); _refused("str_normalize str_new", 2, str_normalize(u, NFC), 0);
    _fi_arm(3); _served("str_normalize NFC allocates no buffer for the walk", 3, _norm_len(str_normalize(u, NFC)) == 5);
    _fi_arm(3); _served("str_normalize NFKD allocates no buffer for the walk", 3, _norm_len(str_normalize(u, NFKD)) == 5);
    var eb[8];
    store8(&eb, 0xC3);
    store8(&eb + 1, 0xA9);
    var ea = str_new(&eb, 2);
    _fi_arm(1); _refused("str_normalize U+00E9 text", 1, str_normalize(ea, NFD), 0);
    _fi_arm(2); _refused("str_normalize U+00E9 str_new", 2, str_normalize(ea, NFD), 0);
    _fi_arm(3); _served("str_normalize U+00E9 NFD: no buffer at any depth", 3, _norm_len(str_normalize(ea, NFD)) == 3);
    _fi_arm(3); _served("str_normalize U+00E9 NFKD: no buffer at any depth", 3, _norm_len(str_normalize(ea, NFKD)) == 3);
    _fi_arm(3); _served("str_normalize U+00E9 NFC", 3, _norm_len(str_normalize(ea, NFC)) == 2);
    # A segment of more than 32 code points (x and 40 marks) takes a block of its own, first.
    var mb[96];
    store8(&mb, 120);
    var mi = 0;
    while (mi < 40) { store8(&mb + 1 + mi * 2, 0xCC); store8(&mb + 2 + mi * 2, 0x81); mi = mi + 1; }
    var ms = str_new(&mb, 81);
    _fi_arm(1); _refused("str_normalize long segment", 1, str_normalize(ms, NFC), 0);
    _fi_arm(2); _refused("str_normalize long segment text", 2, str_normalize(ms, NFC), 0);
    _fi_arm(3); _refused("str_normalize long segment str_new", 3, str_normalize(ms, NFC), 0);
    _fi_arm(4); _served("str_normalize long segment", 4, _norm_len(str_normalize(ms, NFC)) == 81);
    # str_eq_normalized: two blocks for each side; a refused one is "not equal".
    _fi_arm(1); _refused("str_eq_normalized a text", 1, str_eq_normalized(u, u, NFC), 0);
    _fi_arm(2); _refused("str_eq_normalized a str_new", 2, str_eq_normalized(u, u, NFC), 0);
    _fi_arm(3); _refused("str_eq_normalized b text", 3, str_eq_normalized(u, u, NFC), 0);
    _fi_arm(4); _refused("str_eq_normalized b str_new", 4, str_eq_normalized(u, u, NFC), 0);
    _fi_arm(5); _served("str_eq_normalized", 5, str_eq_normalized(u, u, NFC));

    _fi_arm(1); _refused("_http_parse_url result", 1, _http_parse_url("http://h/p"), 0);
    _fi_arm(2); _refused("_http_parse_url host", 2, _http_parse_url("http://h/p"), 0);
    _fi_arm(1); _refused("_http_build_request", 1, _http_build_request("GET", "h", 80, "/"), 0);
    _fi_arm(1); _refused("_http_parse_response", 1, _http_parse_response("HTTP/1.1 200 OK\r\n\r\n", 19), 0);
    # http_get on an empty host: parse_url allocates its result then refuses, and the error
    # response is the SECOND allocation.
    _fi_arm(2); _refused("http_get (bad-url response)", 2, http_get("http://"), 0);

    return _rows_done();
}
var ec = main();
syscall(60, ec);
CYR


# ── the WebSocket client (lib/ws.cyr) — CYRIUS-2026-0011's "the allocation is checked" half ──
# Frames come from a FILE in the probe's cwd, as ws_recv_frame_short_reads.tcyr does, so no
# socket is needed. ⚠ THE REFUSED-PAYLOAD ROW USES A ZERO-LENGTH FRAME ON PURPOSE: for a non-empty
# frame an unchecked alloc would read into address 0, get EFAULT, and close the connection — the
# right answer by accident. With plen = 0 nothing is read, so without the check the reader stores
# the NUL terminator at address 0 (rc 139).
cat > "$W/fi/ws_probe.cyr" <<'CYR'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/fmt.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
include "lib/bayan.cyr"
include "lib/ws.cyr"
include "rows.cyr"

# A ws handle (state OPEN) reading one unmasked FIN|TEXT frame of `n` <= 3 bytes ("abc").
# O_WRONLY|O_CREAT|O_TRUNC = 577. Allocates (ws_new) — call it BEFORE arming.
fn _frame_ws(n): i64 {
    var fb[8];
    store8(&fb, 0x81);
    store8(&fb + 1, n);
    memcpy(&fb + 2, "abc", 3);
    var wfd = sys_open("wsframe.bin", 577, 420);
    sys_write(wfd, &fb, 2 + n);
    sys_close(wfd);
    var ws = ws_new(sys_open("wsframe.bin", 0, 0));
    store64(ws + 8, WS_OPEN);
    return ws;
}

# The same handle reading "ab" + "c", one message in two frames.
fn _parts_ws(): i64 {
    var wfd = sys_open("wsparts.bin", 577, 420);
    sys_write(wfd, "\x01\x02ab\x80\x01c", 7);
    sys_close(wfd);
    var ws = ws_new(sys_open("wsparts.bin", 0, 0));
    store64(ws + 8, WS_OPEN);
    return ws;
}

# 1 iff ws_recv_frame refused the frame the documented way: 0, len_out 0, connection CLOSED.
fn _recv_refused(ws): i64 {
    var op[8];
    var ln[8];
    store64(&ln, 99);
    var p = ws_recv_frame(ws, &op, &ln);
    if (p != 0) { return 0; }
    if (load64(&ln) != 0) { return 0; }
    if (ws_state(ws) != WS_CLOSED) { return 0; }
    return 1;
}

# 1 iff ws_recv_frame returned the n-byte payload with the connection still OPEN.
fn _recv_served(ws, n): i64 {
    var op[8];
    var ln[8];
    var p = ws_recv_frame(ws, &op, &ln);
    if (p == 0) { return 0; }
    if (load64(&ln) != n) { return 0; }
    if (ws_state(ws) != WS_OPEN) { return 0; }
    return 1;
}

# A socketpair with a 101 (129 bytes, the answer to RFC 6455's sample nonce, which _hs_connect gives the
# client) and the frame FIN|TEXT "hi" queued on its server end. Returns the client end (sv[0]); the
# server end is sv[4]. Allocates nothing.
var _HS_101 = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=\r\n\r\n\x81\x02hi";
fn _hs_pair(sv): i64 {
    syscall(53, 1, 1, 0, sv);                    # socketpair(AF_UNIX, SOCK_STREAM)
    syscall(1, load32(sv + 4), _HS_101, 133);
    return load32(sv);
}
fn _hs_connect(sv): i64 { return _ws_connect_key(_hs_pair(sv), "/p", "h", "the sample nonce"); }

# ws_connect's state, or -1 when it returned no handle.
fn _connect_state(r): i64 {
    if (r == 0) { return 0 - 1; }
    return ws_state(r);
}

fn main(): i64 {
    alloc_init();
    var key = "dGhlIHNhbXBsZSBub25jZQ==";

    _fi_arm(1); _refused("ws_new", 1, ws_new(3), 0);
    _fi_arm(2); _served("ws_new", 2, ws_new(3) != 0);

    # the request buffer sized from its inputs. (6.8.3: the key and the accept value are stack buffers;
    # the key was a heap one, taken first.)
    _fi_arm(1); _refused("_ws_handshake_request buf", 1, _ws_handshake_request("/p", "h", key), 0);
    _fi_arm(2); _served("_ws_handshake_request", 2, _ws_handshake_request("/p", "h", key) != 0);
    # ws_connect: no handle at all, or a CLOSED one when the request could not be built (fd -1:
    # the refusal must come before any I/O)
    _fi_arm(1); _refused("ws_connect ws_new", 1, ws_connect(0 - 1, "/p", "h"), 0);
    _fi_arm(2); _refused("ws_connect request buf", 2, _connect_state(ws_connect(0 - 1, "/p", "h")), WS_CLOSED);

    # 6.7.18 (audit finding 19): bytes the server sent past the 101's header block are kept in a
    # buffer of their own (k=3, after ws_new and the request) — a refused one is a CLOSED
    # handle, never a copy into address 0. A socketpair: the 101 and a frame are queued first.
    var sp[8];
    _fi_arm(3); _refused("ws_connect pending bytes", 3, _connect_state(_hs_connect(&sp)), WS_CLOSED);
    var wc = 0;
    _fi_arm(4); wc = _hs_connect(&sp);
    _served("ws_connect pending bytes", 4, _connect_state(wc) == WS_OPEN);
    _fi_arm(2);
    var hi = ws_recv(wc);
    _served("ws_recv of the kept frame", 2, hi != 0 && streq(hi, "hi") == 1);

    # the sender allocates NOTHING (6.6.20): its masked copy was an alloc(len) taken after the
    # header was sent — refused for len > 0 it left a header with no payload, and alloc(0) made
    # every empty frame report -1. It is a stack buffer now, so an armed first alloc must never
    # be reached, for a payload frame and an empty one alike.
    var ow = ws_new(sys_open("wsout.bin", 577, 420));
    store64(ow + 8, WS_OPEN);
    _fi_arm(1); _served("_ws_send_frame allocates nothing (2-byte frame)", 1, ws_send_text(ow, "hi") == 2);
    _fi_arm(1); _served("_ws_send_frame allocates nothing (ws_ping)", 1, ws_ping(ow) == 0);

    # CYRIUS-2026-0011: the payload allocation (zero-length frame — see the note above this probe)
    var w0 = _frame_ws(0);
    _fi_arm(1); _refused("ws_recv_frame payload (empty frame)", 1, _recv_refused(w0), 1);
    var w3 = _frame_ws(3);
    _fi_arm(1); _refused("ws_recv_frame payload (3 bytes)", 1, _recv_refused(w3), 1);
    var w0b = _frame_ws(0);
    _fi_arm(2); _served("ws_recv_frame (empty frame)", 2, _recv_served(w0b, 0));
    var w3b = _frame_ws(3);
    _fi_arm(2); _served("ws_recv_frame (3 bytes)", 2, _recv_served(w3b, 3));

    # 6.8.3: a message in parts takes ONE alloc, for the whole (its parts are gathered in a freelist block)
    var wp = _parts_ws();
    _fi_arm(1); _refused("ws_recv message in parts", 1, ws_recv(wp), 0);
    if (ws_state(wp) != WS_CLOSED) { return _bad("ws_recv message in parts", 1, "left the connection OPEN"); }
    var wpb = _parts_ws();
    _fi_arm(2);
    var abc = ws_recv(wpb);
    _served("ws_recv message in parts", 2, abc != 0 && streq(abc, "abc") == 1);
    return _rows_done();
}
var ec = main();
syscall(60, ec);
CYR

# ── the WebSocket server (lib/ws_server.cyr) ──
# The handshake runs on a real upgrade request through lib/sandhi.cyr's real header reader (since
# 6.6.19 R2 lib/ws_server.cyr includes it itself). ⛔ 6.7.19 (bote's filing): its ONE allocation
# is the handle. It made eight until then — the four header copies (k=1..4), the concatenation,
# the digest and sha1's two — every one kept, a refused upgrade's included; the headers are
# judged in place now and the scratch is on the stack. The handle is taken BEFORE the 101 is
# sent, so a refused one (k=1) sends nothing: the row checks that the output file did not grow.
# ⚠ ws_server_recv's two rows cover both payload shapes: an unchecked message allocation is
# written through by the payload read for a non-empty frame and by the NUL store for an empty one.
cat > "$W/fi/wss_probe.cyr" <<'CYR'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/fmt.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
include "lib/bayan.cyr"
include "lib/ws_server.cyr"

var _WSS_REQ = "GET / HTTP/1.1\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n";
fn _wss_hs(fd): i64 { return ws_server_handshake(fd, _WSS_REQ, strlen(_WSS_REQ)); }
var _WSS_BAD = "GET / HTTP/1.1\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 8\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n";
fn _wss_bad(fd): i64 { return ws_server_handshake(fd, _WSS_BAD, strlen(_WSS_BAD)); }
include "rows.cyr"

# A server handle reading one FIN|TEXT frame of `n` <= 3 bytes, masked with a zero key. Allocates —
# call it BEFORE arming.
fn _frame_wss(n): i64 {
    var fb[16];
    memset(&fb, 0, 16);
    store8(&fb, 0x81);
    store8(&fb + 1, 0x80 | n);
    memcpy(&fb + 6, "abc", 3);
    var wfd = sys_open("wssframe.bin", 577, 420);
    sys_write(wfd, &fb, 6 + n);
    sys_close(wfd);
    return ws_server_new(sys_open("wssframe.bin", 0, 0));
}

# A server handle reading "ab" + "c", one message in two frames, each masked with a zero key.
fn _parts_wss(): i64 {
    var wfd = sys_open("wssparts.bin", 577, 420);
    sys_write(wfd, "\x01\x82\x00\x00\x00\x00ab\x80\x81\x00\x00\x00\x00c", 15);
    sys_close(wfd);
    return ws_server_new(sys_open("wssparts.bin", 0, 0));
}

fn main(): i64 {
    alloc_init();
    var ofd = sys_open("wssout.bin", 577, 420);

    _fi_arm(1); _refused("ws_server_new", 1, ws_server_new(ofd), 0);
    _fi_arm(2); _served("ws_server_new", 2, ws_server_new(ofd) != 0);

    var at0 = sys_lseek(ofd, 0, 1);
    _fi_arm(1); _refused("ws_server_handshake handle", 1, _wss_hs(ofd), 0);
    if (sys_lseek(ofd, 0, 1) != at0) { return _bad("ws_server_handshake handle", 1, "sent the 101 with no handle to return"); }
    _fi_arm(2); _served("ws_server_handshake", 2, _wss_hs(ofd) != 0);
    if (sys_lseek(ofd, 0, 1) - at0 != 129) { return _bad("ws_server_handshake", 2, "did not send the 129-byte 101"); }
    _fi_arm(1); _served("ws_server_handshake: a refused upgrade allocates nothing", 1, _wss_bad(ofd) == 0);

    # ws_server_send_close allocates NOTHING (6.7.19): its code + reason copy was a heap buffer
    # every close kept; the code goes from its stack and the reason from where it lies, one frame
    # of 2 + 2 + 3 bytes.
    var ws = ws_server_new(ofd);
    var at1 = sys_lseek(ofd, 0, 1);
    _fi_arm(1); _served("ws_server_send_close allocates nothing", 1, ws_server_send_close(ws, 1000, "bye") == 0);
    if (sys_lseek(ofd, 0, 1) - at1 != 7) { return _bad("ws_server_send_close", 1, "did not send its 7-byte frame"); }

    # one allocation per data frame: the message it returns, read straight into (6.7.18,
    # CYRIUS-2026-0043 — the lazy process-global 1 MiB buffer and the copy out of it are gone)
    var r0 = _frame_wss(0);
    _fi_arm(1); _refused("ws_server_recv message (empty frame)", 1, ws_server_recv(r0), 0);
    var r3 = _frame_wss(3);
    _fi_arm(1); _refused("ws_server_recv message (3 bytes)", 1, ws_server_recv(r3), 0);
    var r3b = _frame_wss(3);
    _fi_arm(2); _served("ws_server_recv", 2, ws_server_recv(r3b) != 0);
    # 6.8.3: a message in parts takes ONE alloc, for the whole
    var rp = _parts_wss();
    _fi_arm(1); _refused("ws_server_recv message in parts", 1, ws_server_recv(rp), 0);
    var rpb = _parts_wss();
    _fi_arm(2);
    var abc = ws_server_recv(rpb);
    _served("ws_server_recv message in parts", 2, abc != 0 && streq(abc, "abc") == 1);
    return _rows_done();
}
var ec = main();
syscall(60, ec);
CYR

# ── the HTTP client's whole call (lib/http.cyr http_get_r), 6.7.18 ──
# A forked child serves a canned 200 on a loopback listener, one connection per request, so its
# own allocations never touch this process's count. http_get_r's allocations, in order: the URL
# struct and its host copy (k=1, 2), the request (k=3), the 64 KiB receive buffer (k=4) and the
# response struct (k=5). Until 6.7.18 a refused response struct was read through (load64(0):
# SIGSEGV) — k=5 is the row for that; and _http_prepare's two results went through a 16-byte heap
# slot each call (one more allocation, its own refusal path), on the stack since the 6.7.18 lib
# review (_http_fetch).
cat > "$W/fi/http_probe.cyr" <<'CYR'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/tagged.cyr"
include "lib/net.cyr"
include "lib/http.cyr"
include "rows.cyr"

# A listener on 127.0.0.1 and a forked child answering `n` connections with a canned 200, each
# after reading its request. Returns the port; the child's pid is at pid_out.
fn _hp_serve(n, pid_out): i64 {
    var lt, lfd = tcp_socket();
    var bt, bv = sock_bind(lfd, INADDR_LOOPBACK(), 0);
    var st, sv = sock_listen(lfd, 16);
    var sa[16];
    var sl[8];
    store64(&sl, 16);
    sys_getsockname(lfd, &sa, &sl);
    var port = ((load8(&sa + 2) & 0xFF) << 8) | (load8(&sa + 3) & 0xFF);
    var pid = sys_fork();
    if (pid == 0) {
        # The child must never outlive a probe that died: it lets go of the gate's output pipe
        # (whose reader waits for every writer) and gives up after 10 s with no connection.
        sys_close(1);
        sys_close(2);
        sock_set_recv_timeout(lfd, 10, 0);
        var i = 0;
        var rq[2048];
        while (i < n) {
            var at, afd = sock_accept(lfd);
            if (is_err_result(at) == 1) { sys_exit(0); }
            if (is_err_result(at) == 0) {
                var got = 0;
                var done = 0;
                while (done == 0 && got < 2000) {
                    var r = _net_os_recv(afd, &rq + got, 2000 - got);
                    if (r <= 0) { done = 1; }
                    else {
                        got = got + r;
                        if (got >= 4 && memeq(&rq + got - 4, "\r\n\r\n", 4) == 1) { done = 1; }
                    }
                }
                sock_send_all(afd, "HTTP/1.0 200 OK\r\n\r\nhi", 21);
                sock_close(afd);
            }
            i = i + 1;
        }
        sys_exit(0);
    }
    sock_close(lfd);
    store64(pid_out, pid);
    return port;
}

fn main(): i64 {
    alloc_init();
    var pid[8];
    var port = _hp_serve(8, &pid);
    var url = alloc(64);
    memset(url, 0, 64);
    memcpy(url, "http://127.0.0.1:", 17);
    var e = fmt_int_buf(port, url + 17);
    memcpy(url + 17 + e, "/", 1);

    var k = 1;
    while (k <= 3) {
        _fi_arm(k);
        var t0, v0 = http_get_r(url);
        _refused("http_get_r url / request", k, is_err_result(t0), 1);
        k = k + 1;
    }
    _fi_arm(4);
    var t5, v5 = http_get_r(url);
    _refused("http_get_r receive buffer", 4, is_err_result(t5) == 1 && v5 == HttpOther, 1);
    _fi_arm(5);
    var t6, v6 = http_get_r(url);
    _refused("http_get_r response struct", 5, is_err_result(t6) == 1 && v6 == HttpOther, 1);
    _fi_arm(6);
    var t7, v7 = http_get_r(url);
    _served("http_get_r", 6, is_err_result(t7) == 0 && http_status(v7) == 200);
    var srv = load64(&pid);
    if (srv > 1) { sys_kill(srv, 9); sys_waitpid(srv, 0, 0); }   # a refused fork's -1 is every process
    return _rows_done();
}
var ec = main();
syscall(60, ec);
CYR

# Compile and run one probe from $W/fi; leaves its row count in $_n (fails the gate on anything
# else). Called directly, never in $(...), so a `fail` inside it ends the gate AND is printed.
_run_probe() {
    _p=$1
    rc=0
    ( cd "$W/fi" && "$CC" < "$_p.cyr" > "$W/$_p" 2> "$W/$_p.err" ) || rc=$?
    [ "$rc" = 0 ] && [ -s "$W/$_p" ] || { { grep -m5 'error' "$W/$_p.err" || true; } | sed 's/^/      /'; fail "the fault-injection $_p did not compile (rc $rc)"; }
    chmod +x "$W/$_p"
    rc=0
    _out=$(cd "$W" && "./$_p" 2> "$W/$_p.run.err") || rc=$?
    if [ "$rc" != 0 ]; then
        sed 's/^/      /' "$W/$_p.run.err" | head -5
        fail "$_p exited $rc — a refused allocation was written through (139 = SIGSEGV) or returned the wrong value"
    fi
    _n=$(printf '%s\n' "$_out" | sed -n 's/^\([0-9][0-9]*\) rows$/\1/p' | tail -1)
    [ -n "$_n" ] || fail "$_p printed no row count — it did not run to the end"
}
_run_probe probe; n=$_n
[ "$n" -ge 78 ] || fail "only $n rows ran in probe (floor 78; 75 until 6.7.21's sized str_join added three; 67 until 6.7.21 gave the four non-aborting builder verbs a refused and a served row each; 65 until 6.7.21 gave the two case maps an allocates-no-code-point-slot row each; 67 until 6.7.19 turned sha1's three rows into two allocates-nothing rows and moved regex's three lazy-init buffers off the heap, 63 until 6.7.19's str_cstr_from_buf added two) — the probe is not exercising the sites it names"
_run_probe ws_probe; nw=$_n
[ "$nw" -ge 17 ] || fail "only $nw rows ran in ws_probe (floor 17; 12 until 6.7.18 added the three pending-bytes rows, 15 until 6.8.3 joined a message's parts)"
_run_probe wss_probe; ns=$_n
[ "$ns" -ge 11 ] || fail "only $ns rows ran in wss_probe (floor 11; 6.7.19's handshake allocates its handle only — its six refusal rows became two rows and an allocates-nothing row — and send_close nothing, its two rows one)"
_run_probe http_probe; nh=$_n
[ "$nh" -ge 6 ] || fail "only $nh rows ran in http_probe (floor 6)"
echo "PASS: stdlib_alloc_refusal_sentinels ($n + $nw ws + $ns ws_server + $nh http rows: every refused alloc returned its sentinel, every count exact)"
