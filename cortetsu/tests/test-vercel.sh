#!/usr/bin/env bash
# INT-DEV-02: the first poll only records; a new failed deployment is
# announced once; only the last 7 days count; bad input is an error. No network.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
# createdAt is in ms: 1000000000 ms is --now 1000000 s.
dep() { printf '{"id":"%s","name":"web","state":"%s","target":"production","url":"web-%s.vercel.app","createdAt":%s}' "$1" "$2" "$1" "$3"; }
list() { printf '{"deployments":[%s]}' "$(IFS=,; echo "$*")"; }
list "$(dep a ERROR 1000000000)" "$(dep old ERROR 1)" > "$tmp/a.json"
list "$(dep a ERROR 1000000000)" "$(dep b ERROR 1000050000)" "$(dep c READY 1000050000)" > "$tmp/b.json"
run() { bash "$root/cortetsu/bin/cortetsu-vercel" poll --state "$tmp/seen.json" --source "$1" --dry-run --now "${2:-1000000}"; }
check() { jq -e "$2" <<<"$1" >/dev/null || { echo "FAIL: $3: $1"; exit 1; }; }
check "$(run "$tmp/a.json")" '.failed==1 and .announced==0 and .error==""' "first poll only records; old failures do not count"
check "$(run "$tmp/a.json" 1000100)" '.announced==0' "nothing new"
check "$(run "$tmp/b.json" 1000200)" '.failed==2 and .announced==1' "a new failure is announced, READY ignored"
check "$(run "$tmp/b.json" 1000300)" '.announced==0' "announced once"
check "$(run "$tmp/b.json" 1200000)" '.announced==0' "re-primed after a day off"
echo '{"error":{"code":"forbidden"}}' > "$tmp/bad.json"
check "$(run "$tmp/bad.json")" '.failed==0 and .error!=""' "an API error is an error"
echo 'not json' > "$tmp/garbage.json"
check "$(run "$tmp/garbage.json")" '.error!=""' "garbage is an error"
echo '{"deployments":[{"uid":"x","state":"ERROR","created":1}]}' > "$tmp/renamed.json"
check "$(run "$tmp/renamed.json")" '.failed==0 and .error!=""' "a changed field layout is an error, not 0"
echo '{"deployments":[{"id":"x","readyState":"ERROR","createdAt":1}]}' > "$tmp/nostate.json"
check "$(run "$tmp/nostate.json")" '.error!=""' "a renamed state field is an error, not 0"
echo "PASS: vercel announces each failed deployment once"
