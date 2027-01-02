#!/bin/sh
# ci.sh — install Cyrius from latest release for CI pipelines
# Usage: sh scripts/ci.sh [version]
# Pulls the x86_64-linux release tarball, verifies it, installs it as ~/.cyrius/versions/<v> and
# links its bin/ and lib/ as ~/.cyrius/bin and ~/.cyrius/lib. A machine that cannot start x86_64
# Linux programs is refused: scripts/install.sh takes each machine's own archive.

set -e

# 6.6.20 (SEC-07): whether the version came from the caller or from the "latest" lookup — an
# auto-resolved version older than the first signed release is refused below.
_VERSION_FROM_LATEST=0
[ -n "${1:-}" ] || _VERSION_FROM_LATEST=1
VERSION="${1:-$(curl -sf https://api.github.com/repos/MacCracken/cyrius/releases/latest | grep '"tag_name"' | head -1 | sed 's/.*"tag_name": "//;s/".*//')}"

if [ -z "$VERSION" ]; then
    echo "error: could not determine version"
    exit 1
fi

CYRIUS_HOME="${CYRIUS_HOME:-$HOME/.cyrius}"
TARBALL="cyrius-${VERSION}-x86_64-linux.tar.gz"
URL="https://github.com/MacCracken/cyrius/releases/download/${VERSION}/${TARBALL}"

# ⛔ CYRIUS-2026-0007 (v6.6.6) — EVERY downloaded artifact lands in a PRIVATE directory, never a fixed
# /tmp name. This script used /tmp/$TARBALL, /tmp/$TARBALL.sha256, /tmp/SHA256SUMS,
# /tmp/SHA256SUMS.sig, /tmp/cyrius-release.pub and /tmp/cyrius_tsum — six predictable paths, in
# a world-writable directory, holding the tarball being installed AND the three inputs to the
# signature check that is supposed to authorise it. Any local user could create those names
# first (the sticky bit stops them DELETING another user's file, not creating one that does not
# exist yet), own the resulting files, and rewrite them between the download and the verify, or
# between the verify and `tar xzf` — including `cyrius-release.pub`, so the signature would be
# checked against THEIR key. A verification whose inputs another user can swap is not a
# verification. mktemp -d is 0700 and unpredictable, so there is nothing to pre-create and
# nothing to swap. CHANGELOG [6.6.6]
TD=$(mktemp -d) && [ -d "$TD" ] || { echo "error: could not create a private temp directory (TMPDIR=${TMPDIR:-/tmp}) — refusing to stage a release in a shared one" >&2; exit 1; }
chmod 700 "$TD" 2>/dev/null || true
trap 'rm -rf "$TD"' EXIT
trap 'rm -rf "$TD"; exit 1' INT TERM HUP

echo "=== Cyrius CI Setup ==="
echo "  version: $VERSION"
echo "  target:  $CYRIUS_HOME"

echo "  fetching $TARBALL..."
curl -sfL "$URL" -o "$TD/$TARBALL" || {
    echo "error: failed to download $URL"
    exit 1
}

# the release-integrity hardening item (v6.2.30): verify the published .sha256 sidecar fail-closed before
# extracting. Pre-fix, ci.sh curl'd + untarred with NO integrity check at all —
# a CI pipeline installing an unverified toolchain is the supply-chain hole the
# sovereignty stance exists to remove. macOS runners ship `shasum`, not
# `sha256sum`, so try both.
echo "  verifying checksum..."
curl -sfL "${URL}.sha256" -o "$TD/${TARBALL}.sha256" || {
    echo "error: could not fetch ${URL}.sha256 — refusing to install unverified tarball"
    exit 1
}
(
    cd "$TD"
    if command -v sha256sum > /dev/null 2>&1; then
        sha256sum -c "${TARBALL}.sha256" > /dev/null 2>&1
    elif command -v shasum > /dev/null 2>&1; then
        shasum -a 256 -c "${TARBALL}.sha256" > /dev/null 2>&1
    else
        echo "error: no SHA-256 tool (sha256sum/shasum) — cannot verify" >&2
        exit 1
    fi
) || {
    echo "error: checksum mismatch (or no verifier) for $TARBALL — aborting"
    exit 1
}
echo "  checksum verified"
rm -f "$TD/${TARBALL}.sha256"

# the release-signing hardening item (v6.2.31): if a trusted cyrsign is present (a prior install on PATH /
# in $CYRIUS_HOME/bin — the upgrade path), also verify the sovereign Ed25519
# signature over SHA256SUMS against the pinned public key, then confirm this
# tarball matches the SIGNED manifest line. Fail-closed. A fresh CI box with no
# prior cyrsign / an unsigned release falls back to the HTTPS + .sha256 floor.
CYRIUS_RELEASE_PUBKEY="adbde6b11ccf8d86dc760387fa7f4dfbe3942fa318e459fb6e62d1536e254008"
BASE="https://github.com/MacCracken/cyrius/releases/download/${VERSION}"
# ⛔ 6.6.20 (SEC-07): a trusted verifier that cannot fetch the signature is a REFUSAL at or above
# the first signed release. This block skipped whenever SHA256SUMS or its .sig failed to download,
# so with cyrsign on PATH a tampered 6.6.19 served with its tarball + .sha256 and no SHA256SUMS
# installed ("signature check skipped"). Every release since 6.2.31 is signed (release.yml refuses
# to publish one that is not), so the missing pair is a stripped signature. Same rule, same
# constant, as scripts/install.sh — tests/gates/toolchain/install_signature_required.sh holds
# them in step. CHANGELOG [6.6.20]
_FIRST_SIGNED_RELEASE="6.2.31"
# _predates_signing V → true iff V is a WELL-FORMED release version (three decimal fields, no
# leading zero) strictly below the first signed release; anything else must verify.
_predates_signing() {
    case "$1" in ''|*[!0-9.]*|.*|*.|*..*|0[0-9]*|*.0[0-9]*) return 1 ;; esac
    case "$1" in *.*.*.*) return 1 ;; *.*.*) ;; *) return 1 ;; esac
    [ "$1" != "$_FIRST_SIGNED_RELEASE" ] || return 1
    [ "$(printf '%s\n%s\n' "$1" "$_FIRST_SIGNED_RELEASE" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" = "$1" ]
}
_cs=""
if command -v cyrsign > /dev/null 2>&1; then _cs="cyrsign"
elif [ -x "$CYRIUS_HOME/bin/cyrsign" ]; then _cs="$CYRIUS_HOME/bin/cyrsign"; fi
_sig_fetched=0
if [ -n "$_cs" ] && curl -sfL "${BASE}/SHA256SUMS" -o "$TD/SHA256SUMS" 2>/dev/null \
        && curl -sfL "${BASE}/SHA256SUMS.sig" -o "$TD/SHA256SUMS.sig" 2>/dev/null; then
    _sig_fetched=1
fi
if [ -n "$_cs" ] && [ "$_sig_fetched" -eq 0 ]; then
    if _predates_signing "$VERSION" && [ "$_VERSION_FROM_LATEST" != "1" ]; then
        echo "  signature check skipped (pre-signing release $VERSION, requested by name)"
    else
        if _predates_signing "$VERSION"; then
            _sr_why="the latest release resolved to $VERSION, which predates release signing ($_FIRST_SIGNED_RELEASE) — a downgrade to a build nothing can verify"
        else
            _sr_why="every Cyrius release since $_FIRST_SIGNED_RELEASE is signed and a trusted cyrsign is present, but ${VERSION}'s SHA256SUMS / SHA256SUMS.sig could not be fetched — a stripped signature, not an unsigned release"
        fi
        if [ "${CYRIUS_ALLOW_UNSIGNED:-0}" = "1" ]; then
            echo "  signature required but absent: $_sr_why — allowed via CYRIUS_ALLOW_UNSIGNED=1 (NOT recommended)"
        else
            echo "error: refusing UNSIGNED $VERSION: $_sr_why. Retry (a network failure looks the same), or set CYRIUS_ALLOW_UNSIGNED=1 only if you genuinely trust this unsigned build." >&2
            exit 1
        fi
    fi
elif [ "$_sig_fetched" -eq 1 ]; then
    printf '%s\n' "$CYRIUS_RELEASE_PUBKEY" > "$TD/cyrius-release.pub"
    grep "  ${TARBALL}$" "$TD/SHA256SUMS" > "$TD/cyrius_tsum" 2>/dev/null || true
    if "$_cs" verify "$TD/SHA256SUMS" "$TD/SHA256SUMS.sig" "$TD/cyrius-release.pub" > /dev/null 2>&1 \
            && [ -s "$TD/cyrius_tsum" ] \
            && ( cd "$TD" && { sha256sum -c cyrius_tsum > /dev/null 2>&1 || shasum -a 256 -c cyrius_tsum > /dev/null 2>&1; } ); then
        echo "  signature verified (Ed25519)"
    else
        echo "error: release signature verification FAILED for $VERSION — aborting" >&2
        exit 1
    fi
    rm -f "$TD/SHA256SUMS" "$TD/SHA256SUMS.sig" "$TD/cyrius-release.pub" "$TD/cyrius_tsum"
else
    echo "  signature check skipped (no prior cyrsign on this machine)"
fi

# ⛔ 6.7.7 — THE TARBALL IS ONE TOP-LEVEL DIRECTORY. release.yml packs "$STAGE" =
# cyrius-<v>-x86_64-linux/ (bin/, lib/, programs/cyrius-init-templates/, scripts/cyriusly, VERSION,
# the two LICENSE files, install.sh). This script untarred it straight into $CYRIUS_HOME and then linked
# $CYRIUS_HOME/versions/<v>/bin/* — a layout no release has had — so every real install left the
# tree at $CYRIUS_HOME/cyrius-<v>-x86_64-linux/ and failed "cycc not found"; the gates that ran it
# fed it a fabricated versions/<v>/ tarball. It is unpacked in the private staging dir now and its
# parts land where install.sh's tarball path puts them, so a slot written here and one written by
# `cyriusly install` from the same tarball hold the same files. tests/gates/toolchain/
# ci_installs_the_release_tarball.sh builds its tarball with release.yml's own package step.
# CHANGELOG [6.7.7]
STAGE="cyrius-${VERSION}-x86_64-linux"
tar xzf "$TD/$TARBALL" -C "$TD"
rm -f "$TD/$TARBALL"
EX="$TD/$STAGE"
# Nothing is made in $CYRIUS_HOME before the archive is known to have a compiler, a CLI and a stdlib. An empty bin/ or lib/
# passed for one: over an earlier version `current` named the new one while the old compiler answered. CHANGELOG [6.8.4]
for _need in bin lib; do
    [ -n "$(ls -A "$EX/$_need" 2>/dev/null)" ] || {
        echo "error: $TARBALL has no $STAGE/$_need/, or an empty one — not a Cyrius release tarball; refusing to install it" >&2
        exit 1
    }
done
for _need in cycc cyrius; do
    [ -f "$EX/bin/$_need" ] || {
        echo "error: $TARBALL has no $STAGE/bin/$_need — not a release that this script can install" >&2
        exit 1
    }
done
# 6.8.4: the CLI of the archive must start here, asked before versions/<v> is made. On an aarch64 machine every step
# passed, `cyrius: ok` stood for a program that could not start, and the exit code was 0. It is started, and `uname` not
# asked: a machine with an x86_64 emulator can use it. In $CYRIUS_HOME, where it is going to run (TMPDIR may be mounted
# noexec), and from a directory of its own: in a project `cyrius version` goes by the project's pin. CHANGELOG [6.8.4]
_made_home=0
[ -d "$CYRIUS_HOME" ] || _made_home=1
mkdir -p "$CYRIUS_HOME"
PD=$(mktemp -d "$CYRIUS_HOME/.start.XXXXXX") && [ -d "$PD" ] || { echo "error: cannot write to $CYRIUS_HOME" >&2; exit 1; }
trap 'rm -rf "$TD" "$PD"' EXIT
trap 'rm -rf "$TD" "$PD"; exit 1' INT TERM HUP
cp "$EX/bin/cyrius" "$PD/cyrius" && chmod 755 "$PD/cyrius"
_cli=$(cd "$PD" && ./cyrius version 2>/dev/null) || _cli=""
if [ -z "$_cli" ]; then
    _why=$(cd "$PD" && ( ./cyrius version > /dev/null ) 2>&1 | tail -1) || true
    rm -rf "$PD"
    [ "$_made_home" = 0 ] || rmdir "$CYRIUS_HOME" 2>/dev/null || true
    if [ "$(uname -s)-$(uname -m)" = Linux-x86_64 ]; then
        echo "error: the programs of $TARBALL do not start in $CYRIUS_HOME: ${_why:-cyrius version printed nothing}; is it on a file system mounted noexec?" >&2
    else
        echo "error: this machine ($(uname -s) $(uname -m)) cannot start the programs of $TARBALL, which are x86_64 Linux ones; install with scripts/install.sh, which takes this machine's archive" >&2
    fi
    exit 1
fi
rm -rf "$PD"
VD="$CYRIUS_HOME/versions/$VERSION"
mkdir -p "$VD/bin"
# _put <src> <dst-dir> — temp + rename, never `cp` over a binary in place: a running one fails
# ETXTBSY (install.sh `_install_file`, CHANGELOG [6.6.1]).
_put() {
    _pb=$(basename "$1")
    if cp "$1" "$2/.$_pb.new" && chmod 755 "$2/.$_pb.new" && mv -f "$2/.$_pb.new" "$2/$_pb"; then
        return 0
    fi
    rm -f "$2/.$_pb.new"
    echo "error: could not install $_pb into $2" >&2
    exit 1
}
for _f in "$EX/bin"/*; do
    [ -f "$_f" ] || continue
    _put "$_f" "$VD/bin"
done
rm -rf "$VD/lib"
mkdir -p "$VD/lib"
cp -R "$EX/lib/." "$VD/lib/"
# the cyrius-init scaffolding templates: the installed cyrius-init resolves
# <root>/programs/cyrius-init-templates, root = versions/<v>
if [ -d "$EX/programs/cyrius-init-templates" ]; then
    rm -rf "$VD/programs/cyrius-init-templates"
    mkdir -p "$VD/programs/cyrius-init-templates"
    cp -R "$EX/programs/cyrius-init-templates/." "$VD/programs/cyrius-init-templates/"
fi
# the shell twin the compiled cyriusly's `cmdtools` runs (CHANGELOG [6.7.3])
if [ -f "$EX/scripts/cyriusly" ]; then
    mkdir -p "$VD/scripts"
    _put "$EX/scripts/cyriusly" "$VD/scripts"
fi
echo "$VERSION" > "$VD/VERSION"
rm -rf "$EX"

# ⛔ 6.7.7 — NEVER WRITE THROUGH A LINKED $CYRIUS_HOME/bin. A home install.sh made (a cached
# ~/.cyrius, a developer's store) has bin and lib as DIRECTORY links into the active slot
# (install.sh `_switch_active`). The per-file `ln -sf versions/<v>/bin/X $CYRIUS_HOME/bin/X` wrote
# through that link: every binary of the OLD slot became a link into the new one — a store slot no
# longer equal to its tag — while lib stayed on the old stdlib. Such a home is re-pointed the way
# `_switch_active` does it: `ln -sfn` replaces each link (the name never stops resolving), bin and
# lib both or neither, and the old slot is never touched. The per-file links are for the plain bin/
# directory a fresh CI home gets. tests/gates/toolchain/ci_installs_the_release_tarball.sh axis 5.
# CHANGELOG [6.7.7]
# ⛔ 6.7.9 — LIB IS LINKED IN EVERY HOME, the plain-bin one included. Only the linked branch
# re-pointed it, so a fresh CI home got bin/ and no $CYRIUS_HOME/lib at all: a manifest with no
# `cyrius =` pin resolves its stdlib there (`_dep_find_stdlib_dir` fallback (c), cbt/deps/stdlib.cyr) and
# found none ("cannot find cyrius stdlib"), and a cached home kept the stdlib it had while its bins
# moved on. tests/gates/toolchain/ci_installs_the_release_tarball.sh axes 6 and 7. CHANGELOG [6.7.9]
# _point_lib — $CYRIUS_HOME/lib -> versions/<v>/lib as install.sh's `_relink_active` points it: a
# legacy REAL directory is removed (nothing else is), any other name is replaced by `ln -sfn`
# (never `ln -sf`, which follows a directory link and plants lib/lib inside the old slot).
_point_lib() {
    if [ -d "$CYRIUS_HOME/lib" ] && [ ! -L "$CYRIUS_HOME/lib" ]; then
        rm -rf "$CYRIUS_HOME/lib" || return 1
    fi
    ln -sfn "$VD/lib" "$CYRIUS_HOME/lib"
}
if [ -L "$CYRIUS_HOME/bin" ]; then
    _old_bin=$(readlink "$CYRIUS_HOME/bin")
    ln -sfn "$VD/bin" "$CYRIUS_HOME/bin" || {
        echo "error: could not point $CYRIUS_HOME/bin at $VD/bin" >&2
        exit 1
    }
    _point_lib || {
        ln -sfn "$_old_bin" "$CYRIUS_HOME/bin" || true
        echo "error: could not point $CYRIUS_HOME/lib at $VD/lib — $CYRIUS_HOME/bin left on $_old_bin" >&2
        exit 1
    }
else
    # lib first: if it cannot be pointed, no bin has moved yet
    _point_lib || {
        echo "error: could not point $CYRIUS_HOME/lib at $VD/lib — $CYRIUS_HOME/bin left as it was" >&2
        exit 1
    }
    mkdir -p "$CYRIUS_HOME/bin"
    for bin in "$VD"/bin/*; do
        [ -f "$bin" ] && ln -sf "$bin" "$CYRIUS_HOME/bin/$(basename "$bin")"
    done
fi
echo "$VERSION" > "$CYRIUS_HOME/current"

# Verify
if [ -x "$CYRIUS_HOME/bin/cycc" ]; then
    echo "  cycc:  ok"
else
    echo "  error: cycc not found"
    exit 1
fi

if [ -x "$CYRIUS_HOME/bin/cyrius" ]; then
    echo "  cyrius: $_cli"
else
    echo "  error: cyrius not found"
    exit 1
fi

echo ""
echo "Add to PATH:"
echo "  export PATH=\"$CYRIUS_HOME/bin:\$PATH\""
