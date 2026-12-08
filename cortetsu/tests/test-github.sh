#!/usr/bin/env bash
# INT-DEV-01: the first poll only records; a new or updated unread item is
# announced once; API urls become web urls; bad input is an error. No network.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
item() { printf '{"id":"%s","unread":%s,"updated_at":"%s","reason":"review_requested","subject":{"title":"T%s","type":"PullRequest","url":%s},"repository":{"full_name":"o/r"}}' "$1" "$2" "$3" "$1" "$4"; }
printf '[%s,%s]' "$(item 1 true t1 '"https://api.github.com/repos/o/r/pulls/7"')" "$(item 2 false t1 null)" > "$tmp/a.json"
printf '[%s]' "$(item 5 true t1 '"https://api.github.com/repos/o/pulls/pulls/8"')" > "$tmp/p.json"
printf '[%s,%s]' "$(item 1 true t2 '"https://api.github.com/repos/o/r/pulls/7"')" "$(item 3 true t1 null)" > "$tmp/b.json"
run() { bash "$root/cortetsu/bin/cortetsu-github" poll --state "$tmp/seen.json" --source "$1" --dry-run --now "${2:-1000000}"; }
check() { jq -e "$2" <<<"$1" >/dev/null || { echo "FAIL: $3: $1"; exit 1; }; }
check "$(run "$tmp/a.json")" '.unread==1 and .announced==0 and .error==""' "first poll only records"
check "$(run "$tmp/a.json")" '.announced==0' "nothing new"
check "$(run "$tmp/b.json" 1000100)" '.unread==2 and .announced==2' "updated and new items are announced"
check "$(run "$tmp/b.json" 1000200)" '.announced==0' "announced once"
# Back after more than a day off: records again instead of announcing.
printf '[%s]' "$(item 9 true t1 null)" > "$tmp/c.json"
check "$(run "$tmp/c.json" 1200000)" '.announced==0 and .unread==1' "re-primed after a day off"
# A thread that was read and comes back with the same update is not new.
check "$(run "$tmp/b.json" 1200100)" '.announced==0' "seen ids outlive being read"
echo 'nope' > "$tmp/bad.json"
check "$(run "$tmp/bad.json")" '.error!=""' "malformed answer"
# A click on «Abrir» opens the web page of the item (fake notify-send/xdg-open).
printf '#!/bin/sh\necho open\n' > "$tmp/notify-send"
printf '#!/bin/sh\necho "$1" >> "%s/opened"\n' "$tmp" > "$tmp/xdg-open"; chmod +x "$tmp/notify-send" "$tmp/xdg-open"
rm -f "$tmp/seen.json"
PATH="$tmp:$PATH" bash "$root/cortetsu/bin/cortetsu-github" poll --state "$tmp/seen.json" --source "$tmp/a.json" --now 1000000 >/dev/null
PATH="$tmp:$PATH" bash "$root/cortetsu/bin/cortetsu-github" poll --state "$tmp/seen.json" --source "$tmp/b.json" --now 1000100 >/dev/null
opened() { for _ in $(seq 30); do [[ -f $tmp/opened && $(wc -l < "$tmp/opened") -ge $1 ]] && return; sleep 0.1; done; }
opened 2
sort "$tmp/opened" | tr '\n' ' ' | grep -qx 'https://github.com/o/r https://github.com/o/r/pull/7 ' \
    || { echo "FAIL: opened $(cat "$tmp/opened" 2>/dev/null)"; exit 1; }
# A repository named "pulls" keeps its name in the web url.
rm -f "$tmp/seen.json" "$tmp/opened"; echo '[]' > "$tmp/none.json"
PATH="$tmp:$PATH" bash "$root/cortetsu/bin/cortetsu-github" poll --state "$tmp/seen.json" --source "$tmp/none.json" --now 1000000 >/dev/null
PATH="$tmp:$PATH" bash "$root/cortetsu/bin/cortetsu-github" poll --state "$tmp/seen.json" --source "$tmp/p.json" --now 1000100 >/dev/null
opened 1; grep -qx 'https://github.com/o/pulls/pull/8' "$tmp/opened" || { echo "FAIL: pulls repo $(cat "$tmp/opened")"; exit 1; }
echo "PASS: github notifications announce each new item once"
