#!/bin/sh
# tests/gates/memory/lib_buffers_sized_by_const.sh — 6.7.6 (Break 1, lane H)
#
# EVERY FIXED BUFFER IN CYRIUS'S OWN lib/ THAT A NAMED BOUND GOVERNS IS SIZED BY THAT BOUND.
#
# THE SHAPE. Until 6.7.2 an array size had to be a literal, so a buffer and the bound that
# governs what is written into it were two copies of one number: `_LOG_LINE_MAX = 511` beside
# `var buf[512]` (the CYRIUS-2026-0013 site), `TLS_RECORD_MAX_PLAINTEXT` beside `ptbuf[16385]`
# (whose comment said "array size must be a literal"), `TLS_HKDF_LABEL_BUF_LEN` beside
# `infobuf[512]`. A hand-kept copy drifts, and a buffer that drifts below its bound is a stack
# overflow. 6.7.2 made an array size a const context, so since 6.7.6 each of these buffers is
# sized BY its bound: a private bound is a `const`; a public one keeps its `var` for the API
# and is initialised from a `const _NAME` twin (`const _X = N; var X = _X;`), which sizes the
# buffer. (The TLOCAL_MAX_SLOTS family is pinned by tls_window_matches_max_slots.sh.)
#
# 6.7.9 (issues/archived/2026-10-08-lib-literal-bounds-and-writable-public-bounds.md) closed what 6.7.6 left:
# the agnos env blob's 1024 (now `_SPAWN_ENV_MAX`, with the public `SPAWN_ENV_MAX` twin), regex's
# two split tables and their guards (`_RE_MAX_SPLITS`; since 6.7.22 the tables are gone and the bound
# sizes nothing), two top-level arrays declared 8x their
# size (a bare top-level `var x[N]` is N SLOTS: `_fl_heads[72]` was 576 B for 9 heads,
# `_dynlib_registry[256]` 2,048 B for 256 B; 6.8.1's list replaced it), the async kill-task ctx words hard-coded after the
# 40-byte kill state (now named from `_PROC_KILL_STATE`), and — axis 6 — the 6.7.6 split's own
# hazard: the public var a const twin initialises still DROVE loops, caps, strides and allocations
# over the const-sized storage (`TLOCAL_MAX_SLOTS`, `TLS_REG_MAX`, `SPAWN_ARGV_MAX`, `KEV_SIZE`),
# so a program that wrote the var ran them off the end. The literal swaps are byte-identical on
# x86, aarch64, x86-Mach-O, arm64-Mach-O, PE, agnos and cx (100 modules / tests per target).
#
# Proven at the change: with each public var kept literal and each private const kept a var
# (a control copy of lib/), the probe build of every touched module was BYTE-IDENTICAL to
# 6.7.5's on x86, x86-Mach-O, arm64-Mach-O, PE, agnos, aarch64 and cx — every size is the same
# number it was, now written once.
#
# AXES
#   1  every row's declaration is present the stated number of times (a literal-sized copy,
#      a renamed buffer or a dropped const reads RED by name)
#   2  every private bound is a `const` and no `var` of its name is left
#   3  every public bound's var is initialised from its `const _NAME` twin, not a literal
#   4  no cyrius-own lib file still says an array size "must be a literal" (the stale claim
#      that kept these copies alive)
#   5  anti-vacuous floor: the rows above matched >= 40 declarations
#   6  (6.7.9) a public var with a const twin is never READ in cyrius's own lib/ — every loop,
#      cap, stride and allocation reads the const; the var only tells a caller the value. The
#      twin set is DERIVED (every `var X = _X;`). 6.7.12: the TLS stack's twins are held too —
#      their exemption ended with their fix (issues/2026-10-11-tls-public-bound-vars-drive-const-
#      storage.md: every read in lib/tls_native*.cyr and lib/tls.cyr reads `_X`). 6.7.14: the 15th,
#      TLS_SHA256_CTX_LEN, a literal var until then, with its `_TLS_SHA256_CTX_LEN` twin (issues/2026-10-15-
#      tls-sha256-ctx-len-literal-var-drives-transcript-clone.md). 6.8.4: a public var initialised from a const of
#      ANOTHER name is RED: `var CHAN_SIZE = _CHAN_MTX;` was no twin to the derivation, so a read of it passed
#   7  (6.7.9) no literal left beside a named bound: no literal-sized agnos env blob, no literal
#      ctx offset at or past the kill state in the async kill tasks
#
# MUTATION LEDGER (6.7.6, each run in a scratch copy of the tree, each RED):
#   log.cyr one `var buf[_LOG_LINE_MAX + 1]` back to `var buf[512]`          -> axis 1
#   tls_native_hs13.cyr ptbuf back to `[16385]`                               -> axis 1
#   tls_native.cyr `var TLS_RECORD_MAX_PLAINTEXT = 16384;`                    -> axis 3
#   math.cyr `const _F64P_DEC_CAP` back to `var`                              -> axis 2
#   process_agnos.cyr one argv blob back to `var b[1024]`                     -> axis 1
#   keysched's "(array size must be a literal)" comment restored              -> axis 4
# MUTATION LEDGER (6.7.9, each in a scratch copy, each RED naming its site):
#   thread_local.cyr thread_local_alloc back to `s >= TLOCAL_MAX_SLOTS`        -> axis 6
#   thread_agnos.cyr one save loop back to `i < TLOCAL_MAX_SLOTS`              -> axis 6
#   thread_macos.cyr the worker block back to `alloc(TLOCAL_MAX_SLOTS * 8)`    -> axis 6
#   thread_local.cyr one registry scan back to `i < TLS_REG_MAX`               -> axis 6
#   async_agnos.cyr the argv cap back to SPAWN_ARGV_MAX                        -> axis 6
#   async_macos.cyr the kevent stride back to `ei * KEV_SIZE`                  -> axis 6
#   a new `var FOO_MAX = _FOO_MAX;` read in a loop                             -> axis 6 (derived)
#   regression_agnos.cyr one env blob back to `var e[1024]`                    -> axes 1 + 7
#   regex.cyr the second guard back to `sn2 >= 64`                             -> axis 1
#   freelist.cyr back to `var _fl_heads[72];`                                  -> axis 1
#   dynlib.cyr a closed handle unmapped at 4096, whatever its path's length      -> axis 1 (6.8.1)
#   async.cyr `_proc_kill_finish(ctx, ctx + 40)`                               -> axis 7
#   async_macos.cyr `alloc_via(load64(rt + 32), 72)`                           -> axes 1 + 7
#   syscalls_x86_64_agnos.cyr sys_spawn_argv's check back to `> SPAWN_ARGV_MAX`  -> axis 6
# MUTATION LEDGER (6.7.12, the TLS twins, each in the tree, each RED naming its site):
#   tls_native_hs12.cyr one seed copy back to `memcpy(&seed, client_random, TLS12_RANDOM_LEN)` -> axis 6
#   tls_native_lowlevel.cyr the clone copy back to `TLS_SHA384_CTX_LEN`                        -> axis 6
#   tls.cyr tls_write's clamp back to `TLS_RECORD_MAX_PLAINTEXT`                                -> axis 6
# MUTATION LEDGER (6.7.14, in the tree, each RED naming its site):
#   tls_native_lowlevel.cyr the SHA-256 clone copy back to `TLS_SHA256_CTX_LEN`                 -> axis 6
#   tls_native_lowlevel.cyr `var TLS_SHA256_CTX_LEN = 144;` (the twin undone)                  -> axes 3 + 6 (floor)
# MUTATION LEDGER (6.7.18, the lib review, in the tree, each RED naming its site):
#   pam.cyr as 6.7.18 opened it (`var PAM_MAX_PASSWORD = 512;`, `pbuf[520]`, `memset(&pbuf, 0, 520)`) -> axes 1 + 3
#   pam.cyr the length check back to `plen > PAM_MAX_PASSWORD`                                  -> axes 1 + 6
#   tls_native_hs12.cyr as the tls lane left it (`secret var kb_b[96]`, `kb_len > 96`)           -> axes 1 + 2
# MUTATION LEDGER (6.7.21, P2a's normalize step buffers, in the tree, each RED naming its site):
#   unicode/normalize.cyr the compat step buffer written out as `var step_buf[144];`            -> axis 1
#   unicode/normalize.cyr `var _UC_CANON_MAX_CPS = 3;`                                          -> axis 2
#   (6.7.22: one walk covers both decompositions, so the canonical step buffer and its const are gone)
# MUTATION LEDGER (6.7.22, P4's segment buffer, in the tree, each RED naming its site):
#   unicode/normalize.cyr `var seg: i64[32];`                                                  -> axis 1
#   unicode/normalize.cyr the cap back to `store64(&st + _UC_ST_CAP, 32);`                      -> axis 1
#   unicode/normalize.cyr `var _UC_SEG_CPS = 32;`                                               -> axis 2
#   unicode/normalize.cyr `var _UC_ST_SIZE = 72;`                                               -> axis 2
#   regex.cyr `var _RE_FRAMES = 32;` (regex_compile_a's stack of open groups)                   -> axis 2
# MUTATION LEDGER (6.7.22, the large-block cache, in a scratch copy, each RED naming its site):
#   freelist.cyr back to `var _fl_big: i64[73];`                                                -> axis 1
#   freelist.cyr `var _FL_BIG_PAGES = 72;`                                                      -> axis 2
# MUTATION LEDGER (6.8.1, the process-tree lists, in the tree, RED naming its site):
#   regression.cyr `var _REGRESSION_TREE_CAP = 4096;`                                            -> axis 2
# mutant: twin_read_in_lib lib/thread_chan.cyr _chan_new_rt "ch + _CHAN_SIZE" => "ch + CHAN_SIZE" -> "CHAN_SIZE: read inside lib/"
# mutant: twin_named_otherwise lib/thread.cyr - "var CHAN_SIZE = _CHAN_SIZE;" => "var CHAN_SIZE = _CHAN_HDR;" -> "CHAN_SIZE mirrors _CHAN_HDR"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
NAME=lib_buffers_sized_by_const
FAILS=0
MATCHED=0
_fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }
_ok() { echo "  ok: $1"; }

# need FILE COUNT ERE WHAT — the ERE must match exactly COUNT lines of FILE.
need() {
    [ -f "$1" ] || { _fail "$1: missing — the gate is blind, not the code clean"; return; }
    n=$(grep -cE "$3" "$1")
    if [ "$n" -eq "$2" ]; then MATCHED=$((MATCHED + n)); _ok "$1: $4 ($n)"
    else _fail "$1: $4 — expected $2 line(s) matching /$3/, found $n"; fi
}

echo "axis 1 — each buffer is sized by its bound:"
need lib/log.cyr 2 'var buf\[_LOG_LINE_MAX \+ 1\];' "the two line scratches hold _LOG_LINE_MAX + NUL"
need lib/math.cyr 1 'var dg\[_F64P_DEC_CAP\];' "the exact-decimal digits"
need lib/math.cyr 1 'var tmp\[_F64P_DEC_CAP \+ 32\];' "the decimal shift scratch"
need lib/process.cyr 1 'var ks\[_PROC_KILL_STATE\];' "the blocking kill's state"
need lib/thread_win.cyr 1 '^var _chan_wp_keep: i64\[_chan_wp_cap\];' "the idle wait-port pool"
need lib/process_win.cyr 1 '^var _win_job_tab\[_WIN_JOB_SLOTS \* 2\];' "the job table: two words a slot"
need lib/async_macos.cyr 1 'var ch\[_KEV_SIZE\];' "the one-kevent buffer"
need lib/async_macos.cyr 1 'var evb\[_KEV_BATCH \* _KEV_SIZE\];' "the poll's event batch"
need lib/async_macos.cyr 1 'sys_kevent\(load64\(rt\), 0, 0, &evb, _KEV_BATCH, tsp\);' "the poll asks for the batch it sized"
need lib/tls_native_hs13.cyr 1 'var ptbuf\[_TLS_RECORD_MAX_PLAINTEXT \+ 1\];' "the TLS 1.3 seal's plaintext + inner type"
need lib/tls_native_keysched.cyr 1 'var infobuf\[_TLS_HKDF_LABEL_BUF_LEN\];' "the HkdfLabel scratch"
need lib/tls_native_keysched.cyr 1 'var thbuf\[_TLS_MAX_DIGEST_LEN\];' "Derive-Secret's transcript hash"
need lib/tls_native_hs12.cyr 1 'var shbuf\[_TLS_MAX_DIGEST_LEN\];' "the EMS session hash"
need lib/tls_native_hs13.cyr 1 'var dg\[_TLS_MAX_DIGEST_LEN\];' "the TLS 1.2 ECDSA digest"
need lib/tls_native_hs13.cyr 1 'var mh\[_TLS_HANDSHAKE_HEADER_LEN \+ _TLS_MAX_DIGEST_LEN\];' "the HRR message_hash"
need lib/tls_native_lowlevel.cyr 1 'var clone\[_TLS_SHA384_CTX_LEN\];' "the transcript ctx clone"
need lib/tls_native_hs12.cyr 2 'var nonce\[_TLS_AEAD_NONCE_LEN\];' "TLS 1.2 record nonces"
need lib/tls_native_hs13.cyr 2 'var nonce\[_TLS_AEAD_NONCE_LEN\];' "TLS 1.3 record nonces"
need lib/tls_native_hs12.cyr 1 'var expected\[_TLS12_VERIFY_DATA_LEN\];' "the expected verify_data"
need lib/tls_native_hs12.cyr 2 'var seed\[_TLS12_SEED_LEN\];' "the PRF seeds"
need lib/tls_native_hs12.cyr 2 '&seed, _TLS12_SEED_LEN, ' "the PRF reads the seed length it sized"
need lib/tls_native_hs13.cyr 1 'var hrr\[_TLS_RANDOM_LEN\];' "the HRR sentinel random"
need lib/process_agnos.cyr 11 'var b\[_SPAWN_ARGV_MAX\];' "agnos argv blobs"
need lib/async_agnos.cyr 1 'var b\[_SPAWN_ARGV_MAX\];' "agnos async argv blob"
need lib/regression_agnos.cyr 3 'var b\[_SPAWN_ARGV_MAX\];' "agnos regression argv blobs"
# 6.7.9
need lib/process_agnos.cyr 3 'var e\[_SPAWN_ENV_MAX\];' "agnos env blobs"
need lib/regression_agnos.cyr 3 'var e\[_SPAWN_ENV_MAX\];' "agnos regression env blobs"
need lib/async_agnos.cyr 1 'var e\[_SPAWN_ENV_MAX\];' "agnos async env blob"
need lib/process_agnos.cyr 1 '_agp_put_elem\(b, off, _SPAWN_ENV_MAX, ' "the env vec is capped at the blob it fills"
need lib/regression_agnos.cyr 1 '_agnos_blob_ptrs\(e, 0, _SPAWN_ENV_MAX, envp, 0, 1\)' "the regression envp is capped at its blob"
need lib/async_agnos.cyr 1 '_agnos_blob_ptrs\(&e, 0, _SPAWN_ENV_MAX, envp, 0, 1\)' "the async envp is capped at its blob"
need lib/regex.cyr 1 'var fr: _ReG\[_RE_FRAMES\];' "regex_compile_a's stack of open groups (6.7.22; the {n,m} split tables are gone)"
need lib/regex.cyr 1 'if \(depth > _RE_FRAMES\)' "a pattern nested deeper than it takes a heap block"
need lib/freelist.cyr 1 '^var _fl_heads: i64\[_FL_NCLASSES\];' "one head per size class (was [72] = 72 slots)"
need lib/freelist.cyr 1 'while \(i < _FL_NCLASSES\)' "the head reset walks the classes it sized"
need lib/freelist.cyr 1 '^var _fl_big: i64\[_FL_BIG_PAGES \+ 1\];' "the large-block cache: one head per mapping length (6.7.22)"
need lib/freelist.cyr 1 'var i = _FL_BIG_PAGES;' "its eviction walks the lengths it sized"
need lib/dynlib.cyr 1 '_mmap_anon_upto\(_DYNLIB_PATH \+ plen \+ 1, ALLOC_MAX\);' "a loaded library's handle holds its path and the NUL (6.8.1; the table of 16 is gone)"
need lib/dynlib.cyr 1 'cyr_munmap\(handle, _DYNLIB_PATH \+ strlen\(handle \+ _DYNLIB_PATH\) \+ 1\);' "...and is unmapped at the size it was mapped"
need lib/async.cyr 7 '^const _AK_[A-Z]+ = _PROC_KILL_STATE( \+ [0-9]+)?;' "the epoll kill task's ctx words, named from the kill state's size"
need lib/async.cyr 1 'alloc_via\(a, _AK_SIZE\)' "the epoll kill ctx is allocated at the size it names"
need lib/async_macos.cyr 4 '^const _AKM_[A-Z]+ = _PROC_KILL_STATE( \+ [0-9]+)?;' "the kqueue kill task's ctx words, named from the kill state's size"
need lib/async_macos.cyr 1 'alloc_via\(load64\(rt \+ 32\), _AKM_SIZE\)' "the kqueue kill ctx is allocated at the size it names"
# 6.7.18
need lib/ws_server.cyr 1 'var cbuf\[_WSS_CBUF\];' "ws_server_recv's control-frame buffer (CYRIUS-2026-0043)"
need lib/ws.cyr 1 'var cbuf\[_WS_CBUF\];' "ws_recv's control-frame buffer (6.8.3)"
need lib/ws.cyr 1 'var resp\[_WS_HS_MAX\];' "ws_connect's header-block buffer (audit finding 19)"
need lib/ws.cyr 1 '_net_os_recv\(sock, &resp \+ got, _WS_HS_MAX - got\)' "the handshake read fills no more than it sized"
# 6.7.19: ws_server_handshake builds the key + GUID and the 101 on its stack (bote's filing: both
# were heap allocations every upgrade kept).
need lib/ws.cyr 1 'var concat\[_WS_ACCEPT_SRC\];' "the key + GUID the accept value is the SHA-1 of (both sides' since 6.8.3)"
need lib/ws_server.cyr 1 'var resp\[_WSS_RESP_MAX\];' "the handshake's 101 response"
need lib/ws_server.cyr 1 '&resp \+ rlen, _WSS_RESP_MAX - 4 - rlen\);' "...the accept value encoded into the room left, the CRLF CRLF kept"
# 6.7.19: sha1 pads its last block or two in a stack buffer (it padded a heap copy of the message).
need lib/sha1.cyr 1 'var tail\[_SHA1_TAIL\];' "sha1's padded-tail buffer"
need lib/sha1.cyr 1 'memset\(&tail, 0, _SHA1_TAIL\);' "...cleared at the size it holds"
# 6.7.18 (the lib review): pam_unix_authenticate's password copy was `pbuf[520]` beside the public
# PAM_MAX_PASSWORD, which was also its bound — a caller that raised the var had a longer password
# memcpy'd over the copy and the frame.
need lib/pam.cyr 1 'var pbuf\[_PAM_MAX_PASSWORD \+ 8\];' "pam_unix_authenticate's password copy (the password and its NUL)"
need lib/pam.cyr 1 'memset\(&pbuf, 0, _PAM_MAX_PASSWORD \+ 8\);' "...wiped at the size it holds"
need lib/pam.cyr 1 'if \(plen > _PAM_MAX_PASSWORD\) \{ return PAM_AUTH_FAIL; \}' "...and refused past the bound it was sized by"
# 6.7.18 (the cleanup lane): tls_native_12_derive_keys's key_block became a `secret var kb_b[96]`
# beside its own `kb_len > 96` guard — two copies of one bound.
need lib/tls_native_hs12.cyr 1 'secret var kb_b\[_TLS12_KEY_BLOCK_MAX\];' "the TLS 1.2 key_block (every key and IV of the epoch)"
need lib/tls_native_hs12.cyr 1 'if \(kb_len > _TLS12_KEY_BLOCK_MAX\) \{ return TLS_ERR_INTERNAL; \}' "...refused past the size it holds"
# 6.7.21 (P2a): str_normalize's decomposition walk takes its step buffer on the stack (it took a
# heap step buffer per code point and per nested step), sized by the decomposition bound it passes
# as the cap. 6.7.22 (P4): one walk for both decompositions, and a segment's slots on the stack.
need lib/unicode/normalize.cyr 1 'var step_buf\[_UC_COMPAT_MAX_CPS \* 8\];' "the decomposition walk's step buffer"
need lib/unicode/normalize.cyr 2 'unicode_(compat|canonical)_decomp\(cp, &step_buf, _UC_COMPAT_MAX_CPS\);' "...filled at most to the cap it sized"
need lib/unicode/normalize.cyr 1 'var seg: i64\[_UC_SEG_CPS\];' "the segment's slots"
need lib/unicode/normalize.cyr 1 'store64\(&st \+ _UC_ST_CAP, _UC_SEG_CPS\);' "...filled at most to the cap it sized"
need lib/unicode/normalize.cyr 1 'var st\[_UC_ST_SIZE\];' "the walk's state"

echo "axis 2 — each private bound is a const:"
for row in "lib/log.cyr:_LOG_LINE_MAX" "lib/math.cyr:_F64P_DEC_CAP" "lib/process.cyr:_PROC_KILL_STATE" \
           "lib/thread_win.cyr:_chan_wp_cap" "lib/process_win.cyr:_WIN_JOB_SLOTS" "lib/async_macos.cyr:_KEV_BATCH" \
           "lib/tls_native_hs12.cyr:_TLS12_SEED_LEN" "lib/regex.cyr:_RE_FRAMES" "lib/freelist.cyr:_FL_NCLASSES" "lib/freelist.cyr:_FL_BIG_PAGES" \
           "lib/dynlib.cyr:_DYNLIB_PATH" "lib/ws_server.cyr:_WSS_CBUF" "lib/ws.cyr:_WS_CBUF" "lib/ws.cyr:_WS_HS_MAX" \
           "lib/tls_native_hs12.cyr:_TLS12_KEY_BLOCK_MAX" "lib/sha1.cyr:_SHA1_TAIL" \
           "lib/ws_server.cyr:_WSS_RESP_MAX" "lib/ws.cyr:_WS_ACCEPT_SRC" \
           "lib/unicode/normalize.cyr:_UC_SEG_CPS" "lib/unicode/normalize.cyr:_UC_ST_SIZE" \
           "lib/unicode/normalize.cyr:_UC_COMPAT_MAX_CPS" \
           "lib/process.cyr:_PROC_TREE_CAP" "lib/process.cyr:_PROC_TREE_SIZE" \
           "lib/regression.cyr:_REGRESSION_TREE_CAP" "lib/regression.cyr:_REGRESSION_TREE_SIZE"; do
    f=${row%%:*}; c=${row#*:}
    if grep -qE "^const $c *= " "$f" && ! grep -qE "^var $c\b" "$f"; then _ok "$f: $c is a const"
    else _fail "$f: $c is not a top-level const (or a var of its name is back) — a var cannot size a buffer, so the buffer and its bound split into two copies again"; fi
done

echo "axis 3 — each public bound is initialised from its const twin:"
for row in "lib/tls_native.cyr:TLS_RECORD_MAX_PLAINTEXT" "lib/tls_native.cyr:TLS_AEAD_NONCE_LEN" \
           "lib/tls_native_lowlevel.cyr:TLS_HANDSHAKE_HEADER_LEN" "lib/tls_native_lowlevel.cyr:TLS_SHA384_CTX_LEN" \
           "lib/tls_native_lowlevel.cyr:TLS_SHA256_CTX_LEN" \
           "lib/tls_native_keysched.cyr:TLS_HKDF_LABEL_BUF_LEN" "lib/tls_native_keysched.cyr:TLS_MAX_DIGEST_LEN" \
           "lib/tls_native_hs12.cyr:TLS12_VERIFY_DATA_LEN" "lib/tls_native_hs12.cyr:TLS12_RANDOM_LEN" \
           "lib/tls_native_hs13.cyr:TLS_RANDOM_LEN" "lib/async_macos.cyr:KEV_SIZE" \
           "lib/thread_local.cyr:TLS_REG_MAX" "lib/syscalls_x86_64_agnos.cyr:SPAWN_ARGV_MAX" \
           "lib/syscalls_x86_64_agnos.cyr:SPAWN_ENV_MAX" "lib/thread_local.cyr:TLOCAL_MAX_SLOTS" \
           "lib/pam.cyr:PAM_MAX_PASSWORD"; do
    f=${row%%:*}; v=${row#*:}
    if grep -qE "^const _$v *= *[^;]+;" "$f" && grep -qE "^var $v *= *_$v;" "$f"; then _ok "$f: $v = _$v"
    else _fail "$f: expected 'const _$v = N;' and 'var $v = _$v;' — a literal in the var is a second copy of the bound its buffers are sized by"; fi
done
# 6.7.18: the arm64-macOS registry is a chain of chunks (keys, blocks, next) that grows, and its
# first chunk is the .bss array; the chunk's word count derives from the per-chunk entry count.
need lib/thread_local.cyr 1 '^const _TLS_REG_WORDS = _TLS_REG_MAX \* 2 \+ 1;' "the arm64-macOS registry chunk's words derive from _TLS_REG_MAX"
need lib/thread_local.cyr 1 '^var _tls_reg\[_TLS_REG_WORDS\];' "the arm64-macOS thread registry's first chunk"

echo "axis 4 — no stale 'array size must be a literal' claim in cyrius's own lib/:"
# The folds are read from docs/ecosystem.md's table (6.7.22: a hand-written list of twelve stood here, so
# the thirteenth fold file, lib/bayan-pdf.cyr, was graded as cyrius's own). CHANGELOG [6.7.22]
FOLDF=$(sed -n 's/^| `\(lib\/[^`]*\.cyr\)` |.*/\1/p' docs/ecosystem.md)
NFOLD=$(printf '%s\n' "$FOLDF" | grep -c . || true)
[ "$NFOLD" -ge 13 ] || _fail "docs/ecosystem.md's fold table gave $NFOLD fold files (floor 13) — the reader matched too little"
for f in $FOLDF; do [ -f "$f" ] || _fail "docs/ecosystem.md's fold table names $f, which is not in lib/"; done
OWN=$(ls lib/*.cyr | grep -vxF "$FOLDF")
STALE=$(grep -nE 'must be a (LITERAL|literal)' $OWN 2>/dev/null || true)
if [ -z "$STALE" ]; then _ok "none"
else _fail "an array size has been a const context since 6.7.2; size the buffer by its bound: $STALE"; fi

echo "axis 5 — anti-vacuous floor:"
if [ "$MATCHED" -ge 40 ]; then _ok "$MATCHED declarations matched (floor 40)"
else _fail "only $MATCHED declarations matched (floor 40) — the rows are reading nothing"; fi

echo "axis 6 — a public bound's var is never read in cyrius's own lib/ (the const bounds everything):"
# 6.7.12: no exemption. The TLS stack read its twins at ~190 sites until then (TLS12_RANDOM_LEN as the
# PRF seed's memcpy length over the const-sized seed — a raised var smashed the stack); every read is
# the const now, and TLS_RECORD_MAX_PLAINTEXT is the protocol constant (the user's decision D17,
# 2026-10-15). CHANGELOG [6.7.12]
# "file var const" for every `var X = _Y;` in cyrius's own lib/ (with or without a type); a twin is one with X = Y
MIRRORS=$(grep -oE '^var [A-Za-z0-9_]+(: *[A-Za-z0-9_]+)? *= *_[A-Za-z0-9_]+;' $OWN | sed -E 's/^([^:]+):var ([A-Za-z0-9_]+)(: *[A-Za-z0-9_]+)? *= *_([A-Za-z0-9_]+);/\1 \2 \4/' || true)
TWINS=$(printf '%s\n' "$MIRRORS" | awk '$2 == $3 { print $1 ":" $2 }' | sort -u)
# 6.8.4: X = Y is what the derivation goes by, so a mirror of a const of another name is not held to the rule below
ODD=$(printf '%s\n' "$MIRRORS" | awk '$2 != $3 { print $1 " " $2 " _" $3 }' | while read -r f v c; do
    if grep -qE "^const $c *(: *[A-Za-z0-9_]+)? *= *" $OWN; then echo "$f: $v mirrors $c;"; fi; done | tr '\n' ' ')
if [ -z "$ODD" ]; then _ok "every public var that mirrors a const has the const's name"
else _fail "$ODD name the const _<the var's name>: a read of the var in lib/ is not seen otherwise"; fi
NTW=0; NCHK=0
for row in $TWINS; do
    f=${row%%:*}; v=${row#*:}
    NTW=$((NTW + 1))
    # every line naming the var, comments stripped, that is not its own `var X = _X;` declaration
    READS=$(grep -nwE "$v" $OWN | sed -E 's/^([^:]+:[0-9]+:)([^#]*).*/\1\2/' | grep -wE "$v" | grep -vE "^[^:]+:[0-9]+:var $v(: *[A-Za-z0-9_]+)? *= *_$v;" || true)
    NCHK=$((NCHK + 1))
    if [ -z "$READS" ]; then _ok "$v: read nowhere in lib/ but its declaration"; continue; fi
    _fail "$v: read inside lib/ — a write to the public var then drives storage the const sized; read _$v: $(echo "$READS" | tr '\n' ' ')"
done
if [ "$NTW" -ge 17 ] && [ "$NCHK" -eq "$NTW" ]; then _ok "$NTW twins derived, all $NCHK held to the rule (floor 17)"
else _fail "only $NTW twins derived / $NCHK held to the rule (floor 17, every twin held) — the derivation is reading nothing"; fi

echo "axis 7 — no literal left beside a named bound:"
LITENV=$(grep -nE 'var e\[[0-9]+\];|_blob_ptrs\([^,]+, 0, [0-9]+, envp|_put_elem\(b, off, [0-9]+, ' lib/process_agnos.cyr lib/regression_agnos.cyr lib/async_agnos.cyr || true)
if [ -z "$LITENV" ]; then _ok "no literal-sized or literal-capped agnos env blob"
else _fail "a literal env bound is back — size and cap it by _SPAWN_ENV_MAX: $LITENV"; fi
for f in lib/async.cyr lib/async_macos.cyr; do
    KB=$(awk '/^fn _async_kill_task\(|^fn _async_kill_close\(|^fn _async_process_end\(/ { p = 1 } p { print FILENAME ":" FNR ": " $0 } p && /^}/ { p = 0 }' "$f")
    [ -n "$KB" ] || { _fail "$f: no kill-task fns found — the gate is reading nothing"; continue; }
    LIT=$(printf '%s\n' "$KB" | sed -E 's/#.*//' | grep -E '[^p]ctx \+ (4[0-9]|[5-9][0-9]|[1-9][0-9]{2,})\b|alloc_via\([^)]*\), (72|88)\)|alloc_via\(a, (72|88)\)' || true)
    if [ -z "$LIT" ]; then _ok "$f: no literal ctx offset at or past the kill state"
    else _fail "$f: a literal offset past the kill state is back — name it from _PROC_KILL_STATE: $LIT"; fi
done

if [ "$FAILS" -ne 0 ]; then echo "FAIL: $NAME ($FAILS)"; exit 1; fi
echo "PASS: $NAME ($MATCHED buffer declarations sized by their bound)"
