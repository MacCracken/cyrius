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
#   SOURCE_COMMIT   (written by install.sh since 6.6.4) must be the tag's commit and clean
# Untagged slots (an in-flight bump) are reported, not judged.
#
# ANOTHER MACHINE'S SLOT (6.8.4). The tag tracks x86_64 Linux programs, and an install on another machine unpacked that
# machine's archive. When bin/cycc is an ELF for another processor, or a Mach-O, the programs are named and not judged;
# lib/, the shell twin and the stamp are judged as in any slot; and --restore refuses. Through 6.8.3 the report called
# such a slot BAD, and --restore wrote the x86_64 cycc and cross-bins over its programs and said OK. Everything else in
# bin/cycc (a damaged file, a text file, none) is judged, and so is a slot that has an x86_64 Linux program beside a
# foreign bin/cycc: it is an x86_64 slot with a wrong file in it. Where bin/cycc is damaged or gone, --restore looks at the
# programs beside it, and refuses when they are another machine's. CHANGELOG [6.8.4]
#
# Exit: 0 every judged slot is the tag's, or the slot was restored · 1 a slot is BAD, or a restore failed · 2 usage, or a
# refusal · 3 nothing was judged. It was the NUMBER of BAD slots, so two of them read as a refusal and three as 3 (6.8.4).
#   sh scripts/verify-store.sh                 # report; exit 1 on any mismatch
#   sh scripts/verify-store.sh --restore 6.6.2 # rewrite lib/ + tracked bins (+ the twin) of that slot
#                                               #   from the tag, re-assemble its cybs, and
#                                               #   rebuild its cross-bins from the tag's
#                                               #   sources with the tag's cycc
# CYRIUS_HOME overrides the store (default $HOME/.cyrius). --restore never touches a slot
# whose tag does not exist, or whose programs are another machine's, and prints every file it changes.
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
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE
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
_cross_bins() { awk '/^\[release\]/{f=1;next} /^\[/{f=0} f && /^cross_bins/ {gsub(/.*=|\[|\]|"|,/," "); print}' cyrius.cyml; }
# One [release] list of the TAG, `bins` or `cross_bins` (its own cyrius.cyml; the tree's when the tag has none).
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
    git cat-file -e "refs/tags/$1:bootstrap/cybs.cyr" 2>/dev/null && git cat-file -e "refs/tags/$1:bootstrap/asm" 2>/dev/null || return 2
    git show "refs/tags/$1:bootstrap/asm" > "$WK/seed" || return 1
    _seed_starts "$WK/seed" || { [ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] && return 1; return 2; }
    git show "refs/tags/$1:bootstrap/cybs.cyr" | "$WK/seed" > "$2" 2>/dev/null && [ -s "$2" ] || return 1
    chmod +x "$2"
}
# 6.7.3 (the cyriusly cmdtools CWD-script bug): every store writer ships the shell twin to <slot>/scripts/cyriusly from this
# release on; a slot below it never had one and is not judged for it. 0 when $1 >= the floor.
_TWIN_SINCE=6.7.3
_twin_shipped() { [ "$(printf '%s\n%s\n' "$1" "$_TWIN_SINCE" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" = "$_TWIN_SINCE" ]; }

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
            cybs_judged=1; n_bin_bad=$((n_bin_bad+1)); printf '    FAIL      bin/cybs: the tag'"'"'s seed did not assemble the tag'"'"'s bootstrap/cybs.cyr\n'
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
        f="$slot/$rel"; mkdir -p "$(dirname "$f")"
        if [ ! -f "$f" ] || ! git show "refs/tags/$v:$rel" | cmp -s - "$f"; then
            git show "refs/tags/$v:$rel" > "$f.new" && mv -f "$f.new" "$f"; echo "  restored $rel"; changed=$((changed+1))
        fi
    done
    for f in $(find "$slot/lib" -type f -name '*.cyr' 2>/dev/null); do
        rel="lib/${f#$slot/lib/}"
        git cat-file -e "refs/tags/$v:$rel" 2>/dev/null || { rm -f "$f"; echo "  removed  $rel (not at the tag)"; changed=$((changed+1)); }
    done
    for b in $(_tag_tracked_bins "$v"); do
        [ -f "$slot/bin/$b" ] || _always_shipped "$b" || continue
        if ! git show "refs/tags/$v:build/$b" | cmp -s - "$slot/bin/$b"; then
            mkdir -p "$slot/bin"
            git show "refs/tags/$v:build/$b" > "$slot/bin/.$b.new" && chmod +x "$slot/bin/.$b.new" && mv -f "$slot/bin/.$b.new" "$slot/bin/$b"
            echo "  restored bin/$b"; changed=$((changed+1))
        fi
    done
    # the seed (bin/asm) — tracked at the tag as bootstrap/asm
    if [ -f "$slot/bin/asm" ] && git cat-file -e "refs/tags/$v:bootstrap/asm" 2>/dev/null \
       && ! git show "refs/tags/$v:bootstrap/asm" | cmp -s - "$slot/bin/asm"; then
        git show "refs/tags/$v:bootstrap/asm" > "$slot/bin/.asm.new" && chmod +x "$slot/bin/.asm.new" && mv -f "$slot/bin/.asm.new" "$slot/bin/asm"
        echo "  restored bin/asm (the tag's bootstrap/asm)"; changed=$((changed+1))
    fi
    # cybs: re-assembled from the tag (6.6.20 — see _tag_cybs); a host that cannot run the
    # seed says so rather than leaving the slot's cybs in place unremarked
    if [ -f "$slot/bin/cybs" ]; then
        _tag_cybs "$v" "$WK/cybs"; crc=$?
        if [ "$crc" -eq 0 ]; then
            if ! cmp -s "$WK/cybs" "$slot/bin/cybs"; then
                cp "$WK/cybs" "$slot/bin/.cybs.new" && chmod +x "$slot/bin/.cybs.new" && mv -f "$slot/bin/.cybs.new" "$slot/bin/cybs"
                echo "  rebuilt  bin/cybs from the tag's bootstrap/cybs.cyr with the tag's seed"; changed=$((changed+1))
            fi
        elif [ "$crc" -eq 2 ]; then
            echo "  skip bin/cybs (cannot rebuild it here: not at the tag, or this host cannot run the x86-64 Linux seed)"
        else
            echo "  FAIL: could not re-assemble cybs from the tag" >&2; bad=$((bad+1))
        fi
    fi
    # the shell twin (6.7.3, the cyriusly cmdtools CWD-script bug): written when it differs, or when it is missing from a slot
    # at or above the release that started shipping it
    if git cat-file -e "refs/tags/$v:scripts/cyriusly" 2>/dev/null && { [ -f "$slot/scripts/cyriusly" ] || _twin_shipped "$v"; }; then
        if [ ! -f "$slot/scripts/cyriusly" ] || ! git show "refs/tags/$v:scripts/cyriusly" | cmp -s - "$slot/scripts/cyriusly"; then
            mkdir -p "$slot/scripts" && git show "refs/tags/$v:scripts/cyriusly" > "$slot/scripts/.cyriusly.new" \
                && chmod 755 "$slot/scripts/.cyriusly.new" && mv -f "$slot/scripts/.cyriusly.new" "$slot/scripts/cyriusly" \
                && { echo "  restored scripts/cyriusly (the shell twin)"; changed=$((changed+1)); } \
                || { rm -f "$slot/scripts/.cyriusly.new"; echo "  FAIL: could not restore scripts/cyriusly from the tag" >&2; bad=$((bad+1)); }
        fi
    fi
    # cross-bins: rebuild from the tag's sources with the tag's OWN cycc, in a temp tree under
    # the run's CHECKED work dir (v6.6.6: never an unchecked mktemp — an empty T made every
    # "$T/x" below "/x"). CHANGELOG [6.6.6]
    T="$WK/restore"; mkdir -p "$T" || { echo "error: cannot create $T" >&2; exit 1; }
    git archive "refs/tags/$v" src lib | tar -x -C "$T"
    git show "refs/tags/$v:build/cycc" > "$T/cycc" && chmod +x "$T/cycc"
    # ⚠ Recipes mirror scripts/install.sh's cross-bin build EXACTLY — cycc_win is the PE32+
    # compiler that runs ON Windows (CYRIUS_TARGET_WIN=1), not an x86 cross compiler; the
    # first cut of this script rebuilt it as an ELF and had to be re-run. cycc-native-aarch64
    # is TRACKED at every tag and is restored by the tracked-bin loop above.
    for cb in $(_cross_bins); do
        [ -f "$slot/bin/$cb" ] || continue
        cenv=""
        case "$cb" in
            cycc_aarch64) srcf=src/main_aarch64.cyr ;;
            cycc_win)     srcf=src/main_win.cyr; cenv="CYRIUS_TARGET_WIN=1" ;;
            cycc_cx)      srcf=src/main_cx.cyr ;;
            cycc_riscv64) srcf=src/main_riscv64.cyr ;;
            cycc-native-aarch64) continue ;;   # tracked at the tag — handled above
            *) echo "  skip bin/$cb (no source mapping — add it here, mirroring scripts/install.sh)"; continue ;;
        esac
        [ -f "$T/$srcf" ] || { echo "  skip bin/$cb ($srcf not at the tag)"; continue; }
        if ( cd "$T" && env $cenv ./cycc < "$srcf" > "$T/$cb" 2>/dev/null ) && [ -s "$T/$cb" ]; then
            if ! cmp -s "$T/$cb" "$slot/bin/$cb"; then
                cp "$T/$cb" "$slot/bin/.$cb.new" && chmod +x "$slot/bin/.$cb.new" && mv -f "$slot/bin/.$cb.new" "$slot/bin/$cb"
                echo "  rebuilt  bin/$cb from the tag's $srcf with the tag's cycc${cenv:+ ($cenv)}"; changed=$((changed+1))
            fi
        else
            echo "  FAIL: could not rebuild $cb from the tag" >&2; bad=$((bad+1))
        fi
    done
    # The stamp is all that vouches for a cross-bin, so a restore that could not rebuild one writes none: it said `inputs ==
    # tag` over the old file, and the next report called the slot OK. CHANGELOG [6.8.4]
    if [ "$bad" -eq 0 ]; then
        printf '%s\ntree-matches-tag: yes\n' "$(git rev-list -n1 "refs/tags/$v")" > "$slot/SOURCE_COMMIT"
        echo "  stamped SOURCE_COMMIT = tag commit"
    else
        echo "  NOT stamped: what failed above is not the tag's; SOURCE_COMMIT is as it was" >&2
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
