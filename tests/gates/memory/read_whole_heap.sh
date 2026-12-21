#!/bin/sh
# Gate: a whole-file read takes the file's size of heap, not 2-4x it (6.7.19).
#
# ⛔ THE DEFECT (issues/archived/2026-10-28-file-read-whole-keeps-outgrown-buffers.md, from kii 1.9.1's
# release measurements). `_io_read_whole` (lib/io.cyr) started at 4 KiB and, each time the
# buffer filled, allocated one twice the size and copied: the old buffer stayed on the heap (the
# bump heap cannot free, and nothing called free_via), and a buffer filled EXACTLY was doubled
# before the read that would have seen end of file. A read took 4 KiB + 8 KiB + ... + the final
# capacity: 67,104,880 bytes of heap for a 2^24-byte file (4.0x), and 536,866,952 for 2^28 (the
# repro's max). kii's 255 MB inputs cost 517 MB of RSS.
# THE FIX: the first buffer is the size the open fd reports (lseek) plus one slack byte; a full
# buffer reads into a local (one byte; 4 KiB for a source with no size, since 6.8.0) before it
# grows; a buffer the call allocated grows in place on the bump heap (realloc_via: _bump_realloc
# extends the top block), and on every other Allocator the buffer it outgrew goes back through
# free_via.
#
# ROWS (x86_64 Linux; the filed repro, verbatim, built with the stdlib its manifest names)
#   1. regular files of 4096, 2^24, 2^24 + 1 and 2^28 (= the repro's max; sparse, so no disk):
#      the whole file, and heap <= 1.01x the file. 6.7.18: 3.00x, 4.00x, 4.00x, 2.00x.
#   2. 2^28 + 1 (max + 1): still refused (-EFBIG: "read failed", exit 1).
#   3. a pipe on stdin (/dev/stdin: no size, so the read doubles): read to end of file, and the
#      buffer grows IN PLACE (the bump heap's top block, _bump_realloc), so the read takes its
#      final capacity alone: 2^24 bytes with heap <= 1.01x (6.7.18: 4.00x — every size it passed
#      through, plus an empty 2^25 buffer), 2^24 + 1 with heap <= 2^25 + 8, the final capacity
#      (under twice the data: the data + its last growth step + 8; 6.7.18: 67,104,880, 4.00x);
#      an empty pipe.
#   4. the first read's length (a probe whose own `file_read`, defined after the include, records
#      it): a 4096-byte regular file asks for ONE byte, so its bytes go straight to the buffer
#      sized from the fd; a sysctl file (/proc/sys/kernel/overflowgid: no size, end of file past
#      offset 0) asks for 4096 and gets its whole value. 6.8.0's sysctl fix read 4 KiB first for
#      every source and copied a regular file's first 4 KiB through the local (a 4 KiB
#      file_read_whole: 884 ns -> 1,138 - 1,416 ns, at every code offset).
#
# mutant: sized_first_read_4k lib/io.cyr _io_read_whole "    if (left > 0) { flen = 1; }" => "    if (left > 0) { flen = 4096; }" -> "sized first read"
# mutant: sysctl_first_read_1 lib/io.cyr _io_read_whole "    var flen = 4096;" => "    var flen = 1;" -> "sysctl first read"
#
# MUTATION LEDGER (6.7.19, x86_64): lib/io.cyr from 9bbe2b32f (the 6.7.18 reader) in a scratch
# root -> rows 1 and 3 FAIL (4096 12304, 2^24 67104880, 2^24+1 67104880, 2^28 536866952; the
# 2^24 pipe 67104880); row 2 and the pipe's byte counts stay green. lib/ from 5732d8515 (the
# reader sized from the fd, the pipe still copied through alloc_via) -> row 3 FAILS (the 2^24
# pipe 33550440, 2^24 + 1 67104880); so does that commit's lib/alloc.cyr alone (the bump realloc
# that always copies) and its lib/io.cyr alone.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
NAME=read_whole_heap
[ -x "$CC" ] || { echo "FAIL: $NAME: build/cycc missing"; exit 1; }
case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) : ;;
    *) echo "SKIP: $NAME: x86_64 Linux only (the crossos row io_read_whole_heap.tcyr runs everywhere)"; exit 77 ;;
esac
REPRO="$ROOT/docs/development/issues/repros/2026-10-28-file-read-whole-keeps-outgrown-buffers.cyr"
[ -f "$REPRO" ] || { echo "FAIL: $NAME: the filed repro is missing ($REPRO)"; exit 1; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT

# The repro's manifest: stdlib = ["string", "fmt", "alloc", "io", "args", "syscalls"].
{
    for m in string fmt alloc io args syscalls; do echo "include \"lib/$m.cyr\""; done
    cat "$REPRO"
} > "$W/readwhole.cyr"
if ! "$CC" < "$W/readwhole.cyr" > "$W/readwhole" 2> "$W/cc.err"; then
    echo "FAIL: $NAME: the repro did not compile:"; cat "$W/cc.err"; exit 1
fi
chmod +x "$W/readwhole"
[ -s "$W/readwhole" ] || { echo "FAIL: $NAME: the compiler wrote an empty binary"; exit 1; }

fails=0
bad() { echo "  FAIL: $NAME: $*"; fails=$((fails + 1)); }

# "<bytes> <heap>" from the repro, or "" when it failed.
run_file() { "$W/readwhole" "$1" 2> /dev/null; }

# Row 1: regular files, heap <= 1.01x.
for size in 4096 16777216 16777217 268435456; do
    rm -f "$W/f"
    if [ "$size" -ge 268435456 ]; then
        truncate -s "$size" "$W/f" || { bad "truncate -s $size failed"; continue; }
    else
        head -c "$size" /dev/zero > "$W/f"
    fi
    out=$(run_file "$W/f")
    got=${out% *}
    heap=${out#* }
    if [ "$got" != "$size" ]; then bad "file $size: read '$out', expected $size bytes"; continue; fi
    if [ $((heap * 100)) -gt $((size * 101)) ]; then
        bad "file $size: heap $heap is over 1.01x the file"
    else
        echo "  ok: file $size: heap $heap"
    fi
done

# Row 2: max + 1 is still refused.
rm -f "$W/f"
truncate -s 268435457 "$W/f" || bad "truncate -s 268435457 failed"
if "$W/readwhole" "$W/f" > "$W/o" 2> "$W/e"; then
    bad "file max + 1: read '$(cat "$W/o")', expected the refusal"
elif ! grep -q 'read failed' "$W/e"; then
    bad "file max + 1: no 'read failed' (stderr: $(cat "$W/e"))"
else
    echo "  ok: file max + 1: refused"
fi
rm -f "$W/f"

# Row 3: a pipe on stdin, read to end of file, its buffer grown in place.
for size in 0 16777216 16777217; do
    out=$(head -c "$size" /dev/zero | "$W/readwhole" /dev/stdin 2> /dev/null)
    got=${out% *}
    heap=${out#* }
    if [ "$got" != "$size" ]; then bad "pipe $size: read '$out', expected $size bytes"; continue; fi
    if [ "$size" = 16777216 ] && [ $((heap * 100)) -gt $((size * 101)) ]; then
        bad "pipe $size: heap $heap is over 1.01x (the sizes it passed through were kept)"
        continue
    fi
    if [ "$size" = 16777217 ] && [ "$heap" -gt $((33554432 + 8)) ]; then
        bad "pipe $size: heap $heap is over its final capacity 2^25 + 8 (the sizes it passed through were kept)"
        continue
    fi
    echo "  ok: pipe $size: read to end of file, heap $heap"
done

# Row 4: the first read's length — one byte for a source that reports its size, 4096 for one that
# reports none.
probe() {
    {
        for m in string fmt alloc io syscalls; do echo "include \"lib/$m.cyr\""; done
        echo 'var _rq_first = 0 - 1;'
        echo 'fn file_read(fd, buf, len): i64 {'
        echo '    if (_rq_first < 0) { _rq_first = len; }'
        echo '    return sys_read(fd, buf, len);'
        echo '}'
        echo 'fn main(): i64 {'
        echo '    alloc_init();'
        echo '    var n = 0;'
        echo "    var p = file_read_whole(\"$1\", &n);"
        echo '    if (p == 0) { sys_write(2, "read failed\n", 12); return 1; }'
        echo '    fmt_int(_rq_first);'
        echo '    sys_write(1, " ", 1);'
        echo '    fmt_int(n);'
        echo '    sys_write(1, "\n", 1);'
        echo '    return 0;'
        echo '}'
        echo 'var _rc = main();'
        echo 'sys_exit_group(_rc);'
    } > "$W/first.cyr"
    "$CC" < "$W/first.cyr" > "$W/first" 2> "$W/first.err" && [ -s "$W/first" ] && chmod +x "$W/first" \
        && "$W/first" 2> /dev/null
}
head -c 4096 /dev/zero > "$W/f4"
out=$(probe "$W/f4")
if [ "$out" = "1 4096" ]; then echo "  ok: sized first read: a 4096-byte file asks for 1 byte first, reads 4096"
else bad "sized first read: a 4096-byte file gave '$out' (first request, bytes), expected '1 4096'"; fi
if [ -r /proc/sys/kernel/overflowgid ]; then
    want=$(wc -c < /proc/sys/kernel/overflowgid)
    out=$(probe /proc/sys/kernel/overflowgid)
    if [ "$out" = "4096 $want" ]; then echo "  ok: sysctl first read: overflowgid asks for 4096 first, reads $want"
    else bad "sysctl first read: overflowgid gave '$out' (first request, bytes), expected '4096 $want'"; fi
else
    bad "sysctl first read: /proc/sys/kernel/overflowgid is not readable here"
fi
rm -f "$W/f4"

if [ "$fails" -ne 0 ]; then echo "FAIL: $NAME: $fails row(s)"; exit 1; fi
echo "PASS: $NAME"
exit 0
