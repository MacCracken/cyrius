#!/bin/sh
# tls_fallback_openssl.sh — 6.8.8. A second try with TLS 1.2, and what the peer said to the first one, against an
# INDEPENDENT peer: OpenSSL's s_server and s_client. The same rules with both ends ours, and somebody between them:
# tests/tcyr/crossos/tls_native_fallback.tcyr.
#
# WHY. A native client offers TLS 1.3 alone. A program that wants a server with TLS 1.2 only has to try again, and must
# not do it for whoever broke its first connection. For that three things have to hold between two implementations:
#   - the client can tell that the version was refused: the number of the peer's alert (tls_native_get_peer_alert);
#   - a second try says that it is one (TLS_FALLBACK_SCSV, RFC 7507; tls_native_set_fallback), and a server that has
#     TLS 1.3 refuses it with inappropriate_fallback (86);
#   - a server that has TLS 1.3 and answers with TLS 1.2 marks its random (RFC 8446 §4.1.3). ⛔ Ours did neither.
#
# LEGS
#   C  the native client against s_server
#   S  the native server against s_client: the mark is read out of the ServerHello that s_client -msg prints
#   N  6.8.9: a client through lib/tls.cyr, set to TLS 1.2, against an s_server that warns that it does not know the name
#      (unrecognized_name, 112) and goes on. ⛔ Ours took the warning for a refusal, where s_client connects
#      (docs/development/issues/archived/2026-12-31-a-warning-unrecognized-name-ends-our-tls-handshake.md, whose program N1 is)
# What OpenSSL 4.1.1 sends, measured: a TLS 1.2 server says protocol_version (70) to a hello with TLS 1.3 alone. Older
# ones, which do not know supported_versions, say handshake_failure (40), as every server of badssl.com did.
# SKIP (exit 77, named): openssl(1) missing. The rows run are counted against a floor.
#
# mutant: no_scsv lib/tls_native_hs12.cyr tls_native_12_build_client_hello "    var again = load64(ctx + TLS_CTX_OFF_LOWERED);\n" => "    var again = 0;\n" -> "C5 "
# mutant: no_mark lib/tls_native_hs12.cyr _tn_12_server_hs "    if (load64(ctx + TLS_CTX_OFF_LOWERED) == 1) { memcpy(srand + 24, \"DOWNGRD\\x01\", 8); }\n" => "" -> "S1 "
# mutant: second_try_served lib/tls_native_conn.cyr _tn_accept_hs "        if (load64(ctx + TLS_CTX_OFF_MAX_VER) == TLS_VERSION_1_3) { store64(ctx + TLS_CTX_OFF_LOWERED, 1); }\n" => "" -> "S2 "
# mutant: version_unasked lib/tls_native_hs12.cyr _tn_12_parse_client_hello "    if (v12 == 0) { return _tn_hs_fail(ctx, TLS_AD_PROTOCOL_VERSION, TLS_ERR_VERSION); }\n" => "" -> "S7 "
# mutant: alert_after lib/tls_native_hs13.cyr _tn_open_alert "    if (d == TLS_ERR_ALERT) { _tn_keep_alert(ctx, out, n); }\n" => "" -> "C7 "
# mutant: name_warning_is_a_refusal lib/tls_native_hs12.cyr tls_native_connect_12 "            warned = 1;\n            continue;\n" => "" -> "N1 "
# CHANGELOG [6.8.8] [6.8.9]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 1
G=tls_fallback_openssl
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
command -v openssl > /dev/null 2>&1 || {
    echo "SKIP: $G: openssl(1) not found: the peer under test is OpenSSL's s_client / s_server"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
BGP=""
trap 'for p in $BGP; do kill "$p" 2> /dev/null || true; done; rm -rf "$T"' EXIT
FAILS=0
NROWS=0
TO=""
command -v timeout > /dev/null 2>&1 && TO="timeout 30"

openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout "$T/k.pem" -out "$T/c.pem" -days 2 \
    -subj /CN=localhost -addext subjectAltName=DNS:localhost > "$T/req.out" 2>&1 &&
    openssl x509 -in "$T/c.pem" -outform DER -out "$T/c.der" && openssl pkey -in "$T/k.pem" -outform DER -out "$T/k.der" ||
    { echo "FAIL: $G: setup: no certificate"; exit 1; }

# ── probes ──
# cli <port> <3: TLS 1.3 | 2: TLS 1.2 | f: TLS 1.2, a second try>: prints `rc=<n> alert=<n> ver=<n> echo=<1|0>`. After
# the handshake it writes "ping" and reads: s_server -rev sends it back the other way round.
cat > "$T/cli.cyr" << 'EOC'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/net.cyr"
include "lib/args.cyr"
include "lib/tls_native.cyr"

fn _kv(k, v): i64 { sys_write(1, k, strlen(k)); print_num(v); return 0; }
fn main(): i64 {
    alloc_init();
    args_init();
    var ct, fd = tcp_socket();
    var kt, kv = sock_connect(fd, INADDR_LOOPBACK(), atoi(argv(1)));
    if (is_err_result(kt) == 1) { return 41; }
    sock_set_recv_timeout(fd, 10, 0);
    var c = tls_native_new_client(0, 0);
    tls_native_set_verify(c, TLS_VERIFY_NONE);         # the server's chain is not under test
    var how = load8(argv(2));
    if (how != '3') { tls_native_set_version_range(c, TLS_VERSION_1_2, TLS_VERSION_1_2); }
    if (how == 'f') { if (tls_native_set_fallback(c) != TLS_OK) { return 42; } }
    var rc = tls_native_connect(c, fd);
    var echo = 0;
    if (rc == TLS_OK) {
        var b[16];
        tls_native_write(c, "ping\n", 5);
        rc = tls_native_read(c, &b, 16);
        if (rc >= 4) { echo = memeq(&b, "gnip", 4); rc = 0; }
    }
    _kv("rc=", rc);
    _kv(" alert=", tls_native_get_peer_alert(c));
    _kv(" ver=", tls_native_get_version(c));
    _kv(" echo=", echo);
    println(" ");
    tls_native_close(c);
    sock_close(fd);
    return 0;
}
var r = main();
sys_exit(r);
EOC
# srv <portfile> <cert.der> <key.der> <b: both versions | 2: TLS 1.2>: one accept through lib/tls.cyr; prints
# `ok=<1|0> err=<n> alert=<n> ver=<n>`.
cat > "$T/srv.cyr" << 'EOS'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/net.cyr"
include "lib/args.cyr"
include "lib/fmt.cyr"
include "lib/tls.cyr"

fn _kv(k, v): i64 { sys_write(1, k, strlen(k)); print_num(v); return 0; }
fn _hook(hctx, handle): i64 {
    if (load8(argv(4)) == '2') { return tls_native_set_version_range(handle, TLS_VERSION_1_2, TLS_VERSION_1_2); }
    return 0;
}
fn main(): i64 {
    alloc_init();
    args_init();
    var creds: i64[4];
    creds[0] = alloc(4096);
    creds[1] = file_read_all(argv(2), creds[0], 4096);
    creds[2] = alloc(4096);
    creds[3] = file_read_all(argv(3), creds[2], 4096);
    var lt, lfd = tcp_socket();
    var bt, bv = sock_bind(lfd, INADDR_LOOPBACK(), 0);
    var st, sv = sock_listen(lfd, 1);
    var sa[16];
    var sl[8];
    store64(&sl, 16);
    if (sys_getsockname(lfd, &sa, &sl) != 0) { return 41; }
    var num[32];
    var n = fmt_int_buf(((load8(&sa + 2) & 0xFF) << 8) | (load8(&sa + 3) & 0xFF), &num);
    file_write_all(argv(1), &num, n);
    var at, afd = sock_accept(lfd);
    if (is_err_result(at) == 1) { return 42; }
    sock_set_recv_timeout(afd, 10, 0);
    var s = tls_accept_alloc(afd, &creds, &_hook, 0);
    if (s == 0) { return 43; }
    _kv("ok=", tls_accept_complete(s));
    _kv(" err=", tls_native_get_last_error(load64(s)));
    _kv(" alert=", tls_native_get_peer_alert(load64(s)));
    _kv(" ver=", tls_native_get_version(load64(s)));
    println(" ");
    tls_close(s);
    sock_close(afd);
    return 0;
}
var r = main();
sys_exit(r);
EOS
# named <port> <root.der> <host>: one connection through lib/tls.cyr that trusts that root, asks for that host and is set to TLS 1.2
# in its hook; prints `ok=<1|0> err=<n> alert=<n> ver=<n> echo=<1|0>`.
cat > "$T/named.cyr" << 'EON'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/net.cyr"
include "lib/args.cyr"
include "lib/tls.cyr"

var g_root = 0;
var g_rootn = 0;
fn _kv(k, v): i64 { sys_write(1, k, strlen(k)); print_num(v); return 0; }
fn _hook(hctx, handle): i64 {
    tls_native_set_ca_bundle(handle, g_root, g_rootn, 1);
    return tls_native_set_version_range(handle, TLS_VERSION_1_2, TLS_VERSION_1_2);
}
fn main(): i64 {
    alloc_init();
    args_init();
    g_root = alloc(4096);
    g_rootn = file_read_all(argv(2), g_root, 4096);
    var ct, fd = tcp_socket();
    var kt, kv = sock_connect(fd, INADDR_LOOPBACK(), atoi(argv(1)));
    if (is_err_result(kt) == 1) { return 41; }
    sock_set_recv_timeout(fd, 10, 0);
    var c = tls_connect_alloc(fd, argv(3), &_hook, 0);
    if (c == 0) { return 42; }
    var ok = tls_connect_complete(c);
    var echo = 0;
    if (ok == 1) {
        var b[16];
        tls_write(c, "ping\n", 5);
        if (tls_read(c, &b, 16) >= 4) { echo = memeq(&b, "gnip", 4); }
    }
    _kv("ok=", ok);
    _kv(" err=", tls_get_last_error(c));
    _kv(" alert=", tls_get_peer_alert(c));
    _kv(" ver=", tls_get_version(c));
    _kv(" echo=", echo);
    println(" ");
    tls_close(c);
    sock_close(fd);
    return 0;
}
var r = main();
sys_exit(r);
EON
for p in srv cli named; do
    "$CC" < "$T/$p.cyr" > "$T/$p" 2> "$T/$p.err" && chmod +x "$T/$p" || {
        echo "FAIL: $G: the $p probe did not compile"; tail -3 "$T/$p.err"; exit 1; }
    [ "$(head -c 4 "$T/$p" | od -An -tx1 | tr -d ' \n')" = 7f454c46 ] || {
        echo "FAIL: $G: the $p probe compiled to $(wc -c < "$T/$p") bytes that are not an ELF"; exit 1; }
done

# row <label> <what was seen> <what must be in it>...: one row, ok when each is
row() {
    NROWS=$((NROWS + 1))
    _l=$1; _s=$2; shift 2
    for _w in "$@"; do
        case "$_s" in *"$_w"*) : ;; *) echo "  FAIL: $_l: no '$_w' in: $_s"; FAILS=$((FAILS + 1)); return 0 ;; esac
    done
    echo "  ok: $_l"
}

# client <cli's mode, or n: named, for $HOST> <s_server's flags>...: one connection to an s_server of its own; what it printed.
client() {
    _m=$1; shift
    : > "$T/ss.out"
    $TO openssl s_server -accept 127.0.0.1:0 -cert "$T/c.pem" -key "$T/k.pem" "$@" -naccept 1 -rev \
        < /dev/null > "$T/ss.out" 2>&1 &
    _sp=$!
    BGP="$BGP $_sp"
    _port=""
    _w=0
    while [ -z "$_port" ] && [ "$_w" -lt 100 ]; do
        sleep 0.05
        _w=$((_w + 1))
        _port=$(sed -n 's/^ACCEPT .*:\([0-9][0-9]*\)$/\1/p' "$T/ss.out" | head -1)
    done
    if [ -z "$_port" ]; then GOT="s_server did not start: $(head -2 "$T/ss.out" | tr '\n' ' ')"; return 0; fi
    if [ "$_m" = n ]; then GOT=$($TO "$T/named" "$_port" "$T/c.der" "$HOST" 2>&1) || true
    else GOT=$($TO "$T/cli" "$_port" "$_m" 2>&1) || true; fi
    kill "$_sp" 2> /dev/null || true
    wait "$_sp" 2> /dev/null || true
}

# server <b|2> <s_client's flags>...: one s_client at a native server; what srv printed, s_client's alert as
# `told=<number|none>` and the last 8 bytes of the ServerHello's random as `end=<hex>`.
server() {
    _m=$1; shift
    rm -f "$T/port"
    $TO "$T/srv" "$T/port" "$T/c.der" "$T/k.der" "$_m" > "$T/s.out" 2>&1 &
    _sp=$!
    BGP="$BGP $_sp"
    _w=0
    while [ ! -s "$T/port" ] && [ "$_w" -lt 100 ]; do sleep 0.05; _w=$((_w + 1)); done
    if [ ! -s "$T/port" ]; then GOT="the native server published no port"; return 0; fi
    $TO openssl s_client -connect "127.0.0.1:$(cat "$T/port")" -msg "$@" < /dev/null > "$T/sc.out" 2>&1 || true
    wait "$_sp" 2> /dev/null || true
    _told=$(sed -n 's/.*SSL alert number \([0-9][0-9]*\).*/\1/p' "$T/sc.out" | head -1)
    # -msg prints a message as a title and lines of 16 bytes. The random is the bytes 6 to 37 of a ServerHello.
    _end=$(awk '/ServerHello$/ { on = 1; next } on && /^    [0-9a-f][0-9a-f] / { h = h $0; next } on { exit }
        END { gsub(/ /, "", h); print substr(h, 61, 16) }' "$T/sc.out")
    GOT="$(cat "$T/s.out") told=${_told:-none} end=${_end:-none}"
}

echo "== C: the native client, OpenSSL s_server =="
client 3 -tls1_3
row "C1 TLS 1.3 at a TLS 1.3 server" "$GOT" "rc=0 " "alert=0 " "ver=772 " "echo=1 "
client 3 -tls1_2
row "C2 TLS 1.3 at a TLS 1.2 server: the refusal is told, protocol_version" "$GOT" "rc=-17 " "alert=70 "
client f -tls1_2
row "C3 the second try at that server ends well" "$GOT" "rc=0 " "alert=0 " "ver=771 " "echo=1 "
client 2
row "C4 a client that asks for TLS 1.2 first is served by a server that has TLS 1.3" "$GOT" "rc=0 " "ver=771 " "echo=1 "
client f
row "C5 a second try at such a server is refused with inappropriate_fallback" "$GOT" "rc=-17 " "alert=86 "
client 3 -tls1_3 -groups P-521
row "C6 handshake_failure has other causes than the version: no group in common" "$GOT" "rc=-17 " "alert=40 "
client 3 -tls1_3 -Verify 1
row "C7 an alert under the application keys: certificate_required, behind the handshake" "$GOT" "rc=-17 " "alert=116 "
client 2 -tls1_2 -Verify 1
row "C8 the TLS 1.2 server's answer to no certificate: handshake_failure" "$GOT" "rc=-17 " "alert=40 "

echo "== S: the native server, OpenSSL s_client =="
MARK=444f574e47524401
server b -tls1_2
row "S1 both versions, a TLS 1.2 client: served, and the random is marked" "$GOT" "ok=1 " "ver=771 " "end=$MARK"
server b -tls1_2 -fallback_scsv
row "S2 both versions, a second try: inappropriate_fallback" "$GOT" "ok=0 " "err=-14 " "told=86 " "end=none"
server b -fallback_scsv
row "S3 both versions, TLS 1.3 offered: the SCSV means nothing" "$GOT" "ok=1 " "ver=772 "
server 2 -tls1_2 -fallback_scsv
row "S4 TLS 1.2 alone, a second try: served" "$GOT" "ok=1 " "ver=771 " "told=none "
case "$GOT" in *"end=$MARK"*) row "S5 and not marked" "marked: $GOT" "not marked" ;; *) row "S5 and not marked" "$GOT" "end=" ;; esac
server b -tls1_3 -verify_return_error
row "S6 the client's word on a certificate it does not trust, under the handshake keys: unknown_ca" "$GOT" \
    "ok=0 " "err=-17 " "alert=48 "
server 2 -tls1_3
row "S7 TLS 1.2 alone, a client with TLS 1.3 alone: protocol_version (it was handshake_failure)" "$GOT" "ok=0 " "told=70 "

echo "== N: a client through lib/tls.cyr, an s_server that does not know the name =="
cp "$T/c.pem" "$T/c2.pem"
KNOWS="-servername foo.example -cert2 $T/c2.pem -key2 $T/k.pem"
HOST=localhost
# shellcheck disable=SC2086
client n -tls1_2 $KNOWS
row "N1 the server warns with unrecognized_name and goes on: connected" "$GOT" "ok=1 " "err=0 " "alert=0 " "ver=771 " "echo=1 "
# shellcheck disable=SC2086
client n -tls1_2 -servername_fatal $KNOWS
row "N2 one that refuses the name, 112 at the fatal level: no connection" "$GOT" "ok=0 " "err=-17 " "alert=112 " "ver=0 "
HOST=other.example
# shellcheck disable=SC2086
client n -tls1_2 $KNOWS
row "N3 the warning, and a certificate for another host: refused" "$GOT" "ok=0 " "err=-7 " "alert=0 " "ver=0 "

FLOOR=18
if [ "$NROWS" -lt "$FLOOR" ]; then echo "  FAIL: $G: only $NROWS rows ran (floor $FLOOR)"; FAILS=$((FAILS + 1)); fi
if [ "$FAILS" -ne 0 ]; then echo "FAIL: $G: $FAILS failure(s) in $NROWS rows"; exit 1; fi
echo "PASS: $G: $NROWS rows"
exit 0
