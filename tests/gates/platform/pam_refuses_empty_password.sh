#!/bin/sh
# Gate: pam_unix_authenticate runs unix_chkpwd with `nonull`, so an account with no password never
# authenticates — measured against the REAL helper, with no privileged account (6.8.0).
#
# THE CHANGE (issues/archived/2026-10-22-pam-nullok-empty-password-authenticates.md; the user, 2026-10-22: refuse the
# empty password at 6.8.0). lib/pam.cyr ran the helper as `unix_chkpwd <user> nullok`, its only mode: an
# account whose /etc/shadow field is empty, whose /etc/passwd field is empty, or whose stored hash is the hash
# of the empty string took the empty password. It passes `nonull`; no opt-in for passwordless accounts.
# The stand-in row that needs no account at all is tests/tcyr/crossos/pam_fail_closed.tcyr's. CHANGELOG [6.8.0]
#
# HOW. A private user + mount namespace (`unshare -Urm`): a tmpfs over /run (no journal, nscd or userdb socket
# is reached, so nothing is logged and no other source answers for a name), /dev/null over a /dev/log socket,
# and a literal passwd and shadow bind-mounted over /etc/passwd and /etc/shadow. The real helper runs there
# as the namespace's root, which owns that shadow. The hashes are literals ($6$ and yescrypt, made once with
# crypt(3); `openssl passwd` refuses an empty password).
#
# ROWS (Linux only; no unix_chkpwd, or no such namespace — pi refuses the uid_map — is a named SKIP, exit 77)
#   H  the helper itself, run directly, takes the empty password on each E account under `nullok` (0) and
#      refuses it under `nonull` (7): the namespace holds the accounts, and E can only be green by the mode
#   E  the empty password through pam_unix_authenticate: an empty shadow field, a $6$ and a yescrypt hash of
#      "", an empty passwd field with no shadow line -> PAM_AUTH_FAIL (1) each, and the Result form's
#      Err(PamAuthFail); a locked account and an unknown user too
#   P  a set password: the right one is PAM_AUTH_OK (0) for the $6$ and the yescrypt hash; a wrong one, and the
#      empty one, are PAM_AUTH_FAIL; an empty-field account given "x" is PAM_AUTH_FAIL
#   M  the mode put back to `nullok` in a scratch copy of lib/pam.cyr: E's four empty-password rows answer
#      PAM_AUTH_OK (0) — the hole, reopened
# mutant: nullok_back lib/pam.cyr pam_unix_authenticate "\"nonull\"" => "\"nullok\"" -> "E an empty shadow field"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
G=pam_refuses_empty_password
if [ "$(uname -s)" != Linux ]; then echo "SKIP: $G — Linux only (unix_chkpwd is a Linux-PAM helper)"; exit 77; fi
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
HELPER=
for h in /usr/sbin/unix_chkpwd /usr/bin/unix_chkpwd; do
    if [ -z "$HELPER" ] && [ -x "$h" ]; then HELPER=$h; fi
done
if [ -z "$HELPER" ]; then echo "SKIP: $G — no unix_chkpwd here (/usr/sbin, /usr/bin)"; exit 77; fi
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
ulimit -c 0
fails=0
check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected '$2', got '$3'"; fails=$((fails + 1)); fi
}
# $1 compiler, $2 source, $3 output, run from the cwd (its lib/): "yes" or why not.
build() {
    rc=0
    $1 < "$2" > "$3" 2> "$3.err" || rc=$?
    chmod +x "$3" 2>/dev/null
    if [ "$rc" = 0 ] && [ -s "$3" ]; then echo yes; else echo "no (rc $rc: $(grep -v 'unreachable fns' "$3.err" | tr '\n' ' ' | cut -c1-200))"; fi
}

# The accounts. pe: an empty shadow field; p6e / pye: a $6$ / yescrypt hash of ""; pwe: an empty passwd field
# and no shadow line; p6r / pyr: a $6$ / yescrypt hash of "hunter2"; plk: that hash, locked.
cat > "$D/passwd" <<'EOF'
root:x:0:0:root:/root:/bin/sh
pe:x:2001:2001::/:/bin/sh
p6e:x:2002:2002::/:/bin/sh
pye:x:2003:2003::/:/bin/sh
p6r:x:2004:2004::/:/bin/sh
pyr:x:2005:2005::/:/bin/sh
plk:x:2006:2006::/:/bin/sh
pwe::2007:2007::/:/bin/sh
EOF
cat > "$D/shadow" <<'EOF'
root:*:19800:0:99999:7:::
pe::19800:0:99999:7:::
p6e:$6$cyriuspamgate$hWUnGuTR0f81Q7kxdtNm.yFoel45pLX9OOIOawiLwU6aj.B25lXjekHSYIjSqPzRZdLhu4Z9NNkLlqHhQ168h0:19800:0:99999:7:::
pye:$y$j9T$cyriuspamgatesalt012$72cweLWValPjYcbL6IkTZqqePFiGlmGifrZQ3eDsP.0:19800:0:99999:7:::
p6r:$6$cyriuspamgate$OYPuOiaQ4aEq1OD1Uvp2V8jUU/A28Gt4UYsFhYOaF29z14RsbFUh1L0XSf17mexeExFfleWv..y1KyL1sRaQV/:19800:0:99999:7:::
pyr:$y$j9T$cyriuspamgatesalt012$gLcLabpDNqCWusEOWLirAb7pHBy89fidKTLwfEGW8C2:19800:0:99999:7:::
plk:!$6$cyriuspamgate$OYPuOiaQ4aEq1OD1Uvp2V8jUU/A28Gt4UYsFhYOaF29z14RsbFUh1L0XSf17mexeExFfleWv..y1KyL1sRaQV/:19800:0:99999:7:::
EOF
# The program: each row's answer, one `name=answer` line.
cat > "$D/p.cyr" <<'EOF'
include "lib/pam.cyr"
fn row(name, user, pw): i64 {
    syscall(SYS_WRITE, 1, name, strlen(name));
    syscall(SYS_WRITE, 1, "=", 1);
    fmt_int(pam_unix_authenticate(user, pw));
    syscall(SYS_WRITE, 1, "\n", 1);
    return 0;
}
row("e_field", "pe", "");
row("e_sha", "p6e", "");
row("e_yes", "pye", "");
row("e_passwd", "pwe", "");
row("e_locked", "plk", "");
row("e_nouser", "cy-no-such-user", "");
var t, v = pam_unix_authenticate_r("pe", "");
syscall(SYS_WRITE, 1, "e_r=", 4);
fmt_int(is_err_result(t));
syscall(SYS_WRITE, 1, " ", 1);
fmt_int(v == PamAuthFail);
syscall(SYS_WRITE, 1, "\n", 1);
row("p_sha_ok", "p6r", "hunter2");
row("p_yes_ok", "pyr", "hunter2");
row("p_sha_wrong", "p6r", "hunter3");
row("p_yes_wrong", "pyr", "x");
row("p_sha_empty", "p6r", "");
row("p_field_x", "pe", "x");
syscall(SYS_EXIT, 0);
EOF
# Inside the namespace: $1 the scratch dir, $2 the helper. Into it FIRST, and every path in it relative after:
# it may be under /run (TMPDIR=/run/user/<uid>), and the cwd outlives the tmpfs mounted over its path.
cat > "$D/ns.sh" <<'EOF'
cd "$1" || { echo "setup=cd into the scratch dir"; exit 0; }
mount -t tmpfs cyrius-pam-run /run || { echo "setup=a tmpfs over /run"; exit 0; }
if [ -S /dev/log ]; then mount --bind /dev/null /dev/log || { echo "setup=/dev/null over /dev/log"; exit 0; }; fi
mount --bind ./passwd /etc/passwd || { echo "setup=the passwd over /etc/passwd"; exit 0; }
mount --bind ./shadow /etc/shadow || { echo "setup=the shadow over /etc/shadow"; exit 0; }
echo setup=ok
for u in pe p6e pye pwe; do
    for m in nullok nonull; do
        printf '\0' | "$2" "$u" "$m" > /dev/null 2>&1
        echo "h_${u}_$m=$?"
    done
done
printf 'hunter2\0' | "$2" p6r nonull > /dev/null 2>&1
echo "h_p6r=$?"
./p
echo "prog=$?"
./pm | sed 's/^/m_/'
EOF

rc=0; unshare -Urm true > "$D/us.err" 2>&1 || rc=$?
if [ "$rc" != 0 ]; then
    why=$(tr '\n' ' ' < "$D/us.err" | sed 's/ *$//' | cut -c1-160)
    echo "SKIP: $G — no private user + mount namespace here (unshare -Urm: $why)"
    exit 77
fi
check "the program builds" yes "$(build "$CC" "$D/p.cyr" "$D/p")"
# M: the same program against a scratch copy of lib/pam.cyr with the mode put back to nullok.
mkdir -p "$D/mt" && cp -r lib "$D/mt/"
sed 's/store64(&argv + 16, "nonull");/store64(\&argv + 16, "nullok");/' lib/pam.cyr > "$D/mt/lib/pam.cyr"
check "M the mutant changes one line of lib/pam.cyr" 1 \
    "$(diff lib/pam.cyr "$D/mt/lib/pam.cyr" | grep -c '^<' | tr -d ' ')"
check "M the mutant program builds" yes "$(cd "$D/mt" && build "$CC" "$D/p.cyr" "$D/pm")"
unshare -Urm sh "$D/ns.sh" "$D" "$HELPER" > "$D/out" 2>&1
val() { sed -n "s/^$1=//p" "$D/out" | head -1; }
setup=$(val setup)
if [ "$setup" != ok ]; then
    echo "SKIP: $G — the namespace could not be set up: ${setup:-$(head -c 200 "$D/out" | tr '\n' ' ')}"
    exit 77
fi

# ---- H: the helper, run directly ---------------------------------------------------------------
for u in pe p6e pye pwe; do
    check "H unix_chkpwd $u nullok takes the empty password" 0 "$(val "h_${u}_nullok")"
    check "H unix_chkpwd $u nonull refuses it" 7 "$(val "h_${u}_nonull")"
done
check "H unix_chkpwd p6r nonull takes the right password" 0 "$(val h_p6r)"

# ---- E: the empty password -------------------------------------------------------------------
check "the program ran to its end" 0 "$(val prog)"
check "E an empty shadow field: the empty password is PAM_AUTH_FAIL" 1 "$(val e_field)"
check "E a \$6\$ hash of the empty string: PAM_AUTH_FAIL" 1 "$(val e_sha)"
check "E a yescrypt hash of the empty string: PAM_AUTH_FAIL" 1 "$(val e_yes)"
check "E an empty passwd field, no shadow line: PAM_AUTH_FAIL" 1 "$(val e_passwd)"
check "E a locked account: PAM_AUTH_FAIL" 1 "$(val e_locked)"
check "E an unknown user: PAM_AUTH_FAIL" 1 "$(val e_nouser)"
check "E the Result form: Err(PamAuthFail)" "1 1" "$(val e_r)"

# ---- P: a set password -----------------------------------------------------------------------
check "P the right password, a \$6\$ hash: PAM_AUTH_OK" 0 "$(val p_sha_ok)"
check "P the right password, a yescrypt hash: PAM_AUTH_OK" 0 "$(val p_yes_ok)"
check "P a wrong password, a \$6\$ hash: PAM_AUTH_FAIL" 1 "$(val p_sha_wrong)"
check "P a wrong password, a yescrypt hash: PAM_AUTH_FAIL" 1 "$(val p_yes_wrong)"
check "P the empty password for a set one: PAM_AUTH_FAIL" 1 "$(val p_sha_empty)"
check "P an empty shadow field given \"x\": PAM_AUTH_FAIL" 1 "$(val p_field_x)"

# ---- M: nullok put back ----------------------------------------------------------------------
for r in e_field e_sha e_yes e_passwd; do
    check "M nullok: $r takes the empty password again" 0 "$(val "m_$r")"
done
check "M nullok: the right password still verifies" 0 "$(val m_p_sha_ok)"

if [ "$fails" -ne 0 ]; then echo "FAIL: $G ($fails row(s))"; exit 1; fi
echo "PASS: $G — through the real unix_chkpwd the empty password never authenticates (an empty shadow or"
echo "  passwd field, a \$6\$ or yescrypt hash of \"\"), a set one does, and nullok put back reopens all four"
exit 0
