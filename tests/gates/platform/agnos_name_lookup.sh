#!/bin/sh
# agnos_name_lookup.sh — 6.8.8. A name is looked up on agnos: net_resolve_ipv4 and what stands on it ask the
# kernel's nameserver over the kernel's own datagram calls, udp_bind#51 to udp_unbind#54.
#
# ⛔ WHY (issues/archived/2026-12-31-net-resolve-ipv4-asks-no-nameserver-on-agnos.md, voyager's). agnos has no datagram
# socket, so udp_socket() is Err(1) there and net_resolve_ipv4 was -1 for every name but localhost and those in
# /etc/hosts; the nameserver is the DHCP lease's, which the kernel has (net_config#61 field 3), and with no
# /etc/resolv.conf the lookup would have asked 127.0.0.1.
#
# The library runs against the scripted fake kernel (tests/fixtures/agnos_sctrace.cyr, the dns:<letters> modes:
# its header says what each letter is). ⚠ No real agnos is booted here or in any gate of this repository: the calls'
# numbers, operands and answers are those of the peer's comments (lib/syscalls_x86_64_agnos.cyr).
#
#   1  the calls in order with their operands, the byte order of the nameserver and of the answer, a CNAME, NXDOMAIN
#   2  what is no answer: another id, another question, another sender, another port, a query sent back
#   3  the clock: a bound, no bound, 0 ms, a lost query sent again, a clock that stands still, a flood
#   4  the port: random, drawn again below 1024 or when taken, never fixed; a full table; the listener given back
#   5  the nameserver: the kernel's, then /etc/resolv.conf's, never 127.0.0.1
#   6  what stands on it: net_dns_query_ipv4, async_resolve, http_get (which dials the address)
#   7  sandhi (6.8.9): sandhi_resolve_ipv4, and sandhi_http_get, which dials the address and ends at its bound. Until
#      sandhi 1.15.0 it asked for itself, over the datagram socket that agnos does not have. Its own CI has no fake kernel.
#
# mutant: server_order lib/net.cyr _net_agnos_dns_server "return _agnos_bswap32(ns);" => "return ns;" -> "1 the calls of a lookup, in order"
# mutant: send_order lib/net.cyr _net_agnos_dns_ask "store64(&h + 8, _agnos_bswap32(ns));" => "store64(&h + 8, ns);" -> "1 the calls of a lookup, in order"
# mutant: id_unchecked lib/net.cyr _net_dns_answer "if (s[0] != qs[0] || s[1] != qs[1]) { return 0 - 2; }" => "" -> "2 another id is no answer"
# mutant: question_unchecked lib/net.cyr _net_dns_answer "if (s[qi] != qs[qi]) { return 0 - 2; }" => "" -> "2 another question is no answer"
# mutant: response_unchecked lib/net.cyr _net_dns_answer "if ((s[2] & 0x80) == 0) { return 0 - 2; }" => "" -> "2 a query sent back is no answer"
# mutant: sender_unchecked lib/net.cyr _net_agnos_dns_recv "load64(&from) == load64(h + 8) && " => "" -> "2 another sender is no answer"
# mutant: port_unchecked lib/net.cyr _net_agnos_dns_recv " && load64(&from + 8) == load64(h + 16)" => "" -> "2 another port of the nameserver is no answer"
# mutant: stray_ends_it lib/net.cyr _net_agnos_dns_recv "if (n > 0 && load64(&from)" => "if (n > 0 && load64(&from) != load64(h + 8)) { return 0; }\n        if (n > 0 && load64(&from)" -> "2 ten datagrams of another sender do not end the wait"
# mutant: busy_loop lib/net.cyr _net_agnos_dns_recv "sys_sleep_ms(1);" => "" -> "3 no answer within 300 ms"
# mutant: no_clock lib/net.cyr _net_agnos_dns_recv "if (slept > el) { el = slept; }" => "" -> "3 a clock that stands still"
# mutant: second_try_whole lib/net.cyr _net_dns_exchange "if (tries == 0 || now == t0)" => "if (tries == 0)" -> "3 a clock that stands still"
# mutant: sleeps_only lib/net.cyr _net_agnos_dns_recv "var el = (clock_now_ns() - t0) / 1000000;" => "var el = 0;" -> "3 sleeps that last longer than asked"
# mutant: never_again lib/net.cyr _net_dns_exchange "tries < 2" => "tries < 1" -> "3 a lost query is asked again after 2 s"
# mutant: files_time lib/net.cyr _net_dns_lookup "if (lim == 0) { return 0 - 1; }" => "if (lim == 0) { lim = 5; }" -> "3 0 ms: nothing is sent"
# mutant: port_fixed lib/net.cyr _net_agnos_udp_open "if (p < 0) { return 0 - 1; }" => "if (p < 0) { p = 49152; }" -> "4 no random port to be had"
# mutant: random_file lib/net.cyr _net_dns_id "#ifndef CYRIUS_TARGET_AGNOS" => "#ifndef CYRIUS_NOT_HERE" -> "4 no random id to be had"
# mutant: port_low lib/net.cyr _net_agnos_udp_open "if (p >= 1024) {" => "if (p >= 0) {" -> "4 a port below 1024 is drawn again"
# mutant: port_once lib/net.cyr _net_agnos_udp_open "k < 8" => "k < 1" -> "4 a port that is taken"
# mutant: listener_0 lib/net.cyr _net_agnos_udp_open "if (lid >= 0) {" => "if (lid > 0) {" -> "4 listener 0"
# mutant: port_kept lib/net.cyr _net_agnos_dns_ask "sys_udp_unbind(load64(&h));" => "" -> "4 the listener is given back"
# mutant: send_failed lib/net.cyr _net_dns_send "sys_udp_send(load64(h + 8), load64(h + 24), q, qlen) > 0" => "sys_udp_send(load64(h + 8), load64(h + 24), q, qlen) != 0" -> "4 the network is down"
# mutant: loopback lib/net.cyr _net_resolve_files "if (ns == 0 - 1) { return 0 - 1; }" => "if (ns == 0 - 1) { ns = INADDR_LOOPBACK(); }" -> "5 no nameserver at all"
# mutant: file_first lib/net.cyr _net_resolve_files "var ns = _net_agnos_dns_server();" => "var ns = net_nameserver_ipv4(conf);\n    if (ns == 0 - 1) { ns = _net_agnos_dns_server(); }" -> "5 the kernel's nameserver goes before the file's"
# mutant: file_never lib/net.cyr _net_resolve_files "if (ns == 0 - 1) { ns = net_nameserver_ipv4(conf); }" => "" -> "5 the kernel has none: the file's is asked"
# mutant: unset_is_one lib/net.cyr _net_agnos_dns_server "if (ns <= 0)" => "if (ns < 0)" -> "5 no nameserver at all"
# mutant: port_ignored lib/net.cyr _net_agnos_dns_ask "store64(&h + 16, port & 0xFFFF);" => "store64(&h + 16, 53);" -> "6 net_dns_query_ipv4 asks the server and the port it is given"
# mutant: async_port lib/async_agnos.cyr _async_resolve_task "load64(ctx + _AAR_PORT)" => "53" -> "6 async_resolve gives a task"
# mutant: async_host_kept lib/async_agnos.cyr async_resolve "memcpy(ctx + _AAR_HOST, host, n);" => "store64(ctx + _AAR_NS, ns_addr);" -> "6 async_resolve gives a task"
# mutant: sandhi_asks_nobody lib/sandhi.cyr _sandhi_resolve_ipv4_query_tmo_a "#ifdef CYRIUS_TARGET_AGNOS" => "#ifdef CYRIUS_NOT_HERE" -> "7 sandhi_resolve_ipv4 asks the kernel's nameserver"
# mutant: sandhi_without_a_bound lib/sandhi.cyr _sandhi_resolve_ipv4_query_tmo_a "#ifdef CYRIUS_TARGET_AGNOS\n    return net_resolve_ipv4_ms(host, tmo_ms);" => "#ifdef CYRIUS_TARGET_AGNOS\n    return net_resolve_ipv4(host);" -> "7 a nameserver that is silent"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: agnos_name_lookup: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC";; esac
cd "$R" || exit 2
[ -x "$CC" ] || { echo "FAIL agnos_name_lookup: no compiler at $CC"; exit 1; }
fails=0
rows=0
check() {
    rows=$((rows + 1))
    if [ "$2" = "$3" ]; then echo "  ok: $1"
    else echo "  FAIL: $1 — expected [$2], got [$3]"; fails=$((fails + 1)); fi
}
"$CC" < tests/fixtures/agnos_sctrace.cyr > "$T/sct" 2>"$T/sct.err" && chmod +x "$T/sct" || {
    echo "FAIL agnos_name_lookup: the fake-kernel tracer did not build"; head -3 "$T/sct.err"; exit 1; }

# prog <name> <statements>: an agnos program that reports with syscall(999, ..) → $T/<name>
prog() {
    printf 'include "lib/%s.cyr"\ninclude "lib/chrono.cyr"\nvar t0 = clock_now_ms();\n%s\nsys_exit(0);\n' "${3:-net}" "$2" > "$T/$1.cyr"
    CYRIUS_TARGET_AGNOS=1 "$CC" < "$T/$1.cyr" > "$T/$1" 2>"$T/$1.err" && [ -s "$T/$1" ] || {
        echo "  FAIL: the agnos program $1 did not build"; grep -E '^error' "$T/$1.err" | head -3; fails=$((fails + 1)); }
    grep "undefined function" "$T/$1.err" && { echo "  FAIL: $1 has an undefined function"; fails=$((fails + 1)); }
    chmod +x "$T/$1"
}
# run <program> <letters>: the kernel's log → $T/log. What a run bound it has to give back, whatever the row is about.
run() {
    timeout 60 "$T/sct" "$T/$1" "dns:$2" > "$T/log" 2>&1 || true
    b=$(awk '$1 == "sc" && $2 == 51 { n++ } $1 == "sc" && $2 == 52 && !s { s = 1 } END { print n + 0 }' "$T/log")
    case "$2" in *f*) b=0;; *t*) b=$((b - 1));; esac
    case "$2" in *k*) l=0;; *) l=2;; esac
    u=$(awk -v l=$l '$1 == "sc" && $2 == 54 && $3 == l { n++ } END { print n + 0 }' "$T/log")
    [ "$b" = "$u" ] || leaks="$leaks $1/$2:$b/$u"
    grep -q '^exit 0' "$T/log" || lost="$lost $1/$2"
}
leaks=""; lost=""
# what the program reported: "<value> <ms>"
said() { awk '$1 == "sc" && $2 == 999 { print $3, $4; exit }' "$T/log"; }
# n <nr>: how often a call was made
n() { awk -v n="$1" '$1 == "sc" && $2 == n { c++ } END { print c + 0 }' "$T/log"; }
# the calls of a lookup in order, pointers left out, a run of #53 as one: `to` is a2's two ports, high and low
calls() {
    awk '$1 != "sc" { next } $2 == 999 { exit }
         $2 == 53 { if (last != 53) printf " recv(%s,%s,%s)", $3, $5, ($6 != 0) ? "from" : "-"; last = 53; next }
         $2 == 45 { printf " random(%s)", $4 } $2 == 61 { printf " config(%s)", $3 } $2 == 51 { printf " bind(%s)", $3 }
         $2 == 52 { printf " send(%s,%d,%d,%s)", $3, int($4 / 65536), $4 % 65536, $6 } $2 == 54 { printf " unbind(%s)", $3 }
         $2 == 45 || $2 == 61 || $2 == 51 || $2 == 52 || $2 == 54 { last = $2 }' "$T/log" | sed 's/^ //'
}
# where the sends went
sends() { awk '$1 == "sc" && $2 == 52 { printf "%s%s:%d", s, $3, $4 % 65536; s = " " }' "$T/log"; }

prog res 'var r = net_resolve_ipv4("svc.example"); syscall(999, r, clock_now_ms() - t0);'
prog ms3 'var r = net_resolve_ipv4_ms("svc.example", 300); syscall(999, r, clock_now_ms() - t0);'
prog ms0 'var r = net_resolve_ipv4_ms("svc.example", 0); syscall(999, r, clock_now_ms() - t0);'
IP=50462986                 # 10.1.2.3 as lib/net.cyr packs it, 0x0302010A; the kernel's form is 0x0A010203
NS=167772675                # 10.0.2.3 in the kernel's form, 0x0A000203

echo "1 — a lookup, call by call:"
run res A
check "1 the calls of a lookup, in order, each with its operands" \
    "config(3) random(2) random(2) bind(49886) send($NS,49886,53,29) recv(2,512,from) unbind(2)" "$(calls)"
check "1 the query: the random id, one question, type A, class IN, 29 bytes" "dq 11111 1 1 1 29" "$(grep '^dq' "$T/log")"
check "1 the answer, 10.1.2.3 in the order sock_connect takes" "$IP" "$(said | cut -d' ' -f1)"
run res C
check "1 a CNAME before the address" "$IP 1" "$(said | cut -d' ' -f1) $(n 52)"
run res N
check "1 no such name: -1 at once, one send" "-1 1" "$(said | cut -d' ' -f1) $(n 52)"

echo "2 — what is not the answer (each forgery says 10.66.66.66):"
for w in "I:another id" "Q:another question" "S:another sender" "P:another port of the nameserver" "B:a query sent back"; do
    run res "${w%%:*}A"
    check "2 ${w#*:} is no answer: the one after it is, on the first send" "$IP 1 2" \
        "$(said | cut -d' ' -f1) $(n 52) $(grep -c '^dr' "$T/log")"
done
run res SSSSSSSSSSA
check "2 ten datagrams of another sender do not end the wait: one send" "$IP 1" "$(said | cut -d' ' -f1) $(n 52)"
run res IIIIIIIIA
check "2 eight guesses at the id, sent as the nameserver, end that send; the second is answered" "$IP 2" "$(said | cut -d' ' -f1) $(n 52)"

echo "3 — the clock:"
run ms3 ""
check "3 no answer within 300 ms: -1 at 300, two sends, the second at half, asleep in between" "-1 300 2 300" "$(said) $(n 52) $(n 41)"
run res ""
check "3 no answer and no bound: -1 after two sends of 2 s" "-1 4000 2" "$(said) $(n 52)"
run res LA
check "3 a lost query is asked again after 2 s, on the same port, and answered" "$IP 2005 $NS:53 $NS:53 1" "$(said) $(sends) $(n 51)"
run ms0 A
check "3 0 ms: nothing is sent, no port taken" "-1 0 0 0" "$(said) $(n 51) $(n 52)"
run ms3 z
check "3 a clock that stands still: the sleeps are the time, and two sends of 150 ms are the 300" "-1 2 300" \
    "$(said | cut -d' ' -f1) $(n 52) $(n 41)"
run ms3 w
check "3 sleeps that last longer than asked: over at 300 ms all the same" "-1 300" "$(said)"
run ms3 "S*"
check "3 a flood of datagrams of another sender: -1 at 300, no busy loop" "-1 300 300" "$(said) $(n 41)"
run ms3 "zS*"
check "3 the same flood and a clock that stands still" "-1" "$(said | cut -d' ' -f1)"

echo "4 — the port and the listener:"
run res tA
check "4 a port that is taken: another one is drawn" "$IP 2 23125" "$(said | cut -d' ' -f1) $(n 51) $(awk '$2 == 52 { print int($4 / 65536) }' "$T/log")"
run res lA
check "4 a port below 1024 is drawn again" "$IP 23125" "$(said | cut -d' ' -f1) $(awk '$2 == 51 { print $3 }' "$T/log")"
run res kA
check "4 listener 0, the first of a table that nobody uses, is one like the others" "$IP 1 1" \
    "$(said | cut -d' ' -f1) $(n 51) $(n 54)"
run res fA
check "4 a full table: -1 after eight tries, nothing sent, nothing given back" "-1 8 0 0" "$(said | cut -d' ' -f1) $(n 51) $(n 52) $(n 54)"
run res gA
check "4 no random port to be had: -1, no port taken" "-1 0 0" "$(said | cut -d' ' -f1) $(n 51) $(n 52)"
run res eA
check "4 no random id to be had: -1, no port taken, and no file of random bytes is looked for (the one open is /etc/hosts)" \
    "-1 0 0 1" "$(said | cut -d' ' -f1) $(n 51) $(n 52) $(n 7)"
run res dA
check "4 the network is down: -1 at once" "-1 0 1" "$(said) $(n 52)"
run res uA
check "4 a listener that the kernel refuses to read: -1, each send over at once" "-1 0 2" "$(said) $(n 52)"

echo "5 — the nameserver:"
run res cA
check "5 the kernel's nameserver goes before the file's" "$IP $NS:53" "$(said | cut -d' ' -f1) $(sends)"
run res vSA
check "5 a nameserver of 192.168.1.1: asked there, and its answer is known from another's" "$IP 3232235777:53" \
    "$(said | cut -d' ' -f1) $(sends)"
run res ncA
check "5 the kernel has none: the file's is asked, 10.0.2.9 in the same byte order" "$IP 167772681:53" "$(said | cut -d' ' -f1) $(sends)"
run res nA
check "5 no nameserver at all: -1, nothing sent, never 127.0.0.1" "-1 0 0" "$(said | cut -d' ' -f1) $(n 51) $(n 52)"
run res oA
check "5 a kernel that does not know the field, and no file: the same" "-1 0 0" "$(said | cut -d' ' -f1) $(n 51) $(n 52)"
run res hA
check "5 a name in /etc/hosts is answered without a query" "67372042 0 0" "$(said | cut -d' ' -f1) $(n 61) $(n 51)"

echo "6 — what stands on it:"
prog qry 'var r = net_dns_query_ipv4("svc.example", net_parse_ipv4("10.0.2.77"), 5353); syscall(999, r, 0);'
run qry A
check "6 net_dns_query_ipv4 asks the server and the port it is given" "$IP 167772749:5353" "$(said | cut -d' ' -f1) $(sends)"
prog asy 'include "lib/net.cyr"
var name[16]; memcpy(&name, "svc.example", 12);
var rt = async_new(); var h = async_resolve(rt, net_parse_ipv4("10.0.2.77"), 5353, &name);
store8(&name, 0);
var r = 0; if (h != 0) { r = task_join(rt, h); } syscall(999, r, 0);' async
run asy A
check "6 async_resolve gives a task, which asks for the name it was given, at the port it was given" "$IP 167772749:5353 29" \
    "$(said | cut -d' ' -f1) $(sends) $(awk '$1 == "dq" { print $6 }' "$T/log")"
run asy N
check "6 async_resolve: no such name is -1" "-1" "$(said | cut -d' ' -f1)"
prog asl 'include "lib/net.cyr"
var name[400]; memset(&name, 97, 300); var i = 50; while (i < 300) { store8(&name + i, 46); i += 50; } store8(&name + 300, 0);
var rt = async_new(); var r = task_join(rt, async_resolve(rt, net_parse_ipv4("10.0.2.77"), 53, &name)); syscall(999, r, 0);' async
run asl A
check "6 async_resolve: a name of 300 bytes is -1, nothing sent" "-1 0" "$(said | cut -d' ' -f1) $(n 52)"
prog web 'alloc_init(); http_get("http://svc.example/"); syscall(999, 0, 0);' http
run web A
check "6 http_get dials the address that was found: 10.1.2.3 in the kernel's form, port 80" "167838211 80" \
    "$(awk '$1 == "sc" && $2 == 47 { print $3, $4; exit }' "$T/log")"

echo "7 — sandhi over it:"
prog sdn 'alloc_init(); syscall(999, sandhi_resolve_ipv4("svc.example"), sandhi_resolve_ipv6("svc.example"));' sandhi
run sdn A
check "7 sandhi_resolve_ipv4 asks the kernel's nameserver, once; sandhi_resolve_ipv6 has no answer" "$IP 0 $NS:53" "$(said) $(sends)"
run sdn N
check "7 no such name: -1" "-1" "$(said | cut -d' ' -f1)"
run sdn nA
check "7 no nameserver at all: -1, nothing sent" "-1 0" "$(said | cut -d' ' -f1) $(n 52)"
prog sdw 'alloc_init(); var q = sandhi_http_get("http://svc.example/", 0); syscall(999, 0, 0);' sandhi
run sdw A
check "7 sandhi_http_get dials the address that was found, port 80" "167838211 80" \
    "$(awk '$1 == "sc" && $2 == 47 { print $3, $4; exit }' "$T/log")"
prog sdt 'alloc_init(); var o = sandhi_http_options_new(); sandhi_http_options_total_ms(o, 300);
var q = sandhi_http_get_opts("http://svc.example/", 0, o); syscall(999, sandhi_http_err_kind(q) == SANDHI_ERR_TIMEOUT, clock_now_ms() - t0);' sandhi
run sdt ""
check "7 a nameserver that is silent, under a bound of 300 ms: TIMEOUT at 300, nothing dialled" "1 300 0" "$(said) $(n 47)"

check "4 the listener is given back on every way out of every run above" "" "$leaks"
check "every program above ran to its end" "" "$lost"
[ "$rows" -ge 46 ] || { echo "  FAIL: $rows rows ran, 46 or more are here"; fails=$((fails + 1)); }

echo ""
if [ "$fails" -ne 0 ]; then echo "FAIL: agnos_name_lookup — $fails row(s) of $rows failed"; exit 1; fi
echo "PASS: agnos_name_lookup — $rows rows: a name is looked up on agnos (the fake kernel; no real boot)"
