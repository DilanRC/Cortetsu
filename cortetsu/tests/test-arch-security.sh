#!/usr/bin/env bash
# INT-DEV-07: advisories match installed versions in [affected, fixed);
# a failed or malformed source is an error. Fake pacman, saved JSON, no network.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
printf '#!/bin/sh\nprintf "vim 9.0-1\\nopenssl 3.2-1\\nzlib 1.3-1\\ncurl 8.0-1\\n"\n' > "$tmp/pacman"; chmod +x "$tmp/pacman"
cat > "$tmp/all.json" <<'J'
[{"name":"AVG-1","packages":["vim"],"status":"Fixed","severity":"High","type":"rce","affected":"8.0-1","fixed":"9.1-1"},
 {"name":"AVG-2","packages":["openssl"],"status":"Fixed","severity":"Low","type":"dos","affected":"3.0-1","fixed":"3.1-1"},
 {"name":"AVG-3","packages":["zlib","absent"],"status":"Vulnerable","severity":"Critical","type":"x\ty","affected":"1.2-1","fixed":null},
 {"name":"AVG-4","packages":["curl"],"status":"Not affected","severity":"Low","type":"t","affected":"7.0-1","fixed":null},
 {"name":"AVG-5","packages":["curl"],"status":"Vulnerable","severity":"Low","type":"t","affected":"8.1-1","fixed":null}]
J
run() { PATH="$tmp:/usr/bin:/bin" bash "$root/cortetsu/bin/cortetsu-arch-security" --source "$1"; }
check() { jq -e "$2" <<<"$1" >/dev/null || { echo "FAIL: $3: $1"; exit 1; }; }
out=$(run "$tmp/all.json")
check "$out" '[.advisories[].group]==["AVG-1","AVG-3"] and .error==""' "only versions in [affected, fixed)"
check "$out" '.advisories[1].fixed=="" and .advisories[1].type=="x y"' "no fix yet; tabs flattened"
echo 'not json' > "$tmp/bad.json"
check "$(run "$tmp/bad.json")" '.advisories==[] and .error!=""' "malformed source"
check "$(run "$tmp/missing.json")" '.advisories==[] and .error!=""' "missing source"
echo '[]' > "$tmp/empty.json"
check "$(run "$tmp/empty.json")" '.advisories==[] and .error!=""' "an empty tracker is an error"
echo '[{"id":1}]' > "$tmp/shape.json"
check "$(run "$tmp/shape.json")" '.advisories==[] and .error!=""' "reshaped tracker"
echo '[{"name":"AVG-9","packages":["vim"],"status":"Fixed","affected":"1-1","fixed":"2-1"}]' > "$tmp/clean.json"
check "$(run "$tmp/clean.json")" '.advisories==[] and .error==""' "no open advisories"
printf '#!/bin/sh\nexit 1\n' > "$tmp/pacman"
check "$(run "$tmp/all.json")" '.advisories==[] and .error!=""' "unreadable package list"
printf '#!/bin/sh\nprintf "vim 9.0-1\\n"\n' > "$tmp/pacman"
printf '#!/bin/sh\nexit 1\n' > "$tmp/vercmp"; chmod +x "$tmp/vercmp" "$tmp/pacman"
check "$(run "$tmp/all.json")" '.advisories==[] and (.error|contains("vercmp"))' "a vercmp failure is an error"
echo "PASS: arch security matches installed versions"
