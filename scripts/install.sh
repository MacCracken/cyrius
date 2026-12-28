#!/bin/sh
# Cyrius installer
# Usage: curl -sSf https://raw.githubusercontent.com/MacCracken/cyrius/main/scripts/install.sh | sh
#
# Installs the Cyrius toolchain to ~/.cyrius/
# Structure:
#   ~/.cyrius/
#     bin/              symlinks to active version (on PATH)
#     versions/0.9.0/   version-specific binaries
#     current           active version file
#
# Environment:
#   CYRIUS_VERSION   install specific version (default: latest)
#   CYRIUS_HOME      install directory (default: ~/.cyrius)

set -e
# 6.7.9 — every build below (a source install's cycc, the cross-bins, the tools) is a self-build
# whose output is INSTALLED: an inherited CYRIUS_BOUNDS / CYRIUS_POISON would install a
# bounds-checked / poison-mode toolchain
# (gate row E4, tests/gates/frontend/bounds_mode_checked.sh). CHANGELOG [6.7.9]
# 6.7.10 — CYRIUS_COVERAGE too: an inherited execution-coverage mode would instrument (or, with no
# CYRIUS_COVERAGE_FILE, refuse) every compile below. CHANGELOG [6.7.10]
# 6.7.20 — CYRIUS_DCE and CYRIUS_PIE too, the two other compile() modes that change what cycc
# emits: an inherited one built a compacted / position-independent compiler. CHANGELOG [6.7.20]
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE

# 6.6.17: whether CYRIUS_HOME was DEFAULTED — then it is the user's store by definition, and
# the --refresh-only released-slot guard treats it as live whether or not it resolves.
_CYRIUS_HOME_DEFAULTED=0
[ -n "${CYRIUS_HOME:-}" ] || _CYRIUS_HOME_DEFAULTED=1
CYRIUS_HOME="${CYRIUS_HOME:-$HOME/.cyrius}"
REPO="MacCracken/cyrius"
VERSION="${CYRIUS_VERSION:-}"
# the release-signing hardening item (v6.2.31): the release Ed25519 public key — the signature trust anchor.
# Canonical copy: keys/cyrius-release.ed25519.pub. install.sh ships from an
# immutable tag — but since 6.6.20 (SEC-07) `cyriusly install <v>` runs the
# installer of max(<v>, its installer floor), so THIS copy verifies OLDER releases
# too: at a key rotation it must keep every key that signed a release it may install.
CYRIUS_RELEASE_PUBKEY="adbde6b11ccf8d86dc760387fa7f4dfbe3942fa318e459fb6e62d1536e254008"
ARCH=$(uname -m)

# v5.4.18: --refresh-only mode. Skips tarball fetch / source bootstrap
# and only re-copies lib/ + bin/ from the CURRENT REPO state into
# ~/.cyrius/versions/$VERSION/. Called by version-bump.sh post-bump so
# the install snapshot never lags the repo after a dep or tool bump.
# Only makes sense when run from within a cyrius repo checkout.
#
# ⛔ v6.6.4 CONTRACT: `versions/<v>` is what a consumer pin MEANS, and once <v> is a
# cut release (its tag exists) the slot must equal the tag. This mode keys its
# destination on the working-tree VERSION file, which between a tag and the next
# bump still names the RELEASED version — so every mid-slot refresh wrote the
# in-progress tree into the released slot (measured: the installed "6.6.2" stdlib
# was byte-for-byte 6.6.3's; "6.6.1" carried three 6.6.2 files). It now REFUSES
# when the version is tagged, the tree has moved past the tag, and the destination
# is live (the slot exists, or the home is $HOME/.cyrius). A throwaway
# CYRIUS_HOME needs no override; CYRIUS_REFRESH_RELEASED=1 forces it. The slot
# also gets a SOURCE_COMMIT stamp so `scripts/verify-store.sh` can tell a slot
# built from commit X apart from the tag without rebuilding anything.
REFRESH_ONLY=0
if [ "${1:-}" = "--refresh-only" ]; then
    REFRESH_ONLY=1
    VERSION="$(tr -d '[:space:]' < VERSION 2>/dev/null)"
    if [ -z "$VERSION" ]; then
        echo "error: --refresh-only must run from a cyrius repo (VERSION file not found)" >&2
        exit 1
    fi
fi

# Parse a single array from cyrius.cyml's [release] table. Outputs
# space-separated entries. Returns empty if key/section missing.
_parse_release_array() {
    local cyml="${CYRIUS_CYML:-cyrius.cyml}"
    [ -f "$cyml" ] || return 0
    awk -v k="$1" '
        /^\[release\]/ { in_r = 1; next }
        in_r && /^\[/ { exit }
        in_r && $1 == k {
            sub(/^[^=]+= \[/, ""); sub(/\].*$/, "")
            gsub(/[",]/, " "); gsub(/ +/, " ")
            sub(/^ +/, ""); sub(/ +$/, ""); print; exit
        }' "$cyml"
}

# Colors (if terminal)
if [ -t 1 ]; then
    BOLD="\033[1m"
    GREEN="\033[32m"
    YELLOW="\033[33m"
    RED="\033[31m"
    DIM="\033[2m"
    RESET="\033[0m"
else
    BOLD="" GREEN="" YELLOW="" RED="" DIM="" RESET=""
fi

info() { printf "  ${GREEN}>${RESET} %s\n" "$1"; }
warn() { printf "  ${YELLOW}!${RESET} %s\n" "$1"; }
err()  { printf "  ${RED}x${RESET} %s\n" "$1" >&2; exit 1; }

# The physical path of directory $1 whether or not it exists yet: its deepest EXISTING
# ancestor, resolved, with the missing components appended (a missing $HOME too). Never fails,
# so it is safe in an assignment under `set -e`. CHANGELOG [6.6.17]
_rs_real() {
    _rp="$1"
    while [ "$_rp" != "/" ] && [ "${_rp%/}" != "$_rp" ]; do _rp="${_rp%/}"; done
    [ -n "$_rp" ] || _rp="/"
    _rtail=""
    while [ ! -d "$_rp" ]; do
        _rtail="/$(basename "$_rp")$_rtail"
        _rp="$(dirname "$_rp")"
    done
    _rbase="$( (cd "$_rp" 2>/dev/null && pwd -P) || true )"
    [ -n "$_rbase" ] || return 0
    _rout="${_rbase%/}$_rtail"
    [ -n "$_rout" ] || _rout="/"
    printf '%s\n' "$_rout"
    return 0
}

# ── v6.6.4: a RELEASED version's snapshot is written from its tag, never from a drifted tree ──
# Returns 0 when the refresh may proceed. Sets _RS_TREE_MATCHES_TAG (yes / no / untagged) for
# the SOURCE_COMMIT stamp. See the --refresh-only contract at the top of this file.
_released_slot_guard() {
    _RS_TREE_MATCHES_TAG="untagged"
    if ! command -v git >/dev/null 2>&1; then
        warn "git not found — cannot verify $VERSION against its tag; refreshing blind"
        return 0
    fi
    _rs_paths="lib src cbt programs scripts bootstrap cyrius.cyml build"
    # "destination is live": the slot exists and is (or may be) the release — a slot whose
    # own stamp says it was written from a drifted tree is a dev slot, not the release —
    # or the home IS the user's store (both sides resolved, so a trailing slash or a
    # symlinked $HOME cannot dodge the compare).
    _rs_live=0
    if [ -d "$CYRIUS_HOME/versions/$VERSION" ]; then
        _rs_live=1
        if [ -f "$CYRIUS_HOME/versions/$VERSION/SOURCE_COMMIT" ] \
           && grep -q '^tree-matches-tag: no' "$CYRIUS_HOME/versions/$VERSION/SOURCE_COMMIT" 2>/dev/null; then
            _rs_live=0    # written from a drifted tree before: a throwaway being reused
        fi
    fi
    # 6.6.17: resolved whether or not they exist yet. A bare `$(cd … && pwd -P)` failed the
    # assignment under `set -e` when either directory was missing, so --refresh-only exited 1
    # with no message on a store-less HOME — and a home about to be CREATED as $HOME/.cyrius
    # (even under a $HOME that does not exist) is still the user's store.
    _rs_home_real="$(_rs_real "$CYRIUS_HOME")"
    _rs_user_real="$(_rs_real "${HOME:-/nonexistent}/.cyrius")"
    [ -n "$_rs_home_real" ] && [ "$_rs_home_real" = "$_rs_user_real" ] && _rs_live=1
    [ "$_CYRIUS_HOME_DEFAULTED" = 1 ] && _rs_live=1    # unset CYRIUS_HOME: the user's store, outright
    if [ -z "$(git for-each-ref --count=1 refs/tags 2>/dev/null)" ]; then
        # NO tags at all (a --no-tags / shallow clone): "not yet cut" and "not fetched" are
        # indistinguishable, so a live destination cannot be verified — fail CLOSED.
        _RS_TREE_MATCHES_TAG="untagged(no-tags-in-clone)"
        [ "$_rs_live" = 1 ] || return 0
        [ "${CYRIUS_REFRESH_RELEASED:-0}" = "1" ] && { warn "CYRIUS_REFRESH_RELEASED=1 — refreshing a live store from a clone with NO tags"; return 0; }
        printf "  ${RED}x${RESET} refusing --refresh-only: this clone has NO tags, so whether %s is a cut release cannot be checked\n" "$VERSION" >&2
        printf "    (git fetch --tags, or use a throwaway CYRIUS_HOME; CYRIUS_REFRESH_RELEASED=1 forces it).\n" >&2
        exit 1
    fi
    git rev-parse -q --verify "refs/tags/$VERSION" >/dev/null 2>&1 || return 0   # in-flight bump
    # untracked .cyr under lib/ count as drift whether or not they are ignored — the copy
    # loop below is `find -L lib`, which does not consult .gitignore either
    if git diff --quiet "refs/tags/$VERSION" -- $_rs_paths 2>/dev/null \
       && [ -z "$(git ls-files --others --exclude-standard lib 2>/dev/null)" ] \
       && [ -z "$(git ls-files --others --ignored --exclude-standard lib 2>/dev/null | grep '\.cyr$')" ]; then
        _RS_TREE_MATCHES_TAG="yes"       # tree == tag: re-populating the slot is idempotent
        return 0
    fi
    _RS_TREE_MATCHES_TAG="no"
    [ "${CYRIUS_REFRESH_RELEASED:-0}" = "1" ] && { warn "CYRIUS_REFRESH_RELEASED=1 — writing a drifted tree into the RELEASED slot $VERSION"; return 0; }
    [ "$_rs_live" = 1 ] || return 0      # a throwaway home never held the release: proceed
    _rs_stat=$(git diff --stat "refs/tags/$VERSION" -- $_rs_paths 2>/dev/null | tail -1)
    printf "  ${RED}x${RESET} refusing --refresh-only: VERSION=%s is a CUT RELEASE (its tag exists) and the tree has moved past it\n" "$VERSION" >&2
    printf "    (%s).\n" "${_rs_stat:-untracked files under lib/}" >&2
    printf "    %s/versions/%s is what every consumer pinning %s resolves; writing the in-progress tree there\n" "$CYRIUS_HOME" "$VERSION" "$VERSION" >&2
    printf "    replaces the released snapshot under the released name. Choose one:\n" >&2
    printf "      1. bump first:            sh scripts/version-bump.sh <next>      (the slot for <next> is untagged)\n" >&2
    printf "      2. re-cutting %s here:  commit, then git tag -f %s HEAD, then refresh (tree == tag proceeds)\n" "$VERSION" "$VERSION" >&2
    printf "      3. a throwaway home:      CYRIUS_HOME=<tmpdir> sh scripts/install.sh --refresh-only   (no override needed)\n" >&2
    printf "    CYRIUS_REFRESH_RELEASED=1 forces the write. See scripts/verify-store.sh.\n" >&2
    exit 1
}

# ── ETXTBSY-safe install: temp + ATOMIC RENAME, never `cp` over a file in place ──
#
# ⛔ v6.6.1 — v6.5.3 fixed exactly this and fixed it in ONE of THREE copy paths.
# `cp` onto a binary any process is currently executing fails with ETXTBSY ("Text file
# busy"). `~/.cyrius/bin` symlinks into `versions/<current>/bin`, so REINSTALLING THE
# VERSION YOU ARE RUNNING makes the installer overwrite its own running image — reported
# from a clean machine as:
#     cp: cannot create regular file '.../versions/6.6.0/bin/cyriusly': Text file busy
# v6.5.3 wrote the temp+rename loop for the `--refresh-only` path and left the TARBALL
# path (`cyriusly install <v>`) and the SOURCE-BUILD path copying in place. Both are
# routed through here now, so the next copy site added inherits the fix instead of
# repeating the bug a fourth time.
#
# `mv` replaces the directory ENTRY rather than writing through it, so a process holding
# the old inode cannot block it — and it keeps running the old image, which is correct.
# A failure warns and continues rather than aborting the whole install under `set -e`.
_install_file() {   # _install_file <src> <dst-dir> [mode]
    _if_src="$1"; _if_dir="$2"; _if_mode="${3:-}"
    _if_base=$(basename "$_if_src")
    [ -e "$_if_src" ] || return 0
    if cp "$_if_src" "$_if_dir/.$_if_base.new" 2>/dev/null; then
        [ -n "$_if_mode" ] && chmod "$_if_mode" "$_if_dir/.$_if_base.new" 2>/dev/null
        if mv -f "$_if_dir/.$_if_base.new" "$_if_dir/$_if_base" 2>/dev/null; then
            return 0
        fi
    fi
    rm -f "$_if_dir/.$_if_base.new" 2>/dev/null || true
    warn "could not install $_if_base into $_if_dir (continuing)"
    return 0
}

# ── 6.7.3 (the cyriusly cmdtools CWD-script bug): the SHELL TWIN goes into the store, at versions/<v>/scripts/cyriusly ──
#
# The compiled cyriusly (programs/cyriusly.cyr — the x86_64 tarball's bin/cyriusly) delegates
# `cmdtools` to the shell twin scripts/cyriusly. No store held a copy, so it ran the literal
# `scripts/cyriusly` from the CURRENT directory: inside any checkout shipping one, that
# repository's script ran with the user's privileges. It cannot live in bin/, where the compiled
# binary already sits under that name, so it mirrors its repo path (as programs/
# cyrius-init-templates does). When the [release] bins ship the compiled cyriusly a missing twin
# is a REFUSAL — that binary would refuse `cmdtools` by name; with no compiled cyriusly (a
# pre-6.7.3 tarball, a tree that ships none) it is skipped. The refresh-only path runs
# `_twin_required` before it writes anything. CHANGELOG [6.7.3]
_twin_required() {   # _twin_required <twin> <bins>
    [ -f "$1" ] && return 0
    case " $2 " in
        *" cyriusly "*) err "cyrius.cyml [release] bins ship the compiled cyriusly, but its shell twin $1 does not exist — refusing (cyriusly cmdtools runs versions/$VERSION/scripts/cyriusly)" ;;
    esac
    return 0
}
_install_twin() {   # _install_twin <twin> <bins> — 0 when installed, 1 when skipped (call it in an `if`)
    _twin_required "$1" "$2"
    [ -f "$1" ] || return 1
    _it_dst="$CYRIUS_HOME/versions/$VERSION/scripts"
    mkdir -p "$_it_dst" || err "cannot create $_it_dst"
    _install_file "$1" "$_it_dst" 755
    cmp -s "$1" "$_it_dst/cyriusly" || err "could not install the shell twin into $_it_dst"
    return 0
}

# ── v6.6.6: the ACTIVE-toolchain switch never leaves the user without one ──
#
# ⛔ WHAT WAS WRONG: `rm -rf "$CYRIUS_HOME/bin" "$CYRIUS_HOME/lib"` and then two `ln -sf`, at
# both switch sites. Between the `rm` and the `ln` the user HAS NO TOOLCHAIN — `~/.cyrius/bin`
# does not exist — so anything that fails or interrupts there (a kill, ENOSPC, a concurrent
# install) leaves them with nothing, from the script whose entire job is to give them one. And
# the two links move independently, so `bin` succeeding while `lib` fails leaves new binaries
# over an old stdlib. Measured with a second process watching the link through a tight
# re-point loop: the `rm`+`ln` shape showed `bin` ABSENT in 464,025 of 977,258 checks (47 %).
# This is the same defect `cyriusly use --global` had (fixed this release in
# programs/cyriusly.cyr `_cmd_use_v2`) — and install.sh is the PRIMARY creator of these links;
# cyriusly only re-points them.
#
# ⭐ `ln -sfn` REPLACES the entry instead of removing it first (coreutils stages the new link
# and renames it over the old), so the name never stops resolving: 548,405 checks through the
# same loop, zero absent. ⚠ `mv` is NOT the spelling to reach for here, and the obvious form is
# a trap: `mv -f bin.new bin` with `bin` a symlink to a directory moves `bin.new` INSIDE the old
# version's directory and leaves `bin` pointing exactly where it did (measured on GNU mv; `-T`
# fixes it but is not on macOS). `rm -rf` survives for the ONE case it was ever needed for — a
# pre-v5.7.22 install where `bin` is a real directory, which no link can replace.
# CHANGELOG [6.6.6]
_relink_active() {   # _relink_active <target> <link>
    _ra_t="$1"; _ra_l="$2"
    if [ -d "$_ra_l" ] && [ ! -L "$_ra_l" ]; then
        rm -rf "$_ra_l" || return 1      # a legacy REAL directory; nothing else is removed
    fi
    ln -sfn "$_ra_t" "$_ra_l"
}

# Point ~/.cyrius/{bin,lib} at <version-dir>/{bin,lib}: BOTH or NEITHER. If lib cannot be
# re-pointed, bin goes back to what it named, so a failed switch never leaves new binaries over
# an old stdlib. Returns non-zero on failure; the caller reports. CHANGELOG [6.6.6]
_switch_active() {   # _switch_active <version-dir>
    _sa_old_bin=""; _sa_old_lib=""
    if [ -L "$CYRIUS_HOME/bin" ]; then _sa_old_bin=$(readlink "$CYRIUS_HOME/bin"); fi
    if [ -L "$CYRIUS_HOME/lib" ]; then _sa_old_lib=$(readlink "$CYRIUS_HOME/lib"); fi
    _relink_active "$1/bin" "$CYRIUS_HOME/bin" || return 1
    if ! _relink_active "$1/lib" "$CYRIUS_HOME/lib"; then
        if [ -n "$_sa_old_bin" ]; then
            _relink_active "$_sa_old_bin" "$CYRIUS_HOME/bin" || true
        elif [ -L "$CYRIUS_HOME/bin" ] && [ "$(readlink "$CYRIUS_HOME/bin")" = "$1/bin" ]; then
            # nothing was here before this call: leave nothing, so "unchanged" is TRUE
            rm -f "$CYRIUS_HOME/bin" || true
        fi
        return 1
    fi
    return 0
}

# the release-integrity hardening item (v6.2.30): portable, fail-closed checksum verify. Returns 0 on a
# verified match, non-zero on mismatch, and 2 when no SHA-256 tool exists (a
# box that cannot verify must not silently install). $1 = a sha256sum-format
# checksum file ("<hex>  <name>"); run from the directory holding the file.
# macOS ships `shasum` not `sha256sum`, so the prior bare `sha256sum -c` would
# fail there and fall through to the old "continuing anyway" path.
_verify_checksum() {
    if command -v sha256sum > /dev/null 2>&1; then
        sha256sum -c "$1" > /dev/null 2>&1
    elif command -v shasum > /dev/null 2>&1; then
        shasum -a 256 -c "$1" > /dev/null 2>&1
    elif command -v gsha256sum > /dev/null 2>&1; then
        gsha256sum -c "$1" > /dev/null 2>&1
    else
        return 2
    fi
}

# the release-signing hardening item (v6.2.31): verify the release's sovereign Ed25519 signature over
# SHA256SUMS using a TRUSTED, PRE-EXISTING cyrsign (a prior install on PATH or
# in $CYRIUS_HOME/bin) — the upgrade path. Deliberately NOT the cyrsign inside
# the tarball being installed (a malicious tarball verifying itself is circular).
# Chains: (1) signature over SHA256SUMS valid for our pinned pubkey, then (2)
# this tarball's checksum is present in the now-authenticated SHA256SUMS.
# Returns 0 verified, 1 mismatch (fail-closed), 2 no trusted verifier (skip — the
# first-install TOFU floor is the HTTPS + .sha256 above), 3 a trusted verifier IS
# present but SHA256SUMS / SHA256SUMS.sig could not be fetched (the caller decides:
# see _signed_required_enforce — at or above the first signed release that is a
# stripped signature, not an unsigned release).
# _find_verifier → sets _cs to a TRUSTED, pre-existing cyrsign (on PATH, else $CYRIUS_HOME/bin);
# returns 1 when there is none. One discovery for the tarball path and the source-bootstrap path.
_find_verifier() {
    _cs=""
    if command -v cyrsign > /dev/null 2>&1; then _cs="cyrsign"
    elif [ -x "$CYRIUS_HOME/bin/cyrsign" ]; then _cs="$CYRIUS_HOME/bin/cyrsign"
    else return 1; fi
    return 0
}
_verify_signature() {
    _find_verifier || return 2
    curl -sSfL "${DOWNLOAD_URL}/SHA256SUMS"     -o "$TMPDIR/SHA256SUMS"     2>/dev/null || return 3
    curl -sSfL "${DOWNLOAD_URL}/SHA256SUMS.sig" -o "$TMPDIR/SHA256SUMS.sig" 2>/dev/null || return 3
    printf '%s\n' "$CYRIUS_RELEASE_PUBKEY" > "$TMPDIR/release.pub"
    "$_cs" verify "$TMPDIR/SHA256SUMS" "$TMPDIR/SHA256SUMS.sig" "$TMPDIR/release.pub" > /dev/null 2>&1 || return 1
    grep "  ${TARBALL}$" "$TMPDIR/SHA256SUMS" > "$TMPDIR/tarball_sum" 2>/dev/null || return 1
    [ -s "$TMPDIR/tarball_sum" ] || return 1
    ( cd "$TMPDIR" && _verify_checksum tarball_sum ) || return 1
    return 0
}

# the release-integrity hardening item anti-downgrade floor (v6.3.21): once a signed release has been verified on
# this machine, a later install AT OR ABOVE that version MUST also be signed — an
# absent/stripped SHA256SUMS.sig at/above the floor is a downgrade attack (v6.2.31
# signs releases, but the pre-floor code accepted an unsigned same-or-newer version).
# The floor is TOFU-pinned in $CYRIUS_HOME/signed-since (highest version verified
# signed). Legit downgrades to a pre-signing version (< floor) stay allowed.
_SIGNED_FLOOR_FILE="$CYRIUS_HOME/signed-since"

# _version_ge A B → true iff A >= B (dotted major.minor.patch, numeric per field).
_version_ge() {
    [ "$1" = "$2" ] && return 0
    [ "$(printf '%s\n%s\n' "$1" "$2" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)" = "$1" ]
}

# After a SUCCESSFUL signed verify: advance the floor to VERSION (never lower it).
_signed_floor_pin() {
    if [ -f "$_SIGNED_FLOOR_FILE" ]; then
        _cur=$(cat "$_SIGNED_FLOOR_FILE" 2>/dev/null)
        [ -n "$_cur" ] && { _version_ge "$VERSION" "$_cur" || return 0; }
    fi
    mkdir -p "$CYRIUS_HOME" 2>/dev/null
    printf '%s\n' "$VERSION" > "$_SIGNED_FLOOR_FILE"
}

# ⛔ 6.6.20 (SEC-07) — THE FIRST SIGNED RELEASE IS A CONSTANT, NOT A TOFU GUESS. Every release
# from 6.2.31 on publishes SHA256SUMS + SHA256SUMS.sig: release.yml has refused to publish an
# unsigned release since that tag (the release-signing hardening item), and all of them carry the pair. So once a trusted
# verifier is on this machine, a release at or above 6.2.31 whose signature cannot be fetched is a
# STRIPPED signature, never an unsigned release. The TOFU floor below could not say that: it only
# guarded versions at/above the highest one verified HERE, so with signed-since = 6.6.19 a tampered
# 6.6.15 served with its tarball + .sha256 and no SHA256SUMS installed and went active ("signature
# check skipped"), and a machine with no signed-since file guarded nothing. The same constant sits
# in scripts/ci.sh and scripts/install.ps1; tests/gates/toolchain/install_signature_required.sh
# holds the three in step. CHANGELOG [6.6.20]
_FIRST_SIGNED_RELEASE="6.2.31"
# 1 when VERSION came from the GitHub "latest" lookup rather than the caller (set below).
_VERSION_FROM_LATEST=0

# _predates_signing V → true iff V is a WELL-FORMED release version (exactly three dot-separated
# decimal fields, no sign, no leading zero) strictly below the first signed release. Anything
# else — malformed, suffixed, at or above — is a signed-era release and must verify: only a shape
# that provably names a pre-signing tag earns the skip. (Leading zeros are refused because sort -n
# ties "06" with "6" and the tie-break is bytewise.)
_predates_signing() {
    case "$1" in ''|*[!0-9.]*|.*|*.|*..*|0[0-9]*|*.0[0-9]*) return 1 ;; esac
    case "$1" in *.*.*.*) return 1 ;; *.*.*) ;; *) return 1 ;; esac
    [ "$1" != "$_FIRST_SIGNED_RELEASE" ] || return 1
    [ "$(printf '%s\n%s\n' "$1" "$_FIRST_SIGNED_RELEASE" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" = "$1" ]
}

# A trusted verifier is present and the release's signature could not be fetched (rc 3 above).
# Refused, by name, unless VERSION is a pre-signing release the CALLER asked for — an
# auto-resolved "latest" older than the first signed release is not an upgrade anyone published,
# it is a downgrade to a build nothing can verify. CYRIUS_ALLOW_UNSIGNED=1 is the same explicit
# operator override the TOFU floor honours.
# $1 (optional) says what is missing, for the signed-era message; the default is the signature
# pair (the tarball path). The source-bootstrap path passes the tarball.
_signed_required_enforce() {
    if _predates_signing "$VERSION"; then
        [ "$_VERSION_FROM_LATEST" = "1" ] || return 0
        _sr_why="the latest release resolved to $VERSION, which predates release signing ($_FIRST_SIGNED_RELEASE) — 'latest' is never older than a signed release, so this is a downgrade to a build nothing can verify"
        _sr_hint="Retry, or name the version you want with CYRIUS_VERSION"
    else
        _sr_missing="${VERSION}'s SHA256SUMS / SHA256SUMS.sig could not be fetched — a stripped signature, not an unsigned release"
        [ -z "${1:-}" ] || _sr_missing=$1
        _sr_why="every Cyrius release since $_FIRST_SIGNED_RELEASE is signed and a trusted cyrsign is present to check it, but $_sr_missing"
        _sr_hint="Retry (a network failure looks the same)"
    fi
    if [ "${CYRIUS_ALLOW_UNSIGNED:-0}" = "1" ]; then
        info "signature required but absent: $_sr_why — allowed via CYRIUS_ALLOW_UNSIGNED=1 (NOT recommended)"
    else
        err "refusing UNSIGNED $VERSION: $_sr_why. $_sr_hint, or set CYRIUS_ALLOW_UNSIGNED=1 only if you genuinely trust this unsigned build."
    fi
}

# When a release is UNSIGNED (sig skipped/absent): refuse if VERSION >= the floor.
# 6.6.20: with a verifier present _signed_required_enforce runs first and covers every
# signed-era version; this TOFU floor still guards the no-verifier case (a machine that once
# verified a signed release and has since lost its cyrsign).
_signed_floor_enforce() {
    [ -f "$_SIGNED_FLOOR_FILE" ] || return 0
    _floor=$(cat "$_SIGNED_FLOOR_FILE" 2>/dev/null)
    [ -n "$_floor" ] || return 0
    if _version_ge "$VERSION" "$_floor"; then
        if [ "${CYRIUS_ALLOW_UNSIGNED:-0}" = "1" ]; then
            info "anti-downgrade: $VERSION >= signed floor $_floor but UNSIGNED — allowed via CYRIUS_ALLOW_UNSIGNED=1 (NOT recommended)"
        else
            err "anti-downgrade (the release-integrity hardening item): refusing UNSIGNED $VERSION — a signed release ($_floor) was previously verified on this machine, so an absent/stripped signature at or above that version is a downgrade attack. Set CYRIUS_ALLOW_UNSIGNED=1 only if you genuinely trust this unsigned build."
        fi
    fi
}

# ── Detect platform ──

case "$ARCH" in
    x86_64|amd64) ARCH="x86_64" ;;
    aarch64|arm64) ARCH="aarch64" ;;
    riscv64) ARCH="riscv64" ;;
    *) err "unsupported architecture: $ARCH" ;;
esac

OS=$(uname -s | tr '[:upper:]' '[:lower:]')
# Map the host OS to the release tarball suffix. The release pipeline
# publishes per-OS artifacts: <arch>-linux, <arch>-macos, <arch>-windows.
case "$OS" in
    linux)                        OS_SUFFIX="linux" ;;
    darwin)                       OS_SUFFIX="macos" ;;
    mingw*|msys*|cygwin*|windows*) OS_SUFFIX="windows" ;;
    *) err "unsupported OS: $OS (Cyrius targets Linux, macOS, and Windows)" ;;
esac

# Can this machine build from source? Both ways to do that, --refresh-only and the clone further down, begin with programs
# for x86_64 Linux: the seed bootstrap/asm and the tracked build/cycc. So the seed is STARTED, and `uname` is not asked: a
# machine with an x86_64 emulator can build. On empty input the seed writes an ELF header, and that is looked for, not an
# exit code: busybox's sh reads a program it cannot start as a script. Where there is no seed the answer is yes, and the
# step that needs it names it. CHANGELOG [6.8.4]
_seed_starts() {   # _seed_starts <the seed>
    [ -f "$1" ] || return 0
    chmod +x "$1" 2>/dev/null || true
    [ "$("$1" < /dev/null 2>/dev/null | od -An -tx1 -N4 | tr -d ' \n')" = 7f454c46 ]
}
# Why it does not start, in the shell's words. On x86_64 Linux "this machine cannot start x86_64 Linux programs" is not the
# reason, and said so it hid the one there was: a checkout, or the clone in TMPDIR, on a file system mounted noexec.
_seed_why() {   # _seed_why <the seed>
    _sw=$( ( "$1" < /dev/null > /dev/null ) 2>&1 | tail -1 ) || true
    printf '%s' "${_sw:-it started and wrote no program}"
}
# Before a directory is made: it had rebuilt what it could, said that cybs "did not assemble", and left an empty slot.
if [ "$REFRESH_ONLY" -eq 1 ] && ! _seed_starts bootstrap/asm; then
    [ "${ARCH}-${OS_SUFFIX}" != x86_64-linux ] \
        || err "--refresh-only: bootstrap/asm, the seed, does not start here: $(_seed_why bootstrap/asm); is this directory on a file system mounted noexec?"
    err "--refresh-only builds this checkout with bootstrap/asm and build/cycc, which are x86_64 Linux programs, and this machine (${ARCH}-${OS_SUFFIX}) cannot start them. Install a release instead: sh scripts/install.sh"
fi

# 6.7.20 — `_tool_cc <bin>`: ./build/cycc, stdin to stdout, as <bin> ships. A Linux CLI is built with CYRIUS_DCE=1,
# which takes out the stdlib fns it never reaches: x86_64 since 6.7.20, aarch64 and riscv64 since 6.8.4. Every other bin
# is built without it, and so is the CLI for Windows, where the flag writes `nop`s over them instead. A source install on
# macOS does not set it either, though the flag takes code out there; the two macOS archives are built with it. Both
# builders below (`_rebuild_stale` for --refresh-only, `_build_tool` for a source install) go through it; release.yml, the
# scripts/build-*-tarball.sh, `cyrius pulsar`, cyriusly's setup and the check driver build the CLI the same way.
# Gate: tests/gates/toolchain/cli_ships_dce.sh. CHANGELOG [6.7.20], [6.8.4], [6.8.6]
_tool_cc() {
    if [ "$1" = cyrius ] && [ "$OS_SUFFIX" = linux ]; then
        CYRIUS_DCE=1 ./build/cycc
    else
        ./build/cycc
    fi
}

# 6.8.2 — the dlopen helper is for x86_64 Linux alone: lib/fdlopen.cyr answers FDL_ERR_ARCH_UNSUPPORTED on every other
# target, where building one here only failed (macOS) or left a program nothing calls. CHANGELOG [6.8.2]
_HAS_DLOPEN_HELPER=0
if [ "$ARCH" = x86_64 ] && [ "$OS_SUFFIX" = linux ]; then _HAS_DLOPEN_HELPER=1; fi

# ── --refresh-only fast path (v5.4.18) ──
# Skips the Installer banner, version resolve, tarball fetch, and source
# bootstrap. Just re-copies the current repo's build/ + lib/ + scripts
# named in cyrius.cyml [release] into ~/.cyrius/versions/$VERSION/.
# Purpose: version-bump.sh calls this after bumping so the install
# snapshot never rots behind dep/tool bumps.
if [ "$REFRESH_ONLY" -eq 1 ]; then
    printf "\n${BOLD}Refreshing install snapshot for %s${RESET}\n" "$VERSION"
    _released_slot_guard    # v6.6.4: exits 1 before anything is written (see the contract above)
    _twin_required scripts/cyriusly "$(_parse_release_array bins)"   # 6.7.3: likewise (the cyriusly cmdtools CWD-script bug)

    _R_BINS=$(_parse_release_array bins)
    _R_CROSS=$(_parse_release_array cross_bins)
    _R_SCRIPTS=$(_parse_release_array scripts)

    # v5.8.53: rebuild stale build/<bin> from source before copying.
    # Pre-fix, --refresh-only only `cp`'d existing build/<bin> into the
    # snapshot — so a stale binary (gitignored, dev-local) propagated
    # forever. Symptom: cycc_aarch64 froze at 438896 B from v5.8.46
    # through v5.8.52 because `build/cycc_aarch64` was last rebuilt
    # before the v5.8.46 token-cap raise; sit v0.7.2 release flow hit
    # the old 262144 cap on aarch64 cross-build six version-bumps
    # later. The version-bump.sh post-hook calls --refresh-only on
    # every patch; if rebuild is the contract, the contract has to
    # actually rebuild.
    #
    # Source-mapping rules:
    #   - bins entry "cycc"     → seed-bootstrapped, NOT rebuilt here.
    #   - bins entry "cybs"     → ASSEMBLED by the seed from bootstrap/cybs.cyr, every refresh
    #   - bins entry "cyrius"  → cbt/cyrius.cyr
    #   - bins entry <other>   → programs/<name>.cyr (cyrlint, cyrfmt, ark, …)
    #   - cross_bins "cycc_aarch64" → src/main_aarch64.cyr
    #   - cross_bins "cycc_cx"      → src/main_cx.cyr
    #   - cross_bins "cycc_riscv64" → src/main_riscv64.cyr
    #   - cross_bins "cycc_win"     → src/main_win.cyr under CYRIUS_TARGET_WIN=1
    #   - cross_bins "cycc-native-aarch64" → TRACKED, copied as committed (release-gate step 1b
    #     holds it in lockstep with the tree; `cyrius pulsar` regenerates it)
    #   - cross_bins <other>      → REFUSED: no rebuild rule
    # A bin or cross-bin whose mapped source does not exist, or whose rebuild fails, is a
    # REFUSAL, never a copy of whatever sits at build/<bin>: that copy is how a June build/cybs
    # reached 16 tagged slots, each stamped tree-matches-tag: yes, plus the in-flight 6.6.20
    # (CHANGELOG [6.6.20]). The only bins copied as they stand are the two TRACKED ones,
    # cycc and cycc-native-aarch64, which the release gate verifies.
    #
    # Staleness rule: rebuild if binary is missing OR ANY dependency mtime is
    # newer than binary mtime. Dependencies = the direct `$source` PLUS every
    # `.cyr` under EVERY include root a bin can reach ($_REFRESH_DEPROOTS) PLUS
    # build/cycc itself. v6.2.34: the pre-fix rule only compared the binary against its
    # DIRECT source — so a `lib/*.cyr` fix left `build/<bin>` looking fresh vs
    # its unchanged `programs/<bin>.cyr` and was never rebuilt. That shipped a
    # still-broken `cyriusly` (the exec_cmd /bin/sh fix lived in lib/process.cyr,
    # not programs/cyriusly.cyr) even though `--refresh-only`'s contract is "no
    # stale binary." Resolving exact transitive includes in POSIX sh is fragile,
    # so we treat the whole include root as the dep set — conservative (an
    # unrelated touch rebuilds all bins, ~2.5 s) but never ships stale. Errors are
    # surfaced (no `2>/dev/null` swallow) so cycc warnings stay visible.
    #
    # ⛔ 6.6.20 (RS-03): ONE root set for every bin, not a per-bin list. The per-bin lists
    # rotted exactly as v6.5.19 (below) warned: programs/<bin> got "lib" only while
    # programs/cyrius-lsp.cyr includes cbt/srcscan.cyr and programs/ark.cyr includes
    # programs/nous_stub.cyr, and `cyrius` got "lib cbt" while cbt/cyrius.cyr includes
    # src/version_str.cyr — an edit to any of those left the installed binary stale, measured.
    # And the COMPILER was never a dependency: a rebuilt build/cycc left every tool compiled
    # by the old one. A union cannot rot when a bin grows an include; the roots that exist are
    # taken (a missing one would fail `find`, and with it the assignment under `set -e`).
    _REFRESH_DEPROOTS=""
    for _rd in lib cbt src programs; do [ -d "$_rd" ] && _REFRESH_DEPROOTS="$_REFRESH_DEPROOTS $_rd"; done
    _rebuild_stale() {
        local target="$1"
        local source="$2"
        # 6.6.20: a mapped source that does not exist REFUSES. This was `return 0`, and the
        # copy loop below then installed build/$target as it stood — for `cybs` (which has no
        # programs/cybs.cyr) a 12,344 B June binary that cannot compile src/main.cyr, in 16
        # tagged slots, each stamped tree-matches-tag: yes, plus the in-flight 6.6.20.
        # CHANGELOG [6.6.20]
        [ -f "$source" ] || err "cyrius.cyml [release] lists '$target' but its source $source does not exist — refusing to install a build/$target that nothing rebuilt (give it a rebuild rule in scripts/install.sh)"
        if [ -x "build/$target" ] && [ "build/$target" -nt "$source" ] && ! [ "build/cycc" -nt "build/$target" ]; then
            # Direct source and the compiler are older than the binary; check include-root deps.
            local newer_dep
            newer_dep=$(find $_REFRESH_DEPROOTS -name '*.cyr' -newer "build/$target" -print -quit 2>/dev/null)
            if [ -z "$newer_dep" ]; then
                return 0
            fi
        fi
        # A failed rebuild ABORTS the refresh (it always did: this script is `set -e`, and the
        # old `return 1` here sat under a warning that promised a fallback to the existing
        # binary that never happened). Said plainly now, before anything is copied.
        [ -x "build/cycc" ] || err "build/cycc missing — cannot rebuild $target from $source; refusing to install a stale build/$target"
        local err_log
        err_log=$(mktemp) && [ -f "$err_log" ] || { echo "error: mktemp failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
        if cat "$source" | _tool_cc "$target" > "build/$target" 2>"$err_log"; then
            chmod +x "build/$target"
            info "rebuilt $target from $source"
            if [ -s "$err_log" ]; then
                # cycc emitted warnings/notes. Don't fail — these are
                # commonly the "note: N unreachable fns" diagnostic and
                # cross-arch latent-fn warnings (see v5.8.54 EFLADDR/PE
                # parity slot). Surface them so they don't rot silently.
                sed 's/^/    /' "$err_log" >&2
            fi
            rm -f "$err_log"
            return 0
        else
            warn "rebuild of $target from $source failed:"
            sed 's/^/    /' "$err_log" >&2
            rm -f "$err_log"
            rm -f "build/$target"
            err "refusing to refresh: $target did not build from $source (nothing was installed)"
        fi
    }

    # 6.6.20: cybs is the bootstrap compiler, ASSEMBLED by the seed — the one bin with no
    # programs/ source, so `_rebuild_stale` never rebuilt it and every refresh shipped whatever
    # gitignored build/cybs the clone happened to hold. Rebuilt EVERY refresh (milliseconds),
    # with bootstrap/bootstrap.sh's recipe, and installed only once it passes the closure that
    # proves it is the compiler the seed chain needs: it compiles bootstrap/asm.cyr to the
    # seed byte for byte. CHANGELOG [6.6.20]
    _rebuild_cybs() {
        [ -f bootstrap/cybs.cyr ] && [ -x bootstrap/asm ] && [ -f bootstrap/asm.cyr ] \
            || err "cyrius.cyml [release] lists cybs but bootstrap/cybs.cyr, bootstrap/asm or bootstrap/asm.cyr is missing — refusing to install a build/cybs that nothing rebuilt"
        _cb_d=$(mktemp -d) && [ -d "$_cb_d" ] || { echo "error: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
        if bootstrap/asm < bootstrap/cybs.cyr > "$_cb_d/cybs" 2> "$_cb_d/err" \
           && chmod +x "$_cb_d/cybs" \
           && "$_cb_d/cybs" < bootstrap/asm.cyr > "$_cb_d/asm" 2>> "$_cb_d/err" \
           && cmp -s "$_cb_d/asm" bootstrap/asm \
           && mv -f "$_cb_d/cybs" build/cybs; then
            info "rebuilt cybs from bootstrap/cybs.cyr (seed-assembled; it compiles bootstrap/asm.cyr to the seed)"
            rm -rf "$_cb_d"
            return 0
        fi
        [ -s "$_cb_d/err" ] && sed 's/^/    /' "$_cb_d/err" >&2
        rm -rf "$_cb_d"
        rm -f build/cybs
        err "refusing to refresh: cybs did not assemble from bootstrap/cybs.cyr, or the result does not compile bootstrap/asm.cyr to the seed (nothing was installed)"
    }

    for bin in $_R_BINS; do
        case "$bin" in
            cycc)    : ;;  # seed-bootstrapped, never rebuilt by --refresh-only
            cybs)    _rebuild_cybs ;;
            # (6.6.20: every bin now takes the one union root set, _REFRESH_DEPROOTS — the
            # per-bin "lib cbt" below still missed src/version_str.cyr.)
            # v6.5.19: deproots MUST include `cbt` — this is the v6.2.34 bug one
            # directory over, and it silently withheld every CLI fix. `cbt/cyrius.cyr`
            # is a 45 KB shim that `include`s six siblings (core/build/commands/
            # project/quality/deps/pulsar, ~250 KB); the real code lives in THOSE.
            # With deproots left at the "lib" default, editing `cbt/build.cyr` left
            # `build/cyrius` newer than its unchanged direct source and newer than
            # every `lib/*.cyr`, so `--refresh-only` reported "no rebuild needed" and
            # kept shipping the old binary. MEASURED at 6.5.19: after a `cbt/build.cyr`
            # fix, `--refresh-only` exited 0 with `build/cyrius` still 2.5 hours stale.
            # That breaks the contract this function documents ("never ships stale")
            # AND the CLAUDE.md build recipe, which tells you `--refresh-only`
            # "rebuilds the CLI after cbt/ changes" — it did not.
            cyrius) _rebuild_stale "cyrius" "cbt/cyrius.cyr" ;;
            *)      _rebuild_stale "$bin"    "programs/${bin}.cyr" ;;
        esac
    done
    for cbin in $_R_CROSS; do
        case "$cbin" in
            cycc_aarch64) _rebuild_stale "cycc_aarch64" "src/main_aarch64.cyr" ;;
            cycc_cx) _rebuild_stale "cycc_cx" "src/main_cx.cyr" ;;   # cx arc: cx bytecode compiler (plain build/cycc, no env — like cycc_aarch64)
            cycc_riscv64) _rebuild_stale "cycc_riscv64" "src/main_riscv64.cyr" ;;   # runs on x86_64, writes riscv64 Linux. CHANGELOG [6.8.2]
            cycc-native-aarch64)
                # v6.0.7 — native aarch64 self-host. Built by piping
                # src/main_aarch64_native.cyr through build/cycc_aarch64
                # (the x86-host cross-compiler that emits aarch64).
                # _rebuild_stale's build path uses build/cycc (x86),
                # which would produce an x86 binary — so we skip
                # _rebuild_stale and let `cyrius pulsar` handle the
                # native build chain. The binary stays committed
                # (.gitignore whitelist) so a stale x86-host install
                # still has a native binary to fall back on.
                #
                # ⛔ v6.6.5 — "in lockstep" IS WHAT THIS LINE USED TO CLAIM, AND IT WAS NOT
                # TRUE. Nothing in this script, in the release gate, or in CI rebuilds it:
                # the pi leg builds its compilers fresh from source, so a stale tracked binary
                # is invisible to every gate while `--refresh-only` copies it into
                # versions/<v>/bin/ and verify-store.sh restores it from the tag. It was found
                # 2.5 months and ~60 releases stale at the 6.6.5 review (940,536 B from
                # 2026-07-02 against 1,505,480 B from the tree), and by then it was not merely
                # old but WRONG: 6.6.5 moved the aarch64 peer's SYS_UNLINKAT from 35 to 263,
                # so the stale emitter had no 263→35 row and `sys_unlink` compiled against the
                # 6.6.5 stdlib traced as `fanotify_mark` under qemu-aarch64 -strace.
                # ⭐ REGENERATE IT IN ANY RELEASE THAT TOUCHES src/backend/aarch64, the
                # ESYSXLAT chain or the syscall peers. It is deterministic and local, no ARM
                # hardware needed (the second step runs the aarch64 binary only if you want to
                # verify it; qemu-aarch64 is enough for that):
                #   ./build/cycc < src/main_aarch64.cyr > build/cycc_aarch64
                #   build/cycc_aarch64 < src/main_aarch64_native.cyr > build/cycc-native-aarch64
                : ;;
            cycc_win)
                # v6.0.50: unfreeze the PE compiler. Build cycc_win from
                # src/main_win.cyr with CYRIUS_TARGET_WIN=1 (the x86 cycc
                # emits a PE32+ cycc that runs on Windows) instead of copying
                # the frozen cc5_win 5.11.69 binary forward. The 5.11.69 freeze
                # blocked consumers (ai-hwaccel) whose 6.0.x stdlib WIN closure
                # the old frontend couldn't resolve (`undefined PROT_READ`).
                # _rebuild_stale can't set the env var, so the build is inlined;
                # rebuilt unconditionally (no -nt skip) so the unfreeze can't be
                # skipped by the frozen binary's mtime. See issue
                # 2026-06-03-windows-pe-syscall-surface-blocks-detection.md.
                #
                # 6.6.20: a missing source, a missing build/cycc or a failed compile REFUSES, as
                # `_rebuild_stale` does for the bins. They used to skip silently or warn, and the
                # copy loop then installed whatever build/cycc_win the clone held — measured: a
                # broken src/main_win.cyr gave rc 0 and the slot kept the PE compiler built from
                # the earlier source. CHANGELOG [6.6.20]
                [ -f src/main_win.cyr ] || err "cyrius.cyml [release] cross_bins lists 'cycc_win' but its source src/main_win.cyr does not exist — refusing to install a build/cycc_win that nothing rebuilt"
                [ -x build/cycc ] || err "build/cycc missing — cannot rebuild cycc_win from src/main_win.cyr; refusing to install a stale build/cycc_win"
                _cw_err=$(mktemp) && [ -f "$_cw_err" ] || { echo "error: mktemp failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
                if cat src/main_win.cyr | CYRIUS_TARGET_WIN=1 ./build/cycc > build/cycc_win 2>"$_cw_err"; then
                    chmod +x build/cycc_win
                    info "rebuilt cycc_win from src/main_win.cyr (CYRIUS_TARGET_WIN=1 → PE32+)"
                    [ -s "$_cw_err" ] && sed 's/^/    /' "$_cw_err" >&2
                    rm -f "$_cw_err"
                else
                    warn "rebuild of cycc_win from src/main_win.cyr failed:"
                    sed 's/^/    /' "$_cw_err" >&2
                    rm -f "$_cw_err" build/cycc_win
                    err "refusing to refresh: cycc_win did not build from src/main_win.cyr (nothing was installed)"
                fi
                ;;
            # 6.6.20: no rebuild rule is a REFUSAL — this arm used to warn and let the copy loop
            # install whatever build/$cbin the clone held, built from nobody knows what.
            *) err "cyrius.cyml [release] cross_bins lists '$cbin' but scripts/install.sh has no rebuild rule for it — refusing to install a build/$cbin that nothing rebuilt (give it a rebuild rule here)" ;;
        esac
    done

    # The slot is made here, when every bin is built: a refresh refused above ("nothing was installed") had left an empty
    # versions/<v>, which `cyriusly list` shows as an installed version. CHANGELOG [6.8.4]
    mkdir -p "$CYRIUS_HOME/versions/$VERSION/bin"
    mkdir -p "$CYRIUS_HOME/versions/$VERSION/lib"
    _refreshed=0
    # v6.5.3 — install via temp + ATOMIC RENAME, never `cp` over the file in place,
    # and never let one failure kill the loop.
    #
    # `cp` onto a binary that any process is currently executing fails with ETXTBSY
    # ("Text file busy"). Under this script's `set -e` that aborted the WHOLE loop at the
    # first offender — and `cycc` is the FIRST entry in cyrius.cyml's `bins`, so in
    # practice every one of the 17 binaries after it was silently left stale. It was
    # invisible because version-bump.sh invoked this script with `2>/dev/null`.
    #
    # Observed at 6.5.2: `build/cyrius` was correctly 6.5.2 while
    # `~/.cyrius/bin/cyrius` sat at 6.5.1, and the wrapper's own drift detector
    # reported `manifest-pin: 6.5.2 (drift — wrapper is 6.5.1)`.
    #
    # `mv` replaces the directory ENTRY rather than writing through it, so a process
    # executing the old inode cannot block it (and keeps running the old image, which is
    # correct). A failure now warns and continues instead of stranding the rest.
    for bin in $_R_BINS $_R_CROSS; do
        if [ -x "build/$bin" ]; then
            _dst="$CYRIUS_HOME/versions/$VERSION/bin"
            if cp "build/$bin" "$_dst/.$bin.new" 2>/dev/null \
               && chmod +x "$_dst/.$bin.new" 2>/dev/null \
               && mv -f "$_dst/.$bin.new" "$_dst/$bin" 2>/dev/null; then
                _refreshed=$((_refreshed + 1))
            else
                rm -f "$_dst/.$bin.new" 2>/dev/null || true
                warn "could not install $bin into $_dst (continuing)"
            fi
        fi
    done
    _install_file bootstrap/asm "$CYRIUS_HOME/versions/$VERSION/bin" 755

    # v6.1.0: the v6.0.x back-compat install symlinks (cc5 → cycc,
    # cyrc → cybs, + cross-arch variants) were DROPPED here per the
    # v6.0.0 closeout plan. The rename grace period is over; consumers
    # still pinned to 5.11.x must re-pin to a 6.x tag. cycc / cybs are
    # the only names installed.

    # v5.8.53: also rebuild dlopen-helper from C source. Pre-fix, the
    # full-install path (lines below) compiled the helper but
    # --refresh-only skipped it entirely — so a host libc upgrade
    # between two version-bump.sh invocations would leave the snapshot
    # with a stale helper. Same shape as the cross-compiler trap.
    if [ "$_HAS_DLOPEN_HELPER" = 1 ] && [ -f "programs/dlopen-helper.c" ]; then
        if command -v cc > /dev/null 2>&1; then _CC=cc
        elif command -v gcc > /dev/null 2>&1; then _CC=gcc
        else _CC=""
        fi
        if [ -n "$_CC" ]; then
            # v6.6.6: a CHECKED private temp, not "/tmp/dlopen_err_$$" — a pid is predictable
            # and the redirect follows a symlink another user planted there. CHANGELOG [6.6.6]
            _dl_err=$(mktemp) && [ -f "$_dl_err" ] || { echo "error: mktemp failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
            if "$_CC" -O2 -fPIE -pie -o "$CYRIUS_HOME/dlopen-helper" \
                programs/dlopen-helper.c -ldl 2>"$_dl_err"; then
                info "dlopen-helper rebuilt"
            else
                warn "dlopen-helper rebuild failed:"
                sed 's/^/    /' "$_dl_err" >&2
            fi
            rm -f "$_dl_err"
            cp programs/dlopen-helper.c "$CYRIUS_HOME/versions/$VERSION/bin/dlopen-helper.c"
        else
            warn "no C compiler found — dlopen-helper not rebuilt (install cc or gcc)"
        fi
    fi

    for script in $_R_SCRIPTS; do
        # v5.11.69: shim scripts (cyrius-init/port/repl) moved to
        # scripts/shims/. Look there first; fall through to flat
        # scripts/ for the genuinely user-facing scripts that stayed.
        if [ -f "scripts/shims/$script" ]; then
            _install_file "scripts/shims/$script" "$CYRIUS_HOME/versions/$VERSION/bin" 755
            _refreshed=$((_refreshed + 1))
        elif [ -f "scripts/$script" ]; then
            _install_file "scripts/$script" "$CYRIUS_HOME/versions/$VERSION/bin" 755
            _refreshed=$((_refreshed + 1))
        fi
    done
    # 6.7.3 (the cyriusly cmdtools CWD-script bug): the shell twin the compiled cyriusly's `cmdtools` runs (see _install_twin)
    if _install_twin scripts/cyriusly "$_R_BINS"; then _refreshed=$((_refreshed + 1)); fi

    # Stdlib refresh (follow symlinks so dep content gets dereferenced).
    # v5.8.49: walk subdirs recursively so nested stdlib (e.g.
    # `lib/unicode/*.cyr`) reaches the snapshot. Pre-fix, the flat
    # `for f in lib/*.cyr` glob silently dropped subdir files —
    # surfaced when v5.8.49 added the first lib/ subdirectory and
    # consumers couldn't find lib/unicode/categories.cyr through
    # `cyrius deps`. -L on `find` follows symlinks during traversal;
    # `cp -L` deferences any symlinked files when copying.
    _lib_count=0
    while IFS= read -r f; do
        [ -e "$f" ] || continue
        # Compute the destination path preserving the lib/-relative
        # structure: strip leading "lib/", join with snapshot lib dir.
        rel="${f#lib/}"
        dst="$CYRIUS_HOME/versions/$VERSION/lib/$rel"
        mkdir -p "$(dirname "$dst")"
        cp -L "$f" "$dst"
        _lib_count=$((_lib_count + 1))
    done <<EOF_LIB
$(find -L lib -type f -name '*.cyr')
EOF_LIB

    # v6.0.60: cyrius-init scaffolding templates → versions/<v>/programs/ so the
    # cyrius-init binary (F_GETPATH-resolved <root>/programs/cyrius-init-templates)
    # finds them on installs (finishes the v5.9.29 install template path; was
    # dev-mode/repo-only, so installs fell through to the bash shim).
    if [ -d programs/cyrius-init-templates ]; then
        mkdir -p "$CYRIUS_HOME/versions/$VERSION/programs"
        rm -rf "$CYRIUS_HOME/versions/$VERSION/programs/cyrius-init-templates"
        cp -r programs/cyrius-init-templates "$CYRIUS_HOME/versions/$VERSION/programs/"
    fi

    # v6.6.2 — `current` is part of ACTIVATION too; guarding only the bin/lib symlinks
    # would leave the wrapper resolving a version whose directories no longer match.
    if [ "${CYRIUS_NO_ACTIVATE:-0}" != "1" ]; then echo "$VERSION" > "$CYRIUS_HOME/current"; fi
    echo "$VERSION" > "$CYRIUS_HOME/versions/$VERSION/VERSION"
    # v6.6.4: provenance stamp — which commit this slot was written from, whether the tree
    # was dirty, and whether it matched the version's tag. `scripts/verify-store.sh` reads it;
    # a slot whose stamp is not the tag's commit is not the release, whatever its name says.
    if command -v git >/dev/null 2>&1 && git rev-parse -q --verify HEAD >/dev/null 2>&1; then
        _sc="$(git rev-parse HEAD 2>/dev/null)"
        # dirty = the INPUTS moved (the guarded paths), not "any file in the tree": a CHANGELOG
        # edit at the tagged commit is the normal post-tag reconcile and must not read dirty
        [ -z "$(git status --porcelain -- lib src cbt programs scripts bootstrap cyrius.cyml build 2>/dev/null)" ] || _sc="$_sc dirty"
        printf '%s\ntree-matches-tag: %s\n' "$_sc" "${_RS_TREE_MATCHES_TAG:-untagged}" > "$CYRIUS_HOME/versions/$VERSION/SOURCE_COMMIT"
    fi

    # v5.7.22: re-link ~/.cyrius/bin → versions/$VERSION/bin so the
    # PATH-resolved cyrius/cycc/cyrfmt/cyrlint binaries match the
    # version we just refreshed. Pre-v5.7.22, --refresh-only updated
    # the snapshot but left the bin/ symlink pointing at whatever
    # version was previously active. Local devs running version-bump.sh
    # back-to-back saw `cyrius --version` reporting a stale binary
    # while ~/.cyrius/current already advanced (footgun, not breakage).
    # v6.6.6: through _switch_active — atomic per link, both-or-neither, and the legacy
    # real-directory state still cleaned out (the only thing the old `rm -rf` was for).
    if [ "${CYRIUS_NO_ACTIVATE:-0}" = "1" ]; then
        info "CYRIUS_NO_ACTIVATE=1 — leaving the active version at $(cat "$CYRIUS_HOME/current" 2>/dev/null || echo '?')"
    elif ! _switch_active "$CYRIUS_HOME/versions/$VERSION"; then
        err "could not re-point $CYRIUS_HOME/bin + lib at $VERSION — the previous toolchain is unchanged"
    fi

    # v6.0.36: install the build-artifact pre-commit hook when refreshing
    # from inside the git repo, so a fresh clone (or any version-bump) is
    # protected from committing a contaminated build/cycc. See
    # docs/development/issues/archived/2026-05-13-build-artifact-precommit-hook.md.
    if [ -d .git ] && [ -f scripts/hooks/pre-commit ]; then
        cp scripts/hooks/pre-commit .git/hooks/pre-commit && \
            chmod +x .git/hooks/pre-commit && \
            info "installed build-artifact pre-commit hook (.git/hooks/pre-commit)"
    fi

    info "refreshed $_refreshed bins/scripts + $_lib_count stdlib files"
    exit 0
fi

printf "\n${BOLD}Cyrius Installer${RESET}\n\n"

# ── Resolve version ──

if [ -z "$VERSION" ]; then
    _VERSION_FROM_LATEST=1   # 6.6.20 (SEC-07): not the caller's choice — see _signed_required_enforce
    VERSION=$(curl -sSf "https://api.github.com/repos/${REPO}/releases/latest" 2>/dev/null | \
        grep '"tag_name"' | sed 's/.*"tag_name": *"\([^"]*\)".*/\1/' || echo "")
    if [ -z "$VERSION" ]; then
        # API rate-limited or offline — fall back to the VERSION file on main
        VERSION=$(curl -sSf "https://raw.githubusercontent.com/${REPO}/main/VERSION" 2>/dev/null | tr -d '[:space:]')
    fi
    if [ -z "$VERSION" ]; then
        err "could not resolve latest version (GitHub API + raw VERSION both unreachable). Set CYRIUS_VERSION=<tag> and retry."
    fi
fi

info "version:  ${VERSION}"
info "arch:     ${ARCH}"
info "home:     ${CYRIUS_HOME}"
echo ""

# ── Download tarball or bootstrap from source ──

DOWNLOAD_URL="https://github.com/${REPO}/releases/download/${VERSION}"
TARBALL="cyrius-${VERSION}-${ARCH}-${OS_SUFFIX}.tar.gz"
# v6.6.6: CHECKED. An unchecked mktemp -d leaves TMPDIR empty on a full/unwritable temp dir, and
# every "$TMPDIR/x" below then becomes "/x" — the install writes at the filesystem ROOT (and the
# closing `rm -rf "$TMPDIR"` becomes `rm -rf ""`). CHANGELOG [6.6.6]
TMPDIR=$(mktemp -d) && [ -d "$TMPDIR" ] || { echo "error: mktemp -d failed — no private directory to stage the install in" >&2; exit 1; }
# 6.6.20: the staging dir (the tarball, its extracted tree, a source clone) is removed on EVERY
# exit — each refusal below (`err` is `exit 1`), a `set -e` failure (a corrupt tarball's tar),
# and a signal. It was removed in one place, at the end of a SUCCESSFUL install, so every
# refusal left <TMPDIR>/tmp.XXXXXXXXXX/ behind holding the tarball and its tree (the 9.9.9
# gate alone left three per check.sh). The signal traps EXIT, so the EXIT trap does the rm and
# the script stops; a trap that only removed the dir would carry on without it. Held under its
# own name so nothing that reassigns TMPDIR can redirect the rm. CHANGELOG [6.6.20]
_INSTALL_STAGE="$TMPDIR"
trap 'rm -rf "$_INSTALL_STAGE"' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
installed=0

# CYRIUS_INSTALL_TARBALL=/path/to/tarball installs from a local file
# instead of fetching from the release page — used to test the real
# install flow against a locally-built tarball (and for offline installs).
_got_tarball=0
if [ -n "${CYRIUS_INSTALL_TARBALL:-}" ]; then
    # A path with no file was passed over without a word, and the install went to the network. CHANGELOG [6.8.4]
    [ -f "$CYRIUS_INSTALL_TARBALL" ] || err "CYRIUS_INSTALL_TARBALL names no file: $CYRIUS_INSTALL_TARBALL"
    info "installing from local tarball: $CYRIUS_INSTALL_TARBALL"
    # the release-integrity hardening item (v6.2.30): if a .sha256 sidecar sits next to the explicit local
    # tarball, verify it fail-closed; absent a sidecar this trusted offline
    # hook proceeds (it points at a file the operator built/placed themselves).
    if [ -f "${CYRIUS_INSTALL_TARBALL}.sha256" ]; then
        _lt_dir=$(dirname "$CYRIUS_INSTALL_TARBALL")
        _lt_base=$(basename "$CYRIUS_INSTALL_TARBALL")
        cd "$_lt_dir"
        if _verify_checksum "${_lt_base}.sha256"; then
            cd - > /dev/null
            info "checksum verified (local sidecar)"
        else
            _lt_vc=$?
            cd - > /dev/null
            if [ "$_lt_vc" -eq 2 ]; then
                err "no SHA-256 tool found (need sha256sum, shasum, or gsha256sum) — cannot verify $CYRIUS_INSTALL_TARBALL; refusing."
            else
                err "checksum mismatch for $CYRIUS_INSTALL_TARBALL — aborting."
            fi
        fi
    fi
    cp "$CYRIUS_INSTALL_TARBALL" "$TMPDIR/$TARBALL"
    _got_tarball=1
else
    info "downloading Cyrius ${VERSION}..."
    if curl -sSfL "${DOWNLOAD_URL}/${TARBALL}" -o "$TMPDIR/$TARBALL" 2>/dev/null; then
        # the release-integrity hardening item (v6.2.30): the published .sha256 is REQUIRED and the match is
        # fail-closed. Pre-fix this fetched the sidecar "if available" and on a
        # mismatch printed "continuing anyway" then installed the tarball
        # regardless — the advisory-integrity hole the sovereignty stance exists
        # to remove. A missing sidecar or a mismatch now aborts the install.
        if ! curl -sSfL "${DOWNLOAD_URL}/${TARBALL}.sha256" -o "$TMPDIR/checksum" 2>/dev/null; then
            err "could not fetch ${TARBALL}.sha256 — refusing to install an unverified release (set CYRIUS_INSTALL_TARBALL=<local-tarball> for an explicit offline install)."
        fi
        cd "$TMPDIR"
        if _verify_checksum checksum; then
            cd - > /dev/null
            info "checksum verified"
        else
            _vc=$?
            cd - > /dev/null
            if [ "$_vc" -eq 2 ]; then
                err "no SHA-256 tool found (need sha256sum, shasum, or gsha256sum) — cannot verify ${TARBALL}; refusing to install unverified."
            else
                err "checksum mismatch for ${TARBALL} — aborting (corrupted or tampered download)."
            fi
        fi
        # the release-signing hardening item (v6.2.31): if a trusted prior cyrsign is present (upgrade path),
        # additionally verify the release Ed25519 signature; fail-closed on a bad
        # signature. First install has no prior verifier → the HTTPS + .sha256
        # above is the floor (TOFU); the signature guards every later upgrade and
        # manual `cyrsign verify`.
        if _verify_signature; then
            info "signature verified (Ed25519)"
            _signed_floor_pin
        else
            _vs=$?
            if [ "$_vs" -eq 1 ]; then
                err "release signature verification FAILED for ${VERSION} — refusing (tampered SHA256SUMS or wrong key)."
            elif [ "$_vs" -eq 3 ]; then
                # 6.6.20 (SEC-07): a verifier is here and the signature is not — refused at or
                # above the first signed release, whatever this machine's TOFU floor says.
                _signed_required_enforce
                _signed_floor_enforce
                if _predates_signing "$VERSION" && [ "$_VERSION_FROM_LATEST" != "1" ]; then
                    info "signature check skipped (pre-signing release $VERSION, requested by name; integrity is HTTPS + SHA256)"
                else
                    info "signature check skipped (CYRIUS_ALLOW_UNSIGNED=1; integrity is HTTPS + SHA256 only)"
                fi
            else
                # No trusted verifier on this machine (first install). the release-integrity hardening item anti-downgrade: an
                # unsigned release at/above a previously-verified signed floor is still refused
                # (fail-closed) unless CYRIUS_ALLOW_UNSIGNED=1.
                _signed_floor_enforce
                info "signature check skipped (no prior cyrsign; integrity is HTTPS + SHA256)"
            fi
        fi
        _got_tarball=1
    fi
fi

if [ "$_got_tarball" -eq 1 ]; then
    tar xzf "$TMPDIR/$TARBALL" -C "$TMPDIR"
    EXTRACTED="$TMPDIR/cyrius-${VERSION}-${ARCH}-${OS_SUFFIX}"

    # The slot versions/<v> is made only when the archive has a bin/ and a lib/. It was made before the download: an
    # install that stopped left it empty, or with programs and no stdlib, and `cyriusly list` showed <v> as installed.
    # Over an <v> that was installed, it had already replaced the programs. CHANGELOG [6.8.4]
    [ -d "$EXTRACTED" ] \
        || err "${CYRIUS_INSTALL_TARBALL:-$TARBALL} is the archive of another version or another machine: it holds $(tar tzf "$TMPDIR/$TARBALL" | sed 's|^\./||; s|/.*||' | sort -u | tr '\n' ' ')and this install wants cyrius-${VERSION}-${ARCH}-${OS_SUFFIX} (CYRIUS_VERSION names the version)"
    [ -n "$(ls -A "$EXTRACTED/bin" 2>/dev/null)" ] \
        || err "release tarball for ${ARCH}-${OS_SUFFIX} has no bin/ — refusing to install a toolchain with no compiler. This is a release-packaging bug; please report it."
    [ -n "$(ls -A "$EXTRACTED/lib" 2>/dev/null)" ] \
        || err "release tarball for ${ARCH}-${OS_SUFFIX} has no lib/ — refusing to install a toolchain with no stdlib. This is a release-packaging bug; please report it."
    mkdir -p "$CYRIUS_HOME/versions/$VERSION/bin"

    # v6.6.1 — per-file atomic install. `cp -r` here overwrote the RUNNING cyriusly
    # when reinstalling the active version (ETXTBSY). Directories (bin/lib) still
    # copy recursively; regular files go through the rename path.
    for _eb in "$EXTRACTED/bin"/*; do
        [ -e "$_eb" ] || continue
        if [ -d "$_eb" ]; then
            cp -r "$_eb" "$CYRIUS_HOME/versions/$VERSION/bin/"
        else
            _install_file "$_eb" "$CYRIUS_HOME/versions/$VERSION/bin" 755
        fi
    done
    # macOS ships unsigned cross-built Mach-O binaries; an unsigned
    # binary is AMFI-SIGKILL'd on first exec. Ad-hoc codesign each at
    # install time (shell scripts harmlessly fail and are skipped).
    if [ "$OS_SUFFIX" = "macos" ] && command -v codesign > /dev/null 2>&1; then
        for _b in "$CYRIUS_HOME/versions/$VERSION/bin"/*; do
            [ -f "$_b" ] || continue
            if head -c4 "$_b" | od -An -tx1 | tr -d ' \n' | grep -qiE "cffaedfe|cefaedfe|feedface|feedfacf"; then
                codesign -s - -f "$_b" 2>/dev/null || warn "codesign failed for $(basename "$_b")"
            fi
        done
        info "codesigned macOS binaries (ad-hoc)"
    fi
    info "binaries installed"

    # v6.0.62: copy the stdlib CONTENTS into a pre-created dir
    # (mkdir + cp -R src/.) rather than the whole-dir form
    # (cp -r src dest/). The whole-dir form returned 0 yet left
    # versions/<v>/lib MISSING on the GitHub macos-15-arm64 runner
    # (yantra CI, 6.0.59+): install printed "standard library installed"
    # and succeeded, but `cyrius lib sync` then failed with "snapshot lib
    # not found". Not reproducible on ecb — a runner-image cp quirk — but
    # the contents-into-premade-dir pattern is exactly what the downstream
    # backfill workaround proved works there, and it matches the bin copy
    # above. Assert non-empty + fail loud so a packaging regression can
    # never again masquerade as success (the macOS-rot lesson). See
    # 2026-06-04-macos-install-lib-snapshot-missing-breaks-lib-sync.md.
    rm -rf "$CYRIUS_HOME/versions/$VERSION/lib"
    mkdir -p "$CYRIUS_HOME/versions/$VERSION/lib"
    cp -R "$EXTRACTED/lib/." "$CYRIUS_HOME/versions/$VERSION/lib/"
    [ -n "$(ls -A "$CYRIUS_HOME/versions/$VERSION/lib" 2>/dev/null)" ] \
        || err "stdlib snapshot empty after copy from $EXTRACTED/lib — release-packaging/cp bug"
    info "standard library installed"

    # v6.0.60: cyrius-init scaffolding templates → versions/<v>/programs/ so the
    # cyrius-init binary finds them via its F_GETPATH-resolved root.
    if [ -d "$EXTRACTED/programs/cyrius-init-templates" ]; then
        # Same contents-into-premade-dir pattern as the stdlib copy above —
        # the whole-dir `cp -r dir dest/` form is unreliable on the macOS runner.
        rm -rf "$CYRIUS_HOME/versions/$VERSION/programs/cyrius-init-templates"
        mkdir -p "$CYRIUS_HOME/versions/$VERSION/programs/cyrius-init-templates"
        cp -R "$EXTRACTED/programs/cyrius-init-templates/." "$CYRIUS_HOME/versions/$VERSION/programs/cyrius-init-templates/"
        info "cyrius-init templates installed"
    fi

    # 6.7.3 (the cyriusly cmdtools CWD-script bug): the shell twin (see _install_twin). Lenient here — a tarball cut before
    # 6.7.3 has no scripts/, and every 6.7.3+ builder stages one.
    if _install_twin "$EXTRACTED/scripts/cyriusly" ""; then info "cyriusly shell twin installed"; fi

    installed=1
fi

if [ "$installed" -eq 0 ] && [ "$OS_SUFFIX" != "linux" ]; then
    # What a source install builds are Linux programs, so macOS and Windows have the published archive alone.
    err "no prebuilt Cyrius ${VERSION} for ${ARCH}-${OS_SUFFIX} could be fetched, and a source install runs on x86_64 Linux only. Check the release assets for this tag."
fi
if [ "$installed" -eq 0 ] && [ "$ARCH" = riscv64 ] && ! _version_ge "$VERSION" 6.8.4; then
    # Before the signature rule below, which would call an archive that never was a stripped one.
    err "there is no Cyrius ${VERSION} for ${ARCH}-${OS_SUFFIX}: the first release that has one is 6.8.4. Ask for that one or a later one: CYRIUS_VERSION=6.8.4 sh install.sh"
fi

if [ "$installed" -eq 0 ]; then
    # No tarball — bootstrap from source.
    # ⛔ 6.6.20 (SEC-07): the SAME rule as a stripped signature, BEFORE anything is cloned. Every
    # signed-era release publishes its x86_64- and aarch64-linux tarballs, and since 6.8.4 its
    # riscv64-linux one (release.yml's publish job needs the three builds), so with a trusted
    # verifier present a tarball that cannot be fetched for a release at or above 6.2.31 was
    # stripped — and this branch cloned the tag and ran its bootstrap/bootstrap.sh with no
    # signature or floor check at all. Measured: cyrsign in
    # $CYRIUS_HOME/bin, signed-since 6.6.19, CYRIUS_VERSION=6.6.19, every download 404 -> "no
    # prebuilt release found", `git clone --branch 6.6.19`, the clone's bootstrap.sh RAN, the
    # verifier never called. The TOFU floor guards the no-verifier case, as on the tarball path.
    # CHANGELOG [6.6.20]
    if _find_verifier; then
        _signed_required_enforce "the release tarball ${TARBALL} could not be fetched, and a source clone is code nothing can verify — a stripped release, not a missing build"
    fi
    _signed_floor_enforce
    warn "no prebuilt release found, bootstrapping from source..."
    cd "$TMPDIR"
    # the release-integrity hardening item (v6.2.30): clone the immutable tag ONLY. Pre-fix, a failed tag
    # clone silently fell back to `git clone --depth 1` (the default branch /
    # untrusted HEAD), so a missing/renamed/force-pushed tag installed `main`
    # instead of the requested release. A tag-clone failure is now fatal.
    # 6.8.4: where no x86_64 Linux program starts, neither the tag nor git helps, and the line named nothing that does. The
    # clone's seed cannot be asked before there is a clone, so every other machine is told what to do if it cannot.
    # CHANGELOG [6.8.4]
    _no_clone=""
    [ "$ARCH" = x86_64 ] || _no_clone=" A source install also needs a machine that starts x86_64 Linux programs. Where this one cannot, try again later, or ask for a release that has an archive for ${ARCH}-${OS_SUFFIX}: CYRIUS_VERSION=<version> sh install.sh"
    git clone --depth 1 --branch "$VERSION" "https://github.com/${REPO}.git" cyrius 2>/dev/null \
        || err "no prebuilt Cyrius ${VERSION} for ${ARCH}-${OS_SUFFIX} could be fetched, and could not clone tag ${VERSION} from ${REPO} (refusing to fall back to the default branch — untrusted HEAD). Verify the tag exists, and that git is installed.${_no_clone}"
    cd cyrius
    # Asked of the clone's own seed, before anything in the clone runs (see _seed_starts). Through 6.8.3 this went on to
    # "Exec format error" from bootstrap.sh. CHANGELOG [6.8.4]
    [ "$ARCH" != x86_64 ] || _seed_starts bootstrap/asm \
        || err "no prebuilt Cyrius ${VERSION} for ${ARCH}-${OS_SUFFIX} could be fetched, and the source install stops: bootstrap/asm, the seed, does not start in the clone: $(_seed_why bootstrap/asm); is $(dirname "$_INSTALL_STAGE") on a file system mounted noexec? Another place for the clone: TMPDIR=<directory> sh install.sh"
    _seed_starts bootstrap/asm \
        || err "no prebuilt Cyrius ${VERSION} for ${ARCH}-${OS_SUFFIX} could be fetched, and this machine cannot build it: a source install begins with bootstrap/asm and build/cycc, which are x86_64 Linux programs. Try again, or ask for a release that has an archive for ${ARCH}-${OS_SUFFIX}: CYRIUS_VERSION=<version> sh install.sh"

    sh bootstrap/bootstrap.sh
    chmod +x build/cycc

    # Verify self-hosting.
    # v6.6.6: staged in the private $TMPDIR, not at /tmp/cc5_verify{,2}. Those were fixed names
    # in a world-writable directory holding a COMPILER this script then ran: another local user
    # could create them first (the sticky bit stops a delete, not a create) and the `>` would
    # follow their symlink, or they could replace the binary between the two runs. Two installs
    # at once also clobbered each other. Same defect as CYRIUS-2026-0007 in scripts/ci.sh. CHANGELOG [6.6.6]
    _sh1="$TMPDIR/cc5_verify"
    _sh2="$TMPDIR/cc5_verify2"
    cat src/main.cyr | ./build/cycc > "$_sh1"
    chmod +x "$_sh1"
    cat src/main.cyr | "$_sh1" > "$_sh2"
    if cmp -s "$_sh1" "$_sh2"; then
        info "self-hosting verified"
    else
        warn "self-hosting check failed, using committed cycc"
    fi
    rm -f "$_sh1" "$_sh2"

    # Build tools from cyrius.cyml [release].bins + cross_bins
    # (single source of truth introduced at v5.4.18). cyrius itself is
    # special-cased below because its source lives in cbt/, not programs/.
    #
    # v5.8.53: stderr no longer suppressed via `2>/dev/null` and the
    # `|| true` shell trick is gone. Pre-fix, a build failure produced
    # no diagnostic and the downstream `cp` step silently dropped the
    # missing artifact — exactly the trap that froze cycc_aarch64 from
    # v5.8.46 → v5.8.52. Now: capture stderr to a tempfile, surface
    # warnings/notes (cycc emits a "note: N unreachable fns" diagnostic
    # that's normal), and warn loudly if the build itself fails.
    _build_tool() {
        local target="$1"
        local source="$2"
        local err_log
        err_log=$(mktemp) && [ -f "$err_log" ] || { echo "error: mktemp failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
        if cat "$source" | _tool_cc "$target" > "./build/$target" 2>"$err_log"; then
            chmod +x "./build/$target"
            if [ -s "$err_log" ]; then sed 's/^/    /' "$err_log" >&2; fi
            rm -f "$err_log"
        else
            warn "failed to build $target from $source:"
            sed 's/^/    /' "$err_log" >&2
            rm -f "$err_log"
            rm -f "./build/$target"
        fi
    }

    _BINS=$(_parse_release_array bins)
    _CROSS_BINS=$(_parse_release_array cross_bins)
    for tool in $_BINS; do
        if [ "$tool" = "cycc" ] || [ "$tool" = "cyrius" ]; then continue; fi
        if [ -f "programs/${tool}.cyr" ]; then
            _build_tool "$tool" "programs/${tool}.cyr"
        fi
    done
    # cyrius build tool (lives in cbt/cyrius.cyr, not programs/)
    if [ -f cbt/cyrius.cyr ]; then
        _build_tool "cyrius" "cbt/cyrius.cyr"
    fi

    # Cross-compiler(s)
    if [ -f src/main_aarch64.cyr ]; then
        _build_tool "cycc_aarch64" "src/main_aarch64.cyr"
    fi
    # cx arc: cx bytecode compiler — plain build/cycc compiling src/main_cx.cyr
    # (no env, unlike cycc_win). cxvm (the .cyx runtime) rides the bins loop free
    # via programs/cxvm.cyr. Both let an installed cyrius reach --target=cx /
    # `cyrius run *.cyx` without repo sources (the JIT fallback needs src/).
    if [ -f src/main_cx.cyr ]; then
        _build_tool "cycc_cx" "src/main_cx.cyr"
    fi
    # The riscv64 Linux compiler, for `cyrius build --riscv64`. CHANGELOG [6.8.2]
    if [ -f src/main_riscv64.cyr ]; then
        _build_tool "cycc_riscv64" "src/main_riscv64.cyr"
    fi
    # v6.0.50: PE compiler — build cycc_win from src/main_win.cyr with
    # CYRIUS_TARGET_WIN=1 (the x86 cycc emits a PE32+ cycc). Unfreezes it
    # from the frozen cc5_win 5.11.69 binary the copy-step shipped forward
    # (which couldn't resolve the 6.0.x stdlib WIN closure). _build_tool
    # can't set the env, so inline the build.
    if [ -f src/main_win.cyr ] && [ -x build/cycc ]; then
        info "building cycc_win from src/main_win.cyr (CYRIUS_TARGET_WIN=1 → PE32+)"
        if cat src/main_win.cyr | CYRIUS_TARGET_WIN=1 ./build/cycc > build/cycc_win 2>/dev/null; then
            chmod +x build/cycc_win
        else
            warn "cycc_win build failed — falling back to existing build/cycc_win if present"
        fi
    fi

    # Copy binaries. The slot is made here, when there is something to put in it.
    mkdir -p "$CYRIUS_HOME/versions/$VERSION/bin"
    for bin in $_BINS $_CROSS_BINS; do
        if [ -x "./build/$bin" ]; then
            _install_file "./build/$bin" "$CYRIUS_HOME/versions/$VERSION/bin" 755
        fi
    done
    _install_file bootstrap/asm "$CYRIUS_HOME/versions/$VERSION/bin" 755

    # Scripts from [release].scripts (cyrius-repl.sh, cyrius-watch.sh, cyrius-prompt-info — the
    # compiled cyriusly rides the bins loop above, its shell twin the line after this loop)
    # v5.11.69: shim scripts (cyrius-init/port/repl) live in
    # scripts/shims/ — look there first, fall through to flat scripts/.
    _SCRIPTS=$(_parse_release_array scripts)
    for script in $_SCRIPTS; do
        if [ -f "scripts/shims/$script" ]; then
            _install_file "scripts/shims/$script" "$CYRIUS_HOME/versions/$VERSION/bin" 755
        elif [ -f "scripts/$script" ]; then
            _install_file "scripts/$script" "$CYRIUS_HOME/versions/$VERSION/bin" 755
        fi
    done
    # 6.7.3 (the cyriusly cmdtools CWD-script bug): the shell twin the compiled cyriusly's `cmdtools` runs (see _install_twin)
    if _install_twin scripts/cyriusly "$_BINS"; then info "cyriusly shell twin installed"; fi

    # Copy stdlib
    if [ -d lib ]; then
        cp -r lib "$CYRIUS_HOME/versions/$VERSION/"
    fi

    # The cyrius-init scaffolding templates → versions/<v>/programs/, where the cyrius-init binary
    # resolves <root>/programs/cyrius-init-templates. The refresh-only and tarball paths shipped
    # them; this one did not, so `cyrius init` / `cyrius port` had no templates after a source
    # install. Same contents-into-premade-dir copy as the tarball path. CHANGELOG [6.7.7]
    if [ -d programs/cyrius-init-templates ]; then
        rm -rf "$CYRIUS_HOME/versions/$VERSION/programs/cyrius-init-templates"
        mkdir -p "$CYRIUS_HOME/versions/$VERSION/programs/cyrius-init-templates"
        cp -R programs/cyrius-init-templates/. "$CYRIUS_HOME/versions/$VERSION/programs/cyrius-init-templates/"
        info "cyrius-init templates installed"
    fi

    cd /
    info "bootstrapped from source"
fi

# (the staging dir goes with the EXIT trap above — not here: the steps below still run children
# that inherit TMPDIR when the caller exported it, and clang pointed at a removed TMPDIR fails
# "unable to make temporary file" — measured; gcc falls back to /tmp)

# ── Set active version ──

# v6.6.2 — `current` is part of ACTIVATION too; guarding only the bin/lib symlinks
# would leave the wrapper resolving a version whose directories no longer match.
if [ "${CYRIUS_NO_ACTIVATE:-0}" != "1" ]; then echo "$VERSION" > "$CYRIUS_HOME/current"; fi
# Copy VERSION file so cyrius can read it from install directory
echo "$VERSION" > "$CYRIUS_HOME/versions/$VERSION/VERSION"

# ── Create symlinks (directory-level, version-agnostic) ──

# ⛔ v6.6.2 — CYRIUS_NO_ACTIVATE=1 INSTALLS WITHOUT SWITCHING THE ACTIVE VERSION.
#
# WHY IT EXISTS. `install.sh` ACTIVATES whatever it installs: it repoints `~/.cyrius/bin` and
# `~/.cyrius/lib` at the version just installed and writes `current`. That is right for the normal
# case and wrong for a RESTORE. `~/.cyrius/lib` is the default stdlib source every `cyrius deps`
# reads, so restoring an old version in a loop leaves the machine's stdlib pointing at whichever
# version happened to be installed last — a naive restore loop over 27 versions ended with the box
# on 6.2.6 and `~/.cyrius/lib` holding a 2026-era stdlib.
#
# THAT MATTERS NOW because the 2026-09-07 toolchain wipe left 104 of 126 sibling manifests pinning
# a version with no snapshot, and restoring them is Phase 0 of the v6.6.2 ecosystem migration.
# With this flag a restore is a pure ADD: the files land under versions/<v>/ and nothing else moves.
#
#   for v in <the missing ones>; do CYRIUS_NO_ACTIVATE=1 ~/.cyrius/versions/6.6.1/bin/cyriusly install "$v"; done
#
# ⚠ Deliberately opt-IN. The default stays "install means activate", because that is what a user
# typing `cyriusly install <newer>` means, and silently not activating would be its own surprise.
if [ "${CYRIUS_NO_ACTIVATE:-0}" = "1" ]; then
    info "CYRIUS_NO_ACTIVATE=1 — installed $VERSION without activating it (active stays $(cat "$CYRIUS_HOME/current" 2>/dev/null || echo '?'))"
else
info "linking directories..."
# v6.6.6: see _switch_active — never `rm -rf` the live links and then re-create them.
if ! _switch_active "$CYRIUS_HOME/versions/$VERSION"; then
    err "could not re-point $CYRIUS_HOME/bin + lib at $VERSION — the previous toolchain is unchanged"
fi
fi

# ── Install version manager ──
# cyriusly lives in scripts/cyriusly (committed source of truth). The
# release tarball ships it under bin/, so the tarball path already has
# it. The source-bootstrap path also copies it from scripts/. This
# block is a safety net for stale tarballs (pre-5.4.12) that didn't
# include cyriusly — fetch it from the matching tag.
if [ ! -x "$CYRIUS_HOME/bin/cyriusly" ]; then
    if curl -sSfL "https://raw.githubusercontent.com/${REPO}/${VERSION}/scripts/cyriusly" \
        -o "$CYRIUS_HOME/bin/cyriusly" 2>/dev/null; then
        chmod +x "$CYRIUS_HOME/bin/cyriusly"
        info "version manager installed"
    else
        warn "cyriusly not found in tarball and fetch failed — run 'cyrius pulsar' from a repo to install it"
    fi
fi

# ── Build dlopen-helper (v5.5.28) ──
# lib/fdlopen.cyr (foreign-dlopen pattern for static-binary access to
# full glibc state) invokes a tiny C helper built against the host
# libc. Compile at install time; cache version-agnostically at
# $CYRIUS_HOME/dlopen-helper (helper is tied to host libc, not to
# the cyrius version). fdlopen is opt-in, so a helper that cannot be
# built is a warning and never stops the install.
# 6.8.2: the source is C, so no archive has it, and a source install has left its clone by now: outside a checkout
# there is nothing to build from. That was skipped without a word on every release install; it is one line now, with what
# needs the helper and how to build it (lib/fdlopen.cyr names the same command beside FDL_ERR_HELPER_MISSING).
# CHANGELOG [6.8.2]
_DLOPEN_HELPER_SRC=""
if [ "$_HAS_DLOPEN_HELPER" = 0 ]; then
    :
elif [ -f "programs/dlopen-helper.c" ]; then
    _DLOPEN_HELPER_SRC="programs/dlopen-helper.c"
elif [ -f "$CYRIUS_HOME/versions/$VERSION/bin/dlopen-helper.c" ]; then
    _DLOPEN_HELPER_SRC="$CYRIUS_HOME/versions/$VERSION/bin/dlopen-helper.c"
elif [ ! -e "$CYRIUS_HOME/dlopen-helper" ]; then
    warn "no dlopen-helper here: lib/fdlopen.cyr, and the libssl backend of lib/tls.cyr, do not work without it. To build it, in a cyrius checkout: cc -O2 -fPIE -pie -o ~/.cyrius/dlopen-helper programs/dlopen-helper.c -ldl"
fi
if [ -n "$_DLOPEN_HELPER_SRC" ]; then
    if command -v cc > /dev/null 2>&1; then
        _CC=cc
    elif command -v gcc > /dev/null 2>&1; then
        _CC=gcc
    else
        _CC=""
    fi
    if [ -n "$_CC" ]; then
        if "$_CC" -O2 -fPIE -pie -o "$CYRIUS_HOME/dlopen-helper" \
            "$_DLOPEN_HELPER_SRC" -ldl 2>/dev/null; then
            info "dlopen-helper compiled (v5.5.28 foreign-dlopen)"
        else
            warn "dlopen-helper compile failed — fdlopen will report FDL_ERR_HELPER_MISSING"
        fi
    else
        warn "no C compiler found — fdlopen unavailable (install cc or gcc)"
    fi
    # Stash the source so the refresh-only path can rebuild after
    # a host libc upgrade without needing the original checkout.
    mkdir -p "$CYRIUS_HOME/versions/$VERSION/bin"
    cp "$_DLOPEN_HELPER_SRC" "$CYRIUS_HOME/versions/$VERSION/bin/dlopen-helper.c"

    # v6.1.29 — trusted system helper for setuid-root consumers (e.g. shakti).
    # The $CYRIUS_HOME copy lives in the invoking user's $HOME, which a non-root
    # caller of a setuid binary can replace — so fdlopen_init_trusted() refuses
    # it and resolves a ROOT-OWNED system path instead. Install that path here
    # when we have the privilege (running as root); otherwise note how to get it.
    if [ -n "$_CC" ]; then
        if [ "$(id -u)" = "0" ]; then
            mkdir -p /usr/lib/cyrius
            if "$_CC" -O2 -fPIE -pie -o /usr/lib/cyrius/dlopen-helper \
                "$_DLOPEN_HELPER_SRC" -ldl 2>/dev/null; then
                chown root:root /usr/lib/cyrius/dlopen-helper 2>/dev/null || true
                chmod 0755 /usr/lib/cyrius/dlopen-helper
                info "trusted system dlopen-helper installed: /usr/lib/cyrius/dlopen-helper (root:root 0755)"
            else
                warn "system dlopen-helper compile failed — fdlopen_init_trusted will report FDL_ERR_UNTRUSTED"
            fi
        else
            info "skipping /usr/lib/cyrius/dlopen-helper (not root); setuid consumers (fdlopen_init_trusted) need 'sudo sh install.sh' for the trusted helper"
        fi
    fi
fi

# ── Setup PATH ──

add_to_path() {
    local profile="$1"
    if [ -f "$profile" ]; then
        if ! grep -q "\.cyrius/bin" "$profile" 2>/dev/null; then
            printf '\n# Cyrius\nexport PATH="$HOME/.cyrius/bin:$PATH"\n' >> "$profile"
            return 0
        fi
    fi
    return 1
}

path_added=0
for rc in "$HOME/.zshrc" "$HOME/.bashrc" "$HOME/.profile"; do
    if [ -f "$rc" ]; then
        add_to_path "$rc" && path_added=1 && info "PATH added to $(basename $rc)"
    fi
done
if [ "$path_added" -eq 0 ]; then
    add_to_path "$HOME/.profile" && info "PATH added to .profile" || true
fi

# ── Starship prompt integration ──

STARSHIP_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/starship.toml"
if [ -f "$STARSHIP_CONFIG" ] && command -v starship > /dev/null 2>&1; then
    if ! grep -q "custom.cyrius" "$STARSHIP_CONFIG" 2>/dev/null; then
        cat >> "$STARSHIP_CONFIG" << 'STARSHIP'

[custom.cyrius]
command = """if [ -f bootstrap/asm ]; then cat VERSION 2>/dev/null; else cycc --version 2>/dev/null | awk '{print $2}' || cat ~/.cyrius/current 2>/dev/null || echo '?'; fi"""
when = "test -f cyrius.cyml || test -f cyrius.toml"
symbol = "𝕮"
style = "bg:teal"
format = '[[ $symbol( $output) ](fg:base bg:teal)]($style)'
detect_files = ["cyrius.cyml", "cyrius.toml"]
STARSHIP
        info "Starship prompt configured (shows toolchain version in Cyrius projects)"
    fi
elif command -v starship > /dev/null 2>&1; then
    # Starship installed but no config — create minimal config with cyrius section
    mkdir -p "$(dirname "$STARSHIP_CONFIG")"
    cat > "$STARSHIP_CONFIG" << 'STARSHIP'
[custom.cyrius]
command = """if [ -f bootstrap/asm ]; then cat VERSION 2>/dev/null; else cycc --version 2>/dev/null | awk '{print $2}' || cat ~/.cyrius/current 2>/dev/null || echo '?'; fi"""
when = "test -f cyrius.cyml || test -f cyrius.toml"
symbol = "𝕮"
style = "bg:teal"
format = '[[ $symbol( $output) ](fg:base bg:teal)]($style)'
detect_files = ["cyrius.cyml", "cyrius.toml"]
STARSHIP
    info "Starship config created with Cyrius prompt"
fi

# ── Summary ──

printf "\n${BOLD}Cyrius ${VERSION} installed successfully!${RESET}\n\n"

# What was installed, read from the slot. The lists of cyrius.cyml cannot say it here: an archive has no
# cyrius.cyml and a source install has left its clone, so a list read from it was empty. A compiler named for THIS
# machine is no cross-compiler: Apple Silicon's cycc_aarch64 is its cycc under a second name. CHANGELOG [6.8.2]
echo "  Toolchain:"
for bin in "$CYRIUS_HOME/versions/$VERSION/bin"/*; do
    if [ -f "$bin" ] && [ -x "$bin" ]; then
        _kind=""
        case "${bin##*/}" in
            "cycc_$ARCH"|"cycc-native-$ARCH") ;;
            cycc_*|cycc-native-*) _kind=" (cross-compiler)" ;;
        esac
        printf "    ${GREEN}+${RESET} %s\n" "${bin##*/}$_kind"
    fi
done
echo ""
echo "  To get started:"
printf "    ${DIM}# restart your shell, or:${RESET}\n"
echo "    export PATH=\"\$HOME/.cyrius/bin:\$PATH\""
echo ""
printf "    ${DIM}# create a new project:${RESET}\n"
echo "    cyrius init myproject"
echo "    cd myproject"
echo "    cyrius build src/main.cyr build/main"
echo ""
printf "    ${DIM}# manage versions:${RESET}\n"
echo "    cyriusly list"
echo "    cyriusly update"
echo ""
