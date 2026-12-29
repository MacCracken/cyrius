# Standard Library Reference

> **Every first-party module includes what it calls (6.6.9; `log`, `ws` and `ws_server`, which
> call into folds, since 6.6.19).** `include "lib/<m>.cyr"` on its own compiles clean on every
> target — a module never lists requirements for the CALLER to include first. The "Includes:"
> line on an entry names the definers the module pulls in itself; include-once makes a repeat
> include free. The cx bytecode target refuses `lib/tls.cyr`, `lib/tls_native.cyr` and the
> `lib/sigil.cyr` fold by name (too large for a `.cyx`). Pinned per target by
> `tests/gates/toolchain/stdlib_modules_self_sufficient.sh`.

## Core Libraries

### string.cyr

Memory and string operations on null-terminated C strings.

| Function | Signature | Description |
|----------|-----------|-------------|
| `strlen` | `strlen(s) → len` | Length of null-terminated string. Reads whole 8-aligned words, the one holding `s` first (its bytes before `s` masked), so the cost does not depend on `s`'s offset mod 8; every word read holds a byte of the string, so it never crosses a page (6.7.21) |
| `streq` | `streq(a, b) → 0/1` | Compare two strings for equality. One pass, eight bytes a step, stopping at the first difference or NUL (6.7.21; was strlen twice then memeq); no read crosses into a page past either string |
| `memeq` | `memeq(a, b, n) → 0/1` | Compare n bytes (1 for n <= 0). The first bytes alone, then eight bytes a compare (6.7.21); like the byte loop it replaced it reads no page beyond the first differing byte's: `memeq(p, "true", 4)` with a shorter NUL-terminated buffer at `p` is safe (aarch64 and riscv64: aligned loads only, so it runs with aarch64's MMU off) |
| `memcpy` | `memcpy(dst, src, n) → dst` | Copy n bytes; the ranges must not overlap |
| `memmove` | `memmove(dst, src, n) → dst` | Copy n bytes, correct for any overlap (6.7.19) |
| `memset` | `memset(dst, val, n) → dst` | Fill n bytes with the low byte of val |
| `memchr` | `memchr(s, c, n) → idx/-1` | Find byte in buffer. Aligned words from the one holding `s` (6.7.21), each holding a byte below `s + n`: no page past the range is read, but bytes beside it in those words are; c outside 0..255 is -1 without a scan |
| `strchr` | `strchr(s, c) → idx/-1` | Find byte in string; -1 for c 0 (the NUL is never a match) and c outside 0..255. Aligned words, the NUL and c tested together (6.7.21) |
| `print_num` | `print_num(n) → 0/-errno` | Print decimal integer to stdout |
| `println` | `println(s) → 0/-errno` | Print string + newline to stdout |

**A print helper says when its text did not go out (6.8.3).** `print_num`, `println`, `str_print`, `str_println` and
every `fmt_*` below that prints write all of their text, however many calls that takes, and answer 0; `fmt_printf` answers
the length. A failure is a negative errno: -28 on a full disk, -9 on a closed fd, -32 on a pipe nobody reads (SIGPIPE ends
the program first unless it ignores it: `signal_ignore(SIGPIPE)`), -11 (macOS -35) when a non-blocking fd takes no more.
The agnos kernel gives no reason: a write that fails is -1 there. Part of the text may be out by then. Through 6.8.2 each
made one write and answered 0 whatever came back.

### alloc.cyr

Bump allocator over anonymous-mmap chunks (v6.1.19; was `brk`-backed — switched so glibc's `brk` arena can't collide with the fdlopen/libssl bridge). `alloc_init()` is idempotent (v6.1.23). Call it before any allocation. On Linux the chunk grain is 256 MB of lazily-committed address space, mapped `MAP_NORESERVE`; if the kernel still refuses it (strict overcommit, an `RLIMIT_AS`, a board smaller than the grain) the heap drops to 16 MB chunks and grows from there (v6.6.8 — before that a sub-256 MB board failed `alloc_init`, a kernel panic as PID 1). macOS and Windows bump a fixed reserve (256 MB / 16 MB) and then spill chunks of the same grain past it — a request larger than a grain keeps a mapping of its own — and `alloc_used()` counts every chunk (6.7.21: until then each request past the reserve was its own mapping and `alloc_used()` stopped at the reserve's size).

| Function | Signature | Description |
|----------|-----------|-------------|
| `alloc_init` | `alloc_init() → base` | Initialize heap (must call first) |
| `alloc` | `alloc(size) → ptr` | Allocate size bytes (8-byte aligned) |
| `alloc_reset` | `alloc_reset()` | Free all allocations (batch reset) |
| `alloc_used` | `alloc_used() → bytes` | Current allocation total |
| `default_alloc` | `default_alloc() → Allocator` | Process-wide default `Allocator` (static storage since v6.5.7 — see the reset warning) |
| `alloc_fork_prepare` / `alloc_fork_release` | `() → 0` | 6.7.19 — for a fork made by hand in a threaded program WITHOUT `freelist.cyr`: take `alloc()`'s lock (and the poison core's under `CYRIUS_POISON`) before the fork, release it after the fork on both sides. A program with `freelist.cyr` uses `fork_safe()` / `fl_fork_prepare()` (below), which take this lock too — never both pairs |
| `alloc_push` | `alloc_push(al) → 0/-1` | 6.7.19 — open an allocation scope: every `alloc()` (library code, and containers growing through `default_alloc()`) is served by Allocator `al` until the matching `alloc_pop()`. Scopes nest 16 deep. -1, nothing redirected, when `al` is 0, 16 are open, or a thread has started (once threads exist nothing routes, an open scope included — 6.7.19's D7) |
| `alloc_pop` | `alloc_pop() → 0/-1` | 6.7.19 — close the innermost scope (back to the one it covered; the global heap at the bottom). -1 when none is open |
| `alloc_scope_used` | `alloc_scope_used() → bytes` | 6.7.19 — bytes the innermost open scope served through `alloc()` since its push, each rounded up to 8 (0 with none open) |

> **Failure injection through a scope** (6.7.21): push a `test_allocator()` set with
> `test_allocator_fail_after(t, n)` and every `alloc()` — library code and every container
> growing on the default allocator — is refused after `n` served requests, until the
> `alloc_pop()`. The recipe and its row are under *vec.cyr*; `fl_alloc` has its own hook,
> `fl_fail_after` (*freelist.cyr*).

> ⚠ **A scope owns everything `alloc()` returns inside it**, and that memory
> dies with the scope allocator's reset: a `Vec` / `HashMap` / `str_builder` on
> the default allocator, made *before* the push and grown inside it, moves its
> buffer into the scope, and library state made
> lazily on a first call inside a scope is the scope's. Grow long-lived
> containers outside the scope (or push `default_alloc()` around them).
> `alloc_used()` does not count scoped bytes; `alloc_reset()` still means the
> global heap. See the guide's *Allocation scopes*.

> ⚠ **`alloc_reset()` invalidates every pointer the allocator has ever handed
> out**, including ones the stdlib itself is holding — any `Str`, `vec`,
> hashmap, arena or struct built before the reset is dangling afterwards, and
> the reused span is zeroed *and* re-issuable, so a stale read returns zeros
> until something else is allocated over it. Reset only when nothing from the
> previous epoch will be read again. (v6.5.7 moved the default-`Allocator`
> vtable to static storage so the stdlib's own memo survives; consumer-held
> pointers remain the caller's problem.)

**Arenas** — independent bump pools. Freeing or resetting one arena doesn't
touch other arenas or the global allocator. The backing chunks come from the
global bump, and since 6.7.22 a freed arena's chunks go to later arenas.

| Function | Signature | Description |
|----------|-----------|-------------|
| `arena_new` | `arena_new(capacity) → arena` | Fixed-size arena; `arena_alloc` returns 0 once exhausted; a negative capacity returns 0 (6.7.19) |
| `arena_new_growable` | `arena_new_growable(initial) → arena` | v6.5.9 — chains another chunk instead of failing: the first chunk ahead with room, else one appended at `initial` doubled until the request fits (6.7.19) |
| `arena_set_on_full` | `arena_set_on_full(a, policy) → 0/-1` | v6.5.9 — set the exhaustion policy (`ARENA_FULL_*`) |
| `arena_on_full` | `arena_on_full(a) → policy/-1` | v6.5.9 — read the policy back (-1 on a null handle) |
| `arena_alloc` | `arena_alloc(a, size) → ptr` | Allocate from the arena (8-byte aligned); on exhaustion follows the policy |
| `arena_reset` | `arena_reset(a) → 0` | Rewind. For a GROW arena this rewinds to the FIRST chunk and **keeps** the chain, so a request loop converges on its high-water mark |
| `arena_capacity_total` | `arena_capacity_total(a) → bytes` | v6.5.9 — bytes across **every** chunk (what `arena_used`/`arena_remaining`, which see only the current chunk, cannot show once grown) |
| `arena_used` | `arena_used(a) → bytes` | Bytes used in the current chunk |
| `arena_remaining` | `arena_remaining(a) → bytes` | Bytes left in the current chunk |
| `arena_free` | `arena_free(a) → 0` | Invalidate the handle — zeroes bounds, policy **and** the chunk chain so later `arena_alloc` fails. Its chunks go to the next arenas that need one of exactly the same capacity, zeroed (6.7.22; until then they stayed on the heap until `alloc_reset` / exit), so a make / free loop keeps 56 bytes a cycle (96 through `arena_allocator`). ⚠ A pointer into the freed arena may then reach another arena's bytes. An arena holding a chunk an `alloc_push` scope served gives nothing back |

Exhaustion policy constants (v6.5.9). Default is `ARENA_FULL_NULL`, so every
pre-existing arena behaves exactly as before:

| Constant | Value | Behaviour when the current chunk can't serve the request |
|----------|-------|---------------------------------------------------------|
| `ARENA_FULL_NULL` | `0` | Return 0 (the historical behaviour, still the default) |
| `ARENA_FULL_GROW` | `1` | Chain another chunk |
| `ARENA_FULL_SPILL` | `2` | Serve from the global allocator — spilled bytes are **never** reclaimed by `arena_reset` |
| `ARENA_FULL_ABORT` | `3` | Write a diagnostic to stderr and exit 70 at the allocation site, on every target (6.8.0: on agnos it printed and returned 0) |

**Allocator interface** (v5.8.33) — a 40-byte vtable `{alloc_fn, realloc_fn,
free_fn, reset_fn, state}` threaded as a parameter (the `_a` convention).
A constructor that takes more than one block through `a` (`vec_new_a`, `map_new_a` / `map_new_str_a` /
`map_u64_new_a`, `str_cat_a`, `str_clone_a`, `str_from_int_a`, `str_builder_build_a`, `str_split_a`,
`tls_native_transcript_init_in`, `tls_native_keysched_new_in`) answers 0 when any of its requests is
refused and first gives back, through `free_via`, every block it was granted — the caller, holding
0, has no pointer to free them by (6.7.21; it kept them).

| Function | Signature | Description |
|----------|-----------|-------------|
| `allocator_new` | `allocator_new(alloc_fn, realloc_fn, free_fn, reset_fn, state) → Allocator` | Build one from 4 fn pointers + state |
| `alloc_via` | `alloc_via(a, size) → ptr` | Allocate through the vtable |
| `realloc_via` | `realloc_via(a, old_ptr, old_size, new_size) → ptr` | Reallocate through the vtable |
| `free_via` | `free_via(a, ptr) → 0` | Free through the vtable (bump + arena impls treat as a no-op) |
| `reset_via` | `reset_via(a) → 0` | Reset through the vtable |
| `allocator_alloc_fn` / `allocator_realloc_fn` / `allocator_free_fn` / `allocator_reset_fn` / `allocator_state` | `(a) → slot` | Vtable slot accessors (+0/+8/+16/+24/+32) |
| `bump_allocator` | `bump_allocator() → Allocator` | Wraps the global bump — `reset_via` clears **every** global allocation |
| `arena_allocator` | `arena_allocator(capacity) → Allocator` | Wraps a fresh fixed arena |
| `arena_allocator_growable` | `arena_allocator_growable(initial) → Allocator` | v6.5.9 — wraps a fresh growable arena |
| `arena_allocator_set_on_full` | `arena_allocator_set_on_full(al, policy) → 0/-1` | v6.5.9 — set the policy through the allocator handle |
| `test_allocator` | `test_allocator() → Allocator` | Counting allocator for failing-allocator tests (pushed as an `alloc_push` scope, it refuses default-allocator growth too — the recipe under *vec.cyr*, 6.7.21) |
| `test_allocator_fail_after` | `test_allocator_fail_after(a, n) → 0` | Fail every alloc after the nth (-1 disables) |
| `test_allocator_alloc_count` / `test_allocator_bytes_total` | `(a) → n` | Read the counters |

v6.5.10 inlined the two accessor loads inside `alloc_via` / `realloc_via` /
`free_via` / `reset_via` (cyrius does not inline, so each accessor was a real
call): `alloc_via` went 15.1 ns → 11 ns. The accessors remain public API.

### str.cyr

Fat string type: `{data: ptr, len: i64}`. Includes: alloc, string, fmt, vec, fatal.

| Function | Signature | Description |
|----------|-----------|-------------|
| `str_from` | `str_from(cstr) → Str` | Wrap C string as Str |
| `str_new` | `str_new(data, len) → Str` | Create from buffer + length |
| `str_len` | `str_len(s) → len` | Get length (also available as `s.len` on `: Str` typed locals — v5.8.17) |
| `str_data` | `str_data(s) → ptr` | Get raw data pointer (also available as `s.data` on `: Str` typed locals — v5.8.17) |
| `str_print` | `str_print(s) → 0/-errno` | Print to stdout (`println`'s answers, above; -22 for a negative length) |
| `str_println` | `str_println(s) → 0/-errno` | Print + newline |
| `str_eq` | `str_eq(a, b) → 0/1` | Compare two Str |
| `str_cat` | `str_cat(a, b) → Str` | Concatenate (allocates new) |
| `str_sub` | `str_sub(s, start, len) → Str` | Substring (shares data). Checks nothing: a start or a length outside `s` names memory outside it |
| `str_substr` | `str_substr(s, start, end) → Str` | Substring by its ends (shares data), both kept inside `s` |
| `str_clone` | `str_clone(s) → Str` | Deep copy |
| `str_from_buf` | `str_from_buf(ptr, len) → Str` | A fresh Str holding a copy of the `len` bytes at `ptr` (NUL-terminated); 0 if alloc fails |
| `str_cstr_from_buf` | `str_cstr_from_buf(ptr, len) → cstr` | A fresh NUL-terminated C string holding a copy of the `len` bytes at `ptr`; 0 if alloc fails (6.7.19) |
| `str_contains` | `str_contains(s, needle) → 0/1` | Substring search (an empty needle: 1). memchr finds the candidates for the needle's first byte, memeq tests the rest (6.7.21) |
| `str_starts_with` | `str_starts_with(s, prefix) → 0/1` | Prefix check |
| `str_ends_with` | `str_ends_with(s, suffix) → 0/1` | Suffix check |
| `str_index_of` | `str_index_of(s, byte) → idx/-1` | Find byte |
| `str_from_int` | `str_from_int(n) → Str` | Integer to string |
| `str_to_int` | `str_to_int(s) → n` | The decimal digits of `s` as an integer, a first `-` negating it. Never fails: any other byte is skipped (`1a2` is 12) and a number past 64 bits wraps |
| `str_to_int_ok` | `str_to_int_ok(s, out) → 0/1` | 1 with the i64 in `*out` when all of `s` is a decimal integer that fits (an optional `-`, then digits; no blank, no `+`), else 0 with `*out` unchanged (6.8.3) |
| `str_to_hex` | `str_to_hex(s) → n` | The hex digits of `s`, either case. Never fails: any other byte counts as the digit 0 and only the last 16 digits are kept |
| `str_to_hex_ok` | `str_to_hex_ok(s, out) → 0/1` | 1 with the value in `*out` when all of `s` is 1 to 16 hex digits (no `0x`), else 0 with `*out` unchanged (6.8.3) |
| `str_trim` | `str_trim(s) → Str` | Strip whitespace |
| `str_split` | `str_split(s, sep) → vec` | Split by byte separator |
| `str_join` | `str_join(parts, sep) → Str` | Join vec of Str: the result sized first, its bytes + NUL and header the only allocations; 0 if either is refused (6.7.21) |
| `str_builder_new` | `str_builder_new() → sb` | Create string builder: one 96-byte block (header, 64-byte inline buffer, owner); `str_builder_new_a(a)` records `a` as the owner: the plain appenders grow through the owner, an `_a` appender through the `a` it passes (which then becomes the owner), and every grow gives the outgrown buffer back to the Allocator that owned it, never the inline one (6.7.21) |
| `str_builder_add` | `str_builder_add(sb, str)` | Append Str |
| `str_builder_add_cstr` | `str_builder_add_cstr(sb, cstr)` | Append C string |
| `str_builder_add_int` | `str_builder_add_int(sb, n)` | Append integer |
| `str_builder_add_json_str` | `str_builder_add_json_str(sb, s: Str)` | Append a Str as a quoted JSON string (`"`, `\` and U+0000..U+001F escaped; other bytes verbatim); `null` for 0 (6.7.19) |
| `str_builder_add_json_cstr` | `str_builder_add_json_cstr(sb, cstr)` | Append a C string as a JSON value: `null` for 0, else the same escaped string (6.7.10) |
| `str_builder_putc_a` | `str_builder_putc_a(a, sb, ch) → 0/-1` | Append the byte `ch & 0xFF` growing through `a`; -1 with the builder unchanged when the grow is refused (`str_builder_putc` exits there) (6.7.21) |
| `str_builder_add_byte_a` | `str_builder_add_byte_a(a, sb, byte) → 0/-1` | `str_builder_add_byte` through `a`: -1 with the builder unchanged on a refused grow (6.7.21) |
| `str_builder_add_json_str_a` | `str_builder_add_json_str_a(a, sb, s) → 0/-1` | `str_builder_add_json_str` through `a`, the same bytes; the room is taken in one grow, so -1 leaves the builder unchanged (no half-written string) (6.7.21) |
| `str_builder_add_json_cstr_a` | `str_builder_add_json_cstr_a(a, sb, cstr) → 0/-1` | `str_builder_add_json_cstr` through `a`: -1 with the builder unchanged on a refused grow (6.7.21) |
| `str_json_unescape` | `str_json_unescape(p, n) → Str` | Decode the `n` bytes between a JSON string's quotes (RFC 8259: `\uHHHH` as UTF-8, a surrogate pair joined, a lone surrogate U+FFFD) into a fresh Str; 0 if alloc fails (6.7.10) |
| `str_json_unescape_cstr` | `str_json_unescape_cstr(p, n) → cstr` | The same decode into a fresh NUL-terminated C string (a decoded U+0000 ends it); 0 if alloc fails (6.7.10) |
| `str_builder_build` | `str_builder_build(sb) → Str` | Finalize to Str |

### slice.cyr

Stack-allocated 16-byte fat pointer (`{ptr@0, len@8}`). The `slice<T>`
/ `[T]` type annotation reserves the slot at PARSE_VAR time; the
helper API populates / inspects it. Byte-identical layout to the
first 16 bytes of `Str` and `vec` (zero-cost interop).

Subscript (`s[i]` reads v5.8.15; `s[i] = v`, `s[i] OP= v` and the `for` step 6.7.8) and
dot-syntax (`s.ptr` / `s.len`, v5.8.16) work on **fn-local** slices only; every subscript is
bounds-checked (`slice bounds violation`, exit 134), and an `[i8]` / `[i16]` / `[i32]` element
reads sign-extended (6.7.8). A slice is not a parameter, a return type, a field or a
declaration-zone global — each is refused by name (6.7.8): pass `&s`. A top-level slice declared
after the first statement uses the helper API.

| Function | Signature | Description |
|----------|-----------|-------------|
| `slice_set` | `slice_set(&s, ptr, len) → 0` | Initialize in-place; from a whole array with an element type, `var b: T[N]`, `s = &b;` does the same (6.8.5), and any other address has no length of its own and needs this call. A negative `len` is stored as given: such a slice has no element, and every index into it ends the program (exit 134) |
| `slice_of` | `slice_of(&s, ptr, len) → 0` | Builder alias for `slice_set` |
| `slice_ptr` | `slice_ptr(&s) → ptr` | Read .ptr field |
| `slice_len` | `slice_len(&s) → len` | Read .len field |
| `slice_zero` | `slice_zero(&s) → 0` | Set both fields to 0; on a slice local or a top-level slice `s = 0;` does the same (6.8.5) |
| `slice_copy` | `slice_copy(&dst, &src) → 0` | Copy ptr+len fields; between two slices whose elements have one width `dst = src;` does the same (6.8.5) |
| `slice_eq` | `slice_eq(&a, &b) → 0/1` | Pointer-equality (NOT content) |
| `slice_is_empty` | `slice_is_empty(&s) → 0/1` | True iff `.len == 0` |
| `slice_is_null` | `slice_is_null(&s) → 0/1` | True iff `.ptr == 0` |
| `slice_from_cstr` | `slice_from_cstr(&dst, cstr) → 0` | Init from null-terminated string |
| `slice_from_buf` | `slice_from_buf(&dst, buf, len) → 0` | Init from `(buf, len)` pair |
| `vec_as_slice` | `vec_as_slice(&dst, v) → 0` | Snapshot vec's first 16 bytes |
| `slice_get_be` | `slice_get_be(&s, i, w) → value` | The `w`-byte (1..8) big-endian unsigned field at element `i` of a `[u8]` slice, every byte checked (`slice bounds violation`, exit 134) — the network parsers' multi-byte reads (6.7.18) |
| `_slice_idx_get_W(&s, i)` | width 1/2/4/8/16 | Bounds-checked sized load, zero-extended, for a slice reached through its address; `s[i]` on a slice local is compiled in place and calls none of them (6.8.5) |
| `_slice_idx_addr(&s, i, w)` | any width | Bounds-checked element address, the same way (6.7.8) |
| `slice_unchecked_get_W(&s, i)` | width 1/2/4/8/16 | Same as above, no bounds check |
| `sys_read_slice` | `sys_read_slice(fd, &s) → n/-errno` | `sys_read` taking a slice (v5.8.18); -22 for a negative length (6.8.3). On Windows a slice of 4 GiB or more reads at most 1 GiB a call (6.8.3; it answered 0, or read too little) |
| `slice_copy_bytes` | `slice_copy_bytes(&dst, &src) → n` | `memcpy` with min-length cap (v5.8.18); 0 and nothing copied for a negative length (6.8.3) |
| `slice_eq_bytes` | `slice_eq_bytes(&a, &b) → 0/1` | Content equality, length-mismatch is unequal (v5.8.18), and so is a negative length (6.8.3) |

### vec.cyr

Dynamic array. Elements are i64. Includes: alloc, fnptr, fatal.

| Function | Signature | Description |
|----------|-----------|-------------|
| `vec_new` | `vec_new() → vec` | Create empty vec (cap=16) |
| `vec_len` | `vec_len(v) → len` | Current length |
| `vec_cap` | `vec_cap(v) → cap` | Current capacity |
| `vec_push` | `vec_push(v, val)` | Append (auto-grows) |
| `vec_pop` | `vec_pop(v) → val` | Remove + return last |
| `vec_get` | `vec_get(v, idx) → val` | Read at index (bounds-checked) |
| `vec_set` | `vec_set(v, idx, val)` | Write at index (bounds-checked) |
| `vec_find` | `vec_find(v, val) → idx/-1` | Linear search |
| `vec_remove` | `vec_remove(v, idx)` | Remove + shift left |
| `vec_truncate` | `vec_truncate(v, new_len) → 0` | Shrink to `new_len` (no-op if already shorter); keeps capacity + buffer, so it's the bounded-memory save/restore primitive under a bump allocator |
| `vec_sort_by` | `vec_sort_by(v, cmp) → 0` | In-place sort by comparator (introsort: **not stable** — equal keys come out in the algorithm's order; a stable sort is `vec_sort_stable_by` in [sort.cyr](#sortcyr-6721)). **Not** named `vec_sort` — that name is occupied in cyrius's flat namespace and last-definition-wins would displace it. O(n) pre-scan returns immediately on already-ordered input |
| `vec_select_nth` | `vec_select_nth(v, k, cmp) → val` | Element that would sit at index `k` if sorted, partitioning in place (Hoare quickselect, median-of-3; O(n) expected). Aborts on out-of-range `k` |
| `vec_new_a` / `vec_push_a` | `vec_new_a(a)` / `vec_push_a(a, v, val)` | Allocator-threaded variants (v5.8.35). `vec_new_a` returns 0 when either block is refused, a refused buffer giving the header back to `a` (6.7.21). `vec_push_a` returns -1, the vec unchanged, on grow OOM and one element past `VEC_CAP_MAX` (6.7.21's a6; it ended the process there), where `vec_push` aborts the process (`vec: alloc failed` / `vec: capacity overflow`). A full vec doubles (16 from no buffer, held at `VEC_CAP_MAX`); 6.7.21: through the bump allocator by `realloc_via` (the heap's top block grows where it stands), through any other Allocator by `alloc_via` + copy + `free_via` of the outgrown buffer (none when `alloc_via` returns the buffer the vec holds) — so a vec grown through a freeing Allocator takes all its buffers from it |
| `vec_try_get` / `vec_try_set` | `vec_try_get(v, i, &out) → 1/0` / `vec_try_set(v, i, val) → 1/0` | Checked access for library code (6.7.21): 1, or 0 with `out` / the vec untouched when `i` is outside `[0, len)`. `vec_get` / `vec_set` keep their abort |
| `vec_try_select_nth` | `vec_try_select_nth(v, k, cmp, &out) → 1/0` | `vec_select_nth`'s checked form (6.7.21): 0, the vec untouched, for `k` outside `[0, len)` |
| `vec_with_capacity` / `_a` | `vec_with_capacity(n)` / `vec_with_capacity_a(a, n) → vec/0` | A vec whose first buffer holds `n` elements, any `n` (0: no buffer; the first push makes 16); 0 for `n < 0`, `n > VEC_CAP_MAX` or a refused block (a refused buffer frees the header) (6.7.21) |
| `vec_reserve_a` | `vec_reserve_a(a, v, n) → 0/-1` | Room for `n` more elements: grows to exactly `len + n` when the vec has fewer slots (the growth rule above); -1, the vec unchanged, for `n < 0`, `len + n > VEC_CAP_MAX`, a `len + n` that wraps past the i64 range, or a refused buffer (6.7.21) |
| `vec_from_buf` / `_a` | `vec_from_buf(buf, len, cap)` / `vec_from_buf_a(a, buf, len, cap) → vec/0` | A vec over the caller's buffer (`cap` slots, the first `len` elements), no copy; the header through `a`. The vec owns `buf` from then on (a growth leaves it, `vec_free_a` frees it), so through a freeing `a` it must come from `a`. 0 for `len < 0`, `cap < len`, `cap > VEC_CAP_MAX`, no buffer with `cap > 0`, or a refused header (6.7.21) |
| `vec_free_a` | `vec_free_a(a, v) → 0` | Give the buffer, then the header, back to `a` (a no-op on bump / arena memory); 0 does nothing (6.7.21) |

**Testing a refused growth** (6.7.21). Growth on the default allocator (`vec_push`, `vec_push_a(default_alloc(), ..)`)
draws from `alloc()`, so an allocation scope makes it fail on demand — no hook needed:

```
var t = test_allocator();
test_allocator_fail_after(t, 0);            # n served, then every request refused
alloc_push(t);
var rc = vec_push_a(default_alloc(), v, x); # a push that must grow: -1, the vec unchanged
alloc_pop();                                 # the same push now grows on the global heap
```

A push that needs no growth still succeeds inside the scope, and `vec_new()` there returns 0.
`vec_push` (no `_a`) aborts the process on the refusal (`vec: alloc failed`), so test the `_a`
form. The same scope refuses every container growing through `default_alloc()` (`HashMap`,
`str_builder`, …); for `fl_alloc` use `fl_fail_after` (`freelist.cyr`).
(Row: `tests/tcyr/memory/vec_growth_refused_in_scope.tcyr`.)

### io.cyr

File I/O wrappers around Linux syscalls.

| Function | Signature | Description |
|----------|-----------|-------------|
| `file_open` | `file_open(path, flags, mode) → fd` | Open file (legacy int-return). `mode` is the mode an `O_CREAT` gives a new file, & ~umask; on agnos, which has no umask, as given since 6.7.22 (it was dropped there, and every create was 0644) |
| `file_close` | `file_close(fd)` | Close file |
| `file_read` | `file_read(fd, buf, len) → n` | Read bytes: ONE request, as asked — on macOS a `len` over INT_MAX is -22, on Windows one of 4 GiB or more is cut mod 2^32 (the `*_all` helpers split it) |
| `file_write` | `file_write(fd, buf, len) → n` | Write bytes: one request, as `file_read` |
| `file_read_all` | `file_read_all(path, buf, max) → n` | Read entire file. Each request is at most 1 GiB, so any `max` works on every target (6.7.19: over INT_MAX it was -22 on macOS, and a `max` of 2^32 read as an empty file on Windows); the same for `file_read_all_r` and `file_read_whole*` |
| `file_write_all` | `file_write_all(path, buf, len) → n` | Write entire file, at most 1 GiB per request (6.7.19: over INT_MAX it was -22 on macOS); the same for `file_write_all_r`, `file_write_atomic`, `file_replace_atomic` and `file_append_locked`. A failure is a negative errno (`Err` from `_r`), a failed close included (6.8.1: `file_write_all`, `_r` and the append dropped that one), and a negative `len` is -22 (6.8.3: it was answered as itself, so -1 read as "not permitted"). `file_write_all` and `_r` have emptied the file by then; the others leave it as it was. A write that a signal the program handles interrupts is made again (6.8.3: it was a failure, -4) |
| `file_exists` | `file_exists(path) → 0/1` | Check if file exists: a read-only open, closed again. A directory is 1 on every target — on Windows, whose read-only open of a directory is -13 (only `O_DIRECTORY` opens one), a -13 is asked once more with `O_DIRECTORY` (6.7.21's a13; it answered 0 there, natively and for a cx guest on a Windows host). A name the program may not open reads as absent (0) |
| `getenv` | `getenv(name) → cstr/0` | Look up an environment variable |
| `print` | `print(msg, len) → 0/-errno` | Write all `len` bytes to stdout: 0 when every byte went out, else the errno (-28 on a full disk, -9 on a closed stdout, -22 for a negative `len`), with part of the text perhaps written. A signal the program handles does not end it (6.8.3: one write, and 0 whatever came back) |
| `eprint` | `eprint(msg, len) → 0/-errno` | `print`, to stderr |

**Portable syscall bridges — the `x*` family.** These exist because the raw
`sys_*` wrappers do **not** share one signature across targets: agnos's are
length-carrying (`sys_mkdir(path, pathlen)`, no mode) where POSIX takes
`(path, mode)`, so a consumer calling `sys_*` directly is correct on Linux and
silently wrong on agnos, with the surplus argument binding to garbage. Call
these instead of the raw wrappers — the cyrlint `xsys` rule nudges raw sites
here. All take/return raw cstrings + POSIX-shaped `0` / negative-errno.

| Function | Signature | Description |
|----------|-----------|-------------|
| `xopen` | `xopen(path, flags) → fd` | Open a regular file (namelen-bridged; 0644 default create mode) |
| `xunlink` | `xunlink(path) → 0/-errno` | Unlink. Windows routes to `DeleteFileW` (v6.4.58). A file a cyrius descriptor holds open unlinks on Windows too, as on Linux (6.7.21's a12: every open shares delete; it was -13); one held without `FILE_SHARE_DELETE` stays -13. A directory is -21 there, as on Linux, and a link to one (a junction too) is taken away, what it names left alone (6.8.7; it was -21) |
| `xrmdir` | `xrmdir(path) → 0/-errno` | Remove an empty directory. Windows routes to `RemoveDirectoryW` (v6.6.6; **-1 before that**) |
| `xmkdir` | `xmkdir(path, mode) → 0/-errno` | v6.5.7 — create a directory. Windows **does** route here |
| `xmkdir_p` | `xmkdir_p(path, mode) → 0/-1` | v6.5.7 — `mkdir -p`. Existing directory is success; tries the full path first, walks parents only on failure; paths >1023 bytes return -1 rather than truncating |
| `xsymlink` | `xsymlink(target, linkpath) → 0/-errno` | v6.5.7 — symlink. Windows routes to `CreateSymbolicLinkW` since v6.6.9 (a directory target gets a directory link); it needs Developer Mode or an elevated process, else -1 (**-1 always before 6.6.9**). Since 6.7.12 a link path of any length (`\\?\` at 248+ units; it failed -1 past 260 units); the target is stored as written, except an absolute (drive or UNC) target whose full form is 248+ units, which is passed `\\?\`-prefixed and normalized |
| `xreadlink` | `xreadlink(path, buf, bufsize) → n/-errno` | v6.5.7 — read a symlink target. **NOT NUL-terminated** (readlink(2)'s contract). On Windows since 6.8.7 (it was -1 for every path): the text of a symlink or a junction as UTF-8, with `/` for `\`. No link is -22 and no such name -2; any other negative answer is a link, or a name, that could not be read, so `is_symlink` is the test for a link |
| `xlink` | `xlink(oldpath, newpath) → 0/-errno` | v6.5.7 — hard link. **-1 on Windows** |
| `file_rename` | `file_rename(oldpath, newpath) → 0/-errno` | Rename/replace. Windows routes to `MoveFileExW(REPLACE_EXISTING\|WRITE_THROUGH)` — the rename is on disk when it returns (write-through since v6.6.7; before that the Windows rename was atomic but not durable), except through the by-handle retry below. A directory onto an existing file is -20 and the file is kept, a file onto a directory -21, as Linux (6.7.17's D35 / D36: Windows replaced the file with the directory, and answered -13). A rename to another volume is -18 (EXDEV) and the source is kept, on Windows too (6.7.17's D96: `ERROR_NOT_SAME_DEVICE` answered -1). A rename from or onto a file another descriptor holds open answers 0 on Windows 10 1709+ NTFS, as on Linux (6.7.21's a12; it was -13): `MoveFileExW`'s -13 onto a held file is retried by handle with POSIX semantics (`FileRenameInfoEx`), and the held descriptor keeps reading the old bytes — that retry is atomic but NOT write-through (`SetFileInformationByHandle` has no such flag); a target held without `FILE_SHARE_DELETE`, FAT / exFAT / SMB and wine stay -13 |
| `xfsync` | `xfsync(fd) → 0/-errno` | Flush to stable storage. agnos syncs that one file (`fsync`#115) on its kernel 1.57.18 and later, where an fd that is no file is -1 (6.7.22); an older kernel gets the whole-system `sync`, always 0. Windows routes to `FlushFileBuffers` (v6.6.7; **before that it returned 0 without flushing, for any fd**) and answers a failure's errno through the Win32 table since 6.7.16's D94 (it was -1): a closed fd -9, an `O_RDONLY` handle -13 — Linux flushes one, Windows refuses it |
| `xstat` | `xstat(path, buf) → 0/-errno` | stat into `buf`. **-1 on Windows.** Read fields via `STAT_MODE` etc. — the offsets differ per arch (st_mode @24 x86-Linux, @16 aarch64 and riscv64 Linux, @4 macOS-arm64) |
| `xgetdents` | `xgetdents(fd, buf, n) → n/-errno` | Raw directory entries (caller parses the per-target record): the whole records that fit in `n`, then -22 when the next does not, on macOS too since 6.7.16 (`n` under 64 is -22 there). **-1 on Windows** — use `dir_list` |
| `xlseek` | `xlseek(fd, off, whence) → off/-errno` | Reposition (whence 0=SET / 1=CUR / 2=END) |
| `xflock` | `xflock(fd, op) → 0/-errno` | Advisory whole-file lock (LOCK_SH=1 / LOCK_EX=2 / LOCK_UN=8, +LOCK_NB=4). Windows (6.7.12): `LockFileEx` on one sentinel byte at 2^63 − 1 (Windows locks are mandatory; the data bytes stay readable and writable through other handles), a held `LOCK_NB` is -11; it was -1 for every lock. A re-lock to the mode the handle holds is a no-op that keeps the lock (6.7.13; it was dropped and re-taken, letting a waiting handle in). Every other Windows failure answers its errno through the Win32 table — a closed or a negative fd -9 (6.7.17's D37; it was -1). A bad op (not LOCK_SH, LOCK_EX or LOCK_UN, +LOCK_NB, the op read whole) is -22 whatever the fd and changes no lock, on Linux, macOS and Windows (a cx guest on a Linux or Darwin host too; agnos's arm hands the op to its kernel): each arm checks it first (macOS since 6.7.17's D97 — Darwin's flock answered a non-descriptor -9 whatever the op, and on an open fd took an op naming LOCK_UN as an unlock, else LOCK_EX, else LOCK_SH, whatever other bits it carried: 3, LOCK_SH\|LOCK_EX, locked exclusive and answered 0; one naming none -9; Linux since 6.7.17's D104 — flock(2) answered an op carrying LOCK_MAND (32) 0 with nothing locked, whatever the fd, and read only the low 32 bits: 0x100000002 locked exclusive) |

**Crash-safe write + locking helpers (v6.4.57–.58):**

| Function | Signature | Description |
|----------|-----------|-------------|
| `file_write_atomic` | `file_write_atomic(path, buf, len) → 0/-errno` | Write a unique sibling temp → fsync → close → rename over `path`. On any failure the temp is unlinked, `path` is left intact and the errno is the answer; a failed fsync counts since 6.7.22 (it was renamed over `path` and answered 0). An fsync the filesystem or fd REFUSES, having nothing to flush, is no failure and the write still succeeds: -EINVAL, -ENOTSUP / -EOPNOTSUPP or -ENOSYS, and on Windows `ERROR_INVALID_FUNCTION` or `ERROR_NOT_SUPPORTED`. One a signal interrupts (-EINTR) is asked again. The same for `file_replace_atomic`, which is built on it |
| `file_create_exclusive` | `file_create_exclusive(path, mode) → fd/-17` | No-clobber create, kernel-atomic on every target: `O_CREAT\|O_EXCL` on Linux/macOS, `CREATE_NEW` + `FILE_FLAG_OPEN_REPARSE_POINT` on Windows, `AO_CREAT\|AO_EXCL` on agnos (v6.6.9 — it was a non-atomic `file_exists` pre-check there). A name that exists as a file, a directory or a symlink — **even a dangling one** — is -17 everywhere (before 6.6.9 Windows followed a dangling link and created its target) |
| `file_lock` / `file_unlock` | `(fd) → 0/-errno` | Exclusive lock / release: a contended lock waits (on agnos since kernel 1.57.7; -1 at once before it). On agnos the lock is the process's, not the handle's |
| `file_trylock` | `file_trylock(fd) → 0/-errno` | Non-blocking exclusive lock: -11 when another holder has it (Linux and Windows; Darwin -35, agnos -1) |
| `file_lock_shared` | `file_lock_shared(fd) → 0/-errno` | Shared (read) lock |
| `file_append_locked` | `file_append_locked(path, buf, len) → n/-errno` | Append under an exclusive lock, in an `O_APPEND` open: the kernel puts each write at the end of the file (6.8.1 on agnos too, from kernel 1.58.0; an older one is sought to the end under the lock, and a FAT file there, which does not seek, takes up to 4096 bytes, then -27; on a kernel before 1.58.0 a FAT / exFAT file has no lock, so only one process may append to it at a time) |

**Result-returning variants (v5.8.30):** Each `*_r` returns
`Result<T, IoError>`. The `IoError` enum has variants
`IoNotFound` (ENOENT), `IoAccessDenied` (EACCES), `IoBadFd`
(EBADF), `IoFailed` (EIO), `IoOther` (catch-all).

| Function | Signature |
|----------|-----------|
| `file_open_r` | `file_open_r(path, flags, mode) → Result<fd, IoError>` |
| `file_close_r` | `file_close_r(fd) → Result<0, IoError>` |
| `file_read_r` | `file_read_r(fd, buf, len) → Result<n, IoError>` |
| `file_write_r` | `file_write_r(fd, buf, len) → Result<n, IoError>` |
| `file_read_all_r` | `file_read_all_r(path, buf, max) → Result<n, IoError>` |
| `file_write_all_r` | `file_write_all_r(path, buf, len) → Result<n, IoError>` |

Pair the `_r` variants with the `?` operator (v5.8.29) for clean
chaining: `var fd = file_open_r(path, 0, 0)?; ...`. The legacy
int-returning fns (`file_open`, `file_close`, `file_read`,
`file_write`, `file_read_all`) remain callable as of v6.0.x.

### fmt.cyr

Formatting and printing utilities. Includes: string, vec. The ones that print answer 0 when all of their text went out,
else a negative errno, as [`println`](#stringcyr) does (6.8.3).

| Function | Signature | Description |
|----------|-----------|-------------|
| `fmt_int` | `fmt_int(n)` | Print decimal to stdout |
| `fmt_int_fd` | `fmt_int_fd(fd, n)` | Print decimal to a file descriptor |
| `efmt_int` | `efmt_int(n)` | Print decimal to stderr |
| `fmt_hex` | `fmt_hex(n)` | Print hex (no prefix) |
| `fmt_hex0x` | `fmt_hex0x(n)` | Print hex with 0x prefix |
| `fmt_bool` | `fmt_bool(b)` | Print "true" or "false" |
| `fmt_pad` | `fmt_pad(n)` | Print n spaces |
| `fmt_byte` | `fmt_byte(b)` | Print byte as 2-digit hex |
| `fmt_int_buf` | `fmt_int_buf(n, buf) → len` | Integer to buffer |
| `fmt_hex_buf` | `fmt_hex_buf(n, buf) → len` | Hex to buffer |
| `fmt_float` | `fmt_float(val, decimals)` | Print an f64 to stdout, `fmt_float_buf`'s text |
| `fmt_float_buf` | `fmt_float_buf(val, buf, decimals) → len` | An f64 to buffer with `decimals` digits after the point: its exact value rounded half to even (since 6.7.23). Touches at most max(43, decimals + 24) bytes |
| `fmt_sprintf` | `fmt_sprintf(buf, bufsz, fmt, args) → len` | Printf-like (`%d %x %s %%`) into `buf`, at most `bufsz` bytes including the NUL; `args` is a vec of i64 values; returns the bytes written, NUL excluded. A `bufsz` of 0 or less is 0, with nothing written (6.8.3: a NUL went to `buf[0]`) |
| `fmt_printf` | `fmt_printf(fmt, args) → len/-errno` | Format + print to stdout, a text of any length (6.8.3: it was cut at 511 bytes) |

`fmt_float` and `fmt_float_buf` write the digits of C's `%.*f` and Rust's `{:.N}`: 0.15 at 1 decimal is `0.1` (the
f64 is just below 0.15), 0.45 is `0.5`, 0.125 at 2 is `0.12`. Through 6.7.22 the last digit could be off by one
(`0.2`, `0.4`), and a tie at 0 decimals did not go to the even number (3.5 was `3.0`, now `4.0`). The layout is their
own and did not change; it differs from `{:.N}` (`fmt_float_fixed`, below) in four places:

- there is always a point and a digit after it: 2.5 at 0 decimals is `2.0`, not `2`;
- from 1e20 up the form is `1.0e+20`, not every integer digit;
- digits past the 18th decimal are `0`: 0.1 at 20 is `0.10000000000000000600`;
- a NaN prints its sign bit, `nan` or `-nan` (x86's `0.0 / 0.0` has it set), not `NaN`.

### float_text.cyr (6.7.23)

The decimal text of an f64 / f32, as Rust and serde_json write it: the value rounded ONCE, half to even, at any number
of decimals, or the shortest digits that read back to it. Opt-in: `include "lib/float_text.cyr"`. Includes: str (which
brings alloc, string, fmt, vec). `fmt_float_buf` (lib/fmt.cyr) stays the short printer, with a layout of its own: at
most 18 decimals computed and zeros past them, `N.0` at 0 decimals, `nan` with its sign, and an exponent form from 1e20.

| Function | Signature | Description |
|----------|-----------|-------------|
| `fmt_float_fixed` | `fmt_float_fixed(sb, x, decimals) → 0` | Append `x` to a string builder as Rust's `{:.N}`: `2.5` at 0 is `2`, `0.1` at 20 is `0.10000000000000000555`, `1e20` at 1 is `100000000000000000000.0`. `-` before every negative value, `-0.0` and one that rounds to zero included; `NaN`, never signed; `inf` / `-inf`; no point at 0 decimals; `decimals < 0` reads as 0. A refused grow ends the process, as `str_builder_add`'s does |
| `fmt_float_fixed_a` | `fmt_float_fixed_a(a, sb, x, decimals) → 0/-1` | The same through Allocator `a`: -1, the builder unchanged, when the grow is refused |
| `fmt_float_fixed_buf` | `fmt_float_fixed_buf(x, buf, decimals) → len` | The same text at `buf`, no NUL. Touches exactly the bytes it returns, at most 311 + `decimals` |
| `fmt_float_exp` / `_a` / `_buf` | as the fixed forms | Rust's `{:.Ne}`: `decimals` + 1 significant digits, `e`, the exponent with no `+` and no padding — `1.234e-5`, `1.000e3`, `0.00e0`; the same signs and specials. At most 8 + `decimals` bytes |
| `fmt_f32_fixed` / `fmt_f32_exp`, `_a` / `_buf` | as the f64 forms | `x` is a binary32 pattern (the low 32 bits, what `f32_from` gives), printed from its own exact value: `0.1f32` at 10 is `0.1000000015`. At most 41 + `decimals` / 7 + `decimals` bytes |
| `fmt_float_debug` | `fmt_float_debug(sb, x) → 0` | The shortest digits that read back to `x`, the closest to its value among them, as Rust's `{:?}`: positional from 1e-4 to below 1e16 with at least one fraction digit (`1.0`, `0.0001`), else `1e16`, `9.999999999999999e-5`, `5e-324`; `NaN`, never signed; `inf` / `-inf`; `-0.0`. An exact tie between the two closest goes up, as in Rust |
| `fmt_float_display` | `fmt_float_display(sb, x) → 0` | The same digits as Rust's `{}`: always positional, no `.0` — `1`, `0.1`, `-0`, 327 bytes for `-5e-324` |
| `fmt_float_serde` | `fmt_float_serde(sb, x) → 0` | serde_json's text: positional from 1e-5 to below 1e16 (an f32: 1e-6, 1e13) with the `.0`, else `1e+16`, `1.5e-6`; `null` for a NaN or an infinity. An exact tie goes to the even digit, so 2^-25 is `2.9802322387695312e-8` here and `...313e-8` above |
| `_a` / `_buf` of the three | `(a, sb, x) → 0/-1` / `(x, buf) → len` | As the fixed forms. `_buf` writes at most 24 / 327 / 24 bytes |
| `fmt_f32_debug` / `fmt_f32_display` / `fmt_f32_serde`, `_a` / `_buf` | as the f64 forms | `x` is a binary32 pattern, printed with its OWN shortest digits: 0.1f32 is `0.1`. At most 19 / 48 / 16 bytes |
| `fmt_float_digits_buf` / `fmt_f32_digits_buf` | `(x, buf, tie_even, exp) → count` | The shortest digits of `x` without its sign, for another layout: at most 17 / 9, and `exp[0]` gets the first one's decimal exponent (12.5: `125`, 1; zero: `0`, 0). `tie_even`: 1 as serde_json, 0 as Rust. A NaN or an infinity: 0, nothing written |

### args.cyr

CLI argument parsing. On Linux `args_init()` copies the arguments from the process's initial stack through the `_args_sp0` anchor the landing stores (6.7.21: no `/proc`, no fd — a cyrld-linked `object;` program too, whose `_start` stores the anchor; `/proc/self/cmdline` only where no landing ran — a `shared;` / `object;` image loaded by a foreign host, and a `kernel;` image). Includes: syscalls + alloc + mmap on Linux, alloc + string on agnos, alloc + mmap in the Windows peer, and the per-OS `args_*` peer elsewhere (mmap since 6.7.19: the argument blob is a private mapping, so it survives `alloc_reset()`). On cx the arm includes nothing: cxvm puts the arguments it was given (`cxvm prog.cyx a b`, `cyrius run prog.cyx a b`) into the guest's memory, outside its heap, so `args_init()` is 0 and `argc()` / `argv(n)` ask cxvm (6.8.2); a program cxvm reads from its standard input has none (`argc()` 0), as every guest had through 6.8.1.

| Function | Signature | Description |
|----------|-----------|-------------|
| `args_init` | `args_init() → bytes` | Parse cmdline (call once); a negative errno when it cannot be read (6.7.12); on Linux from the initial stack, so a chroot without `/proc` or a process with no free fd reads it whole (6.7.21) |
| `argc` | `argc() → count` | Number of arguments (on cx 0 for a program cxvm read from its stdin) |
| `argv` | `argv(n) → cstr` | Get argument n (0-based); 0 for every n not below `argc()` and every negative n, on every target (6.7.19: Linux and Windows answered "" at n == `argc()`, a pointer one past the blob) |

### fnptr.cyr

Indirect function calls — an inline-assembly body on x86_64 and aarch64, `callptr` on riscv64 and cx.

| Function | Signature | Description |
|----------|-----------|-------------|
| `fncall0` … `fncall8` | `fncallN(fp, a1, …, aN) → ret` | Call a function pointer with N arguments, **N = 0 through 8**. A callee that returns a pair is received whole on every target, cx included: `var t, v = fncall1(&f, x);` (6.7.9) |

Cyrius-to-cyrius calls are safe at every N. Calling a **C** function is safe up to 6 arguments
on aarch64 and up to 7 on x86_64 SysV (cyrius passes stack arguments last-first, `fncall8`
included since 6.7.6); past that, and for float, struct-by-value or variadic C parameters,
route through a C shim — [`docs/ffi/fncall-abi.md`](ffi/fncall-abi.md) has the rules.

---

## Extended Libraries

### tagged.cyr

Tagged-union primitives + `Option` / `Either` (`Result` carved out
into its own module — see `result.cyr` below). Includes: result, boxed,
fmt (for `option_print`), fatal — so callers that include only `tagged.cyr`
keep getting the `Result` and box symbols.

⭐ **`Option` and `Either` are the VALUE FORM** (`: stack`, since v6.6.0). A payload variant
returns a `(tag, payload)` REGISTER PAIR and allocates nothing; there is no heap box, so there
is no `tag at +0 / value at +8` layout to read. Bind both halves: `var t, v = Some(42);`. The
predicates take the TAG (argument 1 receives the first register, which IS the tag), so
`is_some(t)` and `is_some(f())` are both correct; the readers take both halves. Before 6.6.0
the variants were 16-byte boxes and `unwrap` / `unwrap_or` / `option_print` took one argument
fewer — `docs/development/ecosystem-migration.md` § 6.6.0 – 6.6.2 has the migration.

⛔ **`payload()` and `tag()` are deleted** (6.6.0 / 6.6.2) and stay deleted: a value-form
payload never reaches a one-argument fn, and a same-named reader that silently returned a
box's POINTER would be worse than the compile error. For a box use `boxed_payload` /
`boxed_tag` (next section).

| Function | Signature | Description |
|----------|-----------|-------------|
| `None` | `None() → tag` | Create None — NULLARY, so it returns its tag alone |
| `Some` | `Some(val) → (tag, val)` | Create Some(val) |
| `is_none` | `is_none(t) → 0/1` | Check if None (takes the TAG) |
| `is_some` | `is_some(t) → 0/1` | Check if Some (takes the TAG) |
| `unwrap` | `unwrap(t, v) → val` | Get value or abort |
| `unwrap_or` | `unwrap_or(t, v, fallback) → val` | Get value or fallback |
| `Left` | `Left(val) → (tag, val)` | Create Left variant |
| `Right` | `Right(val) → (tag, val)` | Create Right variant |
| `is_left` | `is_left(t) → 0/1` | Check if Left (takes the TAG) |
| `is_right` | `is_right(t) → 0/1` | Check if Right (takes the TAG) |
| `option_print` | `option_print(t, v)` | Print "Some(N)" or "None". 0, or a negative errno when it did not go out (6.8.3) |
| `is_tag` | `is_tag(t, expected) → 0/1` | Tag-equals check. ⚠ Takes a value-form TAG. On a BOX it compares a pointer to a small integer and is therefore ALWAYS 0 — use `boxed_is` |

### `boxed.cyr` — runtime-tagged BOX primitives (v6.6.2)

The general tagged-union representation, for hand-rolled unions with more than two variants — the
shape `Result` cannot model. Unlike the value form, a box **can** live in a struct field, be a vec
element, and survive a one-argument boundary, because it is one pointer. Includes: alloc.

**Layout is a published contract:** tag at `+0`, payload at `+8`, 16 bytes. It matches what a
plain (non-`: stack`) `enum Foo { A(v); }` still emits, so a box built either way is readable by
`boxed_tag`. Hand-rolled `load64(p)` / `load64(p + 8)` reads against this layout stay correct.

| Function | Signature | Description |
|----------|-----------|-------------|
| `boxed_new` | `boxed_new(t, value) → box` | 16-byte box; tag at +0, payload at +8 |
| `tagged_new` | `tagged_new(t, value) → box` | The pre-v6.6.0 spelling, retained. Same constructor — its meaning never changed, so every existing call site is correct as written |
| `boxed_tag` | `boxed_tag(b) → tag` | Read the discriminant. ⚠ Takes a BOX POINTER, never a value-form tag |
| `boxed_payload` | `boxed_payload(b) → value` | Read the payload |
| `boxed_is` | `boxed_is(b, expected) → 0/1` | The boxed counterpart of `is_tag` |

### result.cyr (v5.8.28)

`Result<T, E>` typed sum type plus the Result-specific helpers,
carved out of `lib/tagged.cyr` so consumers that only need
`Result` can include just this module. `Ok = 0`, `Err = 1`.
Includes: fmt (which brings string + vec), fatal.

⭐ **v6.6.0 — the VALUE FORM.** `Ok(v)` / `Err(e)` return a `(tag, payload)` register pair and
allocate **zero bytes** (previously a 16-byte box per construction from the global bump
allocator, whose only reclaim invalidates every live pointer). Receive with
`var t, v = f();` — a single-variable bind, an assignment, or a `store64` of one is a compile
error naming the fix, because each would keep the tag and drop the payload.

⚠ The `is_*` predicates keep their one-argument signatures: argument 1 receives rax, which IS the
tag, so `is_ok(t)` and even `is_ok(f())` are both correct.

| Function | Signature | Description |
|----------|-----------|-------------|
| `Ok` | `Ok(val) → (tag, val)` | Create Ok(val) (compiler-generated) |
| `Err` | `Err(code) → (tag, code)` | Create Err(code) (compiler-generated) |
| `is_ok` | `is_ok(t) → 0/1` | Check if Ok (takes the TAG) |
| `is_err_result` | `is_err_result(t) → 0/1` | Check if Err (takes the TAG) |
| `result_unwrap` | `result_unwrap(t, v) → val` | Get value or abort (one argument before 6.6.0) |
| `result_unwrap_or` | `result_unwrap_or(t, v, fb) → val` | Get value or fallback (two arguments before 6.6.0) |
| `err_code_of` | `err_code_of(t, v) → code` | 0 if Ok, payload if Err (one argument before 6.6.0) |
| `result_print` | `result_print(t, v)` | Print "Ok(N)" or "Err(N)" (one argument before 6.6.0). 0, or a negative errno when it did not go out (6.8.3) |
| `ok_via` / `err_via` | `ok_via(a, v) → (tag, val)` | Unchanged signature; allocates nothing now, and the allocator argument is ignored |

The `?` propagation operator (v5.8.29 / v5.8.31) is the language-
level companion: `expr?` short-circuits the enclosing fn on `Err`
and unwraps `Ok` to the payload value. See `cyrius-guide.md` for
the operator's parse + emit shape.

### hashmap.cyr

Hash table with string keys and i64 values. FNV-1a hash, seeded per process and finalized (`hashseed.cyr`, below — iteration order differs between runs), open addressing. Includes: alloc, string, str, vec, fmt, fnptr, hashseed, fatal.

| Function | Signature | Description |
|----------|-----------|-------------|
| `map_new` | `map_new() → map` | Create empty map (cap=16) |
| `map_set` | `map_set(m, key, val)` | Set key=value (overwrites). A new key rebuilds the table when live entries + tombstones reach 70%: it doubles only when the live load is past 35%, otherwise it rebuilds in place at the same capacity, allocating nothing. An overwrite never rebuilds. Aborts when a doubling's allocation is refused (`map: alloc failed`) or the doubling would pass `MAP_CAP_MAX` (`map: capacity overflow`); `map_set_a(a, m, key, val)` and `map_u64_set_a` return -1 for both instead, map unchanged (6.7.21's a6: the cap ended the process), and `map_u64_set` returns -1 for the refused allocation and exits on the cap (`map_u64: capacity overflow`). A rehash into a fresh table hands the outgrown one to `free_via` of the Allocator it grows through (6.7.21: it kept every one — 9 for 5,000 inserts), so a map grown through a freeing Allocator (`fl_allocator()`, `poison_allocator()`) takes every table from it (`map_new_a(a)`, then `map_set_a(a, …)` with the same `a`); a no-op on the bump heap and arenas |
| `map_get` | `map_get(m, key) → val` | Get value (0 if missing) |
| `map_has` | `map_has(m, key) → 0/1` | Check if key exists |
| `map_get_key` | `map_get_key(m, key) → key/0` | The key the map stores for `key` — the pointer the latest `map_set` of an equal key stored, which need not be `key` — or 0 when absent (Rust's `get_key_value`): look up with any equal key, store again under the answer. cstr and Str maps; a u64 map answers 0 (6.7.21) |
| `map_delete` | `map_delete(m, key) → 0/1` | Remove key (leaves a counted tombstone; never moves an entry, so a `map_entries`/`map_cap` walk may delete as it goes) |
| `map_count` | `map_count(m) → n` | Number of entries |
| `map_keys` / `map_values` | `map_keys(m) → vec/0` | All keys / all values as a vec, both in one order; 0 when the vec, or its growth, is refused (6.8.3) |
| `map_iter` / `map_iter_ctx` | `map_iter(m, fp)` / `map_iter_ctx(m, fp, ctx) → 0` | Call `fp(key, value)` / `fp(ctx, key, value)` once for each live entry (a deleted one is skipped). cstr and Str maps; `map_iter_ctx` walks a u64 map over nothing (6.7.21). The slot layout `map_entries` points at is not a contract: walk with `map_iter_ctx`, read a stored key with `map_get_key` |
| `map_print` | `map_print(m)` | Print {key: val, ...}. 0, or a negative errno when it did not go out (6.8.3) |

### assert.cyr

Test assertions. Includes: alloc, string, fmt, vec, syscalls.

| Function | Signature | Description |
|----------|-----------|-------------|
| `assert` | `assert(cond, name)` | Pass if cond == 1 |
| `assert_eq` | `assert_eq(a, b, name)` | Pass if a == b (shows got/expected) |
| `assert_neq` | `assert_neq(a, b, name)` | Pass if a != b |
| `assert_gt` | `assert_gt(a, b, name)` | Pass if a > b |
| `assert_skip` | `assert_skip(why)` | A row that cannot run on this host: prints `  not run: why`, tallied as skipped, never passed (6.7.21) |
| `assert_summary` | `assert_summary() → fails` | Print `N passed, M failed (T total)` — `N passed, M failed, K skipped (T total)` when K > 0, N real passes only — and return the fail count. A file whose every row is a skip is graded SKIP by every `.tcyr` reader, never PASS |

### callback.cyr

Functional patterns via function pointers. Includes: fnptr, vec, syscalls.

| Function | Signature | Description |
|----------|-----------|-------------|
| `for_each` | `for_each(vec, &fn)` | Apply fn(item) to each |
| `vec_filter` | `vec_filter(vec, &fn) → vec` | Keep items where fn(item)==1 |
| `vec_map` | `vec_map(vec, &fn) → vec` | Transform each with fn(item) |
| `vec_fold` | `vec_fold(vec, init, &fn) → val` | Accumulate with fn(acc, item) |
| `vec_any` | `vec_any(vec, &fn) → 0/1` | True if any fn(item)==1 |
| `vec_all` | `vec_all(vec, &fn) → 0/1` | True if all fn(item)==1 |
| `vec_find_by` | `vec_find_by(vec, &fn) → item` | First match (0 if none) |
| `fork_with_pre_exec` | `fork_with_pre_exec(cmd, argv, envp, &cb, data) → pid` | Fork + callback + exec; the callback may allocate, with other threads running (6.8.1) |

### bench.cyr

Benchmarking. Includes: alloc, string, fmt, vec, fnptr, syscalls.

The clock is **measured, not declared**: one `now_ns()` read costs ~15 ns on an M-series
Mac and ~3,550 ns on a Raspberry Pi, and `bench_clock_overhead_ns()` finds out which at
first use. `bench_clock_tick_ns()` is the separate question of how finely the counter
steps. Every reported figure is net of the floor. `now_ns()` is 0 where the host's clock cannot be read
(6.8.3).

⚠ **A minimum is only reported when the row's windows can support one (v6.6.5, decided
per ROW since v6.6.9).** Every window whose size the caller chose — each `bench_run_batch*`,
`bench_batch_*` and `bench_stop` window, and each `bench_run` chunk sized for the bar — is
*eligible* and feeds min/max. `bench_run`'s 16-op pilot and geometric-growth chunks are
never eligible on their own: they are booked together with the sized chunk after them, as
one window of several clock pairs. The row resolves iff **every op is in an eligible
window** and its **smallest eligible window per clock pair, at the row's mean per-op
cost**, is at least 100 × (floor + tick) — i.e. the clock can be wrong by at most 1 % of it.
Otherwise `bench_min_ns`/`bench_max_ns` return the **mean** and `bench_min_resolved(b)`
returns 0. No window is ever admitted or refused on its OWN duration: 6.6.5–6.6.8 did
that, and on a row whose typical window sits under the bar it kept only the windows
something slow had landed in, printing a min **above** the mean (hisab, 2026-09-21).
Before 6.6.5, a minimum over windows net of a *mean* floor read low by the clock's own
jitter and reached **0 for real work**. Size explicit batches so `batch_size × per_op`
clears 100 × (`bench_clock_overhead_ns()` + `bench_clock_tick_ns()`), or let `bench_run`
size them for you (it sizes for 4× that).

⛔ **0 is still reachable in exactly one case, and it is named.** If a row's windows do not
in total outlast the clock reads that bracketed them (`raw_total <= windows × floor`), the
netted total clamps at 0 and the mean, min and max are all 0 — `bench_run(noop, 16)`, or
`acc = acc + 1` timed one op per window. `bench_sub_floor(b)` returns 1 exactly there, and
the report's supplementary line says `SUB-FLOOR`. Read it as **below the instrument**, not
as instantaneous, and batch the op or raise `n` to measure it. (Reporting the raw mean
instead would report the *clock* as the op — the 256× inflation v6.5.19 removed.)

⭐ **`min <= avg` holds exactly, to the picosecond, on every row** — batch, `bench_batch_*`,
`bench_stop` and `bench_run`: a row reports extremes only when every op is in an eligible
window, so the mean is a weighted mean of exactly the values min and max range over.
**`avg <= max` is exact until a re-measured LOWER floor is adopted** (`bench_report` always
re-checks at its first report): that raises the mean, which is netted at read time, while
a stored max keeps the floor it was computed with — by about 1 % at most on a resolved row.

| Function | Signature | Description |
|----------|-----------|-------------|
| `bench_new` | `bench_new(name) → bench` | Create benchmark |
| `bench_start` | `bench_start(b)` | Start timer |
| `bench_stop` | `bench_stop(b) → ns` | Stop timer, return elapsed net of one clock read |
| `bench_run` | `bench_run(b, &fn, n)` | Run fn n times, sizing its own windows |
| `bench_run_batch` | `bench_run_batch(b, &fn, batch, rounds)` | Fixed windows of `batch` calls |
| `bench_batch_start` | `bench_batch_start(b)` | Start an inline batch window |
| `bench_batch_stop` | `bench_batch_stop(b, batch) → ns` | Close it; returns per-op ns |
| `bench_iterations` | `bench_iterations(b) → n` | Iterations recorded |
| `bench_windows` | `bench_windows(b) → n` | Timed windows consumed — one clock PAIR each |
| `bench_windows_eligible` | `bench_windows_eligible(b) → n` | Clock pairs inside the windows min/max range over (every caller-sized window; `bench_run`'s pilot and growth chunks ride in the sized chunk after them) — the row can resolve only when this equals `bench_windows(b)` |
| `bench_total_ns` | `bench_total_ns(b) → ns` | Total, netted at read time |
| `bench_avg_ns` | `bench_avg_ns(b) → ns` | Average nanoseconds (rounded half up) |
| `bench_min_ns` | `bench_min_ns(b) → ns` | Minimum over eligible windows if the row resolves, else the mean |
| `bench_max_ns` | `bench_max_ns(b) → ns` | Maximum over eligible windows if the row resolves, else the mean |
| `bench_avg_ps` | `bench_avg_ps(b) → ps` | Average in picoseconds |
| `bench_min_ps` | `bench_min_ps(b) → ps` | Minimum in picoseconds |
| `bench_max_ps` | `bench_max_ps(b) → ps` | Maximum in picoseconds |
| `bench_min_resolved` | `bench_min_resolved(b) → 0/1` | 1 if every op is in an eligible window and the smallest one per clock pair, at the mean cost, is ≥ 100 × clock error |
| `bench_sub_floor` | `bench_sub_floor(b) → 0/1` | 1 if every window was at or under one clock read (the only case that reports 0) |
| `bench_clock_overhead_ns` | `bench_clock_overhead_ns() → ns` | Measured cost of one clock read |
| `bench_clock_tick_ns` | `bench_clock_tick_ns() → ns` | Measured step of the clock |
| `bench_clock_recheck` | `bench_clock_recheck() → -1/0/1` | Re-measure; adopts a LOWER floor only |
| `bench_report` | `bench_report(b)` | Print formatted report |
| `bench_report_all` | `bench_report_all(vec)` | Print all benchmarks |

Report row shape (a consumer-facing grammar — goonj, hisab, mabda, chitra, vani, libro and
szal parse it; integer nanoseconds, and every added line starts with `[` and never contains
` avg`):

```
  name: 250ns avg (min=250ns max=250ns) [100 iters]
    [per op in ps: mean 250000 min 250000; 100 of 100 windows eligible; min UNRESOLVED, shows the mean: ...]
```

A sub-floor row, which is the one that reports 0:

```
  noop: 0ns avg (min=0ns max=0ns) [100 iters]
    [per op in ps: mean 0 min 0; 100 of 100 windows eligible; min UNRESOLVED, shows the
     mean: clock error 2.000us exceeds 1 % of the smallest eligible window at the mean
     cost; SUB-FLOOR: the whole window is at or under one clock
     read (1.000us), so 0 means below the instrument — batch the op or raise n]
```

### bounds.cyr

Opt-in runtime bounds checking by explicit call: a violation prints a `bounds:` line naming the
index and the length to stderr and exits 1. Includes: fmt, string, fatal. This is a library, separate from the compiler's
bounds-checked MODE (`--bounds` / `CYRIUS_BOUNDS=1` / `[build] bounds` / `#bounds`, 6.7.8), which
checks every subscript and exits 134 — the guide's
[*The bounds-checked mode*](guides/cyrius-guide.md#the-bounds-checked-mode-678).

| Function | Signature | Description |
|----------|-----------|-------------|
| `checked_load64` | `checked_load64(buf, len, idx) → val` | Bounds-checked 64-bit read |
| `checked_store64` | `checked_store64(buf, len, idx, val)` | Bounds-checked 64-bit write |
| `checked_load8` | `checked_load8(buf, len, idx) → val` | Bounds-checked byte read |
| `checked_store8` | `checked_store8(buf, len, idx, val)` | Bounds-checked byte write |
| `checked_memcpy` | `checked_memcpy(dst, dlen, src, slen, n)` | Bounds-checked copy |

### trait.cyr

Vtable-based trait objects for run-time polymorphic dispatch — a library pattern with no
compiler checking. It is not the language's `trait` / `impl Trait for Type` (6.7.0), which
dispatch statically ([ADR-007](adr/007-traits.md) §7), nor the language's checked trait objects,
`dyn` (6.7.8 — the guide's [*Trait objects: `dyn`*](guides/cyrius-guide.md#trait-objects-dyn-678)),
whose vtable the compiler builds and verifies; this file stays as the unchecked pattern, its
`{ vtable, data }` order the reverse of a dyn's. Includes: alloc, fmt, fnptr, str. An object, and a
vtable `display_vtable` / `default_vtable` / `eq_vtable` / `from_vtable` made, is `alloc()` memory, so
`alloc_reset()` takes it back; `int_as_display` and `str_as_display` work after one (their vtables are
static since 6.8.3: the next `display()` called a garbage address before).

| Function | Signature | Description |
|----------|-----------|-------------|
| `trait_obj_new` | `trait_obj_new(vtable, data) → obj` | Create trait object |
| `trait_call0` | `trait_call0(obj, slot) → ret` | Call method (0 extra args) |
| `trait_call1` | `trait_call1(obj, slot, arg) → ret` | Call method (1 extra arg) |
| `display` | `display(obj)` | Print via Display trait; answers what the object's print fn does (an int, a Str: 0, or a negative errno, 6.8.3) |
| `to_string` | `to_string(obj) → Str` | String via Display trait |
| `int_as_display` | `int_as_display(n) → obj/0` | Wrap int as Display (16 bytes of the heap; 0 when refused) |
| `str_as_display` | `str_as_display(s) → obj/0` | Wrap Str as Display (16 bytes of the heap; 0 when refused) |

### json.cyr

> **Carved into `lib/bayan.cyr` (bayan 1.0.0, v6.1.25).** JSON / TOML /
> CYML / CSV / base64 / bigint / u128 now live in the `bayan` fold
> (canonical `bayan_*` names; the names below are kept as legacy
> aliases). No longer stdlib — `include "lib/bayan.cyr"`.

Minimal JSON parser and builder.

| Function | Signature | Description |
|----------|-----------|-------------|
| `json_parse` | `json_parse(str) → vec` | Parse JSON object |
| `json_get` | `json_get(pairs, key) → Str/0` | Find value by key |
| `json_get_int` | `json_get_int(pairs, key) → int` | Get as integer |
| `json_build` | `json_build(pairs) → Str` | Build JSON string |
| `json_parse_file` | `json_parse_file(path) → vec` | Parse JSON file (legacy: returns empty vec on file error) |
| `json_parse_file_r` | `json_parse_file_r(path) → Result<vec, JsonError>` | Result variant — file errors surface as `Err(JsonIoErr)` (v5.8.30) |

`enum JsonError { JsonIoErr; JsonParseErr; JsonOther; }` —
file-read failures land as `JsonIoErr`; `JsonParseErr` is reserved
for a future slot when the parser tracks structural errors.
The streaming + tagged-tree + JSON Pointer surfaces (v5.7.20–v5.7.42)
remain best-effort and don't have `_r` variants yet.

### toml.cyr

> **Carved into `lib/bayan.cyr` (bayan 1.0.0, v6.1.25).** No longer
> stdlib — `include "lib/bayan.cyr"` (legacy aliases retained).

Minimal TOML parser for vidya-style content files.

| Function | Signature | Description |
|----------|-----------|-------------|
| `toml_parse` | `toml_parse(str) → vec` | Parse TOML string |
| `toml_parse_file` | `toml_parse_file(path) → vec` | Parse TOML file (legacy) |
| `toml_parse_file_r` | `toml_parse_file_r(path) → Result<vec, TomlError>` | Result variant (v5.8.30) |
| `toml_get` | `toml_get(pairs, key) → Str/0` | Find value by key |
| `toml_get_sections` | `toml_get_sections(secs, name) → vec` | Filter `[[section]]` by name |

`enum TomlError { TomlIoErr; TomlParseErr; TomlOther; }`.

### cyml.cyr

> **Carved into `lib/bayan.cyr` (bayan 1.0.0, v6.1.25).** No longer
> stdlib — `include "lib/bayan.cyr"` (legacy aliases retained).

CYML parser (TOML header + markdown body) used by vidya for
content files.

| Function | Signature | Description |
|----------|-----------|-------------|
| `cyml_parse` | `cyml_parse(data, len) → CymlDoc` | Parse buffer (always returns a doc; entry_count >= 0) |
| `cyml_parse_file_r` | `cyml_parse_file_r(path) → Result<CymlDoc, CymlError>` | Open + read + parse; file errors → `Err(CymlIoErr)` (v5.8.30) |

`enum CymlError { CymlIoErr; CymlOther; }`. There's no
`cyml_parse_file` legacy fn — cyml previously required consumers
to open + read manually; v5.8.30 added the file-loading helper
in Result-returning form only.

### process.cyr

Process management with Result returns.

| Function | Signature | Description |
|----------|-----------|-------------|
| `run` | `run(cmd, a1, a2) → Result(exit)` | Run + wait |
| `run_capture` | `run_capture(cmd, a1, a2, buf, len) → Result(n)` | Capture stdout |
| `spawn` | `spawn(cmd, a1, a2) → Result(pid)` | Background run |
| `wait_pid` | `wait_pid(pid) → Result(exit)` | Wait for pid |
| `exec_capture` | `exec_capture(args, buf, len) → n` | Capture stdout (cstr argv vec); the exit status is discarded |
| `exec_capture_status` | `exec_capture_status(args, buf, len, st) → n` | Capture stdout AND report the end: `st[0]` = exit code / 128+sig / -2 deadline kill / -1 nothing ran or the end was never observed (e.g. an inherited SIGCHLD = SIG_IGN), `st[1]` = 1 on a signal death (6.6.7). Use it whenever a failed run must not read as short output |
| `exec_feed` | `exec_feed(args, data, n, err_buf, err_cap, err_len_out, st) → fed/-1` | Run `args` with `data[0..n)` on its stdin, stdout dropped, stderr kept up to `err_cap` bytes (6.7.22). `args[0]` with no `/` is looked up on `PATH`; `st` is filled as `exec_capture_status` fills it |
| `path_which` | `path_which(name) → cstr/0` | The first runnable file named `name` on `$PATH`, as a fresh absolute path, or 0 (6.7.20). The answer feeds `exec_vec` / `exec_capture` / `exec_env`, which do no PATH lookup themselves |
| `path_which_in` | `path_which_in(path_env, name) → cstr/0` | The same search over a PATH-shaped string (`:`-separated; `;` on Windows) the caller holds; 0 for a 0 list (6.7.20) |

**`exec_feed` — bytes into a child's stdin (6.7.22).** For a tool that reads its input on stdin (`wl-copy`, `gpg`,
`zstd`, a formatter). On every target but cx, whose cxvm starts no process (the answer is -1 and `st[0]` is -1):
- **It cannot deadlock**: input and stderr move together, and stderr past `err_cap` is read and dropped. `err_len_out`
  gets the bytes kept (0 for either when not wanted).
- **A child that exits without reading does not end the caller**: no SIGPIPE is raised, and the caller's signal mask
  and pending signals are never touched. The answer is the bytes the child's stdin took, fewer than `n` then.
- **The child's exit ends it**, not the end of its stderr: a process it leaves behind holding the pipes (`wl-copy`
  serving the selection) is neither waited for nor ended.
- **-1 when nothing ran**: an empty argv, a name `PATH` does not have, a negative `n`. `n` = 0 is an empty stdin. A
  path `execve` cannot run is the child's exit 127, as for the other verbs; on Windows and agnos it is -1.
- The child gets this process's environment. On Windows and agnos it sees the path found as its own name.
- **The deadline** (`proc_set_timeout_ms`) is an idle one, as the captures': a child that for that long neither takes
  input, nor writes stderr that is kept, nor exits, is ended with its tree: `st[0]` = -2. agnos has no deadline, and
  needs kernel 1.57.9.

**Ending a command with everything it started (6.8.1).** A time limit (`proc_set_timeout_ms`) and
`proc_kill_tree(pid, stbuf)` first list the processes below the child (Linux, from `/proc`). Each kill keeps its list in a
mapping of its own, so it takes nothing from the heap, `alloc_reset()` and the end of an `alloc_push` scope between two
kills are safe, and so are two threads whose limits run out together. Through 6.8.0 one heap block served every kill.
What the command and the processes below it start after the SIGTERM is listed before the SIGKILL and ended with them. A
process whose parent has exited is on no such list. Under a time limit the command leads a process group of its own, and
whoever is still in it gets the SIGKILL, so a process the command left behind, before the SIGTERM or in its trap, is ended
as well (on Linux without a SIGTERM of its own). There two kinds stay out of reach once their parent has exited: a
process that called `setsid()` itself, and one left by a command that leads no group — the children of
`async_run_process` and of `lib/regression.cyr`'s verbs, and a `pid` you forked without `setsid()`. A `pid` of 1 or
below, or past 0x7FFFFFFF, is no child: `proc_kill_tree` returns -1 and signals nothing.

**`path_which` — a bare name looked up on `$PATH` (6.7.20).** `execve(2)` does no PATH lookup, so a program that runs
a tool by name without a shell asks `path_which` for its path first. Its rules, on every target:
- **Only absolute entries are searched.** An empty entry, `.` and any relative entry are skipped — what they name is
  chosen by the current directory (POSIX searches the cwd for an empty entry; this does not).
- **A hit is a regular file with execute permission**, symlinks followed (stat, `S_ISREG`, `access(X_OK)`): a
  directory, a FIFO, a file without `x` and a dangling link are passed over. The first hit wins. agnos has no
  `access(2)`, so there a regular file is a hit. `access` asks about the real uid, and the file can change between the
  lookup and the exec.
- **A name that is empty or holds a `/`** (on Windows also `\` or `:`) is 0: the caller already has a path.
- **PATH unset is 0** — no built-in default list; pass your own to `path_which_in`.
- **A trailing separator is not doubled**: `/usr/bin/` gives `/usr/bin/sh`.
- **Windows**: entries split on `;` (one inside double quotes is part of the entry) and every `"` is dropped; the
  candidate is `<dir>\<name>.exe`, or `<dir>\<name>` when the name already ends in `.exe` in any case, so `git` and
  `git.exe` both find `git.exe`. A `.bat` / `.cmd` is never an answer (`exec_vec`'s arguments must not reach cmd.exe's
  parser). Absolute is `X:\`, `X:/` or a UNC / `\\?\` path; `\dir` and `C:dir` depend on the current drive or
  directory and are skipped. A hit is a file that is not a directory (a symlink is followed; an App Execution Alias
  counts).
- **One allocation per hit — the answer — and none per miss**: the candidate is built in a frame buffer and PATH is
  read where it lies (`env_block`: on Linux and macOS the entry envp — Linux since 6.7.21, so without `/proc` PATH
  is still read (it read as unset); agnos: the staged envp; Windows: `GetEnvironmentVariableW` into the frame). A refused
  allocation is 0. On cx the hit test needs cxvm's `access` route (6.7.20); a Windows host's cxvm serves no `stat`, so
  there it finds nothing, and on a macOS host's cxvm a guest has no environment (no `/proc`), so `path_which` answers 0
  there, while `path_which_in` works.

**Any capture length (6.7.19).** The capture reads ask for at most 1 GiB each, so `len` may be any size. Before,
a `len` over INT_MAX captured nothing on macOS (Darwin refuses the one read, and the child then died of the SIGPIPE
that caused) and a `len` of 2^32 captured nothing on Windows (ReadFile's DWORD count wrapped to 0). lib/regression.cyr's
`regression_exec_capture_status` / `regression_pipe_read_all` / `regression_pipe_write_all` are the same.

**One element, one argument — on Windows too (6.7.19).** Every element of the argv these verbs take (`exec_*`'s
vec, `run` / `run_capture` / `spawn`'s `cmd, a1, a2`, lib/async.cyr's `async_spawn_process` / `async_run_process`)
reaches the child as exactly one argument, byte for byte. Windows has one command line that the child splits
(CommandLineToArgvW), and the elements were joined with spaces, unquoted, so `"a b"` arrived as two arguments and
`""` as none; each element is now quoted by the split's rules (6.7.19's a12). Windows refuses by name, nothing run
(-1 / `Err(1)`): a program path (element 0) holding a `"`, a command line past 32,767 characters, and a line the
heap cannot hold (`error: out of memory for a Windows command line`). A well-formed UTF-8 sequence reaches a
Windows child as its character (every byte was zero-extended, so `café` arrived as `cafÃ©`), in `exec_cmd`'s line
too; a byte that begins no well-formed sequence arrives as its Latin-1 character.
`cmd.exe` does not read `\"` escapes: pass it a line through `exec_cmd`, or words none of which holds a `"`.

**The child's signal state (6.7.9).** Every child these verbs start on Linux and macOS (`run`, `run_capture`,
`spawn`, `exec_*`, `exec_cmd`) begins with SIGPIPE and SIGXFSZ at `SIG_DFL` and, on Linux, an empty signal mask —
not its parent's ignores and blocked set, which would otherwise survive fork and `execve`. Every other ignore (a
`nohup` SIGHUP) is inherited. A child that wants SIGPIPE ignored asks for it itself.

### fs.cyr

Filesystem: paths, directories, tree walking.

| Function | Signature | Description |
|----------|-----------|-------------|
| `path_join` | `path_join(dir, name) → Str` | Join paths |
| `path_basename` | `path_basename(path) → Str` | Last component |
| `path_dirname` | `path_dirname(path) → Str` | Directory part |
| `dir_list` | `dir_list(path) → vec` | List directory |
| `dir_walk` | `dir_walk(path, results)` | Recursive walk |
| `find_files` | `find_files(path, ext) → vec` | Find by extension |
| `is_dir` | `is_dir(path) → 0/1` | Check if directory |
| `is_symlink` | `is_symlink(path) → 0/1` | Is `path` itself a symlink (not followed; a dangling link is 1)? `dir_walk` lists a linked directory but never descends it. On Windows (v6.6.9; **0 for everything before**) a symlink or junction is 1 — a name-surrogate reparse point — and a cloud placeholder or dedup file is 0 |
| `win_handle_under` | `win_handle_under(h, root_h) → 1/0/-1` | **Windows only** (6.7.12, `fs_win`): is the object behind open handle `h` strictly inside the directory behind open handle `root_h`? Both handles' final paths (`GetFinalPathNameByHandleW`) compared without ASCII case, the root's a prefix that ends at a separator; -1 when a final path cannot be had (never 1). What a name check cannot see: a directory swapped for a junction after the name was checked. cbt's `[embed]` / `${file:}` open refuses a file that is not under the project root |

### net.cyr

TCP/UDP sockets. The socket verbs are **Result-returning**; the Err
payload is the negated kernel errno (a positive int), not a
module-prefixed error enum — payload-comparing callers (lib/ws_server.cyr,
the sandhi fold) depend on that.

| Function | Signature | Description |
|----------|-----------|-------------|
| `tcp_socket` / `udp_socket` | `→ Result<fd, errno>` | Create socket |
| `sock_bind` | `sock_bind(fd, addr, port) → Result<0, errno>` | Bind. The address is built on the stack, so a bind allocates nothing, failed or not (6.7.21: it kept a 16-byte `sockaddr_in()` of the no-free heap per call) |
| `sock_listen` | `sock_listen(fd, backlog) → Result<0, errno>` | Listen |
| `sock_accept` | `sock_accept(fd) → Result<client_fd, errno>` | Accept. The accepted socket is BLOCKING on every target, whatever the listener's mode (6.6.16: Windows and macOS used to inherit a non-blocking listener's mode; Linux never did) — call `sock_set_nonblocking` on it if you want it non-blocking |
| `sock_connect` | `sock_connect(fd, addr, port) → Result<0, errno>` | Connect (blocking). The address is built on the stack, so a connect allocates nothing (6.7.21, as `sock_bind`) |
| `net_connect_nb` / `net_connect_nb6` / `net_connect_nb6_scoped` / `net_connect_sa_nb` | `(fd, addr, port, timeout_ms)` · `(fd, addr16, port, timeout_ms)` · `(fd, addr16, port, scope, timeout_ms)` · `(fd, sa, salen, timeout_ms) → 0/-1/-2` | Connect, waiting at most `timeout_ms` (0: one look; < 0 or above 10^12: no limit): `_NET_CONN_NB_OK` 0, `_NET_CONN_NB_ERR` -1 (refused, unreachable, a failed fcntl / getsockopt), `_NET_CONN_NB_TIMEOUT` -2; the socket is left blocking. A signal handler that interrupts the wait (-EINTR) does not end it: it waits again for what is left, and a `timeout_ms` above INT_MAX is no longer cut to its low 32 bits (6.7.19). `_scoped` (6.7.22) takes the index of the interface a link-local address (`fe80::/10`) is on, which Linux requires (see `sockaddr_in6_scoped`). agnos: v4 only; `timeout_ms` is honoured on a 1.57.18 kernel (6.7.22), where a failed connect leaves the fd unconnected, its kernel conn closed; an older one blocks ~8 s whatever it says |
| `sock_send` / `sock_recv` | `(fd, buf, len) → Result<n, errno>` | Send/receive. A peer that reset the connection is `Err(EPIPE)` / `Err(ECONNRESET)`, never SIGPIPE — the same for `sock_send_all` (`-EPIPE` / `-ECONNRESET`) and `sock_send_a` (6.6.16: `MSG_NOSIGNAL` on Linux, `SO_NOSIGPIPE` on macOS; `write(2)` for an fd that is not a socket). A send whose SO_SNDTIMEO (`sock_set_send_timeout`) expired with nothing sent is `Err(EAGAIN)` / `-EAGAIN` from `sock_send_all` — on agnos too since 6.7.21 (a23: the syscall peer answered -1 there, a dead connection's answer, which stays -1 / `Err(1)`). One call asks the kernel for at most 1 GiB, so a `len` over that is a short count on every target (6.7.19: macOS refused one over INT_MAX with `EINVAL`); on Windows a SEND asks for at most 16 MiB (6.7.20: Windows copies a send whole into kernel memory charged to the commit, and refused 1 GiB with `WSAENOBUFS` on a busy box — a non-blocking send to a slow peer now ends in `EAGAIN`, not `WSAENOBUFS`); `sock_send_all` loops. `async_send` / `async_recv` / `async_relay_once` take the same caps — on Windows `async_relay_once` also READS at most 16 MiB a call (6.7.20; 1 GiB through 6.7.19), so one relay is one send on a socket with room. `async_relay_once` loses no byte it read: every count it answers is the source's advance. A short write resumes; a would-block write on a non-blocking `wfd` stops it as `sendfile(2)` does when the source is a regular file (or a block device) — the file is moved back by what was read and not written, and the answer is the bytes `wfd` took, or `-EAGAIN` (Windows `-WSAEWOULDBLOCK`) when none: wait for `wfd` (`fd_wait_ready`) and relay again (6.7.21's D3) — while a pipe or socket source waits for the write side with `fd_wait_ready` and writes all it read (6.7.20's a16); a send timeout on a blocking socket ends it with its errno — `-EAGAIN` on Linux / macOS and agnos (6.7.21's a23: agnos answered -1), `-WSAETIMEDOUT` on Windows. It answers the count relayed, 0 at EOF, or a negative errno — after a partial write the errno only. 6.7.20 waited at every would-block (a file relayed into a socket whose peer never reads never returned); through 6.7.19 it answered the bytes written and lost the rest of its read |
| `sock_sendto` / `sock_sendto6` / `sock_sendto6_scoped` | `(fd, buf, len, addr, port)` · `(fd, buf, len, addr16, port)` · `(fd, buf, len, addr16, port, scope) → n/-errno` | Send ONE datagram to an address, on a socket that need not be connected (a `udp_socket` never bound gets an ephemeral port at its first send) — an mDNS one-shot query sends this way. `addr` is the packed network-byte-order form (`sock_connect`'s), `addr16` points to the 16-byte IPv6 address (an AF_INET6 socket), `port` is host-order. Answers all of `len` — a datagram is never split — or a negative errno: `-EMSGSIZE` (Linux 90, Darwin 40, Windows 10040, `_NET_EMSGSIZE`) for a datagram the socket cannot carry, a `len` over INT_MAX (or negative) refused so before any send on every target; `-EAGAIN` for a full non-blocking socket or an expired SO_SNDTIMEO. On a stream socket the OS ignores the address and it never raises SIGPIPE (`MSG_NOSIGNAL` / `SO_NOSIGPIPE`, as `sock_send`). Every host target, Windows through ws2_32's `sendto` (the raw `sys_sendto` declines there with -38); -38 on agnos (no BSD datagram socket) and cx. No Result box, no allocation (6.7.21). `_scoped` (6.7.22) adds the interface index of a link-local peer or multicast group |
| `sock_close` / `sock_shutdown` | `(fd, [how]) → int` | Bare int — no Err variant since failure on a valid fd is essentially impossible |
| `net_parse_ipv4` | `net_parse_ipv4(s) → addr \| -1` | Strict dotted-quad literal → packed network-byte-order address (the `sock_connect` form). Leading zeros refused (v6.6.9) |
| `net_parse_ipv6` | `net_parse_ipv6(text, out16) → 0 \| -1` | Strict RFC 4291 §2.2 literal (`2001:db8::1`, `::ffff:1.2.3.4`) → the 16 network-order bytes at `out16`, written only on success. Brackets and a zone (`%eth0`) are refused. The parser the TLS host check uses (6.7.22) |
| `sockaddr_in6` / `sockaddr_in6_scoped` | `(addr16, port)` · `(addr16, port, scope) → ptr \| 0` | A 28-byte `sockaddr_in6` in the target's layout, from the heap; 0 when the allocation is refused. `scope` (6.7.22) is the index of the interface a link-local address is on (0: none); one that is not a 32-bit unsigned value, `net_if_index`'s -1 included, gives 0 |
| `net_if_index` | `net_if_index(name) → 1..4294967295 \| -1` | The index of the interface a zone names: by name on Linux and macOS, else a decimal index (not looked up) on every target. Windows and agnos: a name is -1 (6.7.22) |
| `net_is_localhost` | `net_is_localhost(host) → bool` | `localhost` or `*.localhost`, any case, one trailing dot allowed: always the loopback address, never asked of a DNS server (RFC 6761 §6.3) (6.7.22) |
| `net_hosts_ipv4` / `net_hosts_ipv6` | `(path, host) → addr \| -1` · `(path, host, out16, out_scope) → 0 \| -1` | The address of the first line of that family in the hosts(5) file at `path` that lists `host`. IPv6: the 16 bytes at `out16` and, in the 8-byte slot `out_scope`, the index its zone names (0: no zone); both are written only on success, and with `out_scope` 0 a line with a zone is passed over. ⛔ On Windows never pass `/etc/...`: a rooted path there is drive-relative and any local user can plant it (6.7.22) |
| `net_nameserver_ipv4` / `net_nameserver_ipv6` | `(path) → addr \| -1` · `(path, out16, out_scope) → 0 \| -1` | The first `nameserver` of that family in the resolv.conf(5) file at `path`, answered as `net_hosts_ipv4` / `net_hosts_ipv6` answer (`fe80::1%eth0` gives the scope of `eth0`; a zone that names no interface of this machine is passed over). The same ⛔ on Windows (6.7.22) |
| `net_resolve_ipv4` | `net_resolve_ipv4(host) → addr \| -1` | Literal, then `localhost` / `*.localhost` (always 127.0.0.1), then `/etc/hosts`, then one DNS A query to the first IPv4 `nameserver` in `/etc/resolv.conf`, else its first IPv6 one, zone included (6.7.22; 127.0.0.1 if it lists none). IPv4 addresses only, no `search` domains (v6.6.9). On Windows the last two steps are the system resolver |
| `net_resolve_ipv4_ms` | `net_resolve_ipv4_ms(host, ms) → addr \| -1` | `net_resolve_ipv4`, over within `ms` milliseconds: -1 when the time passes first. A literal, `localhost` and a hosts-file name (Linux, macOS) answer even at 0 ms; `ms` < 0: no bound of its own. Windows: the system resolver through `GetAddrInfoExW`, cancelled when the time passes; before Windows 8, which cannot cancel one, -1 (6.7.22) |
| `net_dns_query_ipv4` | `net_dns_query_ipv4(host, ns, port) → addr \| -1` | One A query over UDP to an explicit nameserver; random id, replies that are not for this query are ignored, 2 × 2 s (v6.6.9) — however many such datagrams or signals arrive meanwhile (6.7.22: each read waited its own 2 s, and an empty datagram ended a try) |
| `net_dns_query_ipv4_ms` | `net_dns_query_ipv4_ms(host, ns, port, ms) → addr \| -1` | `net_dns_query_ipv4`, over within `ms` milliseconds, the repeat sent at half of it when that is under 2 s. 0: -1 with nothing sent; < 0: no bound of its own (6.7.22) |

**Socket options** — each takes net.cyr's own per-target route (ws2_32 `setsockopt` on Windows),
so prefer them to a raw `sys_setsockopt`, whose Windows wrapper declines with -38:

| Function | Signature | Description |
|----------|-----------|-------------|
| `sock_set_nodelay` | `sock_set_nodelay(fd, on) → 0/-errno` | Set (`on` != 0) or clear TCP_NODELAY — no Nagle / delayed-ACK stall per request-response round trip. Every target, Windows included; agnos (no TCP options) declines with -38 (6.7.9) |
| `sock_set_recv_timeout` / `sock_set_send_timeout` | `(fd, secs, usecs) → 0/-errno` | SO_RCVTIMEO / SO_SNDTIMEO: a blocking read / write gives up after `secs.usecs`. On agnos the syscall peer enforces the deadline, and 0 / 0 restores its 30 s default rather than meaning "never". On Windows and agnos a negative `secs` or `usecs` — either one — is -EINVAL; on agnos a non-socket fd is -EBADF (negative) / -ENOTSOCK, and a `secs.usecs` past an i64 of microseconds -EINVAL (6.7.21: each was the peer's -1) |
| `sock_get_recv_timeout` / `sock_get_send_timeout` | `(fd) → ms/-errno` | Read SO_RCVTIMEO / SO_SNDTIMEO back in milliseconds: 0 when none is set, or a negative errno (an fd that is no socket: -ENOTSOCK — Linux 88, Darwin 38, Windows 10038; -1 or a closed fd: -EBADF on POSIX). A set timeout reads rounded UP to a whole millisecond — 500 us reads 1, never 0 — and on Linux up to the kernel tick (up to 10 ms at HZ 100). On agnos: the deadline the syscall peer enforces, so 30,000 (its default) when none was set, never 0. A host whose getsockopt stores no value (qemu-user 11.1) answers -EINVAL (22), never a false 0. -38 on cx. Every host target, Windows through ws2_32 `getsockopt` (6.7.21) |
| `sock_reuse` | `sock_reuse(fd) → 0/-errno` | SO_REUSEADDR (SO_EXCLUSIVEADDRUSE on Windows); a no-op success on agnos |
| `sock_reuseport` | `sock_reuseport(fd) → 0/-errno` | SO_REUSEPORT — several sockets on one port (mDNS); -1 on agnos |
| `sock_set_nonblocking` / `sock_clear_nonblocking` | `(fd) → saved/-errno` · `(fd, saved) → 0/-errno` | Set O_NONBLOCK, returning the flags to restore; a no-op on agnos |

### http.cyr

Minimal HTTP/1.0 client.

| Function | Signature | Description |
|----------|-----------|-------------|
| `http_get` | `http_get(url) → resp_ptr` | GET request — back-compat shape; failure → resp with `status == HTTP_ERROR` (-1), a response cut short or over 64 KiB included (6.8.3) |
| `http_get_r` | `http_get_r(url) → Result<resp_ptr, HttpError>` | Result variant (v5.8.31). Bad URL or a request over 2048 bytes → `Err(HttpBadUrl)`; unresolvable host, net failure, a deadline that passed or a response cut short (6.8.3) → `Err(HttpNetErr)`; a response over 64 KiB, or memory refused → `Err(HttpOther)`; 200-299 → `Ok(resp)`; non-2xx → `Err(HttpNon2xx)` |
| `http_get_a` | `http_get_a(a, url) → resp_ptr` | Allocator variant (v5.8.36): the receive buffer and response come from `a` |
| `http_status` / `http_body` / `http_body_len` | `(resp) → field` | Response accessors |

`enum HttpError { HttpBadUrl; HttpNetErr; HttpNon2xx; HttpOther; }`.

A call answers a whole response or a failure, never the part that had arrived (6.8.3). The read ends at the
response's `Content-Length`, whether or not the server then closes; with none it ends when the server closes. A
1xx, a 204 and a 304 have no body, whatever the header says. The failures are `HTTP_ERROR` / `Err(HttpNetErr)`: the
connection closed or reset before the blank line or before `Content-Length` was met, and a `Content-Length` that is
no decimal number, or two that differ. The status line, headers and body together are at most 65,536 bytes: a
longer response is `HTTP_ERROR` / `Err(HttpOther)`; fetch those with sandhi. A response with no `Content-Length` says
nothing of its size: a server that dies in the middle of one and closes cleanly cannot be told from one that is done.

Deadlines (6.7.18, CYRIUS-2026-0049): `HTTP_IDLE_TIMEOUT_MS` (default 5000) bounds every wait — the
connect, the request's send, each read for the next bytes — and `HTTP_TIMEOUT_MS` (default 30000)
the whole call, the host's name lookup included (6.7.22; it started after the lookup). Running out of
either is a failure (`HTTP_ERROR` / `Err(HttpNetErr)`), never a
truncated response returned as complete; 0 turns that bound off. A signal the program catches
extends neither (6.8.3). Both are module vars, read once per call: lower them before fetching
untrusted URLs. A status line whose code is not three digits reads as status 0 (6.7.18).

Note: `http_get` shipped with a long-standing latent bug
(treated net.cyr Result heap pointers as raw int fds) that was
fixed alongside the `http_get_r` addition at v5.8.31.

v6.6.9: the URL's host is resolved with `net_resolve_ipv4` (before it, the host
string's pointer was passed to `sock_connect` as the address, so no call reached
any host), and the request is capped at 2048 bytes — a longer URL is refused
instead of overflowing the request buffer (CYRIUS-2026-0010).

### dynlib.cyr

Pure-cyrius ELF shared-object loader (no libc, no dlopen). x86_64 Linux only: on aarch64, riscv64, macOS, agnos and Windows
`dynlib_open` answers 0 and `dynlib_bootstrap_tls` 0 without a syscall (Intel macOS since 6.8.3: `dynlib_open` loaded an ELF
file there) — on Windows the loader's body is compiled out, so a PE build that links the file warns at nothing (6.7.20).

| Function | Signature | Description |
|----------|-----------|-------------|
| `dynlib_open` | `dynlib_open(path) → handle/0` | Open + parse + relocate. A library that is already loaded gives the same handle and counts one more open. A damaged or cut file is 0 (6.8.3: it ended the program) |
| `dynlib_open_r` | `dynlib_open_r(path) → Result<handle, DynlibError>` | Result variant (v5.8.31) — distinguishes `DynlibNotFound` (open failed) from `DynlibBadElf` (open ok, parse failed) |
| `dynlib_sym` | `dynlib_sym(handle, name) → addr/0` | Symbol lookup (GNU hash if available, else linear scan) |
| `dynlib_sym_r` | `dynlib_sym_r(handle, name) → Result<addr, DynlibError>` | Result variant; null handle → `Err(DynlibNotFound)`, missing symbol → `Err(DynlibSymMissing)` |
| `dynlib_unresolved` | `dynlib_unresolved(handle) → count/-1` | How many symbols the library imports that no loaded library defined when it was opened, weak ones left out; -1: no loaded library's handle (6.8.3) |
| `dynlib_unresolved_name` | `dynlib_unresolved_name(handle) → cstr/0` | The first of them, in the library's own memory; 0: none (6.8.3) |
| `dynlib_close` | `dynlib_close(handle) → 0` | Undo one open; the last one unmaps the library, unless another loaded library uses it (6.8.1: the first close unmapped it, and opening it again gave the dead handle) |

Nothing the loader keeps is in `alloc()` memory: a handle, the block `dynlib_bootstrap_tls` puts behind `%fs` (one a call) and
the empty environment `dynlib_bootstrap_environ` gives libc outlive `alloc_reset()` and an `alloc_push` scope (6.8.1). A
library's thread-local variables (libc's `errno` among them) live in that block, whichever came first, and `dynlib_sym` answers
the calling thread's copy of one, or 0 in a thread without a block (6.8.1: they were all one word, the block's own address).
The list of loaded libraries has no lock: open and close from one thread at a time.

Since 6.8.3 the file is checked before it is used. `dynlib_open` answers 0, and leaves nothing mapped, when a program header
names more than the file or the segment has, when a table of the dynamic section is not all inside the library, or when the
kernel refuses a map or a protection. (The libraries it needs are loaded by the time a protection is refused, and stay. So do
the bytes of the refused one when one of those was bound to it.) A single bad symbol, hash link or relocation is skipped, and
a symbol whose value is outside the library is not found. Once the relocations are made each segment gets the protection its
file asks for, so the library's code cannot be written to. Two exceptions: a cyrius `shared;` object is one segment that asks
for all three, and gets them; and a segment stays writable when `dynlib_init` has yet to store an address in it (an IRELATIVE
relocation in the code of a library with DT_TEXTREL).

An import nobody defines does not refuse the open: `libc.so.6` has some when glibc's loader was not opened before it. A call to
one ends the program, so one that needs the whole library asks first:

```
var h = dynlib_open("libfoo.so.1");
if (h != 0 && dynlib_unresolved(h) > 0) {
    var name: cstring = dynlib_unresolved_name(h);      # `: cstring`, or println prints its address as a number
    println(name);
}
```

`enum DynlibError { DynlibNotFound; DynlibBadElf; DynlibSymMissing; DynlibOther; }`.

`dynlib_read_auxv(buf, maxbytes) → bytes/-1/-2/-3` copies this process's auxv — whole (tag, value) pairs up to and including
AT_NULL, within `maxbytes` rounded down to 16 — and `dynlib_auxv_get(buf, bytes, tag) → value/0` reads one entry of the copy.
Since 6.7.21 a Linux executable's copy comes from its initial stack (lib/syscalls.cyr's reader, which `auxv_get` shares), so a
chroot without `/proc`, a process with no free fd and a non-dumpable process read it (each answered -1 from
`/proc/self/auxv`); -1 on macOS and Windows, 0 bytes on agnos.

### regex.cyr

Glob matching, string search/replace, **and** a Thompson-NFA / Pike regex
engine (v5.7.18). `private`-by-default since v6.5.0: its `_re_*` fns are
implementation detail and calling one from outside the file is a diagnostic.
The `public` fns below are the whole API surface.
(`lib/niyama.cyr` is the separate 5-engine regex fold — see
[ecosystem.md](ecosystem.md); this module is the stdlib primitive.)
Includes: alloc, string, str, vec, mmap (6.7.19) and unicode/_decode (6.7.22).

**Glob + search/replace:**

| Function | Signature | Description |
|----------|-----------|-------------|
| `glob_match` | `glob_match(pattern, text) → 0/1` | Glob (`*` and `?`) against a C string |
| `str_glob` | `str_glob(s, pattern) → 0/1` | Same, taking a `Str` |
| `find_all` | `find_all(haystack, needle) → vec` | All occurrences, overlapping (`"aa"` in `"aaa"`: 0 and 1; an empty needle: every index 0..len) |
| `str_replace` | `str_replace(s, old, new) → Str` | Replace first (an empty `old`: `new` inserted at 0; none: `s` itself) |
| `str_replace_all` | `str_replace_all(s, old, new) → Str/0` | Replace all, in ONE pass, left to right: the matches never overlap and replaced text is never searched again (`("aab", "ab", "b")` → `"ab"`); the result is allocated once, NUL-terminated (0 when it cannot be). An empty `old`, no match, or `old` equal to `new`: `s` itself. Through 6.7.20 it re-scanned until nothing changed (`"b"` there), and a `new` containing `old` or an empty `old` never ended |

**Regex engine:**

| Function | Signature | Description |
|----------|-----------|-------------|
| `regex_compile` | `regex_compile(pat) → nfa/0` | Compile a null-terminated pattern to an opaque heap NFA; 0 on syntax error |
| `regex_match` | `regex_match(nfa, s) → 0/1` | Anchored at position 0 |
| `regex_search` | `regex_search(nfa, s) → start/-1` | First match anywhere |
| `regex_search_at` | `regex_search_at(nfa, s, len, from) → start/-1` | As `regex_search`, starting at `from` |
| `regex_group_start` | `regex_group_start(nfa, n) → off/-1` | Capture-group `n` start (group 0 = whole match; `n` 0–9) |
| `regex_group_end` | `regex_group_end(nfa, n) → off/-1` | Capture-group `n` end |
| `regex_compile_a` | `regex_compile_a(a, pat, flags) → prog/0` | As `regex_compile`, from Allocator `a`; `flags` is 0 (bytes) or `REGEX_UNICODE` (code points), and an unknown one is refused (6.7.22) |
| `regex_search_a` | `regex_search_a(a, prog, s, len, from, caps) → start/-1/-2` | First match in `s[0 .. len)` at or after `from`; `caps` is 0 or the caller's `i64[20]` (group `n` starts at `caps + n * 16` and ends at `+ 8`), written on a match. -2: `a` refused the scratch memory, which is one block and given back (6.7.22) |
| `regex_match_a` | `regex_match_a(a, prog, s, len, caps) → 1/0/-2` | The same, anchored at offset 0 (6.7.22) |

A search is one pass over the text, so its time is the text's length times the pattern's size, and
a match takes no memory (6.7.22; through 6.7.21 a search restarted at every offset, 4 KB of `a`
searched for `a*b` took 3 s, and each start kept 320 bytes of heap). The program
`regex_compile` returns is one heap block sized by the pattern, with the buffers its matches work
in: `regex_match` and `regex_search` write in it, and `alloc_reset()` ends it like any other
allocation. Two threads may compile at once, and match at once with a program each. To share one
program between threads, search it with `regex_search_a` / `regex_match_a`, which only read it and
answer the groups in the caller's `caps`; every call takes a program of either compile. A pattern
whose program needs more than 4,096 instructions is refused (4,093 literal bytes fit; the two marks of a
repeat whose body can match empty are not counted).

Inside `[...]`, `\b` is the backspace character, U+0008 (6.8.3: it was the letter `b`); outside, a word boundary.

A capture group's number is the position of its `(` in the pattern, 1 to 9, however often the group
is repeated (6.7.22, the user's decision f6, 2026-12-18). In `(a){2}(b)` the `b` is group 2, and the
copies `{n}`, `{n,}` and `{n,m}` make of a group are one group, which holds the last copy that matched,
as under `*` and `+`. A group keeps the last value it was given: `(a|(b)){2}` over `"ba"` leaves group
2 at the `b`, though the second copy took the `a` (PCRE's and Python's rule). A group that took no part
answers -1 (`(a){0,2}(b)` over `"b"`, and any group under `{0}`), and the groups after it keep their
numbers. A tenth `(` is refused. Through 6.7.21 each copy was a group of its own, so `b` was group 3
there and `(a){10}` was refused.

An iteration of `*`, `+` or `{n,}` that matches nothing ends the repeat there and keeps its groups (6.7.23, the
user's decision D8, 2026-12-19; PCRE2's rule). `(a??)*` over `"a"` matches 0-0, as its first iteration takes
nothing, and `(a*)*` over `""` has group 1 at 0-0; they were 0-1 and unset. `(a*)*b` over `"aab"` leaves group 1 at
2-2, the last iteration, which took nothing. Only a repeat with no upper bound over something that can match empty
is concerned. Such repeats may stand inside each other 250 deep, as deep as PCRE2 nests groups; a deeper pattern
is refused. The matcher's buffers and its time for a byte grow with that depth. A repeat of nothing at all is
nothing: `(?:)*`, and since 6.8.3 `(?:)?`, `(?:){2}` and `(?:){0,3}`, which were refused as syntax errors.

A pattern matches bytes: `^.{3}$` refuses `"été"`, which is five, and `[é-ü]` is a class of bytes.
Compiled with `REGEX_UNICODE` (6.7.22) it matches code points: a literal, a range, `.` and a negated
class each take one whole character. Offsets stay byte offsets, and `\w` `\d` `\s` `\b` stay ASCII.
The pattern must be valid UTF-8, or the compile answers 0; the text is read as `lib/unicode` reads
it, strictly: a bad sequence is one U+FFFD and one step (6.7.23; a character cut short was one step a
byte).

---

## System Libraries

### syscalls.cyr

The single public include point for syscalls; it delegates to a per-target peer
(`syscalls_x86_64_linux` / `syscalls_aarch64_linux` / `syscalls_riscv64_linux` (6.8.1) / `syscalls_macos` /
`syscalls_windows` / `syscalls_x86_64_agnos`, the last two **standalone**) plus
the shared `syscalls_linux_common` (which the macOS peer also includes). Never include a peer
directly. On x86_64 Linux at 6.7.22 that resolves to **146 `SYS_*` number constants + 132 `sys_*`
wrappers** (23 wrappers in the x86_64 peer, 109 in linux_common) — re-derive with
`grep -cE '^fn sys_' lib/syscalls_x86_64_linux.cyr lib/syscalls_linux_common.cyr` and
`grep -cE '^\s*SYS_[A-Z0-9_]+\s*=' lib/syscalls_x86_64_linux.cyr`. The peer files
are the signature reference for the wrappers not listed here (`cyrdoc <peer>` renders them).
On riscv64 Linux every wrapper and constant name is x86_64's, and a `SYS_*` is 1000 + the kernel's own
number (three excepted): [the guide's syscall rules](guides/cyrius-guide.md), rule 8.

Key functions: `sys_open`, `sys_close`, `sys_read`, `sys_write`, `sys_fork`, `sys_execve`, `sys_pipe`, `sys_waitpid`, `sys_kill`, `sys_mount`, `sys_mkdir`, `sys_rmdir`, `sys_chdir` (v6.5.7), `sys_fchdir` / `sys_dup` (6.7.20), `sys_sigprocmask`, `sys_sigpending` / `sys_sigtimedwait` (6.8.6), `sys_signalfd`, `sys_epoll_create`, `sys_epoll_ctl`, `sys_epoll_wait`, `sys_timerfd_create`, `sys_fchownat`, `sys_clock_gettime` (6.7.22), `sys_symlinkat` / `sys_readlinkat` / `sys_getcwd` / `sys_fchmodat2` (6.7.22), `sys_renameat2` / `sys_umask` (6.8.7).

Links by directory fd, the working directory, and chmod with flags (6.7.22): `sys_symlinkat(target, dirfd, linkpath) → 0/-errno` and `sys_readlinkat(dirfd, path, buf, bufsize) → bytes/-errno` (no NUL; a longer text is cut at `bufsize`) resolve their name under `dirfd`, which `sys_symlink` / `sys_readlink` cannot. `sys_getcwd(buf, size) → length with the NUL/-errno` answers -34 (ERANGE) when the path does not fit. `sys_fchmodat2(dirfd, path, mode, flags) → 0/-errno` is Linux 6.6's chmod that reads `AT_SYMLINK_NOFOLLOW` and `AT_EMPTY_PATH`; an older kernel answers -38. macOS has all but `sys_fchmodat2` (-78); Windows and cx decline the four with -38, as agnos does the three by-fd ones.

A rename that replaces nothing (6.8.7): `sys_renameat2(olddirfd, oldpath, newdirfd, newpath, flags) → 0/-errno` is `sys_renameat` with one flag: `RENAME_NOREPLACE` (a taken name answers -17 and nothing moves), `RENAME_EXCHANGE` (the two names swap) or `RENAME_WHITEOUT` (Linux's overlay file systems). A file system that does not know the flag answers -22 on Linux and -45 on macOS: fall back to a check and a plain rename, which can race. The names have Linux's values on every target; macOS's own are other numbers, and the wrapper maps them. Windows, cx and agnos decline with -38.

The mode mask (6.8.7): `sys_umask(mask) → the old mask` sets the process's file mode creation mask, every thread's. No call reads the mask alone: set one, and set the old one back. A cx guest's is its runner's. Windows and agnos take nothing from a mode and answer 0.

Monotonic clock (6.7.22): `sys_clock_monotonic_ns() → i64` is nanoseconds on a monotonic clock, on every target — `CLOCK_MONOTONIC` on Linux and cx, Darwin's `CLOCK_MONOTONIC_RAW` (arm64) or mach time (x86) on macOS, `QueryPerformanceCounter` on Windows, `uptime_us` (#95) with `uptime_ms` (#40) behind it on agnos. Only a difference of two reads means anything. **0 means this host's clock cannot be read** (6.8.3): on Linux a seccomp filter that refuses `clock_gettime`; until then the answer was whatever the stack held. No deadline passes on a clock that stands still, so a loop of your own that waits for one ends on 0 too. It is `chrono`'s `clock_now_ns`, in the leaf every program already includes: a library that needs one deadline need not carry `chrono`. `sys_clock_gettime(clk, ts) → 0/-errno` (Linux, macOS, cx; Windows since 6.8.1) fills a 16-byte timespec and takes LINUX's clock ids on every one of them; on macOS and Windows ids 0 and 5 read the wall clock, 1 / 4 / 6 / 7 the monotonic one, and any other is -EINVAL (-22). On cx the CPU-time clocks (2, 3) are cxvm's own CPU time, the interpreter's included, where its host has one (Linux, arm64 macOS) and -22 elsewhere.

Dropping privilege (Linux; the setres pair dates from 5.11, the other three from 0.9; their contract is held since 6.8.3): `sys_setgroups(size, list)` (32-bit ids; an i64 list goes through `grp.cyr`'s `grp_setgroups`), then `sys_setresgid(rgid, egid, sgid)`, then `sys_setresuid(ruid, euid, suid)`, in that order, each 0 or -errno. ⚠ On Linux each changes the calling **thread** alone, where libc's functions change every thread: drop before the first thread starts. `sys_setuid(uid)` and `sys_setgid(gid)` set all three ids from root, and one's own effective id otherwise. macOS has these two and `sys_setgroups`, for the whole process, and declines the other two with -78; Windows declines all five with -38.

Helper functions: `sigset_new`, `sigset_add`, `sigset_has`, `epoll_event_new`, `epoll_event_set` (6.7.14), `timerspec_new`, `WIFEXITED`, `WEXITSTATUS`, `WIFSIGNALED`, `WTERMSIG`, `is_err`, `err_code`.

On Windows (6.8.1): every `sys_*` wrapper Linux and macOS have is defined there, except `sys_readlink`. One Windows has no call for answers -38 (`-ENOSYS`) and writes nothing: the credentials, `sys_stat` / `sys_fstat` / `sys_lstat`, `sys_recvmsg`, `sys_accept4`, the `*at` family with `AT_FDCWD` too, epoll, inotify, timerfd, signalfd, `sys_sigprocmask`, `sys_sigpending`, `sys_sigtimedwait`, `sys_pause` (at once, so test it in a loop), prctl, seccomp and landlock. `sys_umask` answers 0: there is no mask (6.8.7). Of the helper functions above only the `W*` ones are defined there.

epoll_event readers (6.7.12): `epoll_event_events(ev)` and `epoll_event_data(ev)` read one element of a `sys_epoll_wait` array (or an `epoll_event_new` result) in the peer's layout, and `const EPOLL_EVENT_SIZE` is the array stride — 12 on x86_64 Linux and x86-macOS (packed, data @4), 16 on aarch64 and riscv64 (unpacked, data @8). Step through the array by `EPOLL_EVENT_SIZE` instead of hand-gating `+4` / `+8` per arch.

epoll_event writer (6.7.14): `epoll_event_set(ev, events, data) → ev` fills an epoll_event the caller owns — a stack `var ev[16]` (at least `EPOLL_EVENT_SIZE` bytes) — in the same layout: `events` at 0, `data` at 4 on x86_64 Linux and x86-macOS, at 8 on aarch64 and riscv64. It returns `ev` for `sys_epoll_ctl`. `epoll_event_new` is `alloc(16)` plus `epoll_event_set`; take the writer to register from a stack buffer instead of allocating one per call (lib/async.cyr's registrations do).

Signal disposition (defined in `syscalls.cyr` itself, per-target routed inside
one fn so the `#ifdef`-blind static checker sees a single definition):

| Function | Signature | Description |
|----------|-----------|-------------|
| `signal_ignore` | `signal_ignore(signum) → 0/-errno` | Set the disposition to `SIG_IGN`. For SIGPIPE it is needed for pipes and raw `write(2)`s only — `lib/net.cyr`'s socket writers never raise SIGPIPE since 6.6.16 |
| `signal_default` | `signal_default(signum) → 0/-errno` | v6.5.7 — set it back to `SIG_DFL`. **Not optional alongside `signal_ignore`**: `SIG_IGN` is *inherited across `execve`* (a handler is reset, an ignore is not), so a process that ignores a signal then fork+execve's a child hands that child a disposition its own code never chose. Call it in the child between fork and execve |

The auxiliary vector (defined in `syscalls.cyr` itself, every target, 6.7.21):

| Function | Signature | Description |
|----------|-----------|-------------|
| `auxv_get` | `auxv_get(tag) → value/0` | The value the kernel passed this process for auxv entry `tag` (AT_PAGESZ 6, AT_HWCAP 16, AT_SECURE 23, AT_RANDOM 25, AT_HWCAP2 26, AT_SYSINFO_EHDR 33, …), or 0 when the vector has no such entry or none can be read. On Linux from the initial stack, through the `_args_sp0` anchor the landing stores (no `/proc`, no fd), else `/proc/self/auxv` (a `shared;` / `object;` image loaded by a foreign host, or a `kernel;` image; a cyrld-linked executable reads the stack, 6.7.21's a27); 0 on macOS, Windows and agnos. `dynlib_read_auxv` (dynlib.cyr) copies the whole vector the same way |

Readiness wait (every peer, v6.6.13; `sys_ppoll` 6.7.9):

| Function | Signature | Description |
|----------|-----------|-------------|
| `sys_ppoll` | `sys_ppoll(fds, nfds, tsp, sigmask, sigsetsize) → n/0/-errno` | The kernel's ppoll over a caller-owned array of `nfds` 8-byte `struct pollfd` entries: the count with a nonzero `revents`, 0 when the `struct timespec *tsp` passes (0 = no timeout), or -errno; `sigmask` 0 leaves the mask alone, else `sigsetsize` must be 8. x86_64, aarch64 and riscv64 Linux issue it; macOS declines with -78 and Windows, agnos and cx with -38 (6.7.9) |
| `fd_wait_ready` | `fd_wait_ready(fd, want_write, timeout_ms) → 1/0/-errno` | Wait until `fd` is readable (`want_write` = 0) or writable (≠ 0) for at most `timeout_ms` (< 0 = indefinitely). 1 = ready, **including an error or hang-up** (the next read/write reports it); 0 = timed out; -errno (-4 EINTR — re-check your clock and wait again; -9 EBADF / Windows -10038 WSAENOTSOCK for an fd that is not open or is negative — never a silent timeout). poll(2) on Linux and macOS (any fd); WSAPoll on Windows (**sockets only**); on agnos (6.7.22, kernel 1.57.18) `epoll_wait`#21 on a socket, a channel end, a signalfd, a timerfd or (kernel 1.58.0) a pipe end, -9 for an fd it cannot watch (a file, the console, an older kernel's pipe) and -12 when no epoll instance can be had; an older agnos kernel and cx decline with -38 |

The fd-based mount API (every peer, 6.7.20) — Linux 5.2's calls, which build a mount on file
descriptors and attach it to a directory fd the caller opened and checked, where `sys_mount`
resolves its target path again at call time. x86_64, aarch64 and riscv64 Linux issue them (428-432,
one number on every arch); macOS declines with -78, Windows and agnos with -38, cx with -38. The flag
and command words are the `MountApi` enum on every peer: `FSOPEN_CLOEXEC`, `FSMOUNT_CLOEXEC`,
`FSCONFIG_SET_FLAG` / `_SET_STRING` / `_CMD_CREATE`, `MOUNT_ATTR_RDONLY` / `_NOSUID` / `_NODEV` /
`_NOEXEC`, `MOVE_MOUNT_F_EMPTY_PATH`, `OPEN_TREE_CLONE`, `OPEN_TREE_CLOEXEC`:

| Function | Signature | Description |
|----------|-----------|-------------|
| `sys_open_tree` | `sys_open_tree(dfd, path, flags) → fd/-errno` | An fd for the mount at `dfd` / `path`; with `OPEN_TREE_CLONE` a detached copy to attach (needs CAP_SYS_ADMIN) |
| `sys_move_mount` | `sys_move_mount(from_dfd, from_path, to_dfd, to_path, flags) → 0/-errno` | Move or attach a mount; `MOVE_MOUNT_F_EMPTY_PATH` takes `from_dfd` itself as the source |
| `sys_fsopen` | `sys_fsopen(fsname, flags) → fd/-errno` | A filesystem context for `fsname` (e.g. `"tmpfs"`) |
| `sys_fsconfig` | `sys_fsconfig(fd, cmd, key, value, aux) → 0/-errno` | Set a flag or string option on the context, or `FSCONFIG_CMD_CREATE` its superblock |
| `sys_fsmount` | `sys_fsmount(fd, flags, attr_flags) → fd/-errno` | A detached mount of the created context, with `MOUNT_ATTR_*` |

**agnos-only additions (`lib/syscalls_x86_64_agnos.cyr`, v6.5.9 / v6.6.7)** — the agnos
peer is standalone, so these exist on no other target:

| Function | Signature | Description |
|----------|-----------|-------------|
| `sys_chan_endow` | `sys_chan_endow(fd) → child_fd / -CH_E_*` | Arm a channel endpoint for placement into the next `sys_spawn_path*` child. ⚠ The return is an **fd**, not a status — the parent must announce it to the child itself (canonically `AGNOS_CHAN=<fd>` in the env blob) |
| `sys_spawn_path_env` | `sys_spawn_path_env(path, len, env, envlen) → pid` | `sys_spawn_path` (non-blocking from-disk spawn, returns the pid immediately) with a per-process env blob (packed `KEY=VALUE\0…`, ≤1024 B, ≤16 entries). ⛔ The kernel treats a mis-shaped `env`/`envlen` as *fall back to the default environment*, **never** as an error — a bad call degrades silently, which is why this is a named wrapper rather than a raw 4-arg `syscall()` |
| `sys_spawn_argv` | `sys_spawn_argv(blob, len, env, envlen, flags) → pid / -SPAWN_E_*` | v6.6.7 (agnos 1.57.6) — spawn with a REAL argv: `blob` is `argv0\0argv1\0…` (argv[0] is the path; arguments may contain spaces), `flags` 0 or `SPAWN_F_CLEANFD` (the child gets only 0/1/2 + redirects + the endowment). ⛔ len/flags are range-checked here: #43 packs them into one register, so an oversized len would silently set flag bits |
| `sys_exec_redirect_add` / `_clear` | `(src, dst) → 0/-1` · `() → 0` | v6.6.7 — add a pair to (or empty) the caller's one-shot redirect set; `sys_exec_redirect(1, w)` + `sys_exec_redirect_add(2, 1)` is `2>&1`. src/dst are refused outside [0, 32) (a src of 0x100+ would become an op) |
| `sys_chan_endow_stdio` / `sys_chan_endow_disarm` | `(fd) → child_fd` · `() → 0` | v6.6.7 — PTY-mode endowment (the channel becomes the child's 0/1/2) and the explicit disarm. `sys_chan_endow(-1)` is now REFUSED (-5) instead of silently disarming |
| `sys_chan_winsz_set` | `sys_chan_winsz_set(fd, cols, rows, xpix, ypix) → 0/-CH_E_*` | 6.7.22 (agnos 1.57.17) — the emulator's end sizes the terminal it endowed, or is about to; pixels 0 = unknown. A field outside 0..65535 is -6 before the kernel call (the four share one word), cols or rows 0 the kernel's -6. A changed size raises SIGWINCH in the terminal's watchers |
| `sys_chan_winsz` / `sys_chan_winsz_px` | `(fd) → word/-1` | 6.7.22 (agnos 1.57.17) — the size of the terminal channel `fd`: `(cols << 16) \| rows`, or `(xpix << 16) \| ypix`. -1 is "not a terminal, or never sized", so it also tells a terminal channel from a display channel. Probe: `sys_chan_caps` bits 6 and 7 |
| `sys_waitpid_block` / `sys_waitpid_any_block` | `(pid) → status` · `() → status` | v6.6.7 (1.57.7 `WAIT_BLOCK`) — block in the kernel until the child exits. pid < 0 and > 254 are refused: `0x100 \| -1` is the NON-blocking wait-any poll, which reaps whichever child exited. Decode with `WIFEXITED`/`WEXITSTATUS`/`WIFSIGNALED`/`WTERMSIG` (ABI §4.9; SIGKILL = 265) |
| `sys_thread_create` · `sys_thread_exit` | `(desc) → tid/-1/-11` · no return | 6.8.1 (agnos 1.58.0, #117 / #118) — start a thread from a 40-byte descriptor `{ entry, stack top, argument, FS base, address of a u32 tid word }` / end the calling one. The entry must not return, and the stack top is 8 past a multiple of 16. -11: none of the machine's 48 slots is free. The kernel stores 0 in the tid word and wakes it once the thread's stack may be freed. `thread_create` (thread.cyr) does all of it |
| `sys_futex` | `sys_futex(uaddr, op, val, timeout_ms) → 0/-11/-110/-1 · count` | 6.8.1 (agnos 1.58.0, #119) — `FUTEX_WAIT` (0) sleeps while the u32 at `uaddr` is `val`, at most `timeout_ms` (< 0: no limit): 0 woken, -11 it was not `val`, -110 the time ran out. `FUTEX_WAKE` (1) wakes at most `val` waiters and answers how many |
| `sys_thread_self` | `sys_thread_self(op, val) → tid / 0 / value / -1` | 6.8.1 (agnos 1.58.0, #120) — `THS_TID` (0) the caller's thread id (the first thread's is the pid), `THS_SET_FS` (1) / `THS_GET_FS` (2) its FS base, which `thread_local.cyr` owns. -1 on an older kernel |
| `sys_kill_tree` · `sys_spawn_limits` · `sys_sock_peer` · `sys_sched_yield_to` | | v6.6.7 — `kill`#16 with `KILL_TREE`; #107 one-shot caps for the next child (`(0, 0)` probes AND disarms); #106 the packed remote address of a conn; #108 the directed yield |
| `sys_read_nb` / `sys_write_nb` | `(fd, buf, n)` | v6.6.7 — the O_NONBLOCK forms (a4 = 1): read → -2 "nothing yet", write → 0 when a full pipe takes nothing. `sys_read` / `sys_write` pass a4 = 0 and BLOCK on pipes and channels (agnos 1.57.8 / 1.57.9) |
| `sys_getcwd` | `sys_getcwd(buf, size) → n/-1/-38` | 6.7.22 (agnos 1.57.18, #113) — the working directory and its NUL into `buf`; the length does NOT count the NUL (Linux's getcwd(2) counts it). -1 when it does not fit, with nothing written; -38 on an older kernel. `sys_chdir` (#112) answers 0 / -1 there since the same release, where it was -38 |
| `sys_open_mode` | `sys_open_mode(name, namelen, flags, mode) → fd/-1` | 6.7.22 (agnos 1.57.18) — `sys_open` whose create stores `mode` (0..07777) as given; agnos has no umask. A mode outside that range is -1 with nothing created. FAT / exFAT and an older kernel ignore the mode. `file_open` takes it on every target |
| `sys_epoll_set` | `sys_epoll_set(epfd, target, events) → 0/-1` | 6.7.22 (agnos 1.57.17, #20 op 3) — watch `target` for `events` (`EPOLLIN`, `EPOLLOUT`, `EPOLLRDHUP`; `EPOLLERR` / `EPOLLHUP` always come), replacing its watch; 0 events deletes it. `target` is a signalfd, timerfd, kernel-socket, (1.57.18) channel or (1.58.0) pipe fd, `EP_TCP \| id` for a TCP conn or listener the caller owns, or `EP_KEYS` (6.8.1, agnos 1.58.0) for the keys: `EPOLLIN` when `sys_kbscan` would return a scancode. -1: not watchable. `sys_epoll_ctl(epfd, op, fd)` keeps agnos's own ops, 1 (watch for input) and 2 (clear ALL, not Linux's DEL) |
| `sys_epoll_wait` | `sys_epoll_wait(epfd, events, max, timeout) → n/0/-4/-1` | 6.7.22 — Linux's four arguments (it took three and only polled): at most `timeout` ms, 0 polls, < 0 no limit; -4 a signal came first. A record is 12 bytes, `{u32 mask; u64 target}`. A kernel before agnos 1.57.18 is polled, asleep in between. ⚠ A kernel before agnos 1.57.20 never frees an instance's watch list: keep one per process |
| `sys_sock_connect_dl` | `sys_sock_connect_dl(dst_ip, dst_port, src_port, ms) → conn_id/-1` | 6.7.22 (agnos 1.57.18, #47 with `SC_TIMED`) — `sys_sock_connect` bounded by `ms`: > 0 at most that long (and ~8 s), < 0 the ~8 s alone, 0 no wait at all — the id at once, then `EPOLLOUT` on `EP_TCP \| id` is connected and `EPOLLERR` / `EPOLLHUP` refused. -1 is a refusal and a deadline alike; `net_connect_nb` tells them apart. An older kernel ignores `ms` |
| `sys_power_source` | `sys_power_source() → word/-1` | 6.7.22 (agnos 1.57.18, #114) — what the machine runs on, one cached word: the state is `w & 0xFF` (`PSRC_UNKNOWN` 0, `PSRC_MAINS` 1, `PSRC_BATTERY` 2), the `PSRC_F_*` bits above it say why, so never compare the whole word. Negative on a kernel before 1.57.18 |
| `sys_boot_kernel` | `sys_boot_kernel(op, fd) → word / 0 / -1..-8` | 6.7.23 (agnos 1.57.20, #116) — the boot partition's kernel. `BKO_STATE`: a word of `BKS_*` bits (test a bit, never the whole word), negative only on a kernel before 1.57.20; `fd` is ignored. `BKO_INSTALL`: the kernel in the open regular file `fd` is written, read back and compared, and tried once at the next boot → 0, or the negative of a `BKE_*` (`BKE_ARG` 1, `BKE_IMAGE` 2, `BKE_ESP` 3, `BKE_TRIAL` 4, `BKE_SPACE` 5, `BKE_IO` 6, `BKE_BUSY` 7, `BKE_LOADER` 8). It becomes the default only if it comes up; nothing confirms it from user space |
| `sys_getpeername` / `sys_getsockname` | `(fd, addr, addrlen) → 0/-1/-38` | v6.6.7 — the portable pair on agnos, via #106 (peer) and the bind stash (local; a client conn has no local port on agnos → -38) |

The reverse direction (6.7.9): the agnos peer declares `sys_ioctl(fd, request, argp)` and
`sys_fstatat(dirfd, path, buf, flags)` so portable source naming them compiles for agnos without
an `#ifdef`; agnos has neither call, so both return -38, as its `sys_ppoll` does — and its
`sys_fstat` (no fstat by fd) and `sys_access` (no access(2)), which answered -1 through 6.7.19
(6.7.20's a5).

### sys.cyr (v6.1.28)

System introspection: uname, sysinfo, the calling thread's id and a root check. Raw return
convention — the queries return 0 / -errno and the accessors plain values. Linux and agnos issue
the real `uname` / `sysinfo` calls; macOS synthesises both from `sysctl(2)` into the same
Linux-shaped buffers (v6.5.16), so every accessor works unchanged there; Windows returns -38
(not wired). The agnos `utsname` and `sysinfo` structs have their own layouts — use the `UTS_*` /
`SI_*` offsets and `UTS_SIZE` / `SYSINFO_SIZE` rather than literals. Includes: syscalls.

| Function | Signature | Description |
|----------|-----------|-------------|
| `sys_uname` | `sys_uname(out) → 0/-errno` | Fill a caller buffer of at least `UTS_SIZE` bytes |
| `uname_hostname` / `uname_release` / `uname_machine` | `(uts) → cstr` | Pointers into a filled `utsname` buffer |
| `sys_sysinfo` | `sys_sysinfo(out) → 0/-errno` | Fill a caller buffer of at least `SYSINFO_SIZE` bytes |
| `sys_sysinfo_n` | `sys_sysinfo_n(out, len) → 0/-errno` | agnos: ask for the tail bands too (`SYSINFO_SIZE_CPU` / `_BLK` / `_FULL`); a short `len` leaves a band unwritten, it does not fail. Elsewhere `len` is ignored |
| `sysinfo_uptime` / `sysinfo_total_memory` / `sysinfo_free_memory` / `sysinfo_procs` | `(info) → n` | Seconds, bytes (Linux's `mem_unit` applied, saturating) and the process count from a filled buffer |
| `sysinfo_cpu_user` / `sysinfo_cpu_kern` | `(buf, cpu) → ticks/-1` | agnos only: per-core 100 Hz ticks in ring 3 / ring 0 (`cpu` 0..3) |
| `sysinfo_blk_read` / `sysinfo_blk_write` | `(buf, tag) → sectors/-1` | agnos only: cumulative sectors per block-device tag |
| `sys_sched_kicks` | `sys_sched_kicks() → n/-1/-errno` | agnos: reschedule IPIs sent since boot (-1 from a kernel older than 1.57.9); -ENOSYS elsewhere: -78 on macOS (Darwin's ENOSYS, since 6.7.16), -38 on Linux, Windows and cx |
| `system_uptime` / `system_total_memory` / `system_free_memory` | `() → n/-errno` | One-call forms of the accessors |
| `sys_gettid` | `sys_gettid() → tid/-errno` | Thread id: Linux `gettid`, agnos `thread_self`#120 (its pid on a kernel before 1.58.0); -ENOSYS where it is not wired: -78 on macOS (Darwin's ENOSYS, since 6.7.16), -38 on Windows and cx |
| `is_root` | `is_root() → 0/1` | Effective uid 0 (Linux, macOS), uid 0 (agnos); always 0 on Windows |

## Identity & Authentication

Pure-cyrius parsers for `/etc/passwd`, `/etc/group`, `/etc/shadow` that bypass glibc NSS entirely — same architectural stance musl libc takes. Added in v5.5.26 (pwd/grp) and v5.5.27 (shadow/pam) as the landing for the NSS-dispatch work that the v5.5.23-25 arc proved was not tractable through glibc's dlopen surface. See `docs/development/issues/archived/dynlib-nss-bootstrap.md` for the full why.

### pwd.cyr (v5.5.26)

`/etc/passwd` reader. Caller protocol: 56 B `pwrec` (uid, gid, name ptr, passwd ptr, gecos ptr, dir ptr, shell ptr) + a `strbuf` scratch for the string fields.

| Function | Signature | Description |
|----------|-----------|-------------|
| `pwd_getpwuid` | `(uid, pwrec, strbuf, strbufsz) → 1/0/-1/-2` | Look up by uid (legacy int-return) |
| `pwd_getpwnam` | `(name, pwrec, strbuf, strbufsz) → 1/0/-1/-2` | Look up by name (legacy) |
| `pwd_getpwuid_r` | `(uid, pwrec, strbuf, strbufsz) → Result<0, PwdError>` | Result variant (v5.8.31) |
| `pwd_getpwnam_r` | `(name, pwrec, strbuf, strbufsz) → Result<0, PwdError>` | Result variant (v5.8.31) |
| `pwd_invalidate_cache` | `() → 0` | Force re-read on next call |
| `pwd_uid` / `pwd_gid` / `pwd_name` / `pwd_passwd` / `pwd_gecos` / `pwd_dir` / `pwd_shell` | `(pwrec) → value` | Accessors |

Legacy returns: `1` = found, `0` = not found, `-1` = `/etc/passwd`
unreadable, `-2` = strbuf too small.

`/etc/passwd`, `/etc/group` and `/etc/shadow` are read whole on a module's first lookup and kept until its
`*_invalidate_cache`. A file over 16 MiB is "unreadable" (`-1` from every lookup), never the first part of it
(6.8.3: only the first 128 KiB was read, and an account or a membership past them did not exist).

Any number of threads may look something up at the same time, the program's first lookups included: one thread reads the
file and the others wait for it (6.8.3: a first lookup made by two threads at once could answer wrongly). Do not call a
module's `*_invalidate_cache` while another thread looks something up in it: the text that thread is reading becomes 0.

A lookup copies the record it found into the caller's buffers and no other: on `0` and `-1` they are as they were, and
`-2` is about the record asked for (6.8.3: `shadow_getspnam` for an unknown user left the last user's hash in `strbuf`,
and a longer record before the one asked for was `-2`).

A uid or gid is 0 .. 4294967295, or down to -2147483648 in the signed form (macOS's `nobody` is -2). A line with any
other id is malformed and skipped (6.8.3: 18446744073709551616 was uid 0).

`enum PwdError { PwdNotFound; PwdLoadFailed; PwdBufTooSmall; PwdOther; }`.
`_r` variants map `1`→`Ok(0)`, `0`→`Err(PwdNotFound)`,
`-1`→`Err(PwdLoadFailed)`, `-2`→`Err(PwdBufTooSmall)`.

### grp.cyr (v5.5.26)

`/etc/group` reader with `getgrouplist` semantics matching glibc (primary gid prepended, supplementary gids appended for every group that lists `user` as a member).

| Function | Signature | Description |
|----------|-----------|-------------|
| `grp_getgrgid` | `(gid, grrec, strbuf, strbufsz) → 1/0/-1/-2` | Look up by gid (legacy) |
| `grp_getgrnam` | `(name, grrec, strbuf, strbufsz) → 1/0/-1/-2` | Look up by name (legacy) |
| `grp_getgrouplist` | `(user, primary_gid, gid_buf, max) → count / -1 / -2` | All gids for user, in i64 slots (legacy) |
| `grp_setgroups` | `(gids, n) → 0 / -1 / -12 / -22 / -38` | Set the calling thread's groups (macOS: the process's) to an i64 list, `grp_getgrouplist`'s (6.8.2). On Linux call it before the first thread starts |
| `grp_getgrgid_r` / `grp_getgrnam_r` | `(...) → Result<0, GrpError>` | Result variants (v5.8.31) |
| `grp_getgrouplist_r` | `(user, primary_gid, gid_buf, max) → Result<count, GrpError>` | Result variant (v5.8.31) |
| `grp_invalidate_cache` | `() → 0` | Force re-read on next call |
| `grp_gid` / `grp_name` / `grp_passwd` | `(grrec) → value` | Accessors |

24 B `grrec`.
`enum GrpError { GrpNotFound; GrpLoadFailed; GrpBufTooSmall; GrpOther; }`.
A `gid_buf` too small is -2 from `grp_getgrouplist` and `Err(GrpBufTooSmall)` from
`grp_getgrouplist_r`. Neither says how many slots the list takes: retry with a larger buffer.

The kernel's group list is 32-bit ids, and `grp_getgrouplist` fills 64-bit slots. Set its list with
`grp_setgroups`, which packs it: handed to `sys_setgroups` as it is, {1000, 27} sets the groups 0 and 1000.
`grp_setgroups` answers -1 without the right to set groups, -12 without memory for the packed list, -22 for a
negative count, a count over 65536, an id outside 0 .. 4294967295 or one the kernel knows no group for here (an id
its user namespace does not map, and 4294967295 on Linux), and -38 where the target has no such call (Windows,
agnos, cx).

### shadow.cyr (v5.5.27)

`/etc/shadow` reader. On a normal Linux system the file is mode `0600 root:root`; non-root callers get `rc=-1` (EACCES). For non-root authentication, use `lib/pam.cyr` below — same path `pam_unix.so` itself takes from unprivileged processes.

| Function | Signature | Description |
|----------|-----------|-------------|
| `shadow_getspnam` | `(name, sprec, strbuf, strbufsz) → 1/0/-1/-2` | Look up by username (legacy) |
| `shadow_getspnam_r` | `(name, sprec, strbuf, strbufsz) → Result<0, ShadowError>` | Result variant (v5.8.31) |
| `shadow_invalidate_cache` | `() → 0` | Set every hash the module holds to 0 and read the file again on the next call. Call it once no more hashes are needed (6.8.3: the hashes stayed in memory) |
| `shadow_name` / `shadow_hash` / `shadow_last_change` | `(sprec) → value` | Accessors |

24 B `sprec` (name, hash, last_change). `last_change` is a day from 0 to 2147483647, or -1 for an empty field and for
one that is no such number (6.8.3: `-1` was day 0, which means "must change the password"). The hash is the full crypt(3)
encoding (`$6$salt$hash` / `$5$salt$hash` / `*` / `!`).
`enum ShadowError { ShadowNotFound; ShadowLoadFailed; ShadowBufTooSmall; ShadowOther; }`.
`ShadowLoadFailed` typically signals "no read access to /etc/shadow"
(caller is non-root); use `pam_unix_authenticate` (below) for the
non-root authentication path.

### pam.cyr (v5.5.27)

Non-root password verification via the setuid-root `unix_chkpwd` helper that Linux-PAM ships for exactly this purpose. Forks the helper, pipes the password to its stdin, returns based on its exit code. Works against any NSS backend the system is configured for (`files`, LDAP, SSSD, …) — `unix_chkpwd` does a normal glibc lookup inside its setuid environment.

| Function | Signature | Description |
|----------|-----------|-------------|
| `pam_unix_available` | `() → 0/1` | `1` if `/usr/sbin/unix_chkpwd` or `/usr/bin/unix_chkpwd` is present |
| `pam_unix_authenticate` | `(user, password) → PAM_AUTH_*` | Verify `password` for `user` (legacy int-return) |
| `pam_unix_authenticate_r` | `(user, password) → Result<0, PamError>` | Result variant (v5.8.31) |

Legacy return constants:

| Constant | Value | Meaning |
|----------|-------|---------|
| `PAM_AUTH_OK` | `0` | Password verified |
| `PAM_AUTH_FAIL` | `1` | Rejected (wrong password, locked, disabled, no password set) |
| `PAM_AUTH_HELPER_MISSING` | `-2` | `unix_chkpwd` not on system |
| `PAM_AUTH_PIPE_FAILED` | `-3` | `sys_pipe` errored |
| `PAM_AUTH_FORK_FAILED` | `-4` | `sys_fork` errored |
| `PAM_AUTH_EXEC_FAILED` | `-5` | Helper present but couldn't run |

The helper runs as `unix_chkpwd <user> nonull` (6.8.0): an account with no password never authenticates —
an empty field in `/etc/shadow` or `/etc/passwd`, or a stored hash of the empty string, is `PAM_AUTH_FAIL`
for the empty password as for any other. There is no opt-in for passwordless accounts. Through 6.7.24 the
mode was `nullok`, and all three took the empty password.

`PAM_MAX_PASSWORD` (`512`, 6.7.18): the longest password `pam_unix_authenticate` passes on —
`unix_chkpwd` reads at most `PAM_MAX_RESP_SIZE` (512) bytes, so a longer one is `PAM_AUTH_FAIL`
before anything runs. It tells the value only: the bound is the private const `_PAM_MAX_PASSWORD`,
which also sizes the stack copy the password is written from, so writing the var changes nothing.

`enum PamError { PamAuthFail; PamHelperMissing; PamPipeFailed; PamForkFailed; PamExecFailed; PamOther; }`.
`pam_unix_authenticate_r` maps `PAM_AUTH_OK`→`Ok(0)` and every
non-zero code to its corresponding variant. `pam_unix_available`
stays bool-returning — no Err semantics needed.

An inline cyrius SHA-512-crypt implementation (for root consumers that want to skip the subprocess fork) was considered for v5.5.27 but deferred — Drepper's algorithm is ~120 LoC of error-prone interleaved hashing, and `unix_chkpwd` is ~1 ms and covers every crypt type the system supports automatically. Can land as a future patch if a zero-fork consumer needs it.

### random.cyr (v5.7.35)

Kernel-entropy source via `getrandom(2)`. Linux 3.17+, available on
x86_64 (syscall 318), aarch64 and riscv64 (syscall 278 on both). agnosys-surfaced
when its drm/luks/security work needed a libc-free entropy path.

| Function | Signature | Description |
|----------|-----------|-------------|
| `random_bytes` | `random_bytes(buf, len) → bytes_written` | Fill `buf` with `len` bytes; loops on short reads (getrandom returns short for >256-byte requests) |

Plus the `GrndFlag` enum:

| Constant | Value | Meaning |
|----------|-------|---------|
| `GRND_NONBLOCK` | `0x0001` | Non-blocking; `EAGAIN` if pool not yet initialized |
| `GRND_RANDOM` | `0x0002` | Use `/dev/random` pool (vs the default `/dev/urandom` semantics) |
| `GRND_INSECURE` | `0x0004` | Allow uninitialized pool — only for non-cryptographic uses (Linux 5.6+) |

### security.cyr (v5.7.35; whole since 6.8.3)

Landlock, Linux's sandbox a process puts itself in (5.13 and later, no root needed). The module holds the constants of
`linux/landlock.h` as of Linux 7.4 and two fns; the three calls are `lib/syscalls.cyr`'s. The structs' layouts are in the
module's header.

| Function | Signature | Description |
|----------|-----------|-------------|
| `landlock_abi` | `landlock_abi() → i64` | 6.8.3 — the running kernel's Landlock ABI, 1 and up; 0 when it has none (an older Linux, one built or started without it, every other system) |
| `landlock_fs_rights` | `landlock_fs_rights(abi) → mask` | 6.8.3 — every file right a kernel of that ABI knows: what a program that wants no file but those its rules allow puts in `handled_access_fs`. A kernel refuses a right it does not know (-22). 0 for an `abi` under 1 |

The steps, in this order (each answers 0, or a negative errno, and each answer is worth reading):

```cyrius
var abi = landlock_abi();                                  # 0: nothing below restricts anything
var attr: i64[1];
attr[0] = landlock_fs_rights(abi);                         # HANDLED: taken away unless a rule gives it back
var rs = sys_landlock_create_ruleset(&attr, 8, 0);
var rule[12];                                              # u64 allowed_access, then an s32 descriptor
store64(&rule, LANDLOCK_ACCESS_FS_READ_FILE | LANDLOCK_ACCESS_FS_READ_DIR);
store32(&rule + 8, sys_open("/usr", 0x280000, 0));         # O_PATH | O_CLOEXEC
sys_landlock_add_rule(rs, LANDLOCK_RULE_PATH_BENEATH, &rule, 0);
sys_prctl(38, 1, 0, 0, 0);                                 # PR_SET_NO_NEW_PRIVS: without it the next call is -1
sys_landlock_restrict_self(rs, 0);
```

⚠ A right that is not handled stays open to the program, and so does a file it opened before. The restriction covers the
calling thread and what it starts from then on, not the threads that are already running (`LANDLOCK_RESTRICT_SELF_TSYNC`,
ABI 8, covers those too).

| `LandlockAccessFs` | Bit | Use |
|------|-----|-----|
| `LANDLOCK_ACCESS_FS_EXECUTE` | `1<<0` | Execute file |
| `LANDLOCK_ACCESS_FS_WRITE_FILE` | `1<<1` | Open for write |
| `LANDLOCK_ACCESS_FS_READ_FILE` | `1<<2` | Open for read |
| `LANDLOCK_ACCESS_FS_READ_DIR` | `1<<3` | Open dir |
| `LANDLOCK_ACCESS_FS_REMOVE_DIR` | `1<<4` | rmdir |
| `LANDLOCK_ACCESS_FS_REMOVE_FILE` | `1<<5` | unlink |
| `LANDLOCK_ACCESS_FS_MAKE_*` | `1<<6` … `1<<12` | mknod char/dir/reg/sock/fifo/block/sym |
| `LANDLOCK_ACCESS_FS_REFER` | `1<<13` | Link or rename into another directory (ABI 2). Denied by any ruleset that handles a file right, handled or not |
| `LANDLOCK_ACCESS_FS_TRUNCATE` | `1<<14` | truncate, ftruncate, `O_TRUNC` (ABI 3) |
| `LANDLOCK_ACCESS_FS_IOCTL_DEV` | `1<<15` | ioctl on a device (ABI 5) |
| `LANDLOCK_ACCESS_FS_RESOLVE_UNIX` | `1<<16` | Connect to a UNIX socket by its path (ABI 9) |

| Other constants (6.8.3) | Values | Use |
|------|-----|-----|
| `LANDLOCK_ACCESS_NET_BIND_TCP`, `_CONNECT_TCP`, `_BIND_UDP`, `_CONNECT_SEND_UDP` | 1, 2, 4, 8 | `handled_access_net`, and a port rule's rights (TCP ABI 4, UDP ABI 10) |
| `LANDLOCK_SCOPE_ABSTRACT_UNIX_SOCKET`, `LANDLOCK_SCOPE_SIGNAL` | 1, 2 | `scoped`: no such socket, no signal, outside the sandbox (ABI 6) |
| `LANDLOCK_PERMISSION_NAMESPACE_USE`, `_CAPABILITY_USE` | 1, 2 | `handled_permissions` (ABI 12) |
| `LANDLOCK_RULE_PATH_BENEATH`, `_NET_PORT`, `_NAMESPACE`, `_CAPABILITY` | 1, 2, 3, 4 | `sys_landlock_add_rule`'s rule types |
| `LANDLOCK_CREATE_RULESET_VERSION`, `_ERRATA`; `LANDLOCK_ADD_RULE_QUIET`; `LANDLOCK_RESTRICT_SELF_LOG_SAME_EXEC_OFF`, `_LOG_NEW_EXEC_ON`, `_LOG_SUBDOMAINS_OFF`, `_TSYNC`, `_NO_NEW_PRIVS` | 1, 2; 1; 1, 2, 4, 8, 16 | the three calls' flags |

---

## Concurrency

OS threads, atomics, async runtime, and portable locks.

### thread.cyr

OS thread creation and synchronization: clone + futex on Linux, where each thread gets its own mmap'd stack and a TLS block installed at clone time. The other targets route to a peer with the same public surface — `thread_win` (Win32 threads), `thread_macos` (libSystem `pthread_create` on arm64 since v6.5.44, raw `bsdthread_*` on x86 since 6.6.19, joins and channels parked on `__ulock`) and `thread_agnos` (6.8.1: `thread_create`#117 and `futex`#119 on an agnos kernel that has them, 1.58.0 or later; on an older one bodies run inline. See the capabilities and the agnos note below).

| Function | Signature | Description |
|----------|-----------|-------------|
| `thread_create` | `thread_create(fp, arg) → ptr` | Create and spawn a thread running `fn(arg)`; returns thread struct pointer or 0 on failure. A thread whose stack cannot get its guard page is refused too (6.8.3, Linux and x86 macOS; it ran without one, and an overrun wrote into whatever is mapped below): at `vm.max_map_count` the guard needs one mapping more than the stack |
| `thread_create_detached` | `thread_create_detached(fp, arg) → 1/0` | v6.5.8 — spawn a thread nobody joins; the child releases its own stack + TLS on exit. **Returns a boolean, not a handle, deliberately** — a handle would invite `thread_join`, whose `munmap_stack` would double-unmap a range the child already released. Fixes the leak that degraded a thread-per-request server to `thread_create` returning 0 after ~65 K spawns (`vm.max_map_count`) |
| `thread_join` | `thread_join(t) → 0/-1` | Block until thread completes; frees its stack. -1 for a null handle, and on Windows for one that cannot be waited on (closed already, or without the right): the thread may still run then, so free nothing it uses, and the handle is left open (6.8.3; it was closed and the answer was 0). On Linux the handle and the thread's TLS block live in that mapping too (6.7.19), so join frees them; on macOS the next `thread_create` uses them again (6.7.22). The handle is gone after it on every target |
| `thread_is_done` | `thread_is_done(t) → 1/0/-1` | v6.5.8 — non-blocking "has it finished?" on a `thread_create` handle (-1 if null). Enables the reaper shape — poll while running, join once it returns 1. ⛔ **Valid only BEFORE `thread_join`**: join consumes the handle (on Windows it `CloseHandle`s it), so a post-join query inspects a closed handle and reports "not done". A detached thread has no handle by design |
| `gettid` | `gettid() → i64` | Get current thread ID |
| `mmap_stack` | `mmap_stack(size) → ptr/-errno` | Map a thread stack of `size` bytes with a guard page below it; the lowest usable address, or -errno with nothing left mapped. A guard page that cannot be set is such a failure (6.8.3) |
| `munmap_stack` | `munmap_stack(addr, size) → 0/-errno` | Free thread stack via munmap |
| `mutex_new` | `mutex_new() → ptr` | Create a mutex (lib/sync.cyr's 8-byte cell, 0 = unlocked) |
| `mutex_lock` | `mutex_lock(m) → 0` | Acquire mutex; parks when contended (futex / `__ulock` / WaitOnAddress; acquire barrier) |
| `mutex_trylock` | `mutex_trylock(m) → 1/0` | 6.7.21 — acquire without waiting: 1 taken, 0 held (see sync.cyr below) |
| `mutex_timedlock` | `mutex_timedlock(m, deadline_ns) → 1/0` | 6.7.21 — acquire by an absolute `clock_now_ns` deadline: 1 taken, 0 the deadline passed first (see sync.cyr below) |
| `mutex_unlock` | `mutex_unlock(m) → 0` | Release mutex; wakes one waiter (release barrier) |
| `chan_new` | `chan_new(cap) → ptr` | Create a bounded MPMC channel with capacity cap; 0 when refused or `cap` is negative. One `freelist.cyr` block since 6.7.22 (the heap on cx): release it with `chan_free`; `alloc_reset()` and `alloc_pop()` do not |
| `chan_send` | `chan_send(ch, val) → 0/-1` | Send value to channel (blocks if full where `CHAN_BLOCKING == 1`; on a serial peer it answers at once; returns -1 if closed) |
| `chan_recv` | `chan_recv(ch) → val` | Receive from channel (blocks if empty where `CHAN_BLOCKING == 1`; on a serial peer it answers at once; returns 0 once closed and empty) |
| `chan_try_send` | `chan_try_send(ch, val) → 0/-1/-2` | Non-blocking send: 0 enqueued, -1 closed, -2 full (nothing enqueued — the caller drops, retries or sheds). Same contract on every target |
| `chan_try_recv` | `chan_try_recv(ch) → val/0` | Non-blocking receive (returns 0 if empty or closed) |
| `chan_close` | `chan_close(ch) → 0` | Close channel; wakes every blocked receiver (0) and sender (-1) |
| `chan_free` | `chan_free(ch) → 0` | 6.7.22 — release a channel **no thread is using** (join its threads first); 0 for a null channel. Queued values are dropped, not freed. On cx it keeps the memory |

Two capabilities, exported by every thread peer, say what a target can do — ask them, never
test a target name: `THREADS_CONCURRENT` (1 = `thread_create` starts a second thread; 0 = the
body runs inline at create) and `CHAN_BLOCKING` (1 = `chan_recv` / `chan_send` block and any
number of producer and consumer threads may share the ring; 0 = no second thread exists to end
a wait). Both capabilities: Linux 1 · macOS 1 (arm64 and x86) · Windows 1 · cx 0 · agnos the
kernel's own answer, read when the program starts: 1 from agnos 1.58.0, 0 before (6.8.1; 0 on every
kernel until then). A pool of workers that loops on `chan_recv` needs `CHAN_BLOCKING == 1`.

**agnos (6.8.1).** Processes and threads share 48 slots, the whole machine's, so `thread_create` answers
0 far sooner than on Linux: a pool must run with the threads it got. A stack is `THREAD_STACK_SIZE` =
512 KB (a public var there: set it before starting a thread that needs another size, 32 KB at least) and
has no guard page: an overrun is found when the thread's body returns, and ends the program with
status 70. `sys_exit` ends the process from any thread; to end one thread, return from its body.

⚠ **Fork from a threaded program with `fork_safe()`** (`freelist.cyr`, 6.7.19), not a bare
`sys_fork()`. fork copies only the calling thread: an allocator lock another thread holds at
that moment stays held in the child, and the child's first allocation spins for ever. A child
that only `execve`s without allocating is unaffected (`process.cyr`'s `run` / `spawn` build
their argv on the stack). `async_timeout` and `fork_with_pre_exec`, whose child runs your code, fork with it since
6.8.1.

⚠ `chan_*` here is the **in-process MPMC thread channel**. agnos's kernel
channel syscalls (`#97 chan_op`, minted v6.5.8) are deliberately named
`sys_chan_*` — reusing `chan_send`/`chan_recv`/`chan_close` would have let
last-definition-wins silently replace the MPMC channel on agnos only.

### thread_local.cyr (v6.0.61)

Per-thread slot storage (TLS): **128 slots × 8 bytes** per thread. The public `TLOCAL_MAX_SLOTS` reports
the count; the storage is sized by a `const`, so writing the var changes nothing (6.7.9). On Linux the
block hangs off the CPU thread-pointer register (`%fs` on x86_64, `TPIDR_EL0` on aarch64, `tp` on
riscv64) and each worker gets a fresh one at clone time; Windows uses the Win32 TLS API (one TlsAlloc index, a block
per thread); macOS owns its thread-pointer register, so each real thread's block is found through
a `TPIDRRO_EL0`-keyed registry on arm64 (v6.5.44) and the gs base on x86 (6.6.19); agnos keeps
the first thread's slots in one array and gives every later thread a block through `%fs` (6.8.1; before agnos
1.58.0 threads run one after another and all use the array); cx, single-threaded, keeps one array.
Includes: syscalls, alloc, atomic, mmap.
The Linux block `thread_local_init` installs and the Windows blocks are private mappings, never the
bump heap, so a slot keeps its value across `alloc_reset()` (6.7.19; until then a reset handed the
block to the program's next allocation).
No thread is ever handed another thread's slots (6.7.18). On arm64 macOS the registry grows by
64-entry chunks, so any number of threads may be live: `thread_create` returns 0 when a chunk, the
thread's control block or its slot block cannot be allocated, or `pthread_create` fails. A slot access from a thread no `thread_create` started is refused with a
named line and exit 70. Until 6.7.18, a thread past the 64th live one used the main thread's
slots.

Slots 0–15 are reserved for applications that pick a fixed slot; a library takes its slot from
`thread_local_alloc()` (16 and up) so two libraries never write the same one.

| Function | Signature | Description |
|----------|-----------|-------------|
| `thread_local_init` | `thread_local_init() → 1/0` | Install the main thread's block (workers get theirs at creation); call on the main thread before spawning; returns 1 on success, 0 when the block cannot be had (on Windows too since 6.7.19; it answered 1 there) |
| `thread_local_alloc` | `thread_local_alloc() → slot/-1` | Hand out the next free library slot (monotonic, ≥ 16), or -1 once the 128 are used: test for it, -1 is no slot (6.8.3). Call once, from any thread, and keep the index in your own global (v6.4.65). A claim is a CAS, so claims made at once on several threads get distinct slots (6.7.19; until then two could be handed the same slot) |
| `thread_local_get` | `thread_local_get(slot) → i64` | Read value from slot (0 on fresh slots). A slot outside 0–127, the -1 of an exhausted `thread_local_alloc` among them, ends the program with a named line and exit 70, on every target (6.8.3; it was read, or written, wherever it landed) |
| `thread_local_set` | `thread_local_set(slot, val) → 0` | Write value to slot; a slot outside 0–127 as for `thread_local_get` |
| `thread_local_use_foreign_tls` | `thread_local_use_foreign_tls() → 0` | For cyrius code hosted inside a glibc process (a C launcher): leave the thread-pointer register to glibc and keep the slots in one array, owned by the thread that calls this first. Call it on that thread, before any other `thread_local_*`. Any other thread's slot access is refused with a named line and exit 70; a fork child's first thread takes the array over (6.7.18). Each access costs one `gettid` in this mode |

### atomic.cyr

Atomic memory primitives for concurrent code. Provides race-safe 8-byte load-modify-write and memory-ordering operations. Uses `lock cmpxchg`/`lock xadd`/`mfence` on x86_64; LL-SC loops, `ldar` / `stlr` and `dmb ish` on aarch64; an `lr.d` / `sc.d` loop, `amoadd.d` and fences on riscv64 (6.8.1); plain load/compare/store on cx, whose VM is single-threaded (v6.6.8 — before that `atomic_cas` / `atomic_fetch_add` had empty bodies on cx and every CAS reported failure).

| Function | Signature | Description |
|----------|-----------|-------------|
| `atomic_load` | `atomic_load(ptr) → i64` | Atomic 8-byte load (aligned i64 loads are atomic on every architecture); no ordering |
| `atomic_store` | `atomic_store(ptr, val) → 0` | Atomic 8-byte store; no ordering |
| `atomic_load_acquire` | `atomic_load_acquire(ptr) → i64` | Load-acquire: no later access of this thread is performed before it — the reader's half of a flag publish (6.7.20). aarch64 `ldar`; riscv64 `ld` and `fence r, rw`; a plain load on x86_64 (TSO) and cx. `ptr` must be 8-aligned |
| `atomic_store_release` | `atomic_store_release(ptr, val) → 0` | Store-release: every earlier access of this thread is performed before it — the writer's half (6.7.20). aarch64 `stlr`; riscv64 `fence rw, w` and `sd`; a plain store on x86_64 and cx. `ptr` must be 8-aligned |
| `atomic_cas` | `atomic_cas(ptr, expected, new) → 1/0` | Compare-and-swap; returns 1 if swapped, 0 if not. Acquire-release on aarch64 (`ldaxr` / `stlxr`) and riscv64 (`lr.d.aq` / `sc.d.rl`), a full barrier on x86 (`lock cmpxchg`); bracket with `atomic_fence()` for a full barrier everywhere |
| `atomic_fetch_add` | `atomic_fetch_add(ptr, delta) → old` | Atomic increment; returns old value (pre-add). Acquire-release on aarch64 and riscv64 (`amoadd.d.aqrl`), a full barrier on x86 (`lock xadd`) |
| `atomic_fence` | `atomic_fence() → 0` | Full memory barrier (`mfence` on x86; `dmb ish` on aarch64; `fence rw, rw` on riscv64) |

### sync.cyr (v6.1.16)

Portable process-internal mutex with acquire/release memory ordering. Linux
x86_64, aarch64 and riscv64 use a **three-state** futex lock (v6.5.9 — Drepper "Futexes Are
Tricky", Mutex Take 3: `0` free / `1` held-no-waiters / `2` held-waiters-may-be-parked);
macOS runs the same three-state lock parked on Darwin's `__ulock` (`lib/sync_macos.cyr`, v6.5.44 —
a busy-wait spinlock before that); Windows runs it parked on kernelbase's `WaitOnAddress`
(`lib/sync_windows.cyr`, 6.7.21 — an SRWLOCK before, which could not wait with a deadline); agnos
runs it on `futex#119` from agnos 1.58.0 (6.8.1). An older agnos, whose threads run one after another, and cx,
single-threaded, never wait: the cell records the hold. Includes: atomic, alloc, syscalls,
chrono (`mutex_timedlock`'s clock) and the per-OS `sync_*` peer.

| Function | Signature | Description |
|----------|-----------|-------------|
| `mutex_new` | `mutex_new() → ptr` | Create mutex (8-byte cell = `MUTEX_SIZE`, 0=unlocked) |
| `mutex_lock` | `mutex_lock(m) → 0` | Acquire (blocking; acquire barrier). Uncontended = one CAS, no syscall |
| `mutex_trylock` | `mutex_trylock(m) → 1/0` | 6.7.21 — acquire without waiting: 1 when it took the lock (acquire barrier), 0 when the lock is held. One CAS, never a syscall. cx, and an agnos kernel before 1.58.0: 0 for a held cell — held by the caller's own thread, or on agnos by the thread whose inline `thread_create` is running the caller |
| `mutex_timedlock` | `mutex_timedlock(m, deadline_ns) → 1/0` | 6.7.21 — acquire by `deadline_ns`, an ABSOLUTE time on `clock_now_ns` (`clock_now_ns() + 50000000` = 50 ms): 1 when taken, 0 when the deadline passed first. A deadline already past is a trylock (INT64_MIN included); a free lock is taken whatever the deadline. A waiter that gives up may leave the cell at 2, costing the next unlock one spurious wake. cx, and an agnos kernel before 1.58.0: trylock's answer at once — the holder (the caller's own thread, or on agnos the thread whose inline `thread_create` is running the caller) cannot release before the caller returns |
| `mutex_unlock` | `mutex_unlock(m) → 0` | Release (release barrier). Syscalls **only** when the cell says a waiter may be parked |

The third state is what removes the syscall from the uncontended release path:
an uncontended lock/unlock pair went **392 ns → 48 ns** (against ~7 ns for a bare
`atomic_cas`), and that tax compounded through every lock-guarded structure in
the stdlib. On x86_64 the `lock cmpxchg` is the barrier and no `mfence` stands beside
it (Windows since 6.7.21, Linux and macOS since 6.8.0): **44 ns → 8 ns** on a Ryzen 7
5800H. Every other architecture (aarch64, riscv64) keeps its explicit fences.

### async.cyr

Cooperative async runtime with epoll event loop. Tasks are function pointers scheduled to run to completion or yield; supports timers (via timerfd) and I/O readiness (via epoll). Includes cancellation tokens (v5.11.15) for cooperative cancellation via atomic load/store.

| Function | Signature | Description |
|----------|-----------|-------------|
| `async_new` / `async_new_in` | `() → rt/0` / `(a) → rt/0` | Create a runtime: its epoll set (macOS a kqueue, Windows a completion port), with its memory and its tasks' from the bump allocator, or from the Allocator `a`. 0 when the memory is refused, or since 6.8.3 when the process has no fd left for the set (it answered a runtime that could not wait: a failed program read as exit 0 on it). Test it before `async_spawn` |
| `async_spawn` | `async_spawn(rt, fp, arg) → task` | Schedule task on runtime (function pointer + argument) |
| `async_run` | `async_run(rt) → 0` | Run all spawned tasks to completion; blocks until done |
| `async_wait_fd` / `async_wait_writable` / `async_wait_rw` | `(rt, fd) → 0/-1` | From inside a running task: park it until `fd` is readable / writable / either (epoll on Linux, kqueue on macOS, AFD poll on Windows — sockets only there; agnos: a no-op park, its reads block). The task must be poll-structured: it returns after the call and is re-run from the top when woken. 0 when parked; -1 outside a task, or for an fd the reactor refuses (nothing parked: use blocking I/O). On Windows these answered 0 WITHOUT parking until 6.7.21 (6.7.21's a9: the task finished at its first return) |
| `async_wait_fd_ms` / `async_wait_writable_ms` / `async_wait_rw_ms` | `(rt, fd, ms) → 0/-1` | 6.7.21 — the same park with a deadline: woken when `fd` is ready or `ms` milliseconds pass (relative, on the monotonic clock), whichever is first; `ms` < 0 is no deadline. At the deadline the fd is taken out of the reactor's set (Windows: its poll cancelled) unless another task still waits on it. No task is spawned and nothing is allocated per park (Windows: one poll record per socket parked on at once, from the runtime's allocator, reused), so a connection's idle timer is the park made again with the time left. Linux, where the clock cannot be read (`clock_now_ns()` is 0): the reactor's own waits are the time, so a park also ends beside a shorter one that is made again and again (6.8.4; it never did), but a wait that some fd ended counts for nothing: on a busy runtime the park lasts longer, and beside an fd or an `async_interval` that wakes the runtime more often than the park is long it does not end. agnos: the no-op park |
| `async_timed_out` | `async_timed_out(rt) → 1/0` | 6.7.21 — 1 when the current task's last park ended at its deadline, 0 when its fd was ready (or it parked with none); 0 outside a task and on agnos |
| `async_connect` | `async_connect(rt, addr, port) → task` | A TCP connect that lets the other tasks run: `addr` the 4 IPv4 bytes in network order as an int, `port` in host order. `task_join` gives the connected socket (Linux: non-blocking), or -1 with the socket closed: a peer that refuses, and since 6.8.3 also an address the kernel refuses at once (255.255.255.255 answered a socket, as if connected) and a socket the reactor cannot watch. 0 when no task could be allocated; macOS and agnos answer 0, no task |
| `async_accept` | `async_accept(rt, listen_fd) → task` | Accept one connection on the listening `listen_fd`. `task_join` gives its fd, or a negative error; since 6.8.3 -1 for an fd the reactor cannot watch (a closed one answered 0, which is an fd). Several tasks may wait on one listener: a connection is one task's, and the others wait on (until 6.8.3 the second one's accept held every task until the next client came). When several processes share the listener, set it non-blocking. macOS and agnos answer 0, no task; Windows: a listener associated with the runtime's port |
| `async_recv` / `async_send` | `(rt, fd, buf, len) → task` | One read into `buf` / one write from it, of at most `len` bytes, when `fd` is ready. `task_join` gives the count (`async_recv`: 0 at the end), or a negative error. Linux: an fd epoll cannot watch is read or written at once since 6.8.3, so a regular file gives its bytes and a closed fd -EBADF (both answered 0, "end of file"); and of several `async_recv` on one fd each waits until there is something for it to read, as of several `async_send` until there is room. ⚠ Set the socket non-blocking before `async_send`: on a blocking one the write returns only when the socket has taken all of it, so a peer that does not read holds every task and `async_with_timeout`'s deadline; a non-blocking one answers the bytes it took. macOS and agnos: a plain read or write when the task runs |
| `async_resolve` | `async_resolve(rt, ns_addr, ns_port, host) → task` | Resolve `host` by one DNS A query to the nameserver `ns_addr`:`ns_port` (the 4 IPv4 bytes in network order as an int, as `async_connect` takes; the port in host order). `task_join` gives the address in the same form, or -1: a name DNS cannot carry, no random id to be had, no A record in the reply, a closed port, no reply. Since 6.8.2 the query's id is random, only the reply to this query is taken (its id and its question; seven other datagrams a send are passed over, the eighth ends that send), and a lookup ends by itself: two sends, each waited on for 2 s. `async_with_timeout` bounds it more tightly. 0 when no task could be allocated. Windows asks the system's resolver and ignores the nameserver; macOS and agnos answer 0, no task |
| `async_with_timeout` | `async_with_timeout(rt, task, ms) → 1/0/-1` | Run the loop until `task` is done or `ms` milliseconds have passed. 1: it is done, `task_join` has its result. 0: the time passed first; the task is ended, and a program it waited for is killed and reaped. -1: the deadline could not be armed (no memory, no fd left, a reactor that cannot watch the timer): nothing was run, and `task` is as it was, to be joined or tried again. Linux: until 6.8.3 a timer the reactor refused read as the time having passed. `ms <= 0` is a time that has passed. agnos: no deadline at all, it waits for the task and answers 1 |
| `async_interval` | `async_interval(rt, fp, arg, ms, tok) → task/0` | Call `fp(arg)` every `ms` milliseconds until the cell `tok` is not 0 (`cancel_token_signal`; `tok` 0: for ever). The task's result is 0 when it was cancelled, -1 when its timer could not be watched. 0, no task, for `ms <= 0` or a timer that cannot be made, and always on agnos |
| `async_spawn_process` | `async_spawn_process(rt, path, argv, envp) → task` | Start `path` (both arrays end with a 0) and let the other tasks run until it ends. `task_join` gives its exit code (127: the exec failed), or -1: it could not be started, or a signal ended it. Linux: when no pidfd can be made or watched, the program's end is looked for every 10 ms and the answer is still its exit code (6.8.3; it was -1 or 0). agnos: the other tasks wait until it has ended |
| `async_run_process` | `async_run_process(rt, path, argv, envp, ms) → code/-1/-2` | `async_spawn_process` and its join, for at most `ms` milliseconds (`<= 0`: no limit). -2: the time passed, and the program and what it started are ended. -1: not started, or no deadline could be armed |
| `async_sleep_ms` | `async_sleep_ms(ms) → 0/-1` | Sleep for ms milliseconds (Linux: a timerfd; elsewhere the platform sleep). `ms <= 0` returns at once; above INT_MAX it is clamped on Windows / agnos, never truncated (6.6.20) |
| `task_join` | `task_join(rt, task) → result` | Run the loop until `task` is done and answer what its function returned; at once when it is done already. 0 for a 0 handle |
| `async_join_all` | `async_join_all(rt, tasks, n, results) → n` | `task_join` for each of `tasks[0..n)` (i64s), the results in their places in `results`; a 0 handle's is 0 |
| `async_select` | `async_select(rt, tasks, n) → index/-1` | Run the loop until one of `tasks[0..n)` is done, and answer the index of the first that is. The loop runs every task that is ready, so others may have run, or be done, too; none is cancelled. A task that is done already answers at once. -1 when nothing is left to run and none is done; a 0 handle is passed over |
| `async_spawn_future` | `async_spawn_future(rt, fut) → task` | Schedule a Future (what calling an `async fn` answers): its value is the task's result |
| `future_force` | `future_force(fut) → value` | Run a Future's body and answer its value; what `await` does. An `async fn`'s body runs once, and a later force answers the value it kept; a coroutine goes one step a force (`future_pending`). 0 for a 0 Future |
| `future_pending` | `future_pending(fut) → 1/0` | 1 for a coroutine (an `async fn` that awaits in its body) that has not finished |
| `async_rwlock_new` | `async_rwlock_new() → lk/0` | A reader / writer lock for the tasks of one runtime (not for threads: `sync.cyr`) |
| `async_try_read_lock` / `async_try_write_lock` | `(lk) → 1/0` | Take it shared (refused while a writer holds it) / alone (refused while anyone does); 0 when refused, never a wait |
| `async_read_unlock` / `async_write_unlock` | `(lk) → 0` | Give it back; on a free lock it does nothing |
| `async_read` | `async_read(fd, buf, len) → n/-errno` | One read that does not wait: `-EAGAIN` when nothing is there (Linux: O_NONBLOCK for this read, the fd's flags put back). macOS, Windows and agnos: a plain read, which waits on a blocking fd |
| `async_await_readable_ms` | `async_await_readable_ms(fd, ms) → 1/0` | v6.5.6 — wait at most `ms` (< 0: no limit) for fd to be readable (data, a hang-up, or a pending connection on a listener); 1 = readable (a regular file is always readable), 0 = timeout / EINTR / not open (at once, never a hang); an `ms` above INT_MAX is clamped to it. One `fd_wait_ready` on every host target: poll(2) on Linux (since 6.6.20 — the epoll body it replaced read a regular file as a timeout and hung for ever on a closed fd), BSD poll on macOS and WSAPoll on Windows (sockets only; another HANDLE answers 0 at once) since 6.6.19; on agnos one `epoll_wait`#21 that takes nothing, for a socket, a channel end, a signalfd, a timerfd or (agnos 1.58.0) a pipe end (6.7.22, agnos 1.57.18 — an older kernel has the socket adapter's readiness probe, which pre-accepts / peeks one byte into a stash the next accept / read delivers first), and an fd it cannot watch (a file, an older kernel's pipe) answers 1 at once (its read blocks) |
| `async_await_readable` | `async_await_readable(fd) → 0` | Block without limit until fd is readable: `async_await_readable_ms(fd, -1)`. On macOS, Windows and agnos a no-op that returned at once until 6.6.19 |
| `async_timeout` | `async_timeout(fp, arg, ms) → result/-1` | Run `fp(arg)` in a forked child and answer its result; -1 when `ms` milliseconds passed first or it gave none. At the limit the body and all it started are ended: a TERM, and a KILL for what is left up to 5 s later, so the -1 can come that long after the limit (agnos: a KILL at once). macOS does so since 6.8.5; the body's process alone was ended there. ⚠ On macOS the body runs in a session of its own: it has no controlling terminal, so a Ctrl-C does not reach it and it cannot open `/dev/tty`, and what starts a session itself (a nested `async_timeout`, a command under a time limit) is not reached. A body that has ended may leave a child that still holds its descriptors: -1 comes at the limit, and the child is ended then on macOS; on Linux it runs on. A body that closes its descriptors and runs on is held to the limit on macOS; Linux ends it at once. `ms` < 0: no limit; 0: one look. A signal, or a stop and continue of the process, does not end the wait, and a limit past 32 bits is kept whole (6.8.3: the first read as the time having passed, 2^32 + 5 as 5). The child may allocate with other threads running (6.8.1). Windows has no fork: -1, `fp` is not run |
| `cancel_token_new` | `cancel_token_new() → tok` | Create cancellation token (0 = live) |
| `cancel_token_signal` | `cancel_token_signal(tok) → 0/-1` | Signal cancellation (atomic_store) |
| `cancel_token_check` | `cancel_token_check(tok) → 1/0` | Check if cancelled (atomic_load; 1 = cancelled) |

### freelist.cyr (v6.0.75)

Segregated free-list allocator with individual free (v6.0.52: explicit mmap.cyr include). Allocations rounded to size classes (16, 32, 64, 128, 256, 512, 1024, 2048, 4096 bytes); each class has a singly-linked free list. A large allocation (>4096) is a mapping of its own; since 6.7.22 a freed one of up to 256 KB is kept, at most 2 MB of mappings in all, and the next allocation of its size takes it instead of mapping (kept blocks of other sizes are unmapped to make room, the longest first). 16-byte header per block (next_free, size_class); returned pointer skips header.

| Function | Signature | Description |
|----------|-----------|-------------|
| `fl_init` | `fl_init() → 0` | Initialize freelist allocator (idempotent) |
| `fl_alloc` | `fl_alloc(size) → ptr` | Allocate size bytes (rounded to its class, or a mapping if >4096). 0 when size <= 0 or the mapping is refused. The bytes are whatever the block's last owner left — since 6.7.22 past 4096 too, where a block was always a fresh, zeroed mapping; use `fl_calloc` for zeroes |
| `fl_free` | `fl_free(ptr) → 0/-errno` | Free pointer returned by fl_alloc (chains onto class free list). A large (>4096) block of up to 256 KB is kept for a later `fl_alloc` (6.7.22, above); a larger one, any one in the run-time poison mode, and one a full cache drops are munmap'd, and a refused munmap is returned as its -errno — the mapping is still there — never a silent 0 (6.6.20). A second `fl_free` of a large block still kept is refused and reported, `poison: double free — fl block <addr> (<size> bytes)`, in either mode (6.7.22). With `CYRIUS_POISON` the block's address is not issued again (6.8.5): a small one waits until 4,096 more were freed, a large one is closed, so a stale access faults (Windows, agnos: filled, and kept up to a limit); `poison_queue_set` below |
| `fl_calloc` | `fl_calloc(size) → ptr` | Allocate size bytes that read zero (a fresh mapping already does, and is not written again) |
| `fl_poison_enable` / `fl_poison_disable` / `fl_poison_active` | `() → 0` · `() → 0/1` | Run-time poison mode for this allocator (on from startup under `CYRIUS_POISON`): new blocks are filled and redzoned on both sides, and a freed block is checked and quarantined as fill (the poison core, `poison.cyr`, below). A write to a freed block is reported when `fl_alloc` hands it out again, `[after-free]` (6.7.22; until then it was refilled unchecked), so one in a block never handed out again is not seen (with `CYRIUS_POISON` a sweep sees it too while the block waits, 6.8.5). A block the class list hands back while it is still live (a plain block freed twice) is reported as a double free and skipped — `fl_alloc` takes the next block — and a second `fl_free` of a poisoned block is refused as `poison: double free — fl block <addr> (0 bytes)` (it read as a smashed `[header]`; 6.7.19). With only the run-time switch a detection is counted, not fatal |
| `fl_poison_byte` / `fl_poison_violations` / `fl_poison_reset` | `() → byte` · `() → n` · `() → 0` | The current fill byte, the redzone violations seen, and the counter reset |
| `fork_safe` | `fork_safe() → pid/0/-errno` | 6.7.19 — `sys_fork()` with every allocator lock held across it (freelist's, the poison core's, `alloc()`'s), released on both sides. fork copies only the calling thread, so a lock another thread held at that moment stayed held in the child for good and the child's first `alloc` / `fl_alloc` spun for ever. The child of a threaded program may allocate at once. Returns what `sys_fork` returns (-38 on Windows since 6.7.20, -1 before; the locks released). Without threads it is a plain `sys_fork` |
| `fl_fork_prepare` / `fl_fork_release` | `() → 0` | 6.7.19 — the same locks around a fork made by hand: `fl_fork_prepare()` before, `fl_fork_release()` after it in the parent AND in the child. A superset of `alloc_fork_prepare` / `alloc_fork_release`: call one pair, never both (the spinlocks are not recursive) |
| `fl_fail_after` | `fl_fail_after(n) → 0` | 6.7.21 — failure injection for tests, with `test_allocator_fail_after`'s semantics: the next `n` `fl_alloc` calls are served, every call after them returns 0 (the class path, the large path and `fl_calloc` alike, a free block waiting on its list included) until `fl_fail_after(-1)`. Each call restarts the count; a size <= 0 is refused before it and is not counted. ⚠ A plain global counter: single-threaded tests only. Off, it costs `fl_alloc` one load and a branch |
| `fl_allocator` | `fl_allocator() → Allocator` | 6.7.21 — this allocator behind the `Allocator` vtable (`alloc.cyr`), for any `_a` API or `alloc_push` scope: `alloc_via` is `fl_alloc`, `free_via` is `fl_free`, `realloc_via` is `fl_alloc` + copy + `fl_free` of the old block (0, with the old block kept and untouched, when the new one is refused), `reset_via` is a no-op. The one built-in Allocator that frees. Static storage (every call returns the same one; `alloc_reset()` cannot scrub it); never 0 |
| `fl_capacity` | `fl_capacity(ptr) → bytes` | 6.7.21 — the bytes usable at `ptr` (a live `fl_alloc` block): its class's capacity (16 … 4096, at least the request), the request on the large path, and the request for a block allocated in poison mode (the rest is redzone). 0 for `ptr` 0 |
| `fl_class_free_count` | `fl_class_free_count(size) → n/-1/-2` | 6.7.21 — the free blocks waiting on the class list `fl_alloc(size)` would pop from now (in poison mode, the class of `size` plus its overhead). -1 for a size with no list (<= 0, or > 4096: a large block has no class; the large-block cache is not counted); -2 for a list that loops (a plain block freed twice). Walks under the freelist lock |
| `fl_live_count` | `fl_live_count() → n` | 6.7.21 — the blocks allocated in poison mode and not yet freed (the live list `poison_sweep()` walks). A plain block is never tracked: 0 without poison mode. What the mode takes for itself, for the arenas of an `alloc_push` scope, is not counted (6.8.5) |


## Math & SIMD

Scalar f64 math, SIMD vector types, matrices/linear algebra, and big numbers.

### math.cyr

Scalar f64 primitives that stayed in the stdlib after the v6.1.26 **ganita
carve**: the `F64_*` bit-pattern constants, comparison / rounding / clamping
ops, the exact floating-point remainder (`f64_fmod` / `f64_rem_euclid` and their
binary32 forms, 6.7.21), the fused multiply-add (`f64_fma`, 6.7.23), Rust's f64 / f32 surface (the class tests, `copysign`,
`sin_cos`, `total_cmp`, the trunc-based `fract`, round half away from zero,
`u64 as f64`, the saturating `as` casts, the typed constants; 6.7.21), integer
gcd+lcm, the `f64`-builtin polyfills, and f64 and f32 parsing. All values are f64 **bit
patterns** carried in i64 (an `f32_*` fn's: binary32 bits in the low 32).

The polyfills are what the `f64_exp` / `f64_ln` / `f64_log2` / `f64_exp2` /
`f64_atan` builtins call on aarch64 and riscv64, and what `f64_sin` / `f64_cos` call on
**every** target (6.6.9 — x86 no longer emits x87 `fsin`/`fcos`, so those two
builtins need `include "lib/math.cyr"` everywhere). Five are fdlibm / msun ports
and `exp` / `exp2` are Arm's table-driven design (optimized-routines, glibc's since
2.28; 6.7.21), all with a ≤1-ulp bound and IEEE special values, and they are
**supported public entry points** for one purpose: they use only f64
add/sub/mul/div and integer bit operations, so they return the **same bits on
every target**, where the exp/ln family and `f64_atan` builtins are only promised
to be within 1 ulp (x86 and Windows run x87, aarch64 and riscv64 the polyfill). Call them
directly when output must match across targets (a golden file, a seeded
simulation) — the same bits on every target, not across cyrius versions (6.7.21
changed the last bit of about 10 % of normal and 0.9 % of subnormal `exp` / `exp2`
results, all but ~0.15 % of those to the correctly rounded value). **Neither path is
correctly rounded**: against MPFR, x87 misrounds about 5 % of normal `exp` results
(0.03 % of `exp2`'s) and the exp / exp2 polyfills about 0.1 % of normal results
and 0.002 % of subnormal ones; for the correctly rounded value call
`lib/ganita.cyr`'s `_cr` tier (`ganita_f64_exp_cr`, `ganita_f64_ln_cr`,
`ganita_f64_log2_cr`, …; it has no `exp2`). The `_` prefix is
historical; the names are pinned by `tests/tcyr/crossos/f64_log_exp_polyfill.tcyr`,
`trig_polyfill.tcyr` and `exp2_atan_bigtrig.tcyr`, which call them and check their
bits. (Their internal helpers — `_f64_rem_pio2`, `_f64_k_sin`, `_f64_k_cos` and
the `_f64_trig_*` fns — remain private.)

> **`f64_le`, `f64_ge` and `f64_trunc` are compiler builtins since 6.6.13**, like
> `f64_lt` / `f64_floor` — no include, and the names are reserved. `f64_le(a, b)` /
> `f64_ge(a, b)` → i64 are the inclusive compares, 0 when either side is NaN;
> `f64_trunc(x)` rounds toward zero (`trunc(-0.5)` is -0; ±inf and NaN pass through).
> They were `lib/math.cyr` fns until 6.6.13, at 2-3× the cost of a builtin. A vendored
> `lib/math.cyr` older than 6.6.13 no longer compiles under a 6.6.13 cycc
> (`reserved keyword 'f64_le'`): re-vendor it with `cyrius deps`. Call sites are unchanged.
> See `docs/development/ecosystem-migration.md` § 6.6.13.

| Function | Signature | Description |
|----------|-----------|-------------|
| `f64_clamp` | `f64_clamp(x, lo, hi) → i64` | Clamp x to [lo, hi]; a NaN x passes through (Rust's `clamp`) |
| `f64_min` | `f64_min(a, b) → i64` | Minimum of two f64 values — Rust's `f64::min`: a NaN operand on either side is ignored, so `f64_min(1.0, NaN)` is 1.0 (6.7.21; it was NaN). For a quiet NaN that is IEEE 754-2008 minNum (C's `fmin`); a signalling NaN is ignored the same way, where minNum / glibc's `fmin` return a quiet NaN. Both NaN → b (Rust documents only "a NaN"; rustc returns a); equal operands (+0 / -0 too) → b |
| `f64_max` | `f64_max(a, b) → i64` | Maximum of two f64 values — Rust's `f64::max`, the same NaN rule as `f64_min` (maxNum / C's `fmax` for a quiet NaN; a signalling NaN ignored too) (6.7.21) |
| `f64_lerp` | `f64_lerp(a, b, t) → i64` | Linear interpolation |
| `f64_sign` | `f64_sign(x) → i64` | Sign: -1.0, 0.0, or 1.0 |
| `f64_fract` | `f64_fract(x) → i64` | Fractional part, FLOOR-based: x − floor(x), in [0, 1]. The subtraction rounds, so a tiny negative x gives 1.0 (`f64_fract(-1e-20)` is 1.0) — `f64_fract(-2.75)` is 0.25. Rust's `fract` / C's `modf` are trunc-based: `f64_fract_trunc` |
| `f64_fmod` | `f64_fmod(x, y) → i64` | 6.7.21 — C's `fmod`, Rust's f64 `%`: x − n·y with n = trunc(x / y) taken as an EXACT integer, so nothing rounds; x's sign, \|r\| < \|y\|. `f64_fmod(1.0, 0.1)` is 0.09999999999999995, where `1.0 - f64_trunc(1.0 / 0.1) * 0.1` is 0. C11 F.10.7.1's specials: x = ±inf or y = ±0 → `0xFFF8000000000000` (glibc x86-64's NaN, also `ganita_f64_fmod`'s); a NaN operand → x's if x is one, else y's, quiet bit set; y = ±inf → x; x = ±0 → x; an exact multiple → a zero with x's sign (`f64_fmod(-6.0, 3.0)` is -0). glibc's bits, the **same on every target** (integer operations, no hardware remainder). f64 `%` is still the integer remainder of the bits (6.7.13's D12) |
| `f64_rem_euclid` | `f64_rem_euclid(x, y) → i64` | 6.7.21 — Rust's `f64::rem_euclid`: `f64_fmod`, plus \|y\| when that is negative. The add rounds, so a tiny negative x gives \|y\| itself (`f64_rem_euclid(-1e-20, 24.0)` is 24.0, as Rust documents — compare with \|y\| for a strict [0, \|y\|)); -0 stays -0; `(-1.0, ±inf)` → +inf; NaN as `f64_fmod` |
| `f32_fmod` | `f32_fmod(x, y) → i64` | 6.7.21 — binary32 (the bits in the low 32, as `f32_from` gives them; the high half is ignored): C's `fmodf`, the `f64_fmod` rules, the invalid NaN `0xFFC00000`, a NaN operand quieted (bit 22). Exact: both widen to f64, the f64 core runs, the result narrows without rounding |
| `f32_rem_euclid` | `f32_rem_euclid(x, y) → i64` | 6.7.21 — Rust's `f32::rem_euclid`: `f32_fmod`, plus \|y\| rounded to binary32 when negative (`f32_rem_euclid(-2^-26, 1.0)` is 1.0) |
| `f64_fma` | `f64_fma(a: f64, b: f64, c: f64) → f64` | 6.7.23 — C's `fma`, Rust's `mul_add`: a·b + c rounded ONCE, to nearest, ties to even, a subnormal result too (`a * b + c` rounds twice). The **same bits on every target**: FMA3's `vfmadd231sd` where the x86_64 CPU has it and the OS saves the AVX state, `fmadd` on aarch64, `fmadd.d` on riscv64 (6.8.2), integer code elsewhere. An exact cancellation is +0; a negative product too small for a double, plus +0, is -0; every NaN result (a NaN operand, inf · 0, inf − inf) is `0xFFF8000000000000` |
| `f64_is_nan` / `f64_is_finite` / `f64_is_infinite` / `f64_is_normal` | `(x) → 0 / 1` | 6.7.21 — Rust's class tests, on the bits: a NaN (quiet or signalling, either sign); neither infinite nor NaN; ±inf; normal (not ±0, a subnormal, ±inf or a NaN) |
| `f64_copysign` | `f64_copysign(x, y) → i64` | 6.7.21 — \|x\| with y's sign bit (a NaN's sign too) — Rust's `copysign` |
| `f64_sin_cos` | `f64_sin_cos(x) → (f64, f64)` | 6.7.21 — Rust's `sin_cos`: `var s, c = f64_sin_cos(x);` binds two `f64`s, the bits `f64_sin` / `f64_cos` give (the same polyfills, on every target) |
| `f64_total_cmp` | `f64_total_cmp(a, b) → -1 / 0 / 1` | 6.7.21 — Rust's `total_cmp`, IEEE 754 totalOrder on the bits: −NaN < −inf < … < −0 < +0 < … < +inf < +NaN — a deterministic sort key with NaN or signed zeros among the keys |
| `f64_fract_trunc` | `f64_fract_trunc(x) → i64` | 6.7.21 — Rust's `fract` / C's `modf`: x − trunc(x), x's sign, exact — `f64_fract_trunc(-2.75)` is -0.75. An integer (±0 too) → +0; ±inf → `0xFFF8000000000000`; a NaN quieted |
| `f64_round_ties_away` | `f64_round_ties_away(x) → i64` | 6.7.21 — Rust's `round`: the nearest integer, a half rounded AWAY from zero (0.5 → 1, -0.5 → -1, 2.5 → 3; 0.49999999999999994 → 0; -0.4 → -0). The builtin `f64_round` rounds a half to EVEN (0.5 → 0, 2.5 → 2) |
| `f64_from_u64` | `f64_from_u64(u) → i64` | 6.7.21 — Rust's `u as f64` for a u64 / usize: the nearest double, ties to even. `f64_from` reads its word as a SIGNED i64 (`f64_from(2^63)` is −2^63); `f64_from_u64(2^63)` is 2^63, `f64_from_u64(u64::MAX)` is 2^64 |
| `u64_add_sat` | `u64_add_sat(a, b) → i64` | 6.7.21 — a + b as u64s, u64::MAX on a carry out of bit 63 (Rust's `u64::saturating_add`; the `+\|` operator saturates SIGNED i64) |
| `f64_to_i8_sat` … `f64_to_u64_sat` | `f64_to_{i8,i16,i32,i64,u8,u16,u32,u64}_sat(x) → i64` | 6.7.21 — Rust's saturating `x as T`: a NaN → 0; truncated toward zero; clamped to T's range, ±inf included (negatives → 0 for an unsigned T). `f64_to_i32_sat(1e10)` is 2147483647 and `f64_to_u16_sat(70000.0)` 65535, where `f64_to` gives 1e10 and 70000. `_i64_sat` is `f64_to`; `_u64_sat` returns the u64's bits (≥ 2^63 reads as a negative i64) |
| `f32_min` / `f32_max` / `f32_clamp` | `(a, b)` / `(x, lo, hi) → i64` | 6.7.21 — the binary32 forms of `f64_min` / `f64_max` / `f64_clamp`, the same NaN rule (a NaN operand on either side ignored; both NaN → b; equal operands → b; a NaN x passes `clamp`); compared through the exact widening `f32_to`; 32 bits back |
| `f32_is_nan` / `f32_is_finite` / `f32_is_infinite` / `f32_is_normal`, `f32_copysign`, `f32_total_cmp` | as the f64 forms | 6.7.21 — on the binary32 bits (the low 32; the high half is ignored) |
| `f32_fract_trunc` / `f32_round_ties_away` | `(x) → i64` | 6.7.21 — Rust's `f32::fract` / `f32::round` (`f32_round_ties_away(2.5f)` is 3.0f, `0x40400000`); ±inf → `0xFFC00000` for fract; exact through the widening |
| `f32_to_i8_sat` … `f32_to_u64_sat` | `(x) → i64` | 6.7.21 — Rust's saturating `x as T` from an f32 (the f64 rules on the exact widening) |
| `gcd` | `gcd(a, b) → i64` | Greatest common divisor |
| `lcm` | `lcm(a, b) → i64` | Least common multiple |
| `f64_parse` | `f64_parse(s) → i64` | Parse null-terminated string to f64 — correctly rounded (the nearest double, ties to even, subnormals and both range ends included; 6.6.13). An exponent of any length is read exactly when the value is finite and nonzero — a long mantissa can bring a 7-digit exponent into range: `"0." + 999,700 zeros + "1e1000000"` is 1e299 (6.7.20; it read 0) — and in O(n). Strict `nan` / `inf` front matter; no digits → 0 |
| `f64_parse_n` | `f64_parse_n(s, n) → i64` | The span `s[0..n)`: no NUL is needed, all `n` bytes must be there (up to eight digits are loaded at a time since 6.8.5) and the bytes after them are never used; an `n` of 2147483647 says that a NUL ends the text — `f64_parse`'s grammar and correct rounding, its strict `nan` / `inf` whole inside the span; `n <= 0` → 0. `f64_parse_n("2.57,", 3)` is 2.5 (6.7.9) |
| `f64_parse_ok` | `f64_parse_ok(s, out) → i64` | Parse with success flag: 1 and `*out` (8 bytes) is exactly `f64_parse(s)`, or 0 with `*out` unchanged when `s` does not start with a number — a digit, a `.` with a digit after it, or the strict `nan` / `inf`, after spaces / tabs and one sign (6.7.23: `"null"`, `"north"` and `"."` answered 1 with 0.0) |
| `f32_parse` / `f32_parse_n` / `f32_parse_ok` | `(s)` / `(s, n)` / `(s, out) → i64` | 6.7.23 — the decimal rounded ONCE to the nearest binary32 (ties to even), as its pattern in the low 32 bits: serde_json's `float_roundtrip`, C's `strtof`, Rust's `parse::<f32>`. The grammar, the bounds and the `_ok` flag are `f64_parse*`'s; `nan` → `0x7FC00000`, `inf` → `0x7F800000` / `0xFF800000`; `f32_parse_ok` stores 8 bytes. `f32_from(f64_parse_n(s, n))` rounds twice: it reads `1.0000000596046448` as 1.0 (`0x3F800001` is nearer), `3.4028235677973366e38` as +inf (f32::MAX) and `7.038531e-26` one ulp high |
| `f32_from_i64` / `f32_from_u64` | `(n) → i64` | 6.7.23 — Rust's `n as f32` from an i64 / a u64: rounded once, ties to even, the pattern. `f32_from(f64_from(n))` rounds twice past 2^53: 1152921573326323713 is `0x5D800001`, not `0x5D800000` |
| `f16_from` / `f16_to` | `(x: f32) → i64` / `(h) → f32` | 6.7.23 — binary16 (half precision), for GPU image and vertex formats: an f32 rounded to the nearest binary16, ties to even, as its pattern in the low 16 bits, and the pattern's f32, exact and typed. Subnormals, infinities and signed zeros included; a NaN stays one, quieted. The same bits on every target. |
| `_f64_exp_polyfill` | `_f64_exp_polyfill(x) → i64` | e^x — ≤1 ulp, IEEE specials (+inf→+inf, -inf→+0, overflow→+inf, gradual underflow, a subnormal result rounded once), **same bits on every target** (6.6.8); Arm's table-driven design since 6.7.21: misrounds ~0.1 % of normal and ~0.002 % of subnormal results (fdlibm's kernel: ~10 % and ~0.9 %) |
| `_f64_exp2_polyfill` | `_f64_exp2_polyfill(x) → i64` | 2^x — ≤1 ulp, `exp2(k) == 2^k` exactly for integral k and `exp2(j/128)` correctly rounded, IEEE specials, a subnormal result rounded once, **same bits on every target** (6.6.8); Arm's table-driven design since 6.7.21: misrounds ~0.1 % of normal and ~0.001 % of subnormal results |
| `_f64_ln_polyfill` | `_f64_ln_polyfill(x) → i64` | ln x — ≤1 ulp; ±0→-inf, any negative→NaN, +inf→+inf; **same bits on every target** (6.6.8) |
| `_f64_log2_polyfill` | `_f64_log2_polyfill(x) → i64` | log2 x — ≤1 ulp, `log2(2^k) == k` exactly; specials as ln; **same bits on every target** (6.6.8) |
| `_f64_sin_polyfill` | `_f64_sin_polyfill(x) → i64` | sin x — ≤1 ulp for every finite x (Payne-Hanek reduction up to DBL_MAX); ±0 kept, ±inf/NaN→NaN; the `f64_sin` builtin on every target; **same bits on every target** (a NaN's sign aside) (6.6.9) |
| `_f64_cos_polyfill` | `_f64_cos_polyfill(x) → i64` | cos x — ≤1 ulp for every finite x; ±inf/NaN→NaN; the `f64_cos` builtin on every target; **same bits on every target** (a NaN's sign aside) (6.6.9) |
| `_f64_atan_polyfill` | `_f64_atan_polyfill(x) → i64` | atan x — ≤1 ulp; `atan(±1)` exactly ±π/4, ±inf→±π/2, ±0 kept; **same bits on every target** (6.6.9) |

Constants include `F64_ONE` / `F64_TWO` / `F64_HALF` / `F64_PI` (+ `PI_2`,
`PI_4`, `PI_6`, `2_PI`) / `F64_TAU` / `F64_E` / `F64_LN2` / `F64_LN10` /
`F64_LOG2E` / `F64_SQRT2` / `F64_FRAC_1_SQRT2`, plus the Dekker
double-double constants (`F64_DD_SPLIT`, `F64_2PI_*`, `F64_PI2_*`,
`F64_TRIG_BIG`) of the pre-6.6.9 trig reduction, kept as public constants.
These are UNTYPED words holding bits: `F64_PI * x` is integer arithmetic on the
bits (write `f64_mul(F64_PI, x)`, or bind it to an `f64` first). **Rust's
constants are TYPED (6.7.21)**, so `F64_EPSILON * 4.0` is float arithmetic:
`F64_MAX`, `F64_MIN_POSITIVE` (2^-1022), `F64_EPSILON` (2^-52), `F64_INFINITY`,
`F64_NEG_INFINITY`, `F64_NAN` (`0x7FF8000000000000`) — `var … : f64` — and their
`f32` twins `F32_MAX`, `F32_MIN_POSITIVE` (2^-126), `F32_EPSILON` (2^-23),
`F32_INFINITY`, `F32_NEG_INFINITY`, `F32_NAN` (`0x7FC00000`). There is no
`F64_MIN` (Rust's `MIN` is −MAX, C's `DBL_MIN` is `MIN_POSITIVE`).

> ⛔ **Carved out — no longer in `lib/math.cyr`.** The transcendental,
> hyperbolic, power and combinatorial fns moved into `lib/ganita.cyr` at
> ganita 1.0.0 / **v6.1.26** and are reachable only via
> `include "lib/ganita.cyr"` (canonical `ganita_*`, with the legacy names
> below retained as aliases):
> `f64_sinh`, `f64_cosh`, `f64_tanh`, `f64_asinh`, `f64_acosh`, `f64_atanh`,
> `f64_asin`, `f64_acos`, `f64_atan2`, `f64_pow`, `f64_hypot`, `fibonacci`,
> `binomial`.

### overflow.cyr

The call targets of the saturating and checked operators. `a +| b`, `a -| b` and `a *| b` clamp to
`INT64_MAX` / `INT64_MIN` on signed overflow; `a +? b`, `a -? b` and `a *? b` exit the process
with code **57** on overflow (agnos's exit included); the wrapping `+%` / `-%` / `*%` compile to
plain arithmetic and need nothing. The compiler lowers the first six to calls into this file, so
a program that uses one must `include "lib/overflow.cyr"` (or list `overflow` in `[deps] stdlib`) —
without it the build fails naming the missing helper (`_sat_add_i64`, …) and the stdlib leaf
that defines it. The operators are
not compile-time: a `const` initialiser refuses them. The helpers (`_sat_*_i64`, `_chk_*_i64`) are
private; there is no public fn. Includes: fatal (the exit, a leaf of one fn; 6.8.0).

### simd.cyr

Typed SIMD wrappers over the compiler's packed-vector builtins. **SIMD Phase 5 is complete (v6.4.32): every verb runs on all four backends** — x86 (SSE + AVX2), aarch64 NEON, Windows PE (value-form params + returns, v6.4.31), and cx bytecode (per-lane scalar loops, v6.4.32) — and on riscv64 since 6.8.2 (per-lane loops with x86_64's bits; its base has no vector instruction). Each operation has a value-form (non-PE targets, plus PE since v6.4.31) and a pointer-form (universal) variant; the parser auto-routes `&x` calls to the `_ptr` siblings.

The surface spans four vector families plus flat-array packed verbs:

- **f64v2 (2-lane) / f64v4 (4-lane)** — the double-precision vectors detailed in the table below.
- **f32v4 (4-lane) / f32v8 (8-lane, 256-bit AVX2 on x86)** — single-precision `make`/`splat`/`lane`/`add`/`sub`/`mul`/`fmadd`/`dot`. On aarch64, f32v8 routes through native f32v4 NEON (native 256-bit is x86-AVX2-only).
- **integer vectors** — `i8v16`/`i16v8`/`i32v4`/`i64v2` (+ unsigned) with `iv_add`/`iv_sub`/`iv_mul` (mul is i16/i32/i64; there is no 8-bit vector multiply), the bitwise `iv_and`/`iv_or`/`iv_xor`, the logical shifts `iv_shr`/`iv_shl` by one count for every lane (1-byte lanes included; a count written as a number must be below the lane's bits, a computed one wraps at the lane width), the 16-entry byte lookup `iv_tbl8` (`dst[i] = table[idx[i] & 15]`; SSSE3 on x86, as `iv_dp8`) — these six since 6.7.22, with `_and`/`_or`/`_xor`/`_shr`/`_shl` wrappers on all eight signed and unsigned types and `i8v16_tbl`/`u8v16_tbl` — and `iv_dp8` (u8·i8→i32 widening int8 dot, the BitNet inner loop; exact on every target, the i32 sum wrapping past ±2^31; on x86 it needs SSE4.1 — `pmovzxbw` / `pmovsxbw` since 6.7.19, as `iv_mul` on 32-bit lanes needs `pmulld` — where it needed SSSE3).
- **flat-array packed verbs** — `f32v_*`/`f64v_*`/`iv_*` (and the 256-bit `f32v8_*`/`f64v256_*`) over `(&dst, &a, &b, n)` pointer+count arguments: `add`/`sub`/`mul`/`div`/`sqrt`/`abs`/`fmadd`/`dot`/`scale`/`axpy`, and for `iv_*` `and`/`or`/`xor`/`shr`/`shl`/`tbl8`. Every verb runs on every backend (the cx bytecode oracle lowers them to per-lane scalar loops), and `n` is exact on every target — the packed loop covers the whole registers and a scalar tail the rest, so exactly `n` elements are read and written and a dot sums exactly `n` products. A literal `n` that is a multiple of the lanes emits no tail. Until 6.7.19 x86 and aarch64 rounded `n` up to the lane count, writing up to 3 (`f64v256_*`) or 15 (`iv_*` on bytes) elements past `dst`. `iv_dp8` is exact on every target: until 6.7.19 x86 summed each adjacent pair of u8 × i8 products in a saturating i16 (`pmaddubsw`), so a pair sum past ±32767 clamped (sixteen 255 × 127 pairs gave 262136 on x86, 518160 on aarch64 and cx); and cx returned the whole i64 sum where x86 and aarch64 wrap the i32 (70000 × 255 × -128: -2284800000 on cx, 2010167296 natively). The float VALUES are not identical on every target — two known divergences:
  - **Fused on one target, two roundings on the others.** `f64v_fmadd` / `f64v_dot` / `f64v_axpy` are fused — one rounding, `fmla` — on aarch64 (where `f64v256_fmadd` / `f64v256_dot` delegate to them) and two roundings (`mulpd` + `addpd`, `vmulpd` + `vaddpd`) on x86, riscv64 and cx; `f32v8_fma` is the reverse, fused on x86 (`vfmadd231ps`) and riscv64 (`fmadd.s`) and `fmul` + `fadd` on aarch64 and cx. For one scalar, `f64_fma` ([math.cyr](#mathcyr), 6.7.23) rounds once on every target.
  - **A float dot's summation order is the target's**: lane accumulators reduced at the end on x86, aarch64 and riscv64 (in x86_64's order there), one running sum on cx, so its last bits can differ.

| Function | Signature | Description |
|----------|-----------|-------------|
| `f64v2_make` | `f64v2_make(lo, hi) → f64v2` | Create f64v2 from two i64 bit patterns |
| `f64v2_lo` | `f64v2_lo(v) → i64` | Extract low lane |
| `f64v2_lo_ptr` | `f64v2_lo_ptr(p) → i64` | Extract low lane (pointer form) |
| `f64v2_hi` | `f64v2_hi(v) → i64` | Extract high lane |
| `f64v2_hi_ptr` | `f64v2_hi_ptr(p) → i64` | Extract high lane (pointer form) |
| `f64v2_add` | `f64v2_add(a, b) → f64v2` | Packed-double addition |
| `f64v2_add_ptr` | `f64v2_add_ptr(a, b) → f64v2` | Packed-double add (pointer form) |
| `f64v2_sub` | `f64v2_sub(a, b) → f64v2` | Packed-double subtraction |
| `f64v2_sub_ptr` | `f64v2_sub_ptr(a, b) → f64v2` | Packed-double subtract (pointer form) |
| `f64v2_mul` | `f64v2_mul(a, b) → f64v2` | Packed-double multiply |
| `f64v2_mul_ptr` | `f64v2_mul_ptr(a, b) → f64v2` | Packed-double multiply (pointer form) |
| `f64v2_div` | `f64v2_div(a, b) → f64v2` | Packed-double divide |
| `f64v2_div_ptr` | `f64v2_div_ptr(a, b) → f64v2` | Packed-double divide (pointer form) |
| `f64v2_fmadd` | `f64v2_fmadd(a, b, c) → f64v2` | Fused multiply-add (a*b+c) |
| `f64v2_fmadd_ptr` | `f64v2_fmadd_ptr(a, b, c) → f64v2` | Fused multiply-add (pointer form) |
| `f64v2_dot` | `f64v2_dot(a, b) → i64` | Dot product |
| `f64v2_dot_ptr` | `f64v2_dot_ptr(a, b) → i64` | Dot product (pointer form) |
| `f64v2_scale` | `f64v2_scale(a, s) → f64v2` | Scalar multiply |
| `f64v2_scale_ptr` | `f64v2_scale_ptr(a, s) → f64v2` | Scalar multiply (pointer form) |
| `f64v2_abs` | `f64v2_abs(a) → f64v2` | Absolute value per lane |
| `f64v2_abs_ptr` | `f64v2_abs_ptr(a) → f64v2` | Absolute value (pointer form) |
| `f64v2_sqrt` | `f64v2_sqrt(a) → f64v2` | Square root per lane |
| `f64v2_sqrt_ptr` | `f64v2_sqrt_ptr(a) → f64v2` | Square root (pointer form) |
| `f64v4_make` | `f64v4_make(b0, b1, b2, b3) → f64v4` | Create f64v4 from four i64 bit patterns |
| `f64v4_lane0` | `f64v4_lane0(v) → i64` | Extract lane 0 |
| `f64v4_lane0_ptr` | `f64v4_lane0_ptr(p) → i64` | Extract lane 0 (pointer form) |
| `f64v4_lane1` | `f64v4_lane1(v) → i64` | Extract lane 1 |
| `f64v4_lane1_ptr` | `f64v4_lane1_ptr(p) → i64` | Extract lane 1 (pointer form) |
| `f64v4_lane2` | `f64v4_lane2(v) → i64` | Extract lane 2 |
| `f64v4_lane2_ptr` | `f64v4_lane2_ptr(p) → i64` | Extract lane 2 (pointer form) |
| `f64v4_lane3` | `f64v4_lane3(v) → i64` | Extract lane 3 |
| `f64v4_lane3_ptr` | `f64v4_lane3_ptr(p) → i64` | Extract lane 3 (pointer form) |
| `f64v4_add` | `f64v4_add(a, b) → f64v4` | 4-lane packed-double add |
| `f64v4_add_ptr` | `f64v4_add_ptr(a, b) → f64v4` | 4-lane add (pointer form) |
| `f64v4_sub` | `f64v4_sub(a, b) → f64v4` | 4-lane packed-double subtract |
| `f64v4_sub_ptr` | `f64v4_sub_ptr(a, b) → f64v4` | 4-lane subtract (pointer form) |
| `f64v4_mul` | `f64v4_mul(a, b) → f64v4` | 4-lane packed-double multiply |
| `f64v4_mul_ptr` | `f64v4_mul_ptr(a, b) → f64v4` | 4-lane multiply (pointer form) |
| `f64v4_div` | `f64v4_div(a, b) → f64v4` | 4-lane packed-double divide |
| `f64v4_div_ptr` | `f64v4_div_ptr(a, b) → f64v4` | 4-lane divide (pointer form) |
| `f64v4_fmadd` | `f64v4_fmadd(a, b, c) → f64v4` | 4-lane fused multiply-add |
| `f64v4_fmadd_ptr` | `f64v4_fmadd_ptr(a, b, c) → f64v4` | 4-lane FMA (pointer form) |
| `f64v4_dot` | `f64v4_dot(a, b) → i64` | 4-lane dot product |
| `f64v4_dot_ptr` | `f64v4_dot_ptr(a, b) → i64` | 4-lane dot product (pointer form) |
| `f64v4_scale` | `f64v4_scale(a, s) → f64v4` | 4-lane scalar multiply |
| `f64v4_scale_ptr` | `f64v4_scale_ptr(a, s) → f64v4` | 4-lane scalar multiply (pointer form) |
| `f64v4_abs` | `f64v4_abs(a) → f64v4` | 4-lane absolute value |
| `f64v4_abs_ptr` | `f64v4_abs_ptr(a) → f64v4` | 4-lane absolute value (pointer form) |
| `f64v4_sqrt` | `f64v4_sqrt(a) → f64v4` | 4-lane square root |
| `f64v4_sqrt_ptr` | `f64v4_sqrt_ptr(a) → f64v4` | 4-lane square root (pointer form) |

### matrix.cyr

> **Carved into `lib/ganita.cyr` (ganita 1.0.0, v6.1.26).** Matrix +
> linear-algebra now live in the `ganita` fold (canonical `ganita_*`
> names; the `mat_*` names below are kept as legacy aliases). No longer
> stdlib — `include "lib/ganita.cyr"`.

Row-major dense matrix operations on f64 values (stored as i64 bit patterns). Requires alloc.cyr, fmt.cyr, string.cyr.

| Function | Signature | Description |
|----------|-----------|-------------|
| `mat_new` | `mat_new(rows, cols) → i64` | Create zero-filled rows×cols matrix |
| `mat_rows` | `mat_rows(m) → i64` | Get number of rows |
| `mat_cols` | `mat_cols(m) → i64` | Get number of columns |
| `mat_get` | `mat_get(m, r, c) → i64` | Get element at (row, col) |
| `mat_set` | `mat_set(m, r, c, val)` | Set element at (row, col) |
| `mat_identity` | `mat_identity(n) → i64` | Create n×n identity matrix |
| `mat_from` | `mat_from(rows, cols, data) → i64` | Create matrix from flat array |
| `mat_add` | `mat_add(a, b) → i64` | Matrix addition (returns new) |
| `mat_sub` | `mat_sub(a, b) → i64` | Matrix subtraction (returns new) |
| `mat_scale` | `mat_scale(a, scalar) → i64` | Scalar multiply (returns new) |
| `mat_mul` | `mat_mul(a, b) → i64` | Matrix multiply (a is m×k, b is k×n) |
| `mat_transpose` | `mat_transpose(a) → i64` | Transpose matrix |
| `mat_dot` | `mat_dot(a, b, n) → i64` | Dot product of two n-element arrays |
| `mat_print` | `mat_print(m)` | Print matrix to stdout. 0 when all of it went out, -2 for a null matrix, else the first failed write's negative errno, with nothing written after it (6.8.4; before, 0 whatever became of the text) |

### linalg.cyr

> **Carved into `lib/ganita.cyr` (ganita 1.0.0, v6.1.26)** alongside
> `matrix.cyr`. No longer stdlib — `include "lib/ganita.cyr"` (legacy
> `mat_*` aliases retained).

Dense linear algebra on f64 matrices. Decompositions (LU, Cholesky, QR, SVD, eigendecomposition), solvers, and factorization utilities. Requires alloc.cyr, math.cyr, matrix.cyr.

| Function | Signature | Description |
|----------|-----------|-------------|
| `mat_copy` | `mat_copy(m) → i64` | Deep copy matrix |
| `mat_neg` | `mat_neg(m) → i64` | Negate all elements |
| `mat_row` | `mat_row(m, r) → i64` | Extract row as flat array |
| `mat_col` | `mat_col(m, c) → i64` | Extract column as flat array |
| `mat_set_row` | `mat_set_row(m, r, data)` | Overwrite row from array |
| `mat_set_col` | `mat_set_col(m, c, data)` | Overwrite column from array |
| `mat_submatrix` | `mat_submatrix(m, r0, c0, r1, c1) → i64` | Extract submatrix [r0..r1, c0..c1) |
| `mat_frobenius` | `mat_frobenius(m) → i64` | Frobenius norm |
| `mat_max_norm` | `mat_max_norm(m) → i64` | Infinity norm (max abs row sum) |
| `mat_is_symmetric` | `mat_is_symmetric(m, tol) → 0/1` | Symmetry check within tolerance |
| `mat_eq` | `mat_eq(a, b, tol) → 0/1` | Element-wise equality within tolerance |
| `mat_trace` | `mat_trace(m) → i64` | Trace (sum of diagonal) |
| `mat_lu` | `mat_lu(m, out_lu, out_piv) → i64` | LU decomposition with partial pivoting |
| `mat_lu_solve` | `mat_lu_solve(lu, piv, b, out_x) → i64` | Solve Ax=b from LU factors (0, or -2 refused) |
| `mat_det` | `mat_det(m) → i64` | Determinant via LU |
| `mat_inv` | `mat_inv(m) → i64` | Matrix inverse via LU (0 if singular) |
| `mat_cholesky` | `mat_cholesky(m, out_l) → 0/1` | Cholesky factorization (SPD matrices) |
| `mat_cholesky_solve` | `mat_cholesky_solve(l, b, out_x) → i64` | Solve Ax=b from Cholesky factor (0, or -2 refused) |
| `mat_qr` | `mat_qr(m, out_q, out_r) → i64` | QR decomposition via Householder (0, -1 out of memory, -2 refused) |
| `mat_gaussian_elim` | `mat_gaussian_elim(aug) → 0/1` | Gaussian elimination on augmented matrix |
| `mat_least_squares` | `mat_least_squares(a, b, out_x) → i64` | Least-squares solve via QR (0, -1 out of memory, -2 refused) |
| `mat_eigen_sym` | `mat_eigen_sym(m, out_vals, out_vecs) → i64` | Eigendecomposition (symmetric) via Jacobi |
| `mat_svd` | `mat_svd(m, out_u, out_sigma, out_vt) → i64` | SVD by one-sided Jacobi on a pivoted QR (0, -1 out of memory, -2 refused, -3 no convergence) |
| `mat_pseudo_inv` | `mat_pseudo_inv(m) → i64` | Moore-Penrose pseudoinverse |
| `mat_rank` | `mat_rank(m, tol) → i64` | Numerical rank (SVD-based) |
| `mat_condition` | `mat_condition(m) → i64` | Condition number σ_max/σ_min (-1 if singular) |

### bigint.cyr

> **Carved into `lib/bayan.cyr` (bayan 1.0.0, v6.1.25).** No longer
> stdlib — `include "lib/bayan.cyr"` (legacy aliases retained).

256-bit unsigned integer arithmetic (4×64-bit limbs, little-endian). Core operations: add, subtract, multiply, modular reduction, shift, compare, and hex conversion. Designed for elliptic-curve arithmetic (Ed25519, secp256k1). Requires alloc.cyr, string.cyr.

| Function | Signature | Description |
|----------|-----------|-------------|
| `u256_zero` | `u256_zero() → i64` | Create zero u256 |
| `u256_from` | `u256_from(val) → i64` | Create u256 from u64 |
| `u256_copy` | `u256_copy(dst, src)` | Copy u256 |
| `u256_clone` | `u256_clone(a) → i64` | Clone u256 (allocates new) |
| `u256_limb` | `u256_limb(a, i) → i64` | Get limb i |
| `u256_set_limb` | `u256_set_limb(a, i, v)` | Set limb i |
| `u256_is_zero` | `u256_is_zero(a) → 0/1` | Check if zero |
| `u256_cmp` | `u256_cmp(a, b) → 1/0/-1` | Compare (1 if a>b, -1 if a<b, 0 if equal) |
| `u256_eq` | `u256_eq(a, b) → 0/1` | Equality check |
| `u256_add` | `u256_add(r, a, b) → i64` | Add (returns carry) |
| `u256_sub` | `u256_sub(r, a, b) → i64` | Subtract (returns borrow) |
| `u256_mul` | `u256_mul(r, a, b)` | Multiply (truncates to 256 bits) |
| `u256_shl1` | `u256_shl1(r, a) → i64` | Left shift by 1 bit |
| `u256_shr1` | `u256_shr1(r, a)` | Right shift by 1 bit |
| `u256_mod` | `u256_mod(r, a, p)` | Modular reduction r = a mod p |
| `u256_addmod` | `u256_addmod(r, a, b, p)` | Modular add (a+b) mod p |
| `u256_submod` | `u256_submod(r, a, b, p)` | Modular subtract (a-b) mod p |
| `u256_mulmod` | `u256_mulmod(r, a, b, p)` | Modular multiply (a*b) mod p |
| `u256_to_hex` | `u256_to_hex(a) → i64` | Format as 64-char hex string |
| `u256_from_hex` | `u256_from_hex(s) → i64` | Parse hex string to u256 |

### u128.cyr

> **Carved into `lib/bayan.cyr` (bayan 1.0.0, v6.1.25).** No longer
> stdlib — `include "lib/bayan.cyr"` (legacy aliases retained).

128-bit unsigned integer helpers: construction, arithmetic (add, subtract, multiply), bitwise ops, shifts, comparisons, and division with modulo. Hardware fast-path for 64-bit divisors. Provides u64 modular arithmetic (mulmod, powmod) for cryptographic operations.

| Function | Signature | Description |
|----------|-----------|-------------|
| `u128_set` | `u128_set(dst, lo, hi)` | Set both limbs |
| `u128_from_u64` | `u128_from_u64(dst, lo)` | Zero-extend u64 to u128 |
| `u128_copy` | `u128_copy(dst, src)` | Copy 16 bytes |
| `u128_lo` | `u128_lo(ptr) → i64` | Low 64-bit limb |
| `u128_hi` | `u128_hi(ptr) → i64` | High 64-bit limb |
| `u128_eq` | `u128_eq(a, b) → 0/1` | Byte-identical equality |
| `u128_is_zero` | `u128_is_zero(ptr) → 0/1` | Zero test |
| `u128_add` | `u128_add(dst, a, b)` | Addition (wraps at 2^128) |
| `u128_sub` | `u128_sub(dst, a, b)` | Subtraction (wraps at 2^128) |
| `u128_addeq` | `u128_addeq(dst, src)` | In-place add |
| `u128_subeq` | `u128_subeq(dst, src)` | In-place subtract |
| `u128_mul` | `u128_mul(dst, a, b)` | Multiply (wraps at 2^128) |
| `u128_muleq` | `u128_muleq(dst, src)` | In-place multiply |
| `u128_shl` | `u128_shl(dst, src, n)` | Left shift by n bits |
| `u128_shr` | `u128_shr(dst, src, n)` | Logical right shift by n bits |
| `u128_shleq` | `u128_shleq(dst, n)` | In-place left shift |
| `u128_shreq` | `u128_shreq(dst, n)` | In-place right shift |
| `u128_and` | `u128_and(dst, a, b)` | Bitwise AND |
| `u128_or` | `u128_or(dst, a, b)` | Bitwise OR |
| `u128_xor` | `u128_xor(dst, a, b)` | Bitwise XOR |
| `u128_not` | `u128_not(dst, src)` | Bitwise NOT |
| `u128_andeq` | `u128_andeq(dst, src)` | In-place AND |
| `u128_oreq` | `u128_oreq(dst, src)` | In-place OR |
| `u128_xoreq` | `u128_xoreq(dst, src)` | In-place XOR |
| `u128_ugt` | `u128_ugt(a, b) → 0/1` | Unsigned greater-than |
| `u128_uge` | `u128_uge(a, b) → 0/1` | Unsigned greater-or-equal |
| `u128_ult` | `u128_ult(a, b) → 0/1` | Unsigned less-than |
| `u128_ule` | `u128_ule(a, b) → 0/1` | Unsigned less-or-equal |
| `u128_divmod` | `u128_divmod(qdst, rdst, a, b)` | Division with remainder (exits on division by zero) |
| `u128_div` | `u128_div(dst, a, b)` | Quotient only |
| `u128_mod` | `u128_mod(dst, a, b)` | Remainder only |
| `u128_diveq` | `u128_diveq(dst, src)` | In-place divide |
| `u128_modeq` | `u128_modeq(dst, src)` | In-place modulo |
| `u64_mulmod` | `u64_mulmod(a, b, m) → i64` | (a*b) mod m (u64, hardware fast-path) |
| `u64_powmod` | `u64_powmod(base, exp, m) → i64` | base^exp mod m (u64, square-and-multiply) |


## Crypto

Hashes and constant-time primitives. (x509/RSA/ECDSA live in the folded `sigil` dep; AEAD/key-schedule in `tls_native`.)

### sha1.cyr (v5.6.13)

SHA-1 message digest (FIPS 180-4). WARNING: SHA-1 is NOT collision-resistant (practical attacks since 2017). Use only for legacy interop (git object IDs, WebSocket handshake per RFC 6455, TLS 1.2 cipher names). For new code, prefer `lib/sigil.cyr` (SHA-256 / SHA-512) or `lib/keccak.cyr` (SHAKE-128 / SHAKE-256).

| Function | Signature | Description |
|----------|-----------|-------------|
| `sha1` | `sha1(data, len, digest_out) → 0/-1` | Hash data[0..len) with FIPS 180-4 SHA-1, write 20-byte big-endian digest to digest_out (caller-allocated); -1 for a negative len (digest untouched); allocates nothing (6.7.19) and leaves nothing of the message on the stack (6.8.3) |

### keccak.cyr (v5.4.15)

Keccak-f[1600] permutation and SHAKE-128 / SHAKE-256 extendable-output functions (FIPS 202). Pure reference implementation (64-bit lanes, no platform variants). Includes: string.

| Function | Signature | Description |
|----------|-----------|-------------|
| `shake128` | `shake128(msg, msglen, out, outlen) → 0/-1` | XOF with rate 168 bytes; writes outlen bytes to out; -1, and nothing written, for a negative length (6.8.3) |
| `shake256` | `shake256(msg, msglen, out, outlen) → 0/-1` | The same with rate 136 bytes |

Neither leaves anything of the message on the stack (6.8.3); a caller that hashes a secret clears its own copy and the output.

### ct.cyr (v5.9.18)

Constant-time primitives for cryptographic code. All comparisons and selections use mask-xor arithmetic with no data-dependent branches. Includes nothing — it calls no other module.

| Function | Signature | Description |
|----------|-----------|-------------|
| `ct_select` | `ct_select(cond, a, b) → i64` | Branchless select: return a if cond==0, b if cond==1 |
| `ct_eq_bytes` | `ct_eq_bytes(a, b, n) → 0/1` | Branchless equality of a[0..n) and b[0..n); both buffers must be exactly n bytes |
| `ct_eq_bytes_lens` | `ct_eq_bytes_lens(a, a_len, b, b_len) → 0/1` | Branchless equality with length checks; returns 0 immediately on length mismatch (length is NOT secret) |


## Data & Encoding

Encoding, parsing, time, flags, and logging.

### base64.cyr

> **Carved into `lib/bayan.cyr` (bayan 1.0.0, v6.1.25).** No longer
> stdlib — `include "lib/bayan.cyr"` (legacy aliases retained).

RFC 4648 Base64 encoding/decoding (standard + URL-safe). Requires alloc.cyr, string.cyr.

| Function | Signature | Description |
|----------|-----------|-------------|
| `base64_encode` | `base64_encode(buf, len) → ptr` | Encode buffer to base64 string (null-terminated) |
| `base64_decode` | `base64_decode(encoded, enc_len) → ptr` | Decode base64 to {data_ptr, length} pair |
| `base64url_encode` | `base64url_encode(buf, len) → ptr` | Encode buffer to base64url (no padding, null-terminated) |
| `base64url_decode` | `base64url_decode(encoded, enc_len) → ptr` | Decode base64url with optional padding, returns {data_ptr, length} pair |

### csv.cyr

> **Carved into `lib/bayan.cyr` (bayan 1.0.0, v6.1.25).** No longer
> stdlib — `include "lib/bayan.cyr"` (legacy aliases retained).

RFC 4180 CSV parser and writer. Requires alloc.cyr, string.cyr, vec.cyr, str.cyr.

| Function | Signature | Description |
|----------|-----------|-------------|
| `csv_parse_line` | `csv_parse_line(line) → vec` | Parse CSV line into vec of field strings (handles quoted fields and escapes) |
| `csv_escape` | `csv_escape(field) → ptr` | Escape field for CSV output (quotes if needed) |
| `csv_write_line` | `csv_write_line(fields) → ptr` | Write vec of fields as CSV line (null-terminated string with trailing newline) |

### chrono.cyr

Time and duration utilities for wall-clock and monotonic clocks. Includes: syscalls, alloc, string, atomic, str (6.7.22, for `rfc3339_fmt`), overflow (6.8.3).

The calendar is the **proleptic Gregorian** one, for every year an i64 epoch reaches (6.7.21): a negative epoch is a
date before 1970 (−1 is 1969-12-31T23:59:59Z), year 0 is 1 BC and a leap year, and every conversion is O(1) in the
year. Until 6.7.21 the calendar counted forward from 1970 only: a date before 1970 parsed as a 1970 date and a
negative epoch decoded and printed as garbage, with no error. A `dt_*` DateTime (epoch nanoseconds) holds
1677-09-21T00:12:44Z – 2262-04-11T23:47:16Z; `dt_strptime` answers −1 outside it. Its calendar fields and
`dt_format` take floor(dt / 1e9) (a DateTime of −1 ns is 1969-12-31T23:59:59), while `dt_epoch_secs` truncates
toward zero (−1 ns gives 0). `iso8601_parse` / `iso8601_parse_ok` and `dt_strptime` refuse a day the month does not
have — 2023-02-29 (and 1900-02-29), 2023-04-31; a day 00 as before — and `dt_strptime` a `%j` of 000 or past the
year's last day; until 6.7.21 the day rolled into the next month (2023-02-30 read as 2023-03-02) and `%j` 000 read as
January 1. `dt_strptime` judges the day against the year the input names wherever `%Y` sits, 1970 when it names none.

Time arithmetic that does not fit an i64 **stops at its end** and what fits is exact (6.8.3): `dur_minutes` … `dur_weeks`,
`dur_to_ms`, `dur_to_ns`, `dt_from_epoch_secs`, `dt_add` and `dt_sub` saturate as `+|` and `*|` do. `dur_add` and `dur_sub`
add the seconds and the nanoseconds apart, so a sum is exact while its seconds fit an i64 (150,000 + 150,000 days is
300,000 days) and is the longest Duration past that; `dt_diff` and `dur_between` are exact for any two instants. A time
that did not fit reads `INT64_MAX` or `INT64_MIN` (a Duration from `dur_add` or `dur_sub`: that many seconds and
999,999,999 ns of the same sign). The last value that fits reads the same, so take it as "at or past the end". Until
6.8.3 they all wrapped, to a date or a length of the wrong sign.

| Function | Signature | Description |
|----------|-----------|-------------|
| `clock_now_ns` | `clock_now_ns() → i64` | Current monotonic time in nanoseconds (`syscalls.cyr`'s `sys_clock_monotonic_ns` since 6.7.22: include that leaf alone if this is all you need) |
| `clock_now_ms` | `clock_now_ms() → i64` | Current monotonic time in milliseconds |
| `clock_epoch_secs` | `clock_epoch_secs() → i64` | Current wall-clock epoch seconds. On Linux it reads `CLOCK_REALTIME_COARSE` (6.7.22), the time as of the last tick: just after a second begins it can be one second below `clock_epoch_ns() / 1000000000`. 0 means this host's clock cannot be read (6.8.3; a refused read answered whatever the stack held, and on agnos 0 is an RTC that cannot be read) |
| `clock_epoch_ns` | `clock_epoch_ns() → i64` | Current wall-clock epoch nanoseconds, or 0: this host's clock cannot be read (6.8.3) |
| `sleep_ms` | `sleep_ms(ms)` | Sleep for ms milliseconds (portable across Linux/macOS/Windows/agnos). `ms < 0` sleeps 0; above INT_MAX it sleeps INT_MAX (~24.8 days), never its low 32 bits (6.6.20) |
| `dur_new` | `dur_new(secs, nsecs) → ptr` | Create duration struct {secs, nsecs} |
| `dur_secs` | `dur_secs(d) → i64` | Get seconds component |
| `dur_nsecs` | `dur_nsecs(d) → i64` | Get nanoseconds component |
| `dur_to_ms` | `dur_to_ms(d) → i64` | Convert duration to total milliseconds; the i64 end where it does not fit (6.8.3) |
| `dur_to_ns` | `dur_to_ns(d) → i64` | Convert duration to total nanoseconds; the i64 end where it does not fit, past 106,751 days (6.8.3) |
| `dur_between` | `dur_between(start_ns, end_ns) → ptr` | Measure elapsed time as duration struct |
| `is_leap_year` | `is_leap_year(y) → 0/1` | Check if year is leap (any year, 0 and negative ones included) |
| `epoch_to_date` | `epoch_to_date(epoch) → ptr` | Convert epoch seconds (any, before 1970 too) to date struct {year, month, day, hour, min, sec} |
| `iso8601` | `iso8601(epoch) → ptr` | Format epoch seconds as ISO-8601 string (null-terminated; 0 on a refused alloc). A year outside 0000–9999 is ISO 8601's expanded form, a sign and at least four digits: `+10000-01-01T00:00:00Z`, `-0001-12-31T23:59:59Z` (6.7.21) |
| `iso8601_now` | `iso8601_now() → ptr` | Format current time as ISO-8601 string; `1970-01-01T00:00:00Z` where the clock cannot be read (`clock_epoch_secs` answers 0) |
| `iso8601_parse` | `iso8601_parse(s) → i64` | Parse an RFC 3339 date-time (`YYYY-MM-DDTHH:MM:SS`, then `Z` or `±HH:MM`; `rfc3339_parse`'s strict reading) to epoch seconds, or -1 when it does not parse. An offset is applied and a fraction dropped. ⚠ −1 is also 1969-12-31T23:59:59Z: use `iso8601_parse_ok` where that date can occur. Until 6.7.22 an offset was read as `Z`, and a wrong separator, a missing `Z` and trailing text were accepted. A leap second (`:60`), the expanded year form and a day the month does not have (6.7.21) are errors |
| `iso8601_parse_ok` | `iso8601_parse_ok(s, out) → 1/0` | `iso8601_parse` with a success flag: stores the epoch at `out` and returns 1, or returns 0 with `out` unchanged (6.7.21) |
| `rfc3339_fmt` | `rfc3339_fmt(sb, secs, nanos, digits = -1) → 0/-1` | Append an instant to a string builder as RFC 3339 in UTC, `2026-11-14T10:00:00.123Z` (6.7.22). The fraction is the shortest of 0, 3, 6 or 9 digits that loses nothing, as Rust's chrono serializes, or exactly `digits` (0–9, cut, not rounded). `nanos` counts forward from `secs`, before 1970 too; 1000000000–1999999999 on a second 59 is written `:60`. -1 with nothing appended for a `nanos` or `digits` out of range. A year outside 0000–9999 is written in `iso8601`'s expanded form |
| `rfc3339_parse` | `rfc3339_parse(p, n, secs_out, nanos_out, relaxed = 0) → 1/0` | Parse the `n` bytes at `p` (no NUL needed) as an RFC 3339 date-time (6.7.22): stores epoch seconds and nanoseconds and returns 1, or returns 0 with both unchanged. Strict: `T`/`t`, a fraction of any length (nine digits kept), `Z`/`z` or `±HH:MM`. `relaxed` also reads a space for the `T`, blanks round the fields, `±HHMM`, `UTC`, and the expanded year. A leap second (`:60`) is second 59 with 1000000000 added to the nanoseconds, chrono's form |

### chrono_tz.cyr (6.7.23)

Local time: the zone `TZ` or `/etc/localtime` names, an instant's offset / daylight flag / abbreviation, and the
conversion both ways. Opt-in (`include "lib/chrono_tz.cyr"`; not in the `[deps].stdlib` auto-prepend): `chrono.cyr`
stays UTC. Includes: syscalls, alloc, string, io, chrono.

A zone is a handle, and **0 is UTC**, which every call takes: a host with no zone data needs no `#ifdef`. `TZ` is read
in POSIX's order and as glibc reads it: unset is `/etc/localtime`; empty is UTC; else, one leading `:` dropped, a TZif
file (RFC 9636, versions 1 to 4; an absolute path, or a name under `$TZDIR` or `/usr/share/zoneinfo`) and, when none
loads, a POSIX TZ string (`EST5EDT,M3.2.0,M11.1.0`, `<+0530>-5:30`); anything else is UTC. A zone is one block, read
once and never written again, so threads may share it.

| Target | `TZ` unset | `Area/City` | Abbreviation |
|--------|------------|-------------|--------------|
| Linux, macOS | `/etc/localtime` | the system's zone files | the zone's (`EDT`) |
| Windows | the system zone, every year's rule as Windows itself applies it | UTC, unless `TZDIR` names a directory of zone files | the system zone's long, localized name (`Pacific Standard Time`): Windows has no short one |
| agnos | UTC | UTC | a POSIX string's, else `UTC` |
| cx | the host's, read through cxvm (UTC on a Windows host) | the same | the zone's |

| Function | Signature | Description |
|----------|-----------|-------------|
| `tz_load` / `tz_load_a` | `tz_load() → tz` / `tz_load_a(a) → tz` | The zone this process's `TZ` names, on the default allocator / through `a`. Call it once, at start. 0 is UTC, and the answer when nothing usable is named or an allocation is refused |
| `tz_load_spec` / `tz_load_spec_a` | `tz_load_spec(spec) → tz` / `tz_load_spec_a(a, spec) → tz` | The zone a `TZ` value names (0: as `TZ` unset), for a zone the program chose: `"Europe/Paris"`, a path, a POSIX string |
| `tz_parse_tzif` / `tz_parse_tzif_a` | `tz_parse_tzif(buf, len) → tz/0` | A TZif file's bytes as a zone; 0 when they are not a usable one. Touches no file; `buf` may be freed after |
| `tz_parse_posix` / `tz_parse_posix_a` | `tz_parse_posix(s, len) → tz/0` | A POSIX TZ string as a zone, or 0. One naming daylight time with no dates takes the US rules |
| `tz_free_a` | `tz_free_a(a, tz) → 0` | The zone back to the Allocator that made it; its abbreviations go with it |
| `tz_offset_at` | `tz_offset_at(tz, epoch, out) → 0` | `{offset, isdst, abbr}` at a UTC instant, in the 24 bytes at `out`: seconds east of UTC, 1 in daylight time, a C string that lives as long as the zone. That is `%z` and `%Z` |
| `tz_date_at` | `tz_date_at(tz, epoch, out) → out` | The local `{year, month, day, hour, min, sec}`, `epoch_to_date`'s shape, in the caller's 48 bytes. Allocates nothing |
| `tz_epoch_from_local` | `tz_epoch_from_local(tz, year, month, day, hour, min, sec, out) → 0/err` | The epoch of a local date and time (`touch -t`). A time that happens twice is the **first**, the earlier offset's; one the clock skipped is `TZ_ERR_GAP` (-2), as GNU `touch -t` refuses it; a field out of range (a second of 60, February 30) or an epoch past i64 is `TZ_ERR_INVALID` (-1). On an error `out` is unchanged |

**Privilege and untrusted files.** In a set-id process (`AT_SECURE` on Linux, or a real id that is not the effective one)
`tz_load` ignores `TZ` and `TZDIR`, which are the invoker's, and reads `/etc/localtime`; a spec the program passes to
`tz_load_spec` there may name only `/etc/localtime` or a file under `/usr/share/zoneinfo`. Everywhere a file must be a
regular one of 1 to 65,536 bytes and is opened non-blocking, so a FIFO, a device or a huge file in `TZ` is UTC at once.

Differences from glibc: text after a complete TZ string, or a rule with no end date, is refused (UTC) where glibc keeps
the part before it; the leap seconds of a `right/` file are skipped; a string naming daylight time with no dates
(`XST8XDT`) keeps its own offsets and names past the last transition of `posixrules`, where glibc answers that file's
zone (`EDT`). The bayan fold's `bayan_tz_*` is an older reader of the same formats without the abbreviation, the
local-to-epoch direction or a Windows zone; the two share no name.

### flags.cyr

getopt-long-shaped CLI flag parser with bool/int/string/list flag types. Includes: alloc, string, syscalls.

⚠ **v6.6.5 fixed three silent drops here.** Positionals used to stop at 128 and `flags_parse`
still returned success, so a driver handed 200 paths processed 128 and was told nothing was
wrong (kriya re-implemented operand counting by hand rather than being told); the array now
DOUBLES. `--bool=value` used to SET the flag — the attached value was ignored — and is now
`FLAG_ERR_UNEXPECTED_VALUE`. A repeated string flag kept only the last value; use the new
`FLAG_LIST` type when every occurrence matters. `flags_print_help` also moved off a raw
`syscall(1, 2, …)` onto `sys_write(STDERR_FD, …)` — for consistency with the rest of the stdlib,
not for portability: the compiler rewrites the source syscall number per target (`1 → 64` on
aarch64 and riscv64, `1 → 4` / `0x2000004` on Darwin, and PE routes it).

| Function | Signature | Description |
|----------|-----------|-------------|
| `flags_new` | `flags_new() → handle` | Allocate fresh flags context |
| `flags_add_bool` | `flags_add_bool(h, short_ch, long_name, default_val, help) → idx` | Register bool flag, returns index |
| `flags_add_int` | `flags_add_int(h, short_ch, long_name, default_val, help) → idx` | Register int flag, returns index. It takes a decimal number from -9223372036854775808 to 9223372036854775807; anything else is `FLAG_ERR_BAD_INT` (6.8.3: a longer number wrapped, and 18446744073709551617 was 1) |
| `flags_add_str` | `flags_add_str(h, short_ch, long_name, default_val, help) → idx` | Register string flag, returns index |
| `flags_parse` | `flags_parse(h, argc, argv) → 0/-1` | Parse argv[1..], returns 0 on success or -1 on error |
| `flags_get_bool` | `flags_get_bool(h, idx) → 0/1` | Read bool flag value |
| `flags_get_int` | `flags_get_int(h, idx) → i64` | Read int flag value |
| `flags_get_str` | `flags_get_str(h, idx) → ptr` | Read string flag value (cstr) |
| `flags_positional_count` | `flags_positional_count(h) → count` | Number of positional arguments captured |
| `flags_positional` | `flags_positional(h, idx) → ptr` | Get positional arg at index (cstr), returns 0 if out of range |
| `flags_add_list` | `flags_add_list(h, short_ch, long_name, help) → idx` | Register a REPEATABLE string flag; every occurrence appends (v6.6.5) |
| `flags_list_count` | `flags_list_count(h, idx) → count` | Number of values collected for a FLAG_LIST flag (v6.6.5) |
| `flags_list_at` | `flags_list_at(h, idx, k) → ptr` | Value `k` of a FLAG_LIST flag in argv order, 0 if out of range (v6.6.5) |
| `flags_set_stop_at_positional` | `flags_set_stop_at_positional(h, on)` | POSIX mode: everything after the first positional is a positional (v6.6.5) |
| `flags_error` | `flags_error(h) → code` | Last parse error code (FlagErr enum) |
| `flags_error_arg` | `flags_error_arg(h) → ptr` | The argv token that caused the last error, or 0 (v6.6.5) |
| `flags_error_str` | `flags_error_str(code) → ptr` | Human-readable name for a FlagErr code (v6.6.5) |
| `flags_print_help` | `flags_print_help(h)` | Print usage to stderr. 0, or a negative errno when it did not go out (6.8.3) |

### log.cyr

Structured logging wrapper with level filtering (TRACE/DEBUG/INFO/WARN/ERROR/FATAL), delegating output to the sakshi fold. Includes: string, sakshi.

| Function | Signature | Description |
|----------|-----------|-------------|
| `log_init` | `log_init(level)` | Initialize logging with minimum level |
| `log_level` | `log_level() → i64` | Get current log level |
| `log_set_level` | `log_set_level(level)` | Set log level at runtime |
| `log_enabled` | `log_enabled(level) → 0/1` | Check if level would be logged |
| `log_trace` | `log_trace(msg)` | Log at TRACE level |
| `log_debug` | `log_debug(msg)` | Log at DEBUG level |
| `log_info` | `log_info(msg)` | Log at INFO level |
| `log_warn` | `log_warn(msg)` | Log at WARN level |
| `log_error` | `log_error(msg)` | Log at ERROR level |
| `log_fatal` | `log_fatal(msg)` | Log at FATAL level (does not exit) |
| `log_info_kv` | `log_info_kv(msg, key, val)` | Log with key=value context at INFO level |
| `log_info_int` | `log_info_int(msg, key, val)` | Log with integer key=value at INFO level |


### protobuf.cyr

Minimal proto3 wire-format encode / decode — the subset OTLP, gRPC and plain proto3 messages use;
no `.proto` codegen, messages are built and walked by hand. Encoding appends to a `str_builder`;
decoding is pointer math over a caller's buffer, copying nothing (`pb_read_bytes` hands back a
pointer into it). Every reader takes `(buf, pos, end, …)` and returns the position after the
field, or -1 on truncation or a malformed varint, and a reader handed that -1 as its `pos` answers -1
again (6.8.3), so the reads of one field can be chained and checked once. An f64 travels as its bit
pattern (`double`); `float` narrows and widens internally. Includes: string, str.

| Function | Signature | Description |
|----------|-----------|-------------|
| `pb_tag` | `pb_tag(field_no, wire_type) → tag` | `(field_no << 3) \| wire_type`; wire types `PB_WIRE_VARINT` (0), `_I64` (1), `_LEN` (2), `_I32` (5) |
| `pb_write_varint` | `pb_write_varint(sb, v) → n` | Base-128 varint of `v` as a u64 (a negative i64 is the 10-byte form) |
| `pb_write_int` / `pb_write_bool` / `pb_write_sint` | `(sb, field_no, v) → 0` | Varint field (int32/64, uint, enum, bool); `sint` zigzags first |
| `pb_write_fixed64` / `pb_write_double` | `(sb, field_no, v) → 0` | Wire-1 field, 8 little-endian bytes (`double`: an f64's bits) |
| `pb_write_fixed32` / `pb_write_float` | `(sb, field_no, v) → 0` | Wire-5 field, 4 bytes (`float`: pass an f64; narrowed internally) |
| `pb_write_bytes` | `pb_write_bytes(sb, field_no, ptr, len) → 0/-1` | Length-delimited field; -1, and nothing written, for a negative `len` (6.8.3) |
| `pb_write_string` | `pb_write_string(sb, field_no, cstr) → 0` | Length-delimited field over a NUL-terminated string |
| `pb_write_message` | `pb_write_message(sb, field_no, msg_sb) → 0` | Embed another builder's encoded message |
| `pb_zigzag` / `pb_unzigzag` | `(n) → z` · `(z) → n` | The sint mapping |
| `pb_read_tag` | `pb_read_tag(buf, pos, end, fld_out, wt_out) → pos/-1` | Field number and wire type |
| `pb_read_varint` | `pb_read_varint(buf, pos, end, out) → pos/-1` | -1 on truncation or a value over 64 bits (a tenth byte over 1; until 6.8.3 only an eleventh byte), `out` left alone |
| `pb_read_fixed` | `pb_read_fixed(buf, pos, end, nbytes, out) → pos/-1` | 4- or 8-byte little-endian value |
| `pb_read_double` / `pb_read_float` | `(buf, pos, end, out) → pos/-1` | Into an f64 bit pattern (`float` widened) |
| `pb_read_bytes` | `pb_read_bytes(buf, pos, end, ptr_out, len_out) → pos/-1` | Length-delimited field: a pointer INTO `buf` and its length |
| `pb_skip` | `pb_skip(buf, pos, end, wire_type) → pos/-1` | Step over an unknown field |

## Unicode

### unicode/categories.cyr · unicode/casefold.cyr · unicode/normalize.cyr · unicode/properties.cyr · unicode/utf8.cyr

Unicode 18.0.0 data (17.0.0 before 6.7.23), from the UCD, as four modules over generated tables
(`unicode/_categories_data.cyr`, `_casefold_data.cyr`, `_cased_data.cyr`, `_normalize_data.cyr`,
`_properties_data.cyr`, decoded by `unicode/_decode.cyr` — data sidecars, not API). Code points are plain integers; the `str_*`
forms take and return `Str` (UTF-8). `casefold` and `normalize` include `alloc` and `str` themselves.

UTF-8 is read strictly (6.7.23), as the Unicode Standard's table 3-7 has it and Rust's
`String::from_utf8_lossy` does: an overlong form, a surrogate, a value past U+10FFFF and a character
cut short are not UTF-8, and each **bad sequence** — the bytes that could still have begun a character,
1 to 3 of them, or one byte that could not — is one U+FFFD. Through 6.7.22 overlong forms, surrogates and
leads up to F7 were decoded, and a character cut short gave one U+FFFD a byte. `utf8.cyr` has the decoder
itself, with no tables and no allocation.

| Function | Signature | Description |
|----------|-----------|-------------|
| `unicode_decode_utf8` | `unicode_decode_utf8(src, off, src_len, cp_out) → n` | The code point at byte offset `off` into the i64 at `cp_out`: `n` is its bytes, 1..4. A bad sequence stores U+FFFD and returns `-n`, its bytes (1..3): go on at `off + n`. 0 when `off` is outside the text (6.7.23) |
| `unicode_utf8_valid` | `unicode_utf8_valid(src, src_len) → 0/1` | Is the whole text well-formed UTF-8? (6.7.23) |
| `unicode_category` | `unicode_category(cp) → gc` | GeneralCategory, 0..29 (`GeneralCategory` enum); `GC_CN` (29) for an unassigned code point |
| `unicode_is_alphabetic` / `unicode_is_whitespace` / `unicode_is_numeric` | `(cp) → 0/1` | Alphabetic, White_Space, and the numbers (general category Nd, Nl or No): the answers of Rust's `char::is_alphabetic`, `is_whitespace` and `is_numeric`. 0 for a `cp` that is no code point. In `unicode/properties.cyr` (6.7.23) |
| `unicode_is_cased` / `unicode_is_case_ignorable` | `(cp) → 0/1` | The Cased and Case_Ignorable properties, which settle a final sigma; `ʰ` has both. In `unicode/properties.cyr` (6.7.23) |
| `unicode_to_upper` / `unicode_to_lower` / `unicode_to_title` | `(cp) → cp` | Simple 1:1 case mapping; `cp` unchanged when none |
| `unicode_fold` | `unicode_fold(cp, out_buf, cap) → n` | Full case folding (CaseFolding.txt C + F, no Turkish `T`): 1–3 code points into `out_buf` (i64 slots); 0 if `cap < 3` |
| `str_lower_unicode` / `str_upper_unicode` | `(s) → Str` | New string. `str_lower_unicode` is the full Unicode lowercase (6.7.23), as Rust's `str::to_lowercase`: `İ` becomes `i̇` (i, U+0307) and a `Σ` that ends a word `ς`; `unicode_to_lower` stays 1:1. `str_upper_unicode` maps each code point by `unicode_to_upper` (`ß` stays `ß` — use `unicode_fold` for full folding). The byte length may change; a bad sequence becomes one U+FFFD; 0 when an allocation is refused |
| `unicode_canonical_combining_class` | `(cp) → 0..255` | CCC; 0 for a starter |
| `unicode_canonical_decomp` / `unicode_compat_decomp` | `(cp, out_buf, cap) → n` | One-step canonical (1–3 cps, Hangul algorithmic) / compatibility (1–18 cps) decomposition |
| `unicode_compose` | `unicode_compose(cp1, cp2) → cp/0` | Canonical composition of a pair, Hangul included; 0 when none |
| `str_normalize` | `str_normalize(s, form) → Str` | NFC / NFD / NFKC / NFKD per UAX #15 (`NormalForm`: `NFC` 0, `NFD` 1, `NFKC` 2, `NFKD` 3). Text already in the form is copied; the rest is normalized a segment at a time (a starter and the marks after it). Allocates the text (its length and a NUL) and its `Str` header, and for a segment past 32 code points one block of 8 bytes each (6.7.22; a buffer of 24 bytes an input byte before, 144 for a K-form); 0 when one is refused. A bad sequence becomes one U+FFFD |
| `str_eq_normalized` | `str_eq_normalized(a, b, form) → 0/1` | Equality after normalizing both; 0 too when an allocation is refused |

## Collections (additional)

### heap.cyr (6.7.21)

Binary heap / priority queue. Includes: alloc, fnptr. Opt-in (`include "lib/heap.cyr"`; not in
the `[deps].stdlib` auto-prepend). Two element kinds share one header: a **word heap** holds
8-byte elements and `cmp(ctx, x, y)` gets the words; a **sized heap** holds `esize`-byte elements
(any `esize >= 1`, structs), copied in and out, and `cmp(ctx, pa, pb)` gets pointers to them.
`cmp` is `vec_sort_by`'s contract with a context first: negative when `a` orders first, 0 on a
tie, positive after; only the sign is read, and it must be a total preorder. **Min-first**: the
element that orders first is at the root and pops first, so a drain is ascending. A word heap
made with `cmp == 0` orders its words as signed i64 with the compare inline (no call; the same
layout as a comparator answering that order).

**The algorithm is the contract: Rust std's `BinaryHeap`.** After the same calls the backing
array (`heap_data`) is Rust's, element for element — a port passes `cmp(ctx, a, b) =
Ord::cmp(b, a)` (Rust's heap is a max-heap). push is `sift_up`; pop is `sift_down_to_bottom` then
`sift_up`; `replace_top` is `*heap.peek_mut().unwrap() = x` (`sift_down(0)`); `from_array` is
`From<Vec<T>>` (`rebuild`). Every comparison asks whether one element orders strictly before
another (`cmp(p, q) < 0`): a pushed element stays below an equal parent, the right child wins a
tie between children, and a sinking element stays above an equal child. Pushing a heap's array
in index order into an empty heap rebuilds that array (serde's `BinaryHeap` reader does that).
Pinned against Rust 1.100.1's `BinaryHeap` by `tests/tcyr/stdlib/heap.tcyr` (38 traces).

**Allocation.** The Allocator given at creation serves every block. A refusal is a return value,
never an abort: constructors return 0, `heap_push` / `heap_push_at` / `heap_reserve` return -1
with the heap unchanged, and a size past `HEAP_BYTES_MAX` (a `var`, 1 TiB) is refused the same
way. pop, peek, `replace_top` and clear never allocate (a sized heap's moving element sits in a
hole allocated with the header). Growth is `max(2·cap, len + extra, 8)` and gives the outgrown
buffer back — on the bump allocator (`default_alloc()`, `bump_allocator()`) through
`realloc_via`, which extends the top block in place; through any other Allocator a new block, the
copy, and `free_via` of the old one unless it returned the same pointer. **The backing array is a
view**: element `i` at `heap_data(h) + i·heap_esize(h)` for `i < heap_len(h)`, read-only, valid
until the next push or reserve; the header's first 16 bytes are `(data, len)`, the slice / vec
prefix. Not thread-safe. The word ops take a word heap and the pointer ops a sized one; a
mismatch is not checked.

| Function | Signature | Description |
|----------|-----------|-------------|
| `heap_new_a` / `heap_new` | `heap_new_a(a, cmp, ctx) → h/0` / `heap_new(cmp, ctx)` | A word heap through Allocator `a` / `default_alloc()`; no buffer until the first push. 0 when refused (or `a` is 0) |
| `heap_new_sized_a` / `heap_new_sized` | `heap_new_sized_a(a, esize, cmp, ctx) → h/0` / `heap_new_sized(esize, cmp, ctx)` | A sized heap; 0 when refused, `esize` is not positive or past `HEAP_BYTES_MAX`, or `cmp` is 0 |
| `heap_from_array_a` | `heap_from_array_a(a, src, n, cmp, ctx) → h/0` | A word heap of a copy of `src[0..n)`, heapified as `From<Vec<T>>`; 0 (nothing kept) when refused or `n < 0` |
| `heap_from_array_sized_a` | `heap_from_array_sized_a(a, src, n, esize, cmp, ctx) → h/0` | The same for `n` elements of `esize` bytes |
| `heap_push` / `heap_push_at` | `heap_push(h, x) → 0/-1` / `heap_push_at(h, src) → 0/-1` | Push a word / the `esize` bytes at `src` (copied before any growth, so `src` may point into the heap); -1 with the heap unchanged when growth is refused |
| `heap_pop` / `heap_pop_into` | `heap_pop(h) → x/0` / `heap_pop_into(h, dst) → 1/0` | The first element / 1 with it copied to `dst` (skipped when `dst` is 0; not into the heap's buffer); 0 when empty (a word heap that stores 0 checks `heap_len` first) |
| `heap_peek` / `heap_peek_at` | `heap_peek(h) → x/0` / `heap_peek_at(h) → ptr/0` | The first element / a pointer to it; 0 when empty |
| `heap_replace_top` / `heap_replace_top_at` | `heap_replace_top(h, x) → old/0` / `heap_replace_top_at(h, src, dst) → 1/0` | Replace the first element and sift it down; answers the old one / copies it to `dst` first (`dst` may be `src`). Empty: nothing changes, 0 |
| `heap_len` / `heap_cap` / `heap_esize` | `(h) → i64` | Elements held / held before the next growth / element bytes (8 for a word heap) |
| `heap_data` | `heap_data(h) → ptr` | The backing array (0 before the first buffer) |
| `heap_reserve` | `heap_reserve(h, extra) → 0/-1` | Room for `extra` more; -1 with the heap unchanged when refused or past `HEAP_BYTES_MAX` (`heap_reserve(h, i64 max)` is -1) |
| `heap_clear` | `heap_clear(h) → 0` | Empty it, keeping the buffer |
| `heap_free` | `heap_free(h) → 0` | The buffer and the header back to the Allocator (`h == 0` is a no-op) |

### sort.cyr (6.7.21)

Stable sorts with a fixed comparison order. Includes: alloc, fnptr, vec. Opt-in (`include
"lib/sort.cyr"`; not in the `[deps].stdlib` auto-prepend). Equal keys keep their **input order**
(`vec_sort_by` is introsort and does not), on a vec, a raw word array, an array of `esize`-byte
records, or a raw f64 array. `cmp` is `vec_sort_by`'s contract — negative when its first element
orders first, 0 on a tie, positive after; only the sign is read — with a context first on the slice
forms (`cmp(ctx, a, b)`, the heap's shape). On the word forms `cmp == 0` is signed i64 order, the
compare inline.

**The comparison order is the contract, fixed across releases**, so a port can transcribe a
comparator that is no total order (Rust's `partial_cmp(..).unwrap_or(Equal)` on a float key, where
a NaN ties with every key) and a model computes the same answer. A bottom-up merge sort: run widths
`w = 1, 2, 4, …` while `w < n`; at width `w` the runs `[i, i+w)` and `[i+w, min(i+2w, n))` merge for
`i = 0, 2w, 4w, …` (a last run with no partner is carried over); a merge compares the heads as
`cmp(r, l)`, `r` the right run's and `l` the left's, takes `r` only when the answer is **negative**
and `l` otherwise, and once a run is spent copies the rest of the other with no comparison. No
pre-scan, no insertion-sort cutoff, no galloping. So `[1.0, NaN, 2.0]` sorted descending by
`partial_cmp` gives `[2.0, 1.0, NaN]`, and `[0.5, NaN, 0.25, 0.75]` gives `[0.75, 0.5, NaN, 0.25]`
(a top-down merge or an insertion sort gives other answers). Whatever the comparator answers, the
result is a permutation of the input: no fault, no endless loop; at most `n·⌈log2 n⌉` comparisons.
Pinned by `tests/tcyr/stdlib/sort_stable.tcyr` (800 arrays sorted through the words, vec and sized
forms, hashed against a model of this rule; `f64_sort_stable` by its totalOrder rows).

**Allocation.** The slice forms take the caller's scratch — `n` words (`n·esize` bytes for records),
not overlapping the array — and allocate nothing. The vec forms take `n` words from an Allocator and
give them back with `free_via`, a no-op on the bump allocator (`default_alloc()`, so
`vec_sort_stable_by`), whose blocks come back only at `alloc_reset`: a program that sorts in a loop
passes a freeing Allocator, or its own scratch to `sort_stable_words(load64(v), vec_len(v), tmp, …)`.
A refusal is a return value, never an abort: every form answers 0, or -1 with the array unchanged
when `n < 0`, the array or scratch is 0 (`n >= 2`), the scratch overlaps the array, `esize <= 0` or
`n·esize` passes i64, a sized sort has no `cmp`, or the vec forms' allocator refuses (or `a` / `v`
is 0). Fewer than 2 elements need no scratch. Nothing global is written.

| Function | Signature | Description |
|----------|-----------|-------------|
| `sort_stable_words` | `sort_stable_words(ptr, n, tmp, cmp, ctx) → 0/-1` | `n` words at `ptr` by `cmp(ctx, a, b)` on the words (`cmp` 0: signed i64, inline); `tmp`: `n` words |
| `sort_stable_sized` | `sort_stable_sized(ptr, n, esize, tmp, cmp, ctx) → 0/-1` | `n` records of `esize` bytes by `cmp(ctx, pa, pb)` on pointers to two records (into `ptr` or `tmp`, valid during the call); `tmp`: `n·esize` bytes |
| `f64_sort_stable` | `f64_sort_stable(ptr, n, tmp) → 0/-1` | `n` f64s by IEEE 754 totalOrder (Rust's `f64::total_cmp`: -NaN < -inf < … < -0.0 < +0.0 < … < inf < NaN, NaNs by payload) with no comparator call: the array holds each value's key `bits ^ ((0 - (bits >> 63)) >> 1)` (signed i64 order) while it sorts, and its bits again on return; `tmp`: `n` words |
| `vec_sort_stable_by_a` / `vec_sort_stable_by` | `vec_sort_stable_by_a(a, v, cmp) → 0/-1` / `vec_sort_stable_by(v, cmp)` | A vec by `vec_sort_by`'s `cmp(a, b)` (`cmp` 0: signed i64), the `n`-word scratch from Allocator `a` / `default_alloc()` |

### hashmap_fast.cyr

SIMD-accelerated hash table with Swiss-table-inspired design (metadata + separate key/value arrays). Includes: alloc, string, vec, fnptr, hashseed. **Status: experimental, no production consumers — not in the `[deps].stdlib` auto-prepend list, and no program calls it (kavach, agnosai and agnostic list it in their stdlib but call no `fhm_*` fn; surveyed at 6.7.3). Its in-repo callers are the tests `tests/tcyr/stdlib/hashmap_fast_*.tcyr` and `hashmap_ext.tcyr`. Use hashmap.cyr for production.**

| Function | Signature | Description |
|----------|-----------|-------------|
| `fhm_new` | `fhm_new() → handle` | Create new fast hashmap (initial capacity 16) |
| `fhm_cap` | `fhm_cap(m) → i64` | Current capacity |
| `fhm_count` | `fhm_count(m) → i64` | Number of occupied entries |
| `fhm_size` | `fhm_size(m) → i64` | Alias for fhm_count |
| `fhm_get` | `fhm_get(m, key) → i64` | Get value by key, returns 0 if not found |
| `fhm_get_or` | `fhm_get_or(m, key, default_val) → i64` | Get value with default fallback |
| `fhm_has` | `fhm_has(m, key) → 0/1` | Check if key exists |
| `fhm_set` | `fhm_set(m, key, val) → 0/-1` | Set key-value pair. Rebuilds when live entries + tombstones reach 87.5% (doubling only when the live load is past 43.75%); a new key reuses the first tombstone on its path. -1 only when a doubling's allocation is refused (map unchanged). The same-capacity rebuild is in place: it allocates nothing and cannot fail, and it may move entries inside the same arrays (6.7.3). An overwrite of a PRESENT key never rebuilds: it stores the value in its slot, allocates nothing and cannot fail, so a walk that overwrites as it goes stays valid (6.7.9, as hashmap.cyr) |
| `fhm_delete` | `fhm_delete(m, key) → 0/1` | Delete key, returns 1 if found (leaves a tombstone only in a full group) |
| `fhm_keys` | `fhm_keys(m) → vec` | Get all keys as vec |
| `fhm_values` | `fhm_values(m) → vec` | Get all values as vec |
| `fhm_clear` | `fhm_clear(m)` | Clear all entries |


### hashseed.cyr

The per-process hash seed and finalizer behind `hashmap.cyr` and `hashmap_fast.cyr`, so a key set
that collides in one process does not collide in the next (a precomputed colliding set used to
degrade inserts to O(n²) — 934× measured on 8192 keys). The seed is drawn once, on first use,
from the OS RNG (`sys_getrandom`), with a clock-and-address mix as the fallback when the RNG is
refused. The string hashes are a seeded FNV-1a passed through a 64-bit avalanche finalizer (MurmurHash3's `fmix64`), and `hash_u64`
is a seeded splitmix64, so the low bits a bucket index uses depend on the whole key and the seed. Consequence for callers: hash values and iteration order
differ between runs — never persist a `hash_str` / `hash_u64` value or rely on key order. No
public fn (`_hm_*` are private). Includes: syscalls, atomic, chrono.

## Networking — TLS & WebSockets

Layered on `net.cyr`/`http.cyr` (above). TLS has a libssl façade + a sovereign native stack.

### tls.cyr

TLS client + server façade over two backends: the sovereign stack in `tls_native.cyr` (no OpenSSL) is the default since v6.1.21; `libssl.so.3` (loaded via `fdlopen`-bootstrapped glibc `dlopen`) is the opt-out — `-D CYRIUS_TLS_LIBSSL` at build time or `tls_set_backend(TLS_BACKEND_LIBSSL)` at runtime. The full surface, its return codes and lifecycle are the contract in [`docs/development/lib-tls-contract.md`](development/lib-tls-contract.md). Includes: tls_native, tls_hostid, fdlopen (which brings dynlib + mmap), atomic, chrono.

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_available` | `tls_available() → 1/0` | Is the active backend usable (native always; libssl checks dlopen) |
| `tls_init_main` | `tls_init_main() → 1/0` | Warm the stack once on the main thread before spawning TLS workers (6.6.13): crypto block + every lazy table + the CA cache. Recommended, not required; idempotent; libssl is main-thread only and refuses every call from another thread (6.6.14: `TLS_ERR_WRONG_THREAD` from `tls_read` / `tls_write`) — see `docs/development/lib-tls-contract.md` "Thread safety" |
| `tls_set_backend` | `tls_set_backend(backend) → 0/-1` | Select `TLS_BACKEND_LIBSSL` or `TLS_BACKEND_NATIVE` |
| `tls_get_backend` | `tls_get_backend() → backend` | Active backend |
| `tls_connect` | `tls_connect(sock, host) → ctx/0` | Wrap a connected socket in a TLS session (SNI = host when it is a DNS name; never an IP literal) |
| `tls_connect_with_ctx_hook` | `tls_connect_with_ctx_hook(sock, host, hook_fp, hook_ctx) → ctx/0` | Connect with a pre-handshake hook (ALPN / verify customization) |
| `tls_connect_alloc_in` | `tls_connect_alloc_in(a, sock, host, hook_fp, hook_ctx) → ctx/0` | Staged connect drawing the native ctx, shim, handshake and record buffers from Allocator `a` (an `arena_allocator`), so `tls_close` + `reset_via(a)` reclaims a connection (6.6.13); `a == 0` is `tls_connect_alloc`; libssl ignores `a` |
| `tls_set_deadline` | `tls_set_deadline(ctx, abs_ns) → 0/err` | Bound the handshake and every later `tls_read`/`tls_write` by an absolute `clock_now_ns()` deadline (0 clears): set it between `tls_connect_alloc` and `tls_connect_complete`; past it, reads/writes return `TLS_ERR_TIMEOUT` (-22) and `*_complete` 0 (6.6.13). Both backends (libssl: non-blocking + `fd_wait_ready`, flags restored); `TLS_ERR_NOT_IMPLEMENTED` on a libssl without `SSL_get_error` |
| `tls_set_idle_timeout` | `tls_set_idle_timeout(ctx, ms) → 0/err` | An inactivity timeout beside the deadline, or alone: the handshake or a `tls_read` / `tls_write` that waits `ms` milliseconds with no byte moving ends `TLS_ERR_TIMEOUT` (-22; `*_complete` 0). It starts again whenever bytes move, so a slow live transfer goes on; 0 clears it. A write counts the bytes that leave the send queue, so a peer that keeps reading is never cut for a full buffer, and a silent one ends it within two timeouts (6.8.1). Both backends; `TLS_ERR_NOT_IMPLEMENTED` on a libssl without `SSL_get_error` (6.7.22) |
| `tls_pending` | `tls_pending(ctx) → bytes/err` | Plaintext already held, which the next `tls_read` returns without touching the socket; 0 when none is (wait for the socket first, or return the connection to a pool) and on a failed connection. Bytes still in the socket's queue are not counted. libssl: `SSL_pending`, `TLS_ERR_NOT_IMPLEMENTED` without it (6.7.22) |
| `tls_write` | `tls_write(ctx, buf, len) → n/TLS_ERR_*` | Write plaintext through TLS: `len` on success (fewer only on libssl, past 1 GiB), 0 only for `len == 0`, else a negative `TLS_ERR_*` (-1 for ctx 0; a negative `len` is `TLS_ERR_INVALID_PARAM` and leaves the connection as it was, 6.8.3) — the contract's I/O table. The socket's own send timeout expiring (SO_SNDTIMEO, `sock_set_send_timeout`) is `TLS_ERR_TIMEOUT` on both backends — on libssl since 6.7.21 (a22; it was `TLS_ERR_WOULD_BLOCK` on a blocking socket) |
| `tls_read` | `tls_read(ctx, buf, maxlen) → n/0/TLS_ERR_*` | Read plaintext from TLS: bytes, 0 at the peer's close_notify (sticky), or a negative `TLS_ERR_*` (-1 for ctx 0; `maxlen <= 0` is `TLS_ERR_INVALID_PARAM` and leaves the connection as it was, on libssl since 6.8.3) — the contract's I/O table. The socket's own receive timeout expiring (SO_RCVTIMEO, `sock_set_recv_timeout`) is `TLS_ERR_TIMEOUT` on both backends, in a handshake too (`*_complete` 0, the code recorded) — on libssl since 6.7.21 (a22; it was `TLS_ERR_WOULD_BLOCK`, and a handshake recorded `TLS_ERR_HANDSHAKE_FAILED`) |
| `tls_close` | `tls_close(ctx) → 0` | Shut down the session (libssl frees it; native frees nothing — its ctx lives in the allocator it came from, see `tls_connect_alloc_in`) |
| `tls_set_alpn` | `tls_set_alpn(handle, protos, len) → 0/-1` | Set ALPN advertise list (OpenSSL wire format; call in the hook) |
| `tls_set_verify` | `tls_set_verify(handle, mode, cb) → 0/-1` | Override peer-verification mode |
| `tls_get_alpn_selected` | `tls_get_alpn_selected(ctx, buf, max) → len` | Negotiated ALPN protocol |
| `tls_get_peer_spki_der` | `tls_get_peer_spki_der(ctx, buf, max) → len` | Peer SubjectPublicKeyInfo DER (HPKP pin target) |

The façade also exposes **session resumption** (`tls_connect_alloc`/`tls_connect_complete`, `tls_get_session`/`tls_set_session`/`tls_session_free`, `tls_ctx_set_session_*_cb`, `tls_ctx_set_session_cache_mode`) and **TLS 1.3 0-RTT** (`tls_write_early_data`/`tls_read_early_data`/`tls_get_early_data_status`/`tls_ctx_set_max_early_data`, gated by `tls_supports_early_data`) — the session and 0-RTT verbs are libssl-only; the staged connect serves both backends. The trust-store / mTLS verbs (`tls_ctx_load_verify_locations`, `tls_ctx_set_verify_paths`, `tls_ctx_use_certificate_file`, `tls_ctx_use_private_key_file`) and the server verbs (`tls_accept_alloc`, `tls_accept_alloc_in`, `tls_accept_complete`, `tls_accept`) are in `docs/development/lib-tls-contract.md`.

### tls_native.cyr

Sovereign TLS 1.2 + 1.3 stack — no OpenSSL. ECDSA (P-256/P-384) / RSA (PSS, PKCS#1) / Ed25519 signatures; AES-128/256-GCM + ChaCha20-Poly1305; ALPN, SNI, Extended Master Secret, OS trust-store verification; server-flight reassembly; client + server. Live-interop-proven against Cloudflare + OpenSSL. Includes its whole closure itself, the sigil and bayan folds among them (with sigil's `sys`, `chrono` and `random` sidecar).

**Connection lifecycle:**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_available` | `tls_native_available() → 1` | Capability check (compile-time available) |
| `tls_native_new_client` | `tls_native_new_client(host, host_len) → ctx` | Client context (SNI + hostname verification) |
| `tls_native_new_client_in` | `tls_native_new_client_in(a, host, host_len) → ctx` | Client context whose ctx and every connection allocation come from Allocator `a` (an `arena_allocator`; 0 = global heap) — reclaim with `reset_via(a)` (6.6.13) |
| `tls_native_new_server` | `tls_native_new_server(cert_chain, cert_len, key, key_len) → ctx` | Server context (cert chain + private key) |
| `tls_native_connect` | `tls_native_connect(ctx, fd) → TLS_OK/err` | TLS 1.3 client handshake. A ServerHello or HelloRetryRequest cut into several records is read whole (6.8.3; it was `TLS_ERR_BAD_HANDSHAKE`). A write the peer's reset refuses is `TLS_ERR_ALERT` when the alert it had sent is already queued, else `TLS_ERR_IO` (6.7.22; until then always `TLS_ERR_IO`; Windows drops the alert with the reset) |
| `tls_native_connect_12` | `tls_native_connect_12(ctx, fd) → TLS_OK/err` | TLS 1.2 client handshake. A write the peer's reset refuses is `TLS_ERR_ALERT` when the alert it had sent is already queued, else `TLS_ERR_IO` (6.7.22; until then always `TLS_ERR_IO`; Windows drops the alert with the reset) |
| `tls_native_accept` | `tls_native_accept(ctx, fd) → TLS_OK/err` | TLS 1.3 server handshake. A ClientHello cut into several records is read whole, up to the 131,396 bytes one can have (6.8.3; it was `TLS_ERR_BAD_HANDSHAKE`), so set a deadline for a peer that stops inside it. A write the peer's reset refuses is `TLS_ERR_ALERT` when the alert it had sent is already queued, else `TLS_ERR_IO` (6.7.22; until then always `TLS_ERR_IO`; Windows drops the alert with the reset) |
| `tls_native_accept_12` | `tls_native_accept_12(ctx, fd) → TLS_OK/err` | TLS 1.2 server handshake; a ClientHello cut into several records is read whole, as `tls_native_accept` does (6.8.3); a ClientHello extension block, when present, fills the rest of the message — bytes after it or a block that overruns it are refused with decode_error (`TLS_ERR_BAD_HANDSHAKE`, 6.7.15; until then ignored); so is a ClientHello with no, an empty or an overrunning compression_methods, an extension overrunning its block, or a message too short for its random / session id / cipher_suites — the alert is sent (6.7.16; until then the first four negotiated and the short ones failed with no alert); a compression_methods list without the null method or an extension type named twice is illegal_parameter (6.7.16; until then both negotiated). A write the peer's reset refuses is `TLS_ERR_ALERT` when the alert it had sent is already queued, else `TLS_ERR_IO` (6.7.22; until then always `TLS_ERR_IO`; Windows drops the alert with the reset) |
| `tls_native_write` | `tls_native_write(ctx, buf, len) → n/err` | Send application data (plaintext → AEAD record). A peer that reset the connection is `TLS_ERR_IO` — `TLS_ERR_ALERT` when its alert had already arrived, and every later read too (6.7.22) — never SIGPIPE (6.6.14: `MSG_NOSIGNAL` on Linux, `SO_NOSIGPIPE` on macOS). A write a signal interrupted (-EINTR: a stop / continue under SO_SNDTIMEO, a handler without SA_RESTART) is made again, deadline or not (6.7.19). The socket's own send timeout expiring (SO_SNDTIMEO, `sock_set_send_timeout`) is `TLS_ERR_TIMEOUT`, a dead socket `TLS_ERR_IO` (6.7.21; Windows' `WSAETIMEDOUT` counts as the timeout only with SO_SNDTIMEO armed — Winsock also gives it a dropped connection) |
| `tls_native_read` | `tls_native_read(ctx, buf, max) → n/err` | Receive application data (AEAD record → plaintext). A read a signal interrupted (-EINTR) is made again, deadline or not (6.7.19); the handshake's reads and writes too. The socket's own receive timeout expiring (SO_RCVTIMEO, `sock_set_recv_timeout`; agnos: the peer's per-socket deadline) is `TLS_ERR_TIMEOUT` — in a handshake too — and a dead or reset socket `TLS_ERR_IO`; a non-blocking socket's would-block stays `TLS_ERR_IO` (6.7.21; Windows' `WSAETIMEDOUT` counts as the timeout only with SO_RCVTIMEO armed — Winsock also gives it a dropped connection). A session ticket or KeyUpdate split over records is read as one message (6.8.3) |
| `tls_native_close` | `tls_native_close(ctx) → TLS_OK/err` | Clean close handshake (sends close_notify alert) |

**Configuration (pre-handshake):**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_set_alpn` | `tls_native_set_alpn(ctx, protos, len) → TLS_OK/err` | ALPN advertise list (OpenSSL wire format); a server selecting a protocol not on it is refused, illegal_parameter (1.3 since 6.7.12, 1.2 since 6.7.14); an answer that is not exactly one non-empty name filling the extension is decode_error, nothing selected (6.7.14) |
| `tls_native_set_verify` | `tls_native_set_verify(ctx, mode) → TLS_OK/err` | Peer-verification mode (`TLS_VERIFY_NONE`/`PEER`) |
| `tls_native_set_ca_bundle` | `tls_native_set_ca_bundle(ctx, pem, len, is_der) → TLS_OK/err` | Install a custom CA bundle (PEM or DER) |
| `tls_native_set_ca_system` | `tls_native_set_ca_system(ctx) → TLS_OK/err` | Install the system CA trust store — one immutable root set per process, parsed once and shared (6.6.13: 0 B per further ctx) |
| `tls_native_ca_skipped` | `tls_native_ca_skipped(ctx) → count/err` | Certificate blocks the last trust-root install could not use (6.6.13; since 6.6.14 a malformed block is counted and the rest install): installed + skipped == the bundle's PEM block count; 0 before any install |
| `tls_native_set_version_range` | `tls_native_set_version_range(ctx, min, max) → TLS_OK/err` | Constrain the version, before the handshake. A client offers `max` alone: left at its default it offers TLS 1.3 only and fails against a 1.2-only server (`TLS_ERR_ALERT`) — pin it with (`TLS_VERSION_1_2`, `TLS_VERSION_1_2`) in the pre-handshake hook to reach one (6.7.22's D6: the default stays, and the docs say it). A server at its default accepts 1.2 and 1.3 clients; [min, max] narrows that |
| `tls_native_set_groups` | `tls_native_set_groups(ctx, groups, n) → TLS_OK/err` | The ECDHE groups the ctx offers (client) or accepts (server), preference order: `groups` points at 1-3 i64 `TLS_GROUP_X25519` / `_SECP256R1` / `_SECP384R1`, none twice (default: all three, x25519 first). A 1.3 client shares the first (6.6.15); a 1.2 client refuses an ECDSA server certificate on a curve not listed (6.7.12) |
| `tls_native_set_deadline` | `tls_native_set_deadline(ctx, abs_ns) → TLS_OK/err` | Absolute `clock_now_ns()` deadline for the handshake and every later read/write (0 clears; may change between reads); past it they fail `TLS_ERR_TIMEOUT` (-22) and the ctx fails (6.6.13). Linux/macOS/Windows wait for readiness (poll / WSAPoll) before each read and write non-blocking (flags restored; a Windows socket is left blocking, 6.6.14); agnos sockets take the time left; a custom transport and a Windows HANDLE that is not a socket are checked between calls |
| `tls_native_set_idle_timeout` | `tls_native_set_idle_timeout(ctx, ms) → TLS_OK/err` | Inactivity timeout in milliseconds for the handshake and every later read/write, beside the deadline or alone (0 clears): no byte moving for `ms` fails them `TLS_ERR_TIMEOUT` and the ctx fails; bytes moving start it again (a write: bytes leaving the send queue, judged each `ms`, 6.8.1). Bounds by transport as the deadline does — a custom transport between its calls only (6.7.22) |
| `tls_native_set_time_unchecked` | `tls_native_set_time_unchecked(ctx, on) → TLS_OK/err` | Accept the peer's certificates with their dates unchecked (`on` != 0; 0, the default, checks them): for a host with no readable clock, where a verifying handshake otherwise fails `TLS_ERR_CLOCK` (-24), client and server. An expired certificate is then accepted, on a host whose clock reads too; the chain and the hostname are checked as always. Set it before connect / accept (6.7.22) |

**Introspection (post-handshake):**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_get_state` | `tls_native_get_state(ctx) → state` | Connection state (`TLS_STATE_*`) |
| `tls_native_pending` | `tls_native_pending(ctx) → bytes/err` | Plaintext held for the next `tls_native_read` (the rest of a record longer than the last read asked for); 0 on a ctx that is not connected (6.7.22) |
| `tls_native_get_cipher` | `tls_native_get_cipher(ctx) → suite` | Negotiated ciphersuite |
| `tls_native_get_version` | `tls_native_get_version(ctx) → ver` | Negotiated version (`TLS_VERSION_1_2`/`1_3`) |
| `tls_native_get_alpn_selected` | `tls_native_get_alpn_selected(ctx, buf, max) → len` | Negotiated ALPN |
| `tls_native_get_peer_cert_der` | `tls_native_get_peer_cert_der(ctx, buf, max) → len` | Peer leaf certificate DER |
| `tls_native_get_peer_spki_der` | `tls_native_get_peer_spki_der(ctx, buf, max) → len` | Peer SubjectPublicKeyInfo DER |
| `tls_native_get_last_error` | `tls_native_get_last_error(ctx) → code` | Last error (`TLS_ERR_*`) |
| `tls_native_get_key_algo` | `tls_native_get_key_algo(ctx) → algo` | Peer's signature algorithm (ECDSA/RSA/Ed25519) |
| `tls_native_get_group` | `tls_native_get_group(ctx) → group` | Selected ECDH group — x25519, secp256r1 or secp384r1, both versions and roles (6.6.15; a TLS 1.2 client: the ServerKeyExchange's) |

**Why a peer was refused (6.7.23).** After `sigil_observability_enable()` (off until then) each refused certificate, host
name or handshake signature is one WARN event in sakshi's log with its reason, a client's naming the host it was given:
`tls_native server certificate: a CA of its chain has expired or is not valid yet: example.com`. A failure of the machine (the
clock, memory) is an ERROR. One's own private key and certificate that do not belong together are a WARN too (6.8.1):
`tls_native server credentials: the private key is not the certificate's`. The `TLS_ERR_*` codes are the same either way; the
libssl backend logs nothing.

**Record layer:**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_record_write_header` | `tls_native_record_write_header(buf, ct, version, length) → 5` | Write 5-byte TLSPlaintext/TLSCiphertext header |
| `tls_native_record_read_header` | `tls_native_record_read_header(buf, buflen, ct_out, version_out, length_out) → 5/err` | Parse record header; extract type, version, length |
| `tls_native_record_fragment_count` | `tls_native_record_fragment_count(plaintext_len) → count` | Number of fragments needed (max 16KB plaintext per fragment) |
| `tls_native_record_aad` | `tls_native_record_aad(ct, version, length, aad_out5) → 5` | Generate 5-byte TLS 1.3 AAD from header fields |
| `tls_native_record_aad_12` | `tls_native_record_aad_12(seq8, ct, version, length, aad_out13) → 13` | Generate 13-byte TLS 1.2 AAD (sequence ‖ type ‖ version ‖ length) |
| `tls_native_record_seal` | `tls_native_record_seal(cipher, key, static_iv, seq8, inner_ct, inner, inner_len, out, out_max) → n/err` | Encrypt + authenticate plaintext into record (TLS 1.3). Over 2^14 plaintext bytes is `TLS_ERR_RECORD_OVERFLOW`, a negative length `TLS_ERR_INVALID_PARAM` (6.7.6) |
| `tls_native_record_seal_12` | `tls_native_record_seal_12(cipher, key, iv, seq8, ct, plain, plain_len, out, out_max) → n/err` | Encrypt + authenticate plaintext into record (TLS 1.2 AEAD); length refusals as above (the 2^14 cap since v6.0.72, the negative-length refusal 6.7.6) |
| `tls_native_record_open` | `tls_native_record_open(cipher, key, static_iv, seq8, record, record_len, out, out_max, out_ct) → n/err` | Decrypt + verify ciphertext record, extract content type (TLS 1.3) |
| `tls_native_record_open_12` | `tls_native_record_open_12(cipher, key, iv, seq8, record, record_len, out, out_max, out_ct) → n/err` | Decrypt + verify ciphertext record, extract content type (TLS 1.2) |

**AEAD & ciphersuite selection:**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_aead_nonce` | `tls_native_aead_nonce(static_iv12, seq8, nonce_out12) → 12` | Compute 12-byte TLS 1.3 nonce: XOR(seq ‖ 0x00, static_iv) |
| `tls_native_aead_nonce_12_gcm` | `tls_native_aead_nonce_12_gcm(salt4, explicit8, nonce_out12) → 12` | Compute 12-byte TLS 1.2 GCM nonce: salt ‖ explicit |
| `tls_native_cipher_hash_algo` | `tls_native_cipher_hash_algo(cipher) → algo` | Hash algo for ciphersuite (TLS_HASH_SHA256/384) |
| `tls_native_cipher_key_len` | `tls_native_cipher_key_len(cipher) → bytes` | AEAD key length (16 for AES-128, 32 for AES-256 or ChaCha20) |
| `tls_native_cipher_iv_len` | `tls_native_cipher_iv_len(cipher) → 12` | Static IV length for TLS 1.3 AEAD (always 12) |
| `tls_native_cipher_iv_len_12` | `tls_native_cipher_iv_len_12(cipher) → bytes` | IV/salt length for TLS 1.2 (4 for AES-GCM, 12 for ChaCha20) |
| `tls_native_cipher_tag_len` | `tls_native_cipher_tag_len(cipher) → 16` | AEAD authentication tag length (always 16) |
| `tls_native_cipher_supported` | `tls_native_cipher_supported(cipher) → 0/1` | Capability check (1 = supported by this build) |
| `tls_native_cipher_select` | `tls_native_cipher_select(client_offers, n_offers, server_prefs, n_prefs) → cipher` | Select ciphersuite from client list using server preference order |
| `tls_native_aead_to_wire_12` | `tls_native_aead_to_wire_12(aead_id, auth) → wire_id` | Map internal AEAD identity + auth algo to TLS 1.2 wire ciphersuite ID |

**Key schedule (TLS 1.3):**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_keysched_new` | `tls_native_keysched_new(hash_algo) → handle` | Create key schedule for hash algo (TLS_HASH_SHA256/384) |
| `tls_native_keysched_set_psk` | `tls_native_keysched_set_psk(ks, psk, psk_len) → TLS_OK/err` | Override PSK and recompute early secret (hash_len bytes). A negative `psk_len` is `TLS_ERR_INVALID_PARAM`, the secret unchanged (6.8.3: it was `TLS_OK`) |
| `tls_native_keysched_derive_handshake` | `tls_native_keysched_derive_handshake(ks, dhe, dhe_len, transcript) → TLS_OK/err` | Derive handshake + c/s hs-traffic secrets from DHE + transcript: all or none, and after an error the call may be made again. A negative `dhe_len`, or a transcript on another hash than the schedule's, is `TLS_ERR_INVALID_PARAM` (6.8.3) |
| `tls_native_keysched_derive_master` | `tls_native_keysched_derive_master(ks, transcript) → TLS_OK/err` | Derive app-traffic + exporter + resumption secrets from transcript: all or none. A transcript on another hash than the schedule's is `TLS_ERR_INVALID_PARAM` (6.8.3) |
| `tls_native_keysched_get_secret` | `tls_native_keysched_get_secret(ks, which, out) → len/err` | Read derived secret (early/hs/c-hs/s-hs/app/exporter/resumption) |
| `tls_native_keysched_phase` | `tls_native_keysched_phase(ks) → phase` | Current phase (TLS_KSP_NONE/EARLY/HANDSHAKE/MASTER) |
| `tls_native_key_update_secret` | `tls_native_key_update_secret(secret, secret_len, hash_algo, out) → len/err` | Derive next-gen secret for KeyUpdate post-handshake (HKDF-Expand-Label "traffic upd") |

**Transcript hashing:**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_transcript_init` | `tls_native_transcript_init(hash_algo) → handle/0` | Create transcript state (SHA-256 or SHA-384) |
| `tls_native_transcript_update` | `tls_native_transcript_update(state, data, len) → TLS_OK/err` | Hash serialized handshake message into transcript |
| `tls_native_transcript_digest` | `tls_native_transcript_digest(state, digest_out) → len/err` | Finalize and return digest (32 for SHA-256, 48 for SHA-384) |
| `tls_native_transcript_digest_len` | `tls_native_transcript_digest_len(state) → len/-1` | Get digest length without computing (32 or 48) |

**Derive labels (HKDF-Expand-Label):**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_derive_key` | `tls_native_derive_key(sec, secret_len, hash_algo, key_out, key_len) → len/err` | Derive per-direction write key from secret |
| `tls_native_derive_iv` | `tls_native_derive_iv(sec, secret_len, hash_algo, iv_out, iv_len) → len/err` | Derive per-direction write IV from secret (12 bytes for AEADs) |

**TLS 1.2 PRF & key derivation:**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_12_prf` | `tls_native_12_prf(cipher, sec, secret_len, label, label_len, seed, seed_len, out, out_len) → len/err` | PRF-SHA256/384 for key expansion, master secret, verify data |
| `tls_native_12_master_secret` | `tls_native_12_master_secret(cipher, pre_master, pm_len, client_random, server_random, out48) → 48/err` | Derive master secret from pre-master + randoms |
| `tls_native_12_master_secret_ems` | `tls_native_12_master_secret_ems(cipher, pre_master, pm_len, session_hash, sh_len, out48) → 48/err` | Derive master secret using Extended Master Secret (transcript hash) |
| `tls_native_12_key_block_len` | `tls_native_12_key_block_len(cipher) → bytes/-1` | Bytes of key block needed (2*key_len + 2*iv_len for AEAD) |
| `tls_native_12_key_block` | `tls_native_12_key_block(cipher, master48, client_random, server_random, out, out_len) → len/err` | Generate key block for record encryption keys + IVs |
| `tls_native_12_partition_keys` | `tls_native_12_partition_keys(cipher, key_block, cw_key, sw_key, cw_iv, sw_iv) → TLS_OK/err` | Split key block into client/server write keys + IVs |
| `tls_native_12_cipher_aead_identity` | `tls_native_12_cipher_aead_identity(wire_id) → aead` | Map TLS 1.2 wire ciphersuite ID to internal AEAD identity |
| `tls_native_12_cipher_hash` | `tls_native_12_cipher_hash(wire_id) → algo` | Hash algo for TLS 1.2 ciphersuite (TLS_HASH_SHA256/384) |
| `tls_native_12_cipher_auth` | `tls_native_12_cipher_auth(wire_id) → auth` | Auth algo (TLS12_AUTH_ECDSA/RSA) |
| `tls_native_12_cipher_supported` | `tls_native_12_cipher_supported(wire_id) → 0/1` | Capability check for TLS 1.2 ciphersuite |

**TLS 1.2 handshake messages:**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_12_build_client_hello` | `tls_native_12_build_client_hello(ctx, out, out_max) → len/err` | Build ClientHello with extensions + ciphersuites; supported_groups the ctx's groups (default x25519, secp256r1, secp384r1 — 6.6.15). `TLS_ERR_BUFFER_FULL` when `out` is too small, or a host name makes the extensions longer than 65,535 bytes (6.8.3) |
| `tls_native_12_verify_data` | `tls_native_12_verify_data(cipher, master48, label, label_len, handshake_hash, hh_len, out12) → 12/err` | Compute 12-byte verify_data for Finished message |
| `tls_native_12_build_finished` | `tls_native_12_build_finished(ctx, label, out, out_max) → len/err` | Build Finished message with master secret + transcript hash |
| `tls_native_12_verify_finished` | `tls_native_12_verify_finished(ctx, msg, msg_len, label) → TLS_OK/err` | Verify peer Finished message constant-time |
| `tls_native_12_build_server_hello_done` | `tls_native_12_build_server_hello_done(out, out_max) → len/err` | Build ServerHelloDone (0-byte body handshake message) |
| `tls_native_12_parse_server_hello_done` | `tls_native_12_parse_server_hello_done(msg, msg_len) → TLS_OK/err` | Parse ServerHelloDone (validates empty body) |
| `tls_native_12_build_client_key_exchange` | `tls_native_12_build_client_key_exchange(client_eph_pub, out, out_max) → 37/err` | Build an x25519 ClientKeyExchange (32-byte public key; the 1.2 client builds a secp256r1 / secp384r1 one itself) |
| `tls_native_12_parse_client_key_exchange` | `tls_native_12_parse_client_key_exchange(msg, msg_len, peer_pub_out32) → TLS_OK/err` | Parse an x25519 ClientKeyExchange, extract the peer's 32-byte key (the 1.2 server parses a secp256r1 / secp384r1 one itself, 6.6.15) |
| `tls_native_12_compute_premaster` | `tls_native_12_compute_premaster(ctx, peer_pub, out) → TLS_OK/err` | Derive the pre-master secret on the ctx's group: x25519 (32 B; group 0 too), or sigil's constant-time ECDH on secp256r1 / secp384r1 (the x-coordinate, 32 / 48 B — `out` holds 48; the peer's uncompressed point is validated, TLS_ERR_HANDSHAKE_FAILED if refused) |
| `tls_native_12_derive_keys` | `tls_native_12_derive_keys(ctx, premaster, pm_len) → TLS_OK/err` | Derive master secret, key block, and install keys |
| `tls_native_12_seal` | `tls_native_12_seal(ctx, ct, plain, plain_len, out, out_max) → len/err` | Encrypt + MAC plaintext into TLS 1.2 record |
| `tls_native_12_open` | `tls_native_12_open(ctx, record, record_len, out, out_max, out_ct) → len/err` | Decrypt + verify TLS 1.2 record, extract plaintext + type |
| `tls_native_12_build_server_flight` | `tls_native_12_build_server_flight(ctx, out, out_max) → len/err` | Build server flight (ServerHello + Certificate + done) |

**Handshake (client side — TLS 1.3):**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_client_build_hello` | `tls_native_client_build_hello(ctx, out, out_max) → len/err` | Build the 1.3 ClientHello: supported_groups the ctx's groups, ONE key_share on the first (x25519 by default), ECDSA / RSA-PSS / Ed25519 sig algs (6.6.15). `TLS_ERR_BUFFER_FULL` as `tls_native_12_build_client_hello` (6.8.3) |
| `tls_native_client_process_hrr` | `tls_native_client_process_hrr(ctx, hrr, hrr_len, out, out_max) → len/err` | Take a HelloRetryRequest (once; RFC 8446 §4.1.4 checks, alert recorded on refusal) and build the second ClientHello — new share, cookie echoed, message_hash transcript (6.6.15) |
| `tls_native_client_parse_server_hello` | `tls_native_client_parse_server_hello(ctx, sh, sh_len) → TLS_OK/err` | Parse the ServerHello (on our share's group; after a HelloRetryRequest its cipher), ECDHE, derive handshake secrets; zeroises the ephemeral key and shared secret (6.6.15); the extension block fills the message and carries each type once (decode_error / illegal_parameter, 6.7.14; EncryptedExtensions the same) |
| `tls_native_client_open_handshake` | `tls_native_client_open_handshake(ctx, record, record_len, out, out_max, out_ct) → len/err` | Decrypt server handshake flight with handshake key |
| `tls_native_client_recv_flight` | `tls_native_client_recv_flight(ctx, record, record_len) → TLS_OK/err` | Process server flight record (accumulate for reassembly) |
| `tls_native_client_seal_handshake` | `tls_native_client_seal_handshake(ctx, inner, inner_len, out, out_max) → len/err` | Encrypt client handshake message with handshake key |
| `tls_native_client_finish` | `tls_native_client_finish(ctx, out, out_max) → len/err` | Build + encrypt Finished message, transition to CONNECTED |
| `tls_native_client_verify_chain` | `tls_native_client_verify_chain(ctx, now_unix) → TLS_OK/err` | Verify peer certificate chain against trust store (RFC 5280 path building; every CA's nameConstraints bind the path below it). `now_unix` is the time the dates are checked at; 0 checks no dates (as sigil's `X509_TIME_UNCHECKED` does), and any other time below 1 refuses the chain. The search the peer's certificates drive is bounded (6.7.19): 64 P-256 verifies of signature work — a P-384 check counts 3, an RSA one by modulus and exponent length, up to 8 — and 2^20 units of nameConstraints work; a chain that needs more is TLS_ERR_CERT_INVALID. One check of a CA's constraints may take 2^19 units (sigil's `X509_NC_CHECK_MAX`; 2^16 until 6.8.1): past that the CA is skipped without a name being compared, and the search is charged nothing for it (6.8.1) |
| `tls_native_client_verify_hostname` | `tls_native_client_verify_hostname(ctx) → TLS_OK/err` | Verify SNI host against server cert SubjectAltName; one that is malformed anywhere names no host (6.8.1) |
| `tls_native_client_parse_server_hello_12` | `tls_native_client_parse_server_hello_12(ctx, sh, sh_len) → TLS_OK/err` | Parse the TLS 1.2 ServerHello answering the ctx's own 1.2 ClientHello (`tls_native_12_build_client_hello` first): every extension walked against it (one not offered: unsupported_extension; a type twice: illegal_parameter), the ALPN answer exactly one offered name, a session id of at most 32 bytes; every refusal records its alert, which `tls_native_connect_12` sends (6.7.14); the extension block, when present, fills the rest of the message — a byte after it is decode_error (6.7.15) |

**Handshake (server side — TLS 1.3):**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_server_load_creds` | `tls_native_server_load_creds(ctx) → TLS_OK/err` | Load the certificate and the private key before accepting, and check that they belong together: `TLS_ERR_KEY_MISMATCH` when the key is not the certificate's (6.8.1). Call it once before listening to learn that at start |
| `tls_native_server_respond_hello` | `tls_native_server_respond_hello(ctx, ch_msg, ch_len, out, out_max) → len/err` | Build ServerHello (or ONE HelloRetryRequest; call again with the second ClientHello) in response to ClientHello — x25519 / secp256r1 / secp384r1 (6.6.15); the ClientHello's extension block fills the rest of the message, a byte after it is decode_error (6.7.15); so is a 1-3 byte tail after the block's last whole extension or an empty legacy_compression_methods, and an extension type named twice or a legacy_compression_methods other than the single null method is illegal_parameter (6.7.16; until then all four were answered) |
| `tls_native_server_sent_hrr` | `tls_native_server_sent_hrr(ctx) → 0/1` | Check if last respond_hello was HelloRetryRequest (vs ServerHello) |
| `tls_native_server_derive_handshake` | `tls_native_server_derive_handshake(ctx) → TLS_OK/err` | Derive handshake secrets from ECDHE + CH..SH transcript |
| `tls_native_server_build_flight` | `tls_native_server_build_flight(ctx, out, out_max) → len/err` | Build server flight (EncryptedExtensions + Certificate + Finished) |
| `tls_native_server_recv_client_certificate` | `tls_native_server_recv_client_certificate(ctx, msg, msg_len) → TLS_OK/err` | Process Certificate message, advance transcript + state. `msg` is that one message: a byte behind it is `TLS_ERR_BAD_HANDSHAKE` (6.8.3; the next two as well) |
| `tls_native_server_recv_client_certverify` | `tls_native_server_recv_client_certverify(ctx, msg, msg_len) → TLS_OK/err` | Verify CertificateVerify signature (ECDSA-P256/Ed25519) |
| `tls_native_server_recv_client_finished` | `tls_native_server_recv_client_finished(ctx, msg, msg_len) → TLS_OK/err` | Verify client Finished constant-time, transition to CONNECTED |
| `tls_native_server_derive_master` | `tls_native_server_derive_master(ctx) → TLS_OK/err` | Derive application-traffic + exporter secrets post-Finished |
| `tls_native_server_install_handshake_keys` | `tls_native_server_install_handshake_keys(ctx) → TLS_OK/err` | Install derived server/client hs-traffic keys (TLS 1.2) |
| `tls_native_server_seal_handshake` | `tls_native_server_seal_handshake(ctx, inner, inner_len, out, out_max) → len/err` | Encrypt server handshake message with handshake key |
| `tls_native_server_open_handshake` | `tls_native_server_open_handshake(ctx, record, record_len, out, out_max, out_ct) → len/err` | Decrypt client handshake flight with handshake key |
| `tls_native_server_open_ticket` | `tls_native_server_open_ticket(ctx, blob, blob_len, out) → len/-1` | Decrypt session ticket, recover resumption secret |
| `tls_native_server_new_session_ticket` | `tls_native_server_new_session_ticket(ctx, out, out_max) → len/err` | Build NewSessionTicket message (sealed resumption secret) |

**Application data & record encryption:**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_open_app` | `tls_native_open_app(ctx, record, record_len, out, out_max) → len/0/err` | Decrypt one peer record under the peer's app-traffic key (TLS 1.3 or 1.2, by the ctx's version): the application-data length; 0 for a close_notify / user_canceled alert or a post-handshake handshake record; `TLS_ERR_ALERT` for an error alert |
| `tls_native_seal_app` | `tls_native_seal_app(ctx, buf, len, out, out_max) → len/err` | Seal `len` bytes of `buf` as one application_data record in `out`, under this role's app-traffic write key / IV / sequence (TLS 1.3 or 1.2, by the ctx's version); more than 2^14 bytes is `TLS_ERR_RECORD_OVERFLOW` (the caller fragments) |
| `tls_native_install_app_keys` | `tls_native_install_app_keys(ctx) → TLS_OK/err` | Install derived app-traffic keys into context |

**Sequence & state tracking:**

| Function | Signature | Description |
|----------|-----------|-------------|
| `tls_native_seq_init` | `tls_native_seq_init(seq8) → 0` | Initialize sequence number to 0 |
| `tls_native_seq_increment` | `tls_native_seq_increment(seq8) → 0` | Post-increment 8-byte sequence number (big-endian) |
| `tls_native_handshake_write_header` | `tls_native_handshake_write_header(buf, type, length) → 4` | Write 4-byte handshake message header |
| `tls_native_handshake_read_header` | `tls_native_handshake_read_header(buf, buflen, type_out, length_out) → 4/err` | Parse handshake header, extract type + body length |
| `tls_native_ccs_record_write` | `tls_native_ccs_record_write(buf) → len` | Write ChangeCipherSpec record (legacy 1.2, middlebox compat in 1.3) |
| `tls_native_psk_binder` | `tls_native_psk_binder(psk, psk_len, hash_algo, transcript_hash, th_len, out) → TLS_OK/err` | Compute the PSK binder (RFC 8446 §4.2.11.2) over `transcript_hash` into `out` (Hash.length bytes). A negative `psk_len` is `TLS_ERR_INVALID_PARAM`, nothing written (6.8.3: it was `TLS_OK`) |

### tls_hostid.cyr (6.6.13)

Shared by the TLS stack and `net.cyr`, with no public fn of its own: the one classifier of a client's
`host` as a reference identity (RFC 9525 §6.3), included by both `tls.cyr` and `tls_native.cyr` so the
native SAN walk and the libssl binder agree — an IPv4 / IPv6 literal is matched against iPAddress SANs
only and never sent as SNI, a DNS name against dNSName SANs only; leading-zero IPv4 is refused, as
`net_parse_ipv4` refuses it. It has no includes; callers use `tls_connect`'s `host`.
`net.cyr` includes it since 6.7.22: the public `net_parse_ipv6` is its IPv6 parser, so a change to that
parser changes a public verb.

### ws.cyr

WebSocket client (RFC 6455): handshake upgrade, frame masking, automatic ping→pong, and the close handshake. Includes: syscalls, alloc, string, net (whose `_net_wait_ms` `ws_recv_frame_timeout` waits through, on chrono's monotonic clock, 6.7.19), slice, sha1, freelist (the parts of a message), and the bayan fold (`bayan_base64_encode_into`).

| Function | Signature | Description |
|----------|-----------|-------------|
| `ws_new` | `ws_new(fd) → ws` | WebSocket handle from a connected socket |
| `ws_connect` | `ws_connect(sock, path, host) → ws` | Perform the upgrade handshake: reads the 101's whole header block (up to 8 KiB; longer is CLOSED) and keeps any bytes after it for the frame reader (6.7.18). OPEN only when the answer proves the handshake (RFC 6455 §4.1, 6.8.3): status line `HTTP/1.1 101`, `Upgrade: websocket`, a `Connection` with the token `upgrade`, the one `Sec-WebSocket-Accept` made from our key, no extension and no subprotocol (none is offered); anything else is CLOSED ("101" at bytes 9 to 11 was the whole check). A `path` or `host` with a control byte, a blank or DEL is CLOSED with nothing sent |
| `ws_fd` | `ws_fd(ws) → fd` | Underlying socket fd |
| `ws_state` | `ws_state(ws) → state` | `WS_CONNECTING`/`OPEN`/`CLOSING`/`CLOSED` |
| `ws_send_text` | `ws_send_text(ws, msg) → n` | Send a masked text message |
| `ws_send_binary` | `ws_send_binary(ws, data, len) → n` | Send a masked binary message |
| `ws_ping` | `ws_ping(ws) → 0/-1` | Send an empty ping frame |
| `ws_recv_frame` | `ws_recv_frame(ws, opcode_out, len_out) → payload` | Receive a frame (auto-responds to ping). A frame RFC 6455 forbids fails the connection: 0, CLOSED, its payload unread, `opcode_out` left as it was (6.8.3; read it only when a payload came back) and nothing answered — a control frame over 125 bytes or fragmented (6.7.19), and since 6.8.3 a reserved bit (no extension is ever agreed), a masked frame, an opcode 3-7 or 0xB-0xF. One frame is not always one message: `ws_frame_fin` says. Blocks; an `SO_RCVTIMEO` expiry is a read error that marks the connection CLOSED — bound a wait with `ws_recv_frame_timeout` |
| `ws_recv_frame_timeout` | `ws_recv_frame_timeout(ws, ms, opcode_out, len_out, status_out) → payload/0` | Receive a frame, waiting at most `ms` (0: only what is there; < 0 or above 10^12: no limit) for it to begin. `status_out`: `WS_RECV_OK` (the payload), `WS_RECV_TIMEOUT` (nothing read, still OPEN), `WS_RECV_CLOSED` (not OPEN, it ended mid-read, or `ws_recv_frame` refused the frame), `WS_RECV_ERROR` (the wait failed — an agnos kernel before 1.57.18 has none; state unchanged). Bytes kept past the 101 need no wait (6.7.19) |
| `ws_frame_fin` | `ws_frame_fin(ws) → 1/0` | After a TEXT, BINARY or CONTINUATION frame: 1 when it was its message's last, 0 when CONTINUATION frames follow (6.8.3). A control frame always answers 1 and may stand between the parts |
| `ws_recv` | `ws_recv(ws) → payload/0` | Receive a text or binary message, whole however many frames it came in (6.8.3: each frame was returned as a message), up to `WS_RECV_MAX_PAYLOAD` bytes in all. A PING between the parts is answered. 0 with the connection still OPEN: a PING or PONG came between two messages, call again. 0 with it CLOSED: a CLOSE, the end of the stream, a read error, the size limit, or a peer that broke RFC 6455 — a CONTINUATION with no message begun or a new message inside one among it. The parts are gathered in a freelist block, so the heap keeps only the message. On cx, whose freelist has no memory, a message in parts ends the connection |
| `ws_close` | `ws_close(ws) → 0` | Send close frame + shut down |

### ws_server.cyr

WebSocket server (RFC 6455). An HTTP handler (the sandhi fold's server) detects an upgrade request and calls `ws_server_handshake` on the connection; after the upgrade this module handles frame I/O, masking and control frames. Includes: syscalls, alloc, string, str, net, ws (the `WS_OP_*` opcodes and the `WS_OPEN` / `WS_CLOSING` / `WS_CLOSED` states are ws.cyr's enum constants since 6.7.12 — one home per name; since 6.8.3 the accept value and the header lines are read there for both sides), slice, and the sandhi fold (`_hsv_header_span`, the in-place header reader under `sandhi_server_find_header`).

| Function | Signature | Description |
|----------|-----------|-------------|
| `ws_server_new` | `ws_server_new(fd) → ws` | Create handle for upgraded socket (24 bytes of the global heap) |
| `ws_server_new_a` | `ws_server_new_a(a, fd) → ws/0` | The same, the handle taken from the Allocator `a` (6.7.19) |
| `ws_server_fd` | `ws_server_fd(ws) → fd` | Extract socket file descriptor |
| `ws_server_state` | `ws_server_state(ws) → state` | Get connection state |
| `ws_server_handshake` | `ws_server_handshake(cfd, req_buf, req_len) → ws/0` | Perform upgrade; reply 101 or 0 on failure — a `Sec-WebSocket-Key` must be 22 base64 characters and `==` (6.7.18), `Upgrade` must be `websocket` and a `Connection` must hold the token `upgrade`, both in any case (6.8.3: `Connection`'s value was not read, so `Connection: close` was upgraded). The headers are judged in place: a refused upgrade keeps nothing on the heap, a completed one only its 24-byte handle (6.7.19; they were heap copies, a refused 60 KB header kept 60 KB) |
| `ws_server_handshake_a` | `ws_server_handshake_a(a, cfd, req_buf, req_len) → ws/0` | The same, the handle taken from the Allocator `a` before the 101 is sent (a refused handle sends nothing) — nothing of the global heap (6.7.19) |
| `ws_server_recv_frame` | `ws_server_recv_frame(ws, payload_buf, max, opcode_out) → len/-1` | Receive frame and unmask. -1 on a socket error / close, a frame over `max` or `WS_MAX_PAYLOAD`, or one RFC 6455 forbids — a control frame over 125 bytes or fragmented (6.7.19), and since 6.8.3 a reserved bit, a frame with no mask, an opcode 3-7 or 0xB-0xF — refused before its payload is read; the caller then closes the connection. `ws_server_frame_fin` says whether the frame ends its message |
| `ws_server_frame_fin` | `ws_server_frame_fin(ws) → 1/0` | `ws_frame_fin` for the server's handle: 1 when the frame `ws_server_recv_frame` returned was its message's last (6.8.3) |
| `ws_server_recv` | `ws_server_recv(ws) → data/0` | Receive a text or binary message, whole however many frames it came in (6.8.3: each frame was returned as a message), up to `WS_MAX_PAYLOAD` bytes in all; handles ping and close, between the parts too. 0 ends the connection: a CLOSE, the end of the stream, a read error or a receive timeout (inside a message its parts are lost), the size limit, or a frame `ws_server_recv_frame` refuses, a CONTINUATION with no message begun, a new message inside one — none of them answered (6.7.19, 6.8.3). Each call has its own buffers — a message in one frame the allocation returned, a control frame the call's stack, parts a freelist block that is given back — so connections on different threads never share one (6.7.18, CYRIUS-2026-0043) |
| `ws_server_send_text` | `ws_server_send_text(ws, msg)` | Send text message |
| `ws_server_send_binary` | `ws_server_send_binary(ws, data, len) → 0/-errno` | Send binary message; a negative `len` is -EINVAL (-22), nothing sent (6.7.19) |
| `ws_server_send_ping` | `ws_server_send_ping(ws) → 0/-errno` | Send an empty ping frame (one with a payload: `ws_server_send_frame(ws, WS_OP_PING, data, len)`, 125 bytes at most) |
| `ws_server_send_pong` | `ws_server_send_pong(ws, data, len) → 0/-errno` | Send pong (echo client ping payload). Over 125 bytes is -EINVAL (-22) and nothing is sent — RFC 6455 §5.5's control-frame limit (6.7.19) |
| `ws_server_send_close` | `ws_server_send_close(ws, code, reason) → 0/-errno` | Send close frame with code + reason (allocates nothing since 6.7.19: the code and reason were a heap copy every close kept). A reason over 123 bytes is -EINVAL (-22) and nothing is sent: the 2-byte code and the reason are one control payload, 125 bytes at most (RFC 6455 §5.5, 6.7.19) |
| `ws_server_send_frame` | `ws_server_send_frame(ws, opcode, data, len) → 0/-errno` | Send raw frame. A negative `len`, or a control opcode (8-15 as `opcode & 0x0F` goes on the wire: CLOSE, PING, PONG, the reserved ones) over 125 bytes, is -EINVAL (-22) and nothing is sent (RFC 6455 §5.5, 6.7.19) |
| `ws_server_close` | `ws_server_close(ws)` | Close handshake and free handle |


## Systems & FFI (additional)

Memory mapping, dynamic loading, C FFI, and Windows GPU enumeration. (`dynlib.cyr` is documented above.)

### mmap.cyr

Memory-mapped I/O via direct syscalls. Includes nothing (raw `syscall()` numbers); its `PROT_*` / `MAP_*` values agree with the syscall peers' in either include order.

| Function | Signature | Description |
|----------|-----------|-------------|
| `cyr_mmap` | `cyr_mmap(addr, length, prot, flags, fd, offset) → addr/-errno` | Map region; prot: PROT_READ=1, PROT_WRITE=2, PROT_EXEC=4; flags: MAP_PRIVATE=2, MAP_SHARED=1, MAP_ANONYMOUS=32, MAP_FIXED=16. Windows maps memory alone: without MAP_ANONYMOUS it is -38 (6.8.3; a mapping of zeros before). cx and agnos: -1 |
| `cyr_munmap` | `cyr_munmap(addr, length) → 0` | Unmap region |
| `cyr_mprotect` | `cyr_mprotect(addr, length, prot) → 0/-errno` | Change page protection. Windows declines with -38 (6.7.9 — it no longer draws an "unrouted syscall" warning in every PE build); agnos too (6.8.3; it answered 0 and changed nothing) |
| `mmap_file_ro` | `mmap_file_ro(fd, length) → addr/0` | Map a file from its start for reading (MAP_PRIVATE); 0 for a bad fd, a pipe, a length of 0 or less. On Windows the file is read whole into memory at the call, the fd's position is put back, and what is past the file's end is zeros (6.8.3; every byte was 0 before). cx and agnos: 0 |
| `mmap_file_rw` | `mmap_file_rw(fd, length) → addr/0` | The same for reading and writing: a write stays in the mapping, never in the file |
| `mmap_anon` | `mmap_anon(length) → addr/0` | Anonymous mapping (page-aligned malloc) |

### fdlopen.cyr

Foreign-dlopen: glibc function access from static cyrius binaries via ld.so bootstrap (x86_64 Linux only — elsewhere `fdlopen_helper_available` answers 0, and on Windows the file's raw syscalls are compiled out, so a PE build warns at nothing, 6.7.20). Includes: syscalls, alloc, string, mmap, dynlib, fnptr, io.

The helper and `ld-linux-x86-64.so.2` are checked before they run (6.8.3): `fdlopen_init_full` answers -4 (`FDL_ERR_ELF_PARSE`) for a helper that is damaged, cut short or another machine's, -3 (`FDL_ERR_MMAP_FAILED`) when the kernel refuses a map or a protection, and gives back what it had mapped.

It needs a small C program, `~/.cyrius/dlopen-helper`, and so does the libssl backend of `tls.cyr`. No release archive has it or its source: `install.sh` says so (6.8.2), and the helper is built in a cyrius checkout with `cc -O2 -fPIE -pie -o ~/.cyrius/dlopen-helper programs/dlopen-helper.c -ldl` (`install.sh --refresh-only` there builds it too). Without it `fdlopen_helper_available` answers 0 and the inits -1 (`FDL_ERR_HELPER_MISSING`).

A secure exec (the kernel's AT_SECURE, or a real / effective uid or gid that differ) takes only the root-owned system helper (CYRIUS-2026-0041). Since 6.7.21 AT_SECURE is read from the initial stack's auxv, so a non-dumpable process that is no secure exec, and a process in a chroot without `/proc`, load through the `$HOME` helper (each was refused -9: its `/proc/self/auxv` read failed, which read as a secure exec). A process with no free descriptor is no longer taken for a secure exec either, but the loader cannot open its helper there: it answers -1 (`FDL_ERR_HELPER_MISSING`; it was -9). A process with no readable auxv at all (no landing, `/proc` unreadable) still fails closed.

| Function | Signature | Description |
|----------|-----------|-------------|
| `fdlopen_state_size` | `fdlopen_state_size() → 256` | Bytes to allocate for state buffer |
| `fdlopen_init` | `fdlopen_init(state) → -1/-6/-8` | Probe helper; use fdlopen_init_full for full orchestration |
| `fdlopen_init_full` | `fdlopen_init_full(state) → 0 or negative` | Complete ld.so-entry dance; populates fn pointers on success |
| `fdlopen_helper_available` | `fdlopen_helper_available() → 0/1` | Check if ~/.cyrius/dlopen-helper exists |
| `dl_setjmp` | `dl_setjmp(buf) → 0/nonzero` | Capture the callee-saved registers, sp and the return address into a 128-byte jmp_buf (x86_64, aarch64 and riscv64; not the float registers). Windows and cx: a stub that answers 0 |
| `dl_longjmp` | `dl_longjmp(buf, val)` | Restore state and jump (does not return) |
| `fdlopen_slot` | `fdlopen_slot(state, offset) → fn*` | Get fn pointer at offset in state (0 if uninit) |
| `fdlopen_dlopen` | `fdlopen_dlopen(state) → fn*` | Get real glibc dlopen |
| `fdlopen_dlsym` | `fdlopen_dlsym(state) → fn*` | Get real glibc dlsym |
| `fdlopen_dlclose` | `fdlopen_dlclose(state) → fn*` | Get real glibc dlclose |
| `fdlopen_dlerror` | `fdlopen_dlerror(state) → fn*` | Get real glibc dlerror |
| `fdlopen_getaddrinfo` | `fdlopen_getaddrinfo(state) → fn*` | Get real glibc getaddrinfo |
| `fdlopen_freeaddrinfo` | `fdlopen_freeaddrinfo(state) → fn*` | Get real glibc freeaddrinfo |
| `fdlopen_gai_strerror` | `fdlopen_gai_strerror(state) → fn*` | Get real glibc gai_strerror |
| `fdlopen_strerror` | `fdlopen_strerror(state) → fn*` | Get real glibc strerror |
| `fdlopen_setlocale` | `fdlopen_setlocale(state) → fn*` | Get real glibc setlocale |
| `fdlopen_setenv` | `fdlopen_setenv(state) → fn*` | Get real glibc setenv |
| `fdlopen_unsetenv` | `fdlopen_unsetenv(state) → fn*` | Get real glibc unsetenv |
| `fdlopen_status` | `fdlopen_status(state) → 0/1/negative` | Query init status (1 = success, negative = error code) |

### cffi.cyr

C struct layout helpers for foreign struct interop (field offsets with C alignment/padding rules). Includes: alloc.

| Function | Signature | Description |
|----------|-----------|-------------|
| `cffi_struct_new` | `cffi_struct_new() → layout` | Create new struct layout (supports ≤32 fields) |
| `cffi_field` | `cffi_field(layout, typ) → offset` | Add field, return byte offset |
| `cffi_field_struct` | `cffi_field_struct(layout, size, align) → offset` | Add nested struct field |
| `cffi_field_array` | `cffi_field_array(layout, elem_type, count) → offset` | Add array field (count × elem_type) |
| `cffi_field_count` | `cffi_field_count(layout) → n` | Get number of fields |
| `cffi_offset` | `cffi_offset(layout, n) → offset/-1` | Get byte offset of field N |
| `cffi_sizeof` | `cffi_sizeof(layout) → bytes` | Get total struct size (with tail padding) |
| `cffi_max_align` | `cffi_max_align(layout) → bytes` | Get maximum field alignment |
| `cffi_type_size` | `cffi_type_size(typ) → bytes` | Extract size from CFFI type constant |
| `cffi_type_align` | `cffi_type_align(typ) → bytes` | Extract alignment from CFFI type constant |
| `cffi_get8` | `cffi_get8(buf, layout, field) → u8` | Read u8 at field's offset |
| `cffi_get16` | `cffi_get16(buf, layout, field) → u16` | Read u16 at field's offset |
| `cffi_get32` | `cffi_get32(buf, layout, field) → u32` | Read u32 at field's offset |
| `cffi_get64` | `cffi_get64(buf, layout, field) → u64` | Read u64 at field's offset |
| `cffi_set8` | `cffi_set8(buf, layout, field, val)` | Write u8 at field's offset |
| `cffi_set16` | `cffi_set16(buf, layout, field, val)` | Write u16 at field's offset |
| `cffi_set32` | `cffi_set32(buf, layout, field, val)` | Write u32 at field's offset |
| `cffi_set64` | `cffi_set64(buf, layout, field, val)` | Write u64 at field's offset |

### dxgi.cyr

DXGI GPU enumeration on Windows (PE/x86_64); dispatches COM vtable methods via callptr. Windows-only (CYRIUS_TARGET_WIN).

| Function | Signature | Description |
|----------|-----------|-------------|
| `dxgi_vram_bytes` | `dxgi_vram_bytes() → bytes` | Dedicated VRAM of primary GPU (index 0) via CreateDXGIFactory1 → EnumAdapters1 → GetDesc1 |
| `dxgi_adapter_vram_bytes` | `dxgi_adapter_vram_bytes(index) → bytes` | Dedicated VRAM of adapter at index via DXGI COM dispatch |

### sbi.cyr (6.8.4)

The firmware calls of a riscv64 kernel image (`kernel;`): a console, power off and restart, before the program has a
driver. They are the RISC-V Supervisor Binary Interface's, which OpenSBI answers on QEMU's `virt` machine and on boards.
Includes nothing. Outside a riscv64 kernel image there is no firmware to ask: `sbi_has` is 0, `sbi_boot_dtb` is 0 and
every other fn is -2, on riscv64 Linux as on every other target (`sbi_write` and `sbi_puts` of no bytes are 0).

| Function | Signature | Description |
|----------|-----------|-------------|
| `sbi_putc` | `sbi_putc(c) → 0/error` | The low byte of `c` to the firmware's console: by the debug console extension, or by the old console call where the firmware lacks it or refuses the byte. A firmware may have neither: an error, and nothing printed |
| `sbi_write` | `sbi_write(p, n) → 0/error` | The `n` bytes at `p`; stops at the first that does not go out |
| `sbi_puts` | `sbi_puts(s) → 0/error` | The NUL-terminated string `s` |
| `sbi_shutdown` | `sbi_shutdown() → error` | The machine off, by the system reset extension or, where that is missing, the old shutdown call. Comes back only when it fails; a firmware that cannot power its machine off stops the core |
| `sbi_reboot` | `sbi_reboot() → error` | A cold reboot, by the system reset extension. Comes back only when it fails |
| `sbi_boot_hart` | `sbi_boot_hart() → hart` | The number of the core the image runs on, as the firmware passed it; not always 0 |
| `sbi_boot_dtb` | `sbi_boot_dtb() → addr/0` | The device tree the firmware passed (big-endian, 0xD00DFEED first) |
| `sbi_has` | `sbi_has(ext) → 0/1` | 1 when the firmware has extension `ext` |
| `sbi_call` | `sbi_call(ext, fid, x0, x1, x2) → 0/error` | Any call by its numbers, with three arguments. The error is the answer (-2: not supported); the value a call gives beside it is not returned |


## Testing & Internal Tooling

Test-framework helpers and internal audit/regression scaffolding.

### test.cyr

Table-driven test framework helpers. Include once to pull in lib/assert.cyr + lib/fnptr.cyr (the full unit-test stack).

| Function | Signature | Description |
|----------|-----------|-------------|
| `test_each` | `test_each(cases_vec, fp)` | Iterate through test cases (vec of pointers); call fp(case) for each |

### poison.cyr (6.6.18)

The shared poison core behind `cyrius fuzz --poison` (which compiles with `CYRIUS_POISON`) and
the freelist's `fl_poison_*`: a settable nonzero fill byte (default `0xA5`), a redzone on both
sides of every poisoned block, freed blocks quarantined as fill (a bump or arena block is never
reused, with the flag across `alloc_reset()` too: its pages are closed, or filled and kept; an `fl_alloc`
block waits first, 6.8.5, and is checked against that fill when it is handed out again), and one report
line per detection — fatal (exit **86**, reserved for poison) under the compile flag, counted
otherwise. Under `CYRIUS_POISON`, `alloc()` and arenas are poisoned too; without the flag the
explicit `poison_*` entry points still work. An arena made or grown in an `alloc_push` scope lives as
long as in a plain build: where its chunk is not the global heap's, its blocks are `fl_alloc` blocks
that the mode takes (in a program that includes freelist.cyr), and an `alloc_reset()` leaves them
(6.8.5; the guide's *Fuzzing with `--poison`* says what differs). Includes: atomic, syscalls, alloc.

| Function | Signature | Description |
|----------|-----------|-------------|
| `poison_alloc` | `poison_alloc(n) → ptr/0` | `n` zeroed bytes with both redzones armed and the block listed, whatever the flag |
| `poison_free` | `poison_free(p) → 0` | Check, then quarantine: the bytes become fill and the block stays listed, so a later write is found; a second free is reported as a double free |
| `poison_allocator` | `poison_allocator() → Allocator` | An `Allocator` over `poison_alloc` for any `_a` API |
| `poison_allocator_over` | `poison_allocator_over(inner) → Allocator/0` | Wrap any Allocator with redzones; `reset_via` on it checks and forgets its blocks, then resets `inner`. Reset `inner` only through the wrapper: a direct reset re-issues listed blocks, and the wrapper's next reset reports the lists that then do not end (`poison: reset stopped after …`, 6.7.19). Its state is 32 B (`inner`, its list's head, count and generation); after `poison_forget_all()` a wrapper that outlived `alloc_reset()` (made in a static-buffer `alloc_push` scope) drops its list instead of walking blocks `alloc()` has re-issued (6.7.19) |
| `poison_sweep` | `poison_sweep() → bad` | Check every listed block now; each bad one is reported and counted once. A list that does not end (a block linked twice) stops its walk at the list's count with one line — `poison: sweep stopped after N block(s): the <bump\|fl> list does not end` — counted, and adds 1 to `bad` (6.7.19; it hung). With `CYRIUS_POISON` the freed `fl_alloc` blocks that wait are checked too (6.8.5) |
| `poison_violations` / `poison_reset` | `() → n` · `() → 0` | Detections since the last reset / reset the counter (the lists are kept) |
| `poison_forget_all` | `poison_forget_all() → 0` | Drop every listed bump block — call it after `alloc_reset()` when poisoning without the flag. With it there is no need: `alloc_reset` checks every block itself and issues none of their addresses again (6.8.5; cx alone rewinds its heap, and drops the list). Every `poison_allocator_over` wrapper's and poisoned arena's own list of blocks from the global heap is dropped with it, at its next use (6.7.19) |
| `poison_fill` / `poison_fill_set` | `() → byte` · `(b) → previous/-1` | Read / set the fill (1..255; 0 is refused) for blocks armed from now on |
| `poison_trap_set` | `poison_trap_set(on) → previous` | 1: a detection reports and exits 86; 0: reports and counts |
| `poison_queue_set` | `poison_queue_set(n) → previous/-1` | 6.8.5, with `CYRIUS_POISON` only (call it under `#ifdef CYRIUS_POISON`). How many freed `fl_alloc` blocks wait before their addresses may be issued again: 4,096, or 0 to 4,096. With 0 a freed block is the next one at once and a large one is unmapped, for a test that rests on an address coming back; the blocks past a shorter length leave at the next `fl_free`. -1 for any other `n` |

### audit_walk.cyr

Internal tooling: shared format/lint/doc walkers for cyrius audit + check. Skips symlinks, distlib bundles and AUTO-GENERATED files when traversing .cyr files. The lint and doc walkers FAIL CLOSED (6.6.7): a file the tool did not finish on — crash, deadline kill, refusal, missing tool, no summary line — is counted in AW_LINT_ERRORS / AW_DOC_ERRORS with a `path: reason` note, never as zero findings.

| Function | Signature | Description |
|----------|-----------|-------------|
| `audit_fmt_walk` | `audit_fmt_walk(cyrfmt_path, dirs_vec)` | Run cyrfmt on every .cyr file; sets AW_FMT_FAIL, AW_FMT_SKIPPED, AW_FMT_FAIL_FILES |
| `audit_lint_walk` | `audit_lint_walk(cyrlint_path, dirs_vec)` | Run cyrlint on every .cyr file; sums warnings into AW_LINT_TOTAL, AW_LINT_SKIPPED; unfinished runs into AW_LINT_ERRORS / AW_LINT_ERROR_FILES |
| `audit_doc_walk` | `audit_doc_walk(cyrdoc_path, dirs_vec)` | Run `cyrdoc --check` on every .cyr file; AW_DOC_TOTAL, AW_DOC_SKIPPED, AW_DOC_ERRORS / AW_DOC_ERROR_FILES |
| `audit_print_errors` | `audit_print_errors(notes_vec)` | Print an AW_*_ERROR_FILES list, one `path: reason` per line, capped at 20 |
| `str_starts_with_buf` | `str_starts_with_buf(buf, n, prefix) → 0/1` | Check if first n bytes of buf start with cstring prefix |

### regression.cyr

Testing-stdlib primitives: display formatting, buffer scanning, process execution, network probing, SSH cluster helpers — the reusable verbs carved from `programs/checks/`. The table is curated; `lib/regression.cyr` (and its agnos peer) is the full list.

| Function | Signature | Description |
|----------|-----------|-------------|
| `regression_print` | `regression_print(s)` | Write to stdout (no newline). 0, or a negative errno when it did not go out (6.8.3) |
| `regression_section` | `regression_section(name)` | Print section header "── name ──\n". 0, or a negative errno when it did not go out (6.8.3) |
| `regression_check` | `regression_check(name, exit_code) → exit_code` | Print PASS/FAIL line (0=PASS); returns exit_code |
| `regression_buf_eq` | `regression_buf_eq(p, s, n) → 0/1` | Byte-level prefix compare |
| `regression_count_substr` | `regression_count_substr(buf, n, needle) → count` | Count non-overlapping occurrences of cstring in buffer |
| `regression_file_contains_substr` | `regression_file_contains_substr(path, substr) → 0/1` | Read file and check for substring |
| `regression_pipe_to_bin_capture` | `regression_pipe_to_bin_capture(bin_path, src_path, out_path, envp) → exit` | Pipe src, whole and of any size, to binary stdin; capture stdout to file; return exit code. -1, with nothing run and no output file made, when the source cannot be read (6.8.3: it was an empty stdin and the binary's own exit code, and a source was cut at 1 MiB); an empty file is an empty stdin. -2 when `CYRIUS_CHECK_TIMEOUT` ended the binary, also one that took no input for that long: it is ended before its stdin is closed (6.8.3: it was closed on a part of the source, and the binary's 0 was the answer). A caught signal cuts nothing. On agnos the source is streamed, so a read that fails partway answers -1 after the child has run |
| `regression_pipe_to_bin` | `regression_pipe_to_bin(bin_path, src_path, envp) → exit` | Thin wrapper: pipe to binary with /dev/null output; same returns |
| `regression_pipe_read_all` | `regression_pipe_read_all(fd, buf, cap, timeout_ms) → bytes` | Drain `fd` into `buf` (at most `cap`); `timeout_ms > 0` gives up after that long with no new bytes, `<= 0` reads to the end; a caught signal ends neither (6.8.3). Windows waits by peeking the pipe (PeekNamedPipe + Sleep) — fd 0 / 1 / 2 peek their std handle; a console or a socket is no pipe and reads as with no timeout. Until 6.7.20 a Windows read with a timeout returned 0 at once, bytes waiting or not |
| `regression_pipe_write_all` | `regression_pipe_write_all(fd, buf, n, timeout_ms) → bytes` | Write all `n` bytes; `timeout_ms > 0` gives up after that long with no room (writing PIPE_BUF chunks), `<= 0` writes everything; a caught signal ends neither (6.8.3). ⚠ Windows has no wait for room in a pipe: there a `timeout_ms > 0` write is REFUSED — nothing written, 0 returned, one stderr line — and `timeout_ms = 0` writes everything (the user's D8, 6.7.20; it returned 0 unwritten, silently) |
| `regression_run_with_timeout` | `regression_run_with_timeout(bin_path, timeout_ms, envp) → exit` | Fork+exec with a wall-clock timeout (waited in 1 / 10 / 50 ms slices; the child's tree is ended at the deadline). Returns the exit code, 128+sig on a signal, -2 on timeout, -1 on a fork failure or a child that was never observed (waitpid failed — e.g. an inherited SIGCHLD = SIG_IGN). `timeout_ms <= 0` is an immediate kill (-2) (6.6.20) |
| `regression_exec_capture` | `regression_exec_capture(bin_path, buf, buflen, envp) → bytes` | Run binary, capture stdout; returns bytes read. This verb and every `regression_exec_*_capture*` form (`_status`, `_with_arg_`, `_both`) capture through a file they create EXCLUSIVELY — `O_EXCL\|O_NOFOLLOW`, mode 0600, under `$TMPDIR` when it is absolute, else `/tmp`; a name that already exists (a planted link or file) is skipped, up to 64. With every name taken or the directory unusable, one stderr line names the refusal and the verb returns 0 (status -1), nothing run. The name is unlinked as soon as it is created and the capture is read back from the verb's own fd, so a process killed mid-capture leaves no file behind (6.7.16). POSIX; on Windows (no fork) nothing is created (6.7.15, CYRIUS-2026-0036) |
| `regression_exec_run` | `regression_exec_run(bin_path, envp) → exit` | Run binary (no args), discard I/O; return exit code |
| `regression_exec_with_arg_capture` | `regression_exec_with_arg_capture(bin_path, arg, buf, buflen, envp) → bytes` | Run binary with one arg, capture stdout |
| `regression_exec_with_arg_capture_both` | `regression_exec_with_arg_capture_both(bin_path, arg, buf, buflen, envp) → bytes` | Run binary with arg, capture stdout+stderr |
| `regression_exec_with_arg_capture_both_status` | `regression_exec_with_arg_capture_both_status(bin_path, arg, buf, buflen, envp, st) → bytes` | The same, and report how that ONE run ended: `st[0]` = exit / 128+sig / -2 deadline / -1 not observed, `st[1]` = 1 on a signal death (6.6.7). Count markers and judge the run from the same capture |
| `regression_network_probe` | `regression_network_probe(addr_ipv4, port, timeout_ms) → 0/1` | TCP reachability probe (non-blocking connect + poll), on every target: its socket is `tcp_socket()` / `sock_close()` — on Windows it was a raw socket() that answered -38, so the probe said 0 for every port until 6.7.20 |
| `regression_ssh_target` | `regression_ssh_target(env_name, default_name) → name` | Resolve SSH target (env override or default) |
| `regression_ssh_skip_check` | `regression_ssh_skip_check(target) → 0/1` | Test SSH reachability via ssh -o BatchMode; 0 also when the probe hit the deadline or was never observed (6.6.20) |
| `regression_scp_to` | `regression_scp_to(target, local_path, remote_path, envp) → exit` | SCP local file to remote host. Returns scp's exit status, -2 on the deadline, -1 on a fork failure, a signal, or a child that was never observed (6.6.20) |
| `regression_ssh_remote_exit` | `regression_ssh_remote_exit(target, command, envp) → exit` | SSH remote command, discard I/O. Returns the exit code, 128+sig on a signal, -2 on the deadline, -1 on any other failure, including a child that was never observed (6.6.20) |
| `regression_ssh_remote_exec_capture` | `regression_ssh_remote_exec_capture(target, command, out_path, envp) → exit` | SSH remote command, capture stdout to file. Returns the exit status, -2 on the deadline, -1 on any other failure, including a child that was never observed (6.6.20) |
| `regression_codesign_remote` | `regression_codesign_remote(target, remote_path, envp) → exit` | SSH remote: chmod +x && codesign -s - (macOS adhoc signing); returns as `regression_ssh_remote_exit` |
| `regression_exec_in_dir3` | `regression_exec_in_dir3(work_dir, bin_path, arg1, arg2, arg3, out_path, envp) → exit` | Run binary with up to 3 args in cwd; capture stdout; trailing 0 args skipped. Returns the exit status, -2 on the deadline, -1 on any other failure, including a child that was never observed (6.6.20) and a `work_dir` that cannot be entered (6.8.3: the binary ran in the caller's directory and its exit code came back). `"."` is the caller's own directory; 0 is none. A binary's own 126 stays 126 |
| `regression_exec_in_dir3_env` | `regression_exec_in_dir3_env(work_dir, bin_path, arg1, arg2, arg3, env_extras_vec, out_path, envp) → exit` | Variant of regression_exec_in_dir3 with extra environment variables; same returns |


## Folded sibling distfiles

These modules are byte-identical folds of sibling-repo distfiles (the
sandhi pattern), vendored into `lib/<name>.cyr`. They are **opt-in** —
`include "lib/<name>.cyr"` explicitly (not auto-prepended). Each has its
own canonical API reference in its own repo; this table is a pointer.

⚠ **Versions deliberately do not appear here.** They live in
[ecosystem.md](ecosystem.md)'s fold table, the single source of truth, which is
GATED — `tests/gates/toolchain/fold_table_matches_vendored.sh` parses the
version out of each vendored bundle header and fails if a row disagrees. (An
ungated copy of that column here went stale row by row; it is not kept.)

| Module | Folded dep | Domain |
|--------|-----------|--------|
| `lib/sandhi.cyr` | sandhi | HTTP/2 + JSON-RPC + service discovery + TLS policy |
| `lib/sigil.cyr` | sigil | Security / x509 / Ed25519 — powers native TLS + release/UEFI signing |
| `lib/sakshi.cyr` | sakshi | Tracing / structured logging |
| `lib/patra.cyr` | patra | Storage |
| `lib/sankoch.cyr` | sankoch | Compression |
| `lib/yukti.cyr` | yukti | Hardware enumeration |
| `lib/vani.cyr` | vani | Audio (ALSA PCM + ring buffer + mixer) |
| `lib/niyama.cyr` | niyama | Regex (5 engines: bre / re2 / pcre / fuzzy / vim) |
| `lib/mabda.cyr` | mabda | GPU / compute (AMD-native) |
| `lib/bayan.cyr` | bayan | Data formats + big-int (json / toml / cyml / csv / base64 / yaml / markdown / time zones / round-trip f64 ↔ decimal / bigint `u256` / u128) — carved v6.1.25, `bayan_*` + legacy aliases |
| `lib/bayan-pdf.cyr` | bayan (its second file, 6.7.22) | PDF writer, reader and text extraction, page layout and tables, TrueType embedding — `bayan_pdf_*`; not in `lib/bayan.cyr`, with which it shares no name (alone, or both in either order) |
| `lib/ganita.cyr` | ganita | Linear algebra + advanced math (matrix / linalg / transcendental + fibonacci/binomial / an f32 scalar tier) — carved v6.1.26, `ganita_*` + legacy aliases |
| `lib/yantra.cyr` | yantra | UI / end-to-end testing (WebDriver + Appium + Chromium-CDP RPC) |

## Platform sub-modules

Several modules dispatch to per-OS / per-arch sub-includes that are **not
documented separately** — their public surface is the parent module's (above):

- `args.cyr` → `args_win` / `args_macos` / `args_agnos`
- `process.cyr` → `process_win` / `process_agnos`
- `fs.cyr` → `fs_win` (Windows `dir_list`/`is_dir`/`dir_walk`, v6.1.18; `win_handle_under`, 6.7.12 — the one Windows-only name, in the fs.cyr table)
- `sync.cyr` → `sync_windows` / `sync_macos`
- `thread.cyr` → `thread_win` / `thread_macos` / `thread_agnos`; `thread_chan` (6.8.4: the channel's block, ring and blocking calls, which every target shares)
- `async.cyr` → `async_win` / `async_macos` / `async_agnos`
- `regression.cyr` → `regression_agnos`
- `alloc.cyr` → `alloc_windows` / `alloc_macos` / `alloc_agnos` / `alloc_cx` (the cx bytecode target, v6.6.6); `alloc_scope` (6.7.19: the allocation-scope state every backend's `alloc()` reads)
- `syscalls.cyr` → `syscalls_{x86_64,aarch64,riscv64}_linux` / `syscalls_windows` / `syscalls_macos` / `syscalls_x86_64_agnos` / `syscalls_linux_common`
- `tls_native.cyr` → `tls_native_{lowlevel,keysched,ctx,hs13,hs12,conn}` (the v6.2.5 split; their public surface is documented under `tls_native.cyr` above)

---

> **Coverage note** (re-derived at 6.8.4): **68 of the 118 `lib/*.cyr` modules** have their
> own section here, plus the five public `lib/unicode/` modules (whose six data / decoder
> sidecars are not API). Nine further `### <name>.cyr` headings — `json` / `toml` / `cyml` /
> `base64` / `csv` / `bigint` / `u128` / `matrix` / `linalg` — describe modules **carved out**
> into the `bayan` and `ganita` folds; they document the legacy aliases those folds still define,
> not `lib/*.cyr` files. The 50 modules without a section are so by design:
> - **Folded sibling distfiles** — all **12** folds, in 13 files (listed above; bayan has two); the
>   canonical API for each lives in its own repo.
> - **Platform sub-modules** — 28 per-OS / per-target peers plus the six `tls_native_*` splits
>   (listed above); their public surface is the parent module's.
> - **Three internal leaves**, no public fn of their own — `cpuid` (6.7.23), the CPUID probes `simd` and `math` share;
>   `fatal` (6.8.0), the one fatal exit (`_fatal_exit(code)`: agnos's exit 0, every other target's 60) that the
>   aborts of `vec`, `hashmap`, `str`, `tagged`, `result`, `overflow`, `bounds` and `alloc`'s `ARENA_FULL_ABORT` call;
>   `utf16` (6.8.4), a Windows string as UTF-8 (`_utf16_to_utf8`), for `args` and `fs_win`.
>
> Re-derive with `ls lib/*.cyr | wc -l` and `grep -c '^### ' docs/stdlib-reference.md`.
>
> **The per-module tables are curated, not exhaustive** — do not read a table as a module's
> full public surface. Measured at 6.7.9 against `docs/api-surface.snapshot`, the largest
> first-party gaps are `simd` (75 public fns not tabulated — the f32v4 / f32v8 / integer-vector
> families and the flat-array packed verbs are described in prose above but not row by row),
> `str` (44, mostly the `_a` allocator-threaded variants), `chrono` (31, the `dt_*` / `dur_*`
> datetime surface), `async` (25), `hashmap` (17) and `net` (13), and the syscall peers'
> long tail of raw `sys_*` wrappers.
>
> For any fn not listed, the source files are the canonical signature reference
> — `cyrdoc <file.cyr>` emits markdown from the doc-comment header on every
> public fn.
