#!/bin/sh
# scripts/verify-store.sh — does every RELEASED slot of the install store equal its tag?
#
# v6.6.4. `~/.cyrius/versions/<v>` is what a consumer pin MEANS. Four writers keyed that
# slot on the working-tree VERSION with no notion of "released" (install.sh --refresh-only,
# `cyrius pulsar`, `cyrius lsp`, and the CLAUDE.md hand-copy recipe), so a slot could go
# stale in BOTH directions and nothing would notice:
#   - in-progress content under a released name (the installed "6.6.2" stdlib was 6.6.3's,
#     byte for byte; "6.6.1" carried three 6.6.2 files);
#   - pre-fix content under a re-cut tag (the "6.6.3" cross-compilers were built from the
#     bump commit — the tag's direct parent — and carried the very defect the tag fixed).
# `deps --verify` cannot see either: it trusts the slot. This script trusts the TAG.
#
# For each versions/<v> whose tag exists in this repo:
#   lib/    every file compared byte-for-byte against `git show <v>:lib/<rel>`, both ways
#   bin/    the TRACKED binaries (build/cycc, build/cycc-native-aarch64 when tracked at <v>,
#           and bin/asm = the tag's bootstrap/asm) compared against the tag, and a slot with no
#           bin/cycc is BAD (6.8.4); bin/cybs REBUILT
#           from the tag (its seed assembling its bootstrap/cybs.cyr — deterministic, ms) and
#           compared; every other installed bin is judged by SOURCE_COMMIT and NAMED as such
#   scripts/cyriusly   the shell twin (6.7.3, the cyriusly cmdtools CWD-script bug — what the compiled cyriusly's `cmdtools`
#           runs) compared against the tag's; MISSING from a slot at or above 6.7.3 is BAD
#   [release] scripts, the cyrius-init templates and dlopen-helper.c (6.8.4)   each one that the slot
#           has, compared against the tag's
#   SOURCE_COMMIT   (written by install.sh since 6.6.4) must be the tag's commit and clean
# Untagged slots (an in-flight bump) are reported, not judged.
#
# ANOTHER MACHINE'S SLOT (6.8.4). The tag tracks x86_64 Linux programs, and an install on another machine unpacked that
# machine's archive. When bin/cycc is an ELF for another processor, or a Mach-O, the programs are named and not judged;
# lib/, the shell twin, the other plain files and the stamp are judged as in any slot; and --restore refuses. Through 6.8.3
# the report called such a slot BAD, and --restore wrote the x86_64 cycc and cross-bins over its programs and said OK.
# Everything else in bin/cycc (a damaged file, a text file, none) is judged, and so is a slot that has an x86_64 Linux program beside a
# foreign bin/cycc: it is an x86_64 slot with a wrong file in it. Where bin/cycc is damaged or gone, --restore looks at the
# programs beside it, and refuses when they are another machine's. CHANGELOG [6.8.4]
#
# Exit: 0 every judged slot is the tag's, or the slot was restored · 1 a slot is BAD, or a restore failed · 2 usage, or a
# refusal · 3 nothing was judged. It was the NUMBER of BAD slots, so two of them read as a refusal and three as 3 (6.8.4).
#   sh scripts/verify-store.sh                 # report; exit 1 on any mismatch
#   sh scripts/verify-store.sh --restore 6.6.2 # rewrite lib/, tracked bins and plain files of that slot
#                                               #   from the tag, re-assemble its cybs, and
#                                               #   rebuild every other [release] program in it
#                                               #   from the tag's sources with the tag's cycc
# CYRIUS_HOME overrides the store (default $HOME/.cyrius). --restore never touches a slot
# whose tag does not exist, or whose programs are another machine's, and prints every file it changes.
# It stamps the slot as the tag's when all of that worked. A file it could not write, and a program it could not rebuild
# here, are named; then the slot keeps its SOURCE_COMMIT, and the exit code is 1. CHANGELOG [6.8.4]
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
# 6.7.9 — it rebuilds a tag's cross-bins to compare with the store, and --restore installs them:
# an inherited CYRIUS_BOUNDS / CYRIUS_POISON would report drift, or restore bounds-checked /
# poison-mode compilers
# (gate row E4, tests/gates/frontend/bounds_mode_checked.sh). CHANGELOG [6.7.9]
# 6.7.10 — CYRIUS_COVERAGE too: an inherited execution-coverage mode would instrument (or, with no
# CYRIUS_COVERAGE_FILE, refuse) every compile below. CHANGELOG [6.7.10]
# 6.7.20 — CYRIUS_DCE and CYRIUS_PIE too, the two other compile() modes that change what cycc
# emits: an inherited one built a compacted / position-independent compiler. CHANGELOG [6.7.20]
# 6.8.8 — CYRIUS_RELEASE too: an inherited 0 builds src/main.cyr plain, over its `#release`. CHANGELOG [6.8.8]
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_RELEASE
STORE="${CYRIUS_HOME:-$HOME/.cyrius}"
MODE=report; RESTORE_V=""
[ "${1:-}" = "--restore" ] && { MODE=restore; RESTORE_V="${2:-}"; [ -n "$RESTORE_V" ] || { echo "usage: $0 --restore <version>" >&2; exit 2; }; }
command -v git >/dev/null 2>&1 || { echo "error: git is required" >&2; exit 2; }
[ -d "$STORE/versions" ] || { echo "error: no store at $STORE" >&2; exit 2; }

bad=0; slots=0; judged=0
# one private work dir for the whole run (the tag-built cybs and seed per slot, the restore tree)
WK=$(mktemp -d) && [ -d "$WK" ] || { echo "error: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 2; }
trap 'rm -rf "$WK"' EXIT

# tracked bins per tag: whatever build/* the tag tracks, minus nothing (all are executables)
_tag_tracked_bins() { git ls-tree --name-only "refs/tags/$1" build/ 2>/dev/null | sed 's|^build/||'; }
# One [release] list of the TAG, `bins`, `cross_bins` or `scripts` (its own cyrius.cyml; the tree's when the tag has none).
_tag_release() {   # _tag_release <key> <version>
    { git show "refs/tags/$2:cyrius.cyml" 2>/dev/null || cat cyrius.cyml; } \
      | awk -v k="$1" '/^\[release\]/{f=1;next} /^\[/{f=0} f && $1==k {gsub(/.*=|\[|\]|"|,/," "); print}'
}
# Is the tracked program $1 one that every install of tag $v has? `bins` are (bin/cycc); of the `cross_bins`,
# cycc-native-aarch64 is in no archive, and build/ has files that never ship.
_always_shipped() { case " $(_tag_release bins "$v" | tr '\n' ' ') " in *" $1 "*) return 0 ;; esac; return 1; }
# 6.6.20: cybs is NOT tracked, but it is DETERMINISTIC from the tag — the tag's seed
# (bootstrap/asm) assembling the tag's bootstrap/cybs.cyr, bootstrap.sh's recipe — so it is
# rebuilt and compared instead of trusted. Until 6.6.20 `--refresh-only` copied whatever
# gitignored build/cybs sat in the clone: 16 tagged slots, each stamped tree-matches-tag: yes,
# plus the in-flight 6.6.20, held a June binary that cannot compile src/main.cyr, and this
# script reported them OK.
# $1 = version, $2 = out. 0 = built · 2 = cannot judge here (not at the tag, or this host
# cannot run the x86-64 Linux seed) · 1 = the tag's seed failed on its own source.
# 6.8.4: whether the host can run it is asked by starting it, as scripts/install.sh asks (the same words); `uname` was
# asked, and a machine with an x86_64 emulator judged no cybs. An x86_64 Linux host that cannot start it is a failure.
_seed_starts() {   # _seed_starts <the seed>
    [ -f "$1" ] || return 0
    chmod +x "$1" 2>/dev/null || true
    [ "$("$1" < /dev/null 2>/dev/null | od -An -tx1 -N4 | tr -d ' \n')" = 7f454c46 ]
}
_tag_cybs() {
    _cybs_why="the tag's seed did not assemble the tag's bootstrap/cybs.cyr"
    git cat-file -e "refs/tags/$1:bootstrap/cybs.cyr" 2>/dev/null && git cat-file -e "refs/tags/$1:bootstrap/asm" 2>/dev/null || return 2
    git show "refs/tags/$1:bootstrap/asm" > "$WK/seed" || return 1
    _seed_starts "$WK/seed" || {
        [ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] || return 2
        _cybs_why="the tag's seed does not start here: $( ( "$WK/seed" < /dev/null > /dev/null ) 2>&1 | tail -1 ); is TMPDIR on a file system mounted noexec?"
        return 1
    }
    git show "refs/tags/$1:bootstrap/cybs.cyr" | "$WK/seed" > "$2" 2>/dev/null && [ -s "$2" ] || return 1
    chmod +x "$2"
}
# 6.7.3 (the cyriusly cmdtools CWD-script bug): every store writer ships the shell twin to <slot>/scripts/cyriusly from this
# release on; a slot below it never had one and is not judged for it. 0 when $1 >= the floor.
_TWIN_SINCE=6.7.3
_twin_shipped() { [ "$(printf '%s\n%s\n' "$1" "$_TWIN_SINCE" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" = "$_TWIN_SINCE" ]; }

# The plain files that every installer copies from the tag beside lib/ and the shell twin: "<path in the slot>:<at the tag>".
# Nothing named them, and the stamp was all that vouched for them, as for the untracked programs. CHANGELOG [6.8.4]
_tag_copies() {   # _tag_copies <version>
    for _cs in $(_tag_release scripts "$1"); do
        for _cd in scripts/shims scripts; do   # the order of scripts/install.sh
            git cat-file -e "refs/tags/$1:$_cd/$_cs" 2>/dev/null && { echo "bin/$_cs:$_cd/$_cs"; break; }
        done
    done
    git ls-tree -r --name-only "refs/tags/$1" programs/cyrius-init-templates/ 2>/dev/null | sed 's|.*|&:&|'
    git cat-file -e "refs/tags/$1:programs/dlopen-helper.c" 2>/dev/null && echo "bin/dlopen-helper.c:programs/dlopen-helper.c"
}

# What program image the file $1 is: "an x86_64 ELF", "a riscv64 ELF", "a Mach-O" ..., nothing when it is none.
_image() {
    _ih=$(od -An -tx1 -N20 "$1" 2>/dev/null | tr -d ' \n')
    case "$_ih" in
        7f454c46*) ;;
        cffaedfe*) echo "a Mach-O"; return ;;
        *) return ;;
    esac
    _im=$(printf '%s' "$_ih" | cut -c37-40)   # e_machine, bytes 18 and 19
    case "$_im" in
        3e00) echo "an x86_64 ELF" ;;
        b700) echo "an aarch64 ELF" ;;
        f300) echo "a riscv64 ELF" ;;
        ????) echo "an ELF for machine 0x$(printf '%s' "$_im" | cut -c3-4)$(printf '%s' "$_im" | cut -c1-2)" ;;
    esac
}
# What the programs of slot $1 are when they are another machine's (see the header), nothing when they are judged here.
_foreign_programs() {
    _fp=$(_image "$1/bin/cycc")
    case "$_fp" in ""|"an x86_64 ELF") return ;; esac
    for _ff in "$1"/bin/*; do [ "$(_image "$_ff")" = "an x86_64 ELF" ] && return; done
    echo "$_fp"
}

# The same for a slot whose bin/cycc is no program image, which says nothing of the machine: the first program beside it
# that is another machine's, as "bin/<name> is a riscv64 ELF". Nothing when an x86_64 Linux program is there, or none is.
_foreign_beside() {
    [ -z "$(_image "$1/bin/cycc")" ] || return 0
    _fb=""
    for _ff in "$1"/bin/*; do
        _fi=$(_image "$_ff")
        case "$_fi" in "") ;; "an x86_64 ELF") return 0 ;; *) [ -n "$_fb" ] || _fb="bin/${_ff##*/} is $_fi" ;; esac
    done
    echo "$_fb"
}

# The tracked programs, the seed and cybs of slot $slot against tag $v: counts in n_bin_bad, sets cybs_judged.
_judge_bins() {
    # tracked bins
    for b in $(_tag_tracked_bins "$v"); do
        if [ ! -f "$slot/bin/$b" ]; then
            # A slot with no compiler was OK, and --restore left it without one. CHANGELOG [6.8.4]
            if _always_shipped "$b"; then n_missing=$((n_missing+1)); [ "$MODE" = report ] && printf '    MISSING   bin/%s (tracked at the tag)\n' "$b"; fi
            continue
        fi
        if ! git show "refs/tags/$v:build/$b" | cmp -s - "$slot/bin/$b"; then n_bin_bad=$((n_bin_bad+1)); [ "$MODE" = report ] && printf '    DIFFERS   bin/%s (tracked at the tag)\n' "$b"; fi
    done
    # the seed, installed as bin/asm — tracked at the tag as bootstrap/asm
    if [ -f "$slot/bin/asm" ] && git cat-file -e "refs/tags/$v:bootstrap/asm" 2>/dev/null; then
        if ! git show "refs/tags/$v:bootstrap/asm" | cmp -s - "$slot/bin/asm"; then n_bin_bad=$((n_bin_bad+1)); [ "$MODE" = report ] && printf '    DIFFERS   bin/asm (tracked at the tag as bootstrap/asm)\n'; fi
    fi
    # cybs — rebuilt from the tag and compared (see _tag_cybs)
    if [ -f "$slot/bin/cybs" ]; then
        _tag_cybs "$v" "$WK/cybs"; crc=$?
        if [ "$crc" -eq 0 ]; then
            cybs_judged=1
            if ! cmp -s "$WK/cybs" "$slot/bin/cybs"; then n_bin_bad=$((n_bin_bad+1)); [ "$MODE" = report ] && printf '    DIFFERS   bin/cybs (rebuilt from the tag: its bootstrap/asm assembling its bootstrap/cybs.cyr)\n'; fi
        elif [ "$crc" -eq 1 ]; then
            cybs_judged=1; n_bin_bad=$((n_bin_bad+1)); printf '    FAIL      bin/cybs: %s\n' "$_cybs_why"
        fi
    fi
}

verify_slot() {   # $1 = version
    v=$1; slot="$STORE/versions/$v"; slots=$((slots+1))
    if ! git rev-parse -q --verify "refs/tags/$v" >/dev/null 2>&1; then
        printf '  %-8s untagged (in flight) — not judged\n' "$v"; return 0
    fi
    judged=$((judged+1)); n_lib=0; n_bad=0; n_missing=0; n_extra=0; n_bin_bad=0
    cybs_judged=0; bins_word="verified bins ok"
    foreign=$(_foreign_programs "$slot")
    # lib: every file at the tag must be in the slot and identical; every slot file must be at the tag
    for rel in $(git ls-tree -r --name-only "refs/tags/$v" lib/ 2>/dev/null | grep '\.cyr$'); do
        n_lib=$((n_lib+1)); f="$slot/${rel}"
        if [ ! -f "$f" ]; then n_missing=$((n_missing+1)); [ "$MODE" = report ] && printf '    MISSING   %s\n' "$rel"; continue; fi
        if ! git show "refs/tags/$v:$rel" | cmp -s - "$f"; then n_bad=$((n_bad+1)); [ "$MODE" = report ] && printf '    DIFFERS   %s\n' "$rel"; fi
    done
    for f in $(find "$slot/lib" -type f -name '*.cyr' 2>/dev/null); do
        rel="lib/${f#$slot/lib/}"
        git cat-file -e "refs/tags/$v:$rel" 2>/dev/null || { n_extra=$((n_extra+1)); [ "$MODE" = report ] && printf '    NOT-AT-TAG %s\n' "$rel"; }
    done
    if [ -n "$foreign" ]; then bins_word="no program judged"; else _judge_bins; fi
    # the shell twin (6.7.3, the cyriusly cmdtools CWD-script bug) — what the compiled cyriusly's `cmdtools` runs
    if git cat-file -e "refs/tags/$v:scripts/cyriusly" 2>/dev/null; then
        if [ -f "$slot/scripts/cyriusly" ]; then
            if ! git show "refs/tags/$v:scripts/cyriusly" | cmp -s - "$slot/scripts/cyriusly"; then n_bin_bad=$((n_bin_bad+1)); [ "$MODE" = report ] && printf '    DIFFERS   scripts/cyriusly (the shell twin, tracked at the tag)\n'; fi
        elif _twin_shipped "$v"; then
            n_missing=$((n_missing+1)); [ "$MODE" = report ] && printf '    MISSING   scripts/cyriusly (every writer ships the shell twin since %s)\n' "$_TWIN_SINCE"
        fi
    fi
    for cp_ in $(_tag_copies "$v"); do
        [ -f "$slot/${cp_%%:*}" ] || continue
        if ! git show "refs/tags/$v:${cp_#*:}" | cmp -s - "$slot/${cp_%%:*}"; then n_bin_bad=$((n_bin_bad+1)); [ "$MODE" = report ] && printf '    DIFFERS   %s (tracked at the tag as %s)\n' "${cp_%%:*}" "${cp_#*:}"; fi
    done
    # provenance stamp. The slot is the release when its inputs equal the tag's — the stamp's
    # `tree-matches-tag: yes` says exactly that even when the writing COMMIT is not the tag's
    # (version-bump writes at the pre-bump HEAD; the tag lands later; a post-tag reconcile
    # may run with a docs file edited). Only a stamp that says the inputs had DRIFTED
    # (tree-matches-tag: no, or a dirty guarded tree) marks a content-identical slot suspect
    # — that is the shape the untracked cross-bins can hide behind.
    stamp="?"; tagc="$(git rev-list -n1 "refs/tags/$v" 2>/dev/null)"; stamp_bad=0
    if [ -f "$slot/SOURCE_COMMIT" ]; then
        sc="$(head -1 "$slot/SOURCE_COMMIT")"; tm="$(sed -n 's/^tree-matches-tag: //p' "$slot/SOURCE_COMMIT")"
        case "$sc" in
            "$tagc")       stamp="tag-commit" ;;
            "$tagc dirty") stamp="tag-commit+DIRTY-inputs"; stamp_bad=1 ;;
            *)             stamp="commit ${sc%% *}"; [ "$tm" = "yes" ] && stamp="$stamp (inputs == tag)" || { stamp="$stamp (inputs DRIFTED)"; stamp_bad=1; } ;;
        esac
    else
        stamp="none (install.sh --refresh-only writes one, since 6.6.4)"
    fi
    # every installed bin NOT verified above, by name — bins as well as cross-bins. This line
    # used to name the cross-bins only, so 15 untracked `bins` (cybs among them) were neither
    # checked nor mentioned and an OK read as if they had been. CHANGELOG [6.6.20]
    cross_note=""; why="untracked, judged by the stamp only"
    [ -z "$foreign" ] || why="no x86_64 Linux programs: bin/cycc is $foreign"
    for cb in $(_tag_release bins "$v") $(_tag_release cross_bins "$v"); do
        [ -f "$slot/bin/$cb" ] || continue
        [ -z "$foreign" ] && git cat-file -e "refs/tags/$v:build/$cb" 2>/dev/null && continue   # tracked at the tag: verified above
        [ "$cb" = cybs ] && [ "$cybs_judged" = 1 ] && continue              # rebuilt + compared above
        cross_note="$cross_note $cb"
    done
    total_bad=$((n_bad+n_missing+n_extra+n_bin_bad+stamp_bad))
    if [ "$total_bad" -eq 0 ]; then
        printf '  %-8s OK   lib %d/%d · %s · stamp %s' "$v" "$n_lib" "$n_lib" "$bins_word" "$stamp"
    else
        printf '  %-8s BAD  lib differs %d, missing %d, not-at-tag %d · bins differ %d · stamp %s' "$v" "$n_bad" "$n_missing" "$n_extra" "$n_bin_bad" "$stamp"
        bad=$((bad+1))
    fi
    [ -n "$cross_note" ] && printf ' · NOT verified (%s):%s' "$why" "$cross_note"
    printf '\n'
    return 0
}

# What a restore could not do: named, and the slot is neither stamped nor OK.
_miss() { echo "  $1" >&2; bad=$((bad+1)); }
# Put the file $1 into the slot as $2, mode $3, through a temporary beside it and a rename; $4 is said when it is there and
# only then. `restored` was said after a write that had failed, and the slot stamped. CHANGELOG [6.8.4]
_slot_put() {
    _sp="$slot/$2"; _sn="${_sp%/*}/.${_sp##*/}.new"
    if mkdir -p "${_sp%/*}" && cp "$1" "$_sn" && chmod "$3" "$_sn" && mv -f "$_sn" "$_sp" && cmp -s "$1" "$_sp"; then
        echo "  $4"; changed=$((changed+1)); return 0
    fi
    rm -f "$_sn" 2>/dev/null
    _miss "FAIL: could not write $2"
}
# The file $1 of the tag, as $2 of the slot when it is not that already; $3 and $4 as above.
_slot_from_tag() {
    git show "refs/tags/$v:$1" > "$WK/file" || { _miss "FAIL: could not read $1 at the tag"; return; }
    cmp -s "$WK/file" "$slot/$2" || _slot_put "$WK/file" "$2" "$3" "$4"
}

restore_slot() {   # $1 = version
    v=$1; slot="$STORE/versions/$v"
    git rev-parse -q --verify "refs/tags/$v" >/dev/null 2>&1 || { echo "error: no tag $v — refusing to restore" >&2; exit 2; }
    [ -d "$slot" ] || { echo "error: no slot $slot" >&2; exit 2; }
    foreign=$(_foreign_programs "$slot"); fwhy="bin/cycc is $foreign"
    # The report calls a slot with a damaged bin/cycc BAD, and this would have made it an x86_64 one, OK from then on.
    [ -n "$foreign" ] || { foreign=$(_foreign_beside "$slot"); fwhy="$foreign, and bin/cycc is no program"; }
    if [ -n "$foreign" ]; then
        echo "error: the programs of $slot are no x86_64 Linux ones ($fwhy), and --restore writes only those: refusing to restore, nothing was changed. On the machine they are for: cyriusly install $v" >&2
        exit 2
    fi
    echo "restoring $slot from tag $v"
    changed=0
    for rel in $(git ls-tree -r --name-only "refs/tags/$v" lib/ 2>/dev/null | grep '\.cyr$'); do
        _slot_from_tag "$rel" "$rel" 644 "restored $rel"
    done
    for f in $(find "$slot/lib" -type f -name '*.cyr' 2>/dev/null); do
        rel="lib/${f#$slot/lib/}"
        git cat-file -e "refs/tags/$v:$rel" 2>/dev/null && continue
        if rm -f "$f"; then echo "  removed  $rel (not at the tag)"; changed=$((changed+1))
        else _miss "FAIL: could not remove $rel (not at the tag)"; fi
    done
    for b in $(_tag_tracked_bins "$v"); do
        [ -f "$slot/bin/$b" ] || _always_shipped "$b" || continue
        _slot_from_tag "build/$b" "bin/$b" 755 "restored bin/$b"
    done
    # the seed (bin/asm) — tracked at the tag as bootstrap/asm
    if [ -f "$slot/bin/asm" ] && git cat-file -e "refs/tags/$v:bootstrap/asm" 2>/dev/null; then
        _slot_from_tag bootstrap/asm bin/asm 755 "restored bin/asm (the tag's bootstrap/asm)"
    fi
    # cybs: re-assembled from the tag (6.6.20 — see _tag_cybs); a host that cannot run the
    # seed says so rather than leaving the slot's cybs in place unremarked
    if [ -f "$slot/bin/cybs" ]; then
        _tag_cybs "$v" "$WK/cybs"; crc=$?
        if [ "$crc" -eq 0 ]; then
            cmp -s "$WK/cybs" "$slot/bin/cybs" \
                || _slot_put "$WK/cybs" bin/cybs 755 "rebuilt  bin/cybs from the tag's bootstrap/cybs.cyr with the tag's seed"
        elif [ "$crc" -eq 2 ]; then
            _miss "skip bin/cybs (cannot rebuild it here: not at the tag, or this host cannot run the x86-64 Linux seed)"
        else
            _miss "FAIL: could not re-assemble cybs from the tag: $_cybs_why"
        fi
    fi
    # the shell twin (6.7.3, the cyriusly cmdtools CWD-script bug): written when it differs, or when it is missing from a slot
    # at or above the release that started shipping it
    if git cat-file -e "refs/tags/$v:scripts/cyriusly" 2>/dev/null && { [ -f "$slot/scripts/cyriusly" ] || _twin_shipped "$v"; }; then
        _slot_from_tag scripts/cyriusly scripts/cyriusly 755 "restored scripts/cyriusly (the shell twin)"
    fi
    for cp_ in $(_tag_copies "$v"); do
        [ -f "$slot/${cp_%%:*}" ] || continue
        case "$cp_" in bin/*.c:* | programs/*) cm=644 ;; *) cm=755 ;; esac
        _slot_from_tag "${cp_#*:}" "${cp_%%:*}" "$cm" "restored ${cp_%%:*}"
    done
    # Every other program of the slot that the tag's [release] lists: rebuilt from the tag's sources with the tag's OWN cycc,
    # in a temp tree under the run's CHECKED work dir (v6.6.6: never an unchecked mktemp — an empty T made every
    # "$T/x" below "/x"). CHANGELOG [6.6.6]
    # 6.8.4: the `bins` too. The stamp is all that vouches for them, and it was written over a bin/cyrfmt that nothing had
    # looked at. CHANGELOG [6.8.4]
    T="$WK/restore"; mkdir -p "$T" || { echo "error: cannot create $T" >&2; exit 1; }
    set --
    for d in src lib cbt programs; do git cat-file -e "refs/tags/$v:$d" 2>/dev/null && set -- "$@" "$d"; done
    [ $# -eq 0 ] || git archive "refs/tags/$v" "$@" | tar -x -C "$T"
    git show "refs/tags/$v:build/cycc" > "$T/cycc" 2>/dev/null && chmod +x "$T/cycc"
    # ⚠ Recipes mirror scripts/install.sh's builds EXACTLY — cycc_win is the PE32+
    # compiler that runs ON Windows (CYRIUS_TARGET_WIN=1), not an x86 cross compiler; the
    # first cut of this script rebuilt it as an ELF and had to be re-run. The CLI is built with CYRIUS_DCE=1 where the tag's
    # install.sh does that (6.7.20 and later). A cross-bin with a source of another name needs its line here.
    for b in $(_tag_release bins "$v") $(_tag_release cross_bins "$v"); do
        [ -f "$slot/bin/$b" ] || continue
        [ "$b" != cybs ] || continue                                                # rebuilt above
        git cat-file -e "refs/tags/$v:build/$b" 2>/dev/null && continue             # tracked at the tag: restored above
        benv=""
        case "$b" in
            cyrius)
                srcf=cbt/cyrius.cyr
                if git show "refs/tags/$v:scripts/install.sh" 2>/dev/null | grep -qF 'CYRIUS_DCE=1 ./build/cycc'; then benv="CYRIUS_DCE=1"; fi ;;
            cycc_aarch64) srcf=src/main_aarch64.cyr ;;
            cycc_win)     srcf=src/main_win.cyr; benv="CYRIUS_TARGET_WIN=1" ;;
            cycc_cx)      srcf=src/main_cx.cyr ;;
            cycc_riscv64) srcf=src/main_riscv64.cyr ;;
            *)            srcf="programs/$b.cyr" ;;
        esac
        [ -f "$T/$srcf" ] || { _miss "skip bin/$b (cannot rebuild it: no $srcf at the tag)"; continue; }
        if ( cd "$T" && env $benv ./cycc < "$srcf" > "$T/program" 2>/dev/null ) && [ -s "$T/program" ]; then
            cmp -s "$T/program" "$slot/bin/$b" \
                || _slot_put "$T/program" "bin/$b" 755 "rebuilt  bin/$b from the tag's $srcf with the tag's cycc${benv:+ ($benv)}"
        else
            _miss "FAIL: could not rebuild $b from the tag"
        fi
    done
    # The stamp is all that vouches for what is not tracked, so a restore that left anything as it was writes none: it said
    # `inputs == tag` over the old file, and the next report called the slot OK. CHANGELOG [6.8.4]
    if [ "$bad" -eq 0 ]; then
        printf '%s\ntree-matches-tag: yes\n' "$(git rev-list -n1 "refs/tags/$v")" > "$WK/stamp"
        if cp "$WK/stamp" "$slot/SOURCE_COMMIT"; then echo "  stamped SOURCE_COMMIT = tag commit"
        else _miss "FAIL: could not write SOURCE_COMMIT: the slot is NOT stamped"; fi
    else
        echo "  NOT stamped: what is named above is not the tag's, or nothing here can say that it is; SOURCE_COMMIT is as it was" >&2
    fi
    echo "restore $v: $changed file(s) changed"
}

if [ "$MODE" = restore ]; then
    restore_slot "$RESTORE_V"
    echo "--- verify after restore ---"
    verify_slot "$RESTORE_V"
    [ "$bad" -eq 0 ] || exit 1; exit 0
fi

echo "verify-store: $STORE (tags from $ROOT)"
for d in "$STORE"/versions/*; do
    [ -d "$d" ] || continue
    verify_slot "$(basename "$d")"
done
echo "verify-store: $slots slot(s), $judged tagged, $bad BAD"
if [ "$slots" -gt 0 ] && [ "$judged" -eq 0 ]; then
    echo "verify-store: NOTHING was judged — this clone has no tags for any slot (git fetch --tags); a green here is vacuous" >&2
    exit 3
fi
[ "$bad" -eq 0 ] || exit 1; exit 0
