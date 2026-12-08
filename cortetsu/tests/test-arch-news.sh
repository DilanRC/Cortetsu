#!/usr/bin/env bash
# INT-DEV-04: news after the last full upgrade are unread; a broken feed is an
# error; an unknown last upgrade marks nothing. Saved feed and log, no network.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/feed.xml" <<'X'
<?xml version="1.0"?><rss version="2.0"><channel><title>t</title>
<item><title>New &amp; shiny "intervention"</title><link>https://archlinux.org/news/a/</link><pubDate>Fri, 05 Dec 2026 10:00:00 +0000</pubDate></item>
<item><title>Old</title><link>file:///etc/passwd</link><pubDate>Tue, 01 Dec 2026 10:00:00 +0000</pubDate></item>
</channel></rss>
X
printf '[2026-12-03T21:58:13-0600] [PACMAN] starting full system upgrade\n' > "$tmp/pacman.log"
run() { bash "$root/cortetsu/bin/cortetsu-arch-news" "$@"; }
check() { jq -e "$2" <<<"$1" >/dev/null || { echo "FAIL: $3: $1"; exit 1; }; }
out=$(run --source "$tmp/feed.xml" --log "$tmp/pacman.log")
check "$out" '[.news[].unread]==[true,false] and .error==""' "unread after last upgrade"
check "$out" '.news[0].title=="New & shiny \"intervention\"" and .news[0].date=="2026-12-05T10:00:00Z"' "entities and dates"
check "$(run --source "$tmp/feed.xml" --log "$tmp/missing.log")" '[.news[].unread]==[false,false] and .lastUpgrade==""' "unknown last upgrade"
check "$out" '.news[0].link=="https://archlinux.org/news/a/" and .news[1].link==""' "links outside archlinux.org are dropped"
echo '<rss><channel></channel></rss>' > "$tmp/empty.xml"
check "$(run --source "$tmp/empty.xml" --log "$tmp/pacman.log")" '.news==[] and .error!=""' "empty feed"
echo 'not xml' > "$tmp/bad.xml"
check "$(run --source "$tmp/bad.xml" --log "$tmp/pacman.log")" '.news==[] and .error!=""' "malformed feed"
sed 's/Fri, 05 Dec 2026 10:00:00 +0000/not a date/' "$tmp/feed.xml" > "$tmp/baddate.xml"
check "$(run --source "$tmp/baddate.xml" --log "$tmp/pacman.log")" '.news==[] and .error!=""' "invalid pubDate"
printf '[garbage] [PACMAN] starting full system upgrade\n' > "$tmp/badlog.log"
check "$(run --source "$tmp/feed.xml" --log "$tmp/badlog.log")" '.lastUpgrade=="" and ([.news[].unread]|any|not)' "unparsable upgrade date is unknown"
echo "PASS: arch news marks what arrived after the last upgrade"
