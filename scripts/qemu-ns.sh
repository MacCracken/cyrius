# scripts/qemu-ns.sh — sourced: run a command where riscv64 or aarch64 programs can start each other, under qemu-user
#
#   . "$ROOT/scripts/qemu-ns.sh"
#   qemu_ns_setup <riscv64|aarch64> <scratch dir> || <say $QEMU_NS_WHY, which is why this box cannot>
#   ( qemu_ns_exec <job dir> <command...> )
#
# WHY. qemu-user runs one process. When that program starts another one of its kind, the kernel gets the exec and refuses it
# (ENOEXEC) unless a binfmt_misc entry names qemu for it. Such an entry is the host's and needs root. Since Linux 6.7 a
# user namespace can have binfmt_misc entries of its own, so each job gets one, with no root and no change to the host.
# Where the system refuses that (Ubuntu does), the host's own entry serves, when there is one that keeps argv[0] (package
# qemu-user-binfmt): the jobs then run as plain processes. With neither, qemu_ns_setup fails.
#
# qemu_ns_setup sets QEMU (the program, empty when none is installed), QEMU_NS (the namespace's command, empty when the
# jobs are plain processes) and QEMU_NS_WHY. Its files are in the scratch directory, which must stay until the last job ends.
#
# qemu_ns_exec does not return: call it in a subshell or in the background. The command starts in the job directory,
# which has a tmp/ in it. In a namespace that directory is /mnt and its tmp/ is /tmp (the /tmp of the host would hide
# the directory itself, when the scratch is there), so a command takes its own place from $PWD.
#
# Used by scripts/qemu-corpus.sh, whose gate qemu_corpus_runs.sh holds the mutants of this file, and by
# tests/gates/toolchain/riscv64_tarball_installs.sh. CHANGELOG [6.8.4]
QEMU=""
QEMU_NS="unshare --user --map-root-user --mount --pid --fork --kill-child --mount-proc"
QEMU_NS_ENTRY=""
QEMU_NS_WHY=""

qemu_ns_setup() {
    case $1 in
        riscv64) _qn_em='\xf3' ;;
        aarch64) _qn_em='\xb7' ;;
        *) QEMU_NS_WHY="qemu-ns.sh has no entry for $1"; return 1 ;;
    esac
    QEMU=$(command -v "qemu-$1" || command -v "qemu-$1-static") || { QEMU_NS_WHY="qemu-$1 is not installed (package qemu-user)"; return 1; }
    command -v unshare > /dev/null 2>&1 || { QEMU_NS_WHY="unshare is not installed (package util-linux)"; return 1; }
    # The entry, as the kernel reads it: the \x escapes are text. An ELF file of 64 bits for this machine, of either type a
    # program has (2, or 3 for a position-independent one). P: the program's argv[0] is what the caller of exec gave, not
    # the path it was started by.
    QEMU_NS_ENTRY=$2/entry
    printf '%s' ":qemu-$1:M::\\x7fELF\\x02\\x01\\x01\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x02\\x00$_qn_em\\x00:\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\x00\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\xfe\\xff\\xff\\xff:$QEMU:P" > "$QEMU_NS_ENTRY"
    mkdir -p "$2/probe/tmp"
    if ( qemu_ns_exec "$2/probe" true ) > "$2/probe.out" 2>&1; then return 0; fi
    _qn_he=/proc/sys/fs/binfmt_misc/qemu-$1
    grep -qx enabled "$_qn_he" 2> /dev/null && grep -q '^flags: [A-Z]*P' "$_qn_he" || {
        QEMU_NS_WHY="this system refuses a user namespace with a binfmt_misc entry of its own (Linux 6.7 has them): $(head -1 "$2/probe.out"); and it has no entry $_qn_he that keeps argv[0] (package qemu-user-binfmt)"
        return 1
    }
    QEMU_NS=""
    QEMU=$(sed -n 's/^interpreter //p' "$_qn_he")
    echo "  this system refuses the jobs a namespace: they run as plain processes, on the host's own entry $_qn_he"
}

# A second namespace inside gives the command this user's own uid: as uid 0 a test that expects EACCES sees something else.
qemu_ns_exec() {
    _qn_dir=$1; shift
    # shellcheck disable=SC2086 # QEMU_NS is words, or nothing
    exec $QEMU_NS sh -c '
        if [ "$5" = "" ]; then cd "$2" || exit 77; shift 5; exec "$@"; fi
        mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc && cat "$1" > /proc/sys/fs/binfmt_misc/register \
            && mount --bind "$2" /mnt && mount --bind "$2/tmp" /tmp && cd /mnt || exit 77
        u=$3; g=$4; shift 5
        exec unshare --user --map-user="$u" --map-group="$g" "$@"' sh "$QEMU_NS_ENTRY" "$_qn_dir" "$(id -u)" "$(id -g)" "$QEMU_NS" "$@"
}
