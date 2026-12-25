#!/usr/bin/env bash
# Run every check named in one or more *-checks.txt lists.
#
#     scripts/verification/run-checks.sh LIST...
#
# One check per line: a file name under scripts/features, or a path from the
# repository root, then optional arguments. '#' starts a comment. Every check
# runs even after a failure; the exit status is 1 if any failed. The lists are
# the registry read by scripts/verification/feature-contracts-index.py.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
# As cortetsu/shell.qml sets it for the real shell: the incremental collector of
# Qt 6.12 frees functions and properties of live objects (QTBUG-152364).
export QV4_GC_TIMELIMIT=0
(( $# > 0 )) || { echo "usage: run-checks.sh LIST..." >&2; exit 2; }
failed=()
for list in "$@"; do
    [[ -f "$list" ]] || { echo "missing check list: $list" >&2; exit 2; }
    while read -r name args <&3; do
        [[ -z "$name" || "$name" == \#* ]] && continue
        path="scripts/features/$name"
        [[ -e "$path" ]] || path="$name"
        case "$name" in
            *.py) command=(python3 "$path") ;;
            *.sh) command=(bash "$path") ;;
            *.js|*.mjs|*.cjs) command=(node "$path") ;;
            *) echo "unknown check type: $name" >&2; failed+=("$name"); continue ;;
        esac
        # shellcheck disable=SC2206 # arguments are whitespace-separated by design
        command+=($args)
        echo "::group::$name"
        if "${command[@]}" </dev/null; then
            echo "::endgroup::"
            echo "PASS $name"
        else
            echo "::endgroup::"
            echo "::error::FAIL $name"
            failed+=("$name")
        fi
    done 3< "$list"
done
if (( ${#failed[@]} )); then
    printf 'FAILED (%d): %s\n' "${#failed[@]}" "${failed[*]}"
    exit 1
fi
echo "All listed checks passed."
