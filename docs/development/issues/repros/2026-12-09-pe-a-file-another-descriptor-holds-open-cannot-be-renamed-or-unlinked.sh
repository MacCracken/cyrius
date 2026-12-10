#!/bin/sh
# Windows: a file another descriptor holds open cannot be renamed from, replaced or unlinked (rows 1 to 5), and
# file_exists of a directory answers 0 (row 6). Builds one probe for x86_64 Linux and for PE and runs both in
# build/<this script's name>/ under the current directory. Then it runs the PE build again with CreateFileW's
# dwShareMode patched from 3 to 7 (FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE) at every inlined open.
# Usage: sh 2026-12-09-pe-a-file-another-descriptor-holds-open-cannot-be-renamed-or-unlinked.sh
# Needs `cyrius`; `wine` for the PE runs; GNU grep (-P) and dd for the patch.
set -u
D=build/2026-12-09-pe-a-file-another-descriptor-holds-open-cannot-be-renamed-or-unlinked
mkdir -p "$D" && cd "$D" || exit 1
rm -f sh_b sh_c sh_d
rmdir sh_dir 2>/dev/null
cat > share.cyr <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
alloc_init();
fn p(tag, v): i64 { print(tag, strlen(tag)); print(" ", 1); fmt_int(v); println(""); return 0; }
var buf = alloc(64);
file_write_all("sh_b", "bbbb", 4);
file_write_all("sh_c", "cccccccc", 8);
var fd = file_open("sh_b", O_RDONLY, 0);
p("1 file_rename(c, b), b held open:", file_rename("sh_c", "sh_b"));
p("  the open descriptor reads:", file_read(fd, buf, 64));
sys_close(fd);
file_write_all("sh_b", "bbbb", 4);
fd = file_open("sh_b", O_RDONLY, 0);
p("2 file_write_atomic(b), b held open:", file_write_atomic("sh_b", "aaaaaa", 6));
sys_close(fd);
file_write_all("sh_b", "bbbb", 4);
fd = file_open("sh_b", O_RDONLY, 0);
p("3 file_rename(b, d), b held open:", file_rename("sh_b", "sh_d"));
p("  the open descriptor reads:", file_read(fd, buf, 64));
sys_close(fd);
xunlink("sh_d");
file_write_all("sh_b", "bbbb", 4);
fd = file_open("sh_b", O_RDONLY, 0);
p("4 xunlink(b), b held open:", xunlink("sh_b"));
p("  then file_exists(b):", file_exists("sh_b"));
p("  the open descriptor reads:", file_read(fd, buf, 64));
sys_close(fd);
p("5 file_exists(b) after the close:", file_exists("sh_b"));
xunlink("sh_b"); xunlink("sh_c"); xunlink("sh_d");
xmkdir("sh_dir", 493);
p("6 file_exists(sh_dir), a directory:", file_exists("sh_dir"));
fd = file_open("sh_dir", O_RDONLY, 0);
p("  file_open(sh_dir, O_RDONLY):", fd);
if (fd >= 0) { sys_close(fd); }
xrmdir("sh_dir");
syscall(SYS_EXIT, 0);
EOF
cyrius build share.cyr share 2>&1 | tail -1
cyrius build --win share.cyr share.exe 2>&1 | tail -1
echo "== x86_64 Linux"
./share
command -v wine > /dev/null || { echo "no wine: the PE runs are skipped"; exit 0; }
echo "== PE (wine)"
wine ./share.exe 2> /dev/null
# EOPEN_PE's `mov r8d, 3; xor r9, r9` (src/backend/x86/emit.cyr), one copy per open site: 3 becomes 7.
cp share.exe share7.exe
n=0
for off in $(LC_ALL=C grep -obUaP '\x41\xB8\x03\x00\x00\x00\x4D\x31\xC9' share7.exe | cut -d: -f1); do
    printf '\007' | dd of=share7.exe bs=1 seek=$((off + 2)) conv=notrunc 2> /dev/null
    n=$((n + 1))
done
echo "== PE with dwShareMode 7 at its $n CreateFileW sites (wine)"
wine ./share7.exe 2> /dev/null
