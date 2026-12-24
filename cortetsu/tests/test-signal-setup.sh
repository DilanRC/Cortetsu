#!/usr/bin/env bash
# The signal helper: install leaves exactly three root files and an
# enabled socket, remove leaves none, a rollback ends in remove, and a
# temporary HOME never reaches the system. The system paths of a copy of the
# script point at a temporary directory; sudo and systemctl are stand-ins.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*"; exit 1; }
sys="$tmp/sys" bundle="$tmp/bundle" log="$tmp/log"
mkdir -p "$tmp/bin" "$bundle" "$sys/etc/systemd/system" "$sys/usr/local/libexec" "$tmp/home"
# ExecStart keeps the real path: that is what the unit must say.
sed -E "/^ExecStart=/!s#(^|[ \"])/(etc/systemd|usr/local)#\1$sys/\2#g" \
    "$root/cortetsu/bin/cortetsu-signal-setup" > "$bundle/cortetsu-signal-setup"
[[ $(grep -c "$sys" "$bundle/cortetsu-signal-setup") -ge 12 ]] || fail "the copy still names system paths"
! grep -v '^ExecStart=' "$bundle/cortetsu-signal-setup" | grep -Eq '(^|[ "])/(etc|usr/local)/' \
    || fail "a system path survived in the copy"
echo binary-1 > "$bundle/cortetsu-signal-helper"
chmod +x "$bundle"/*
cat > "$tmp/bin/sudo" <<EOF
#!/usr/bin/env bash
echo "sudo \$*" >> "$log"
if [[ \$1 == -n ]]; then
    [[ -e "$tmp/nopasswd" ]] || exit 1
    shift
else
    [[ \$1 == -S ]] || exit 1
    IFS= read -r given; [[ \$given == s3cret ]] || exit 1
    shift 3
fi
[[ -z "\${CORTETSU_SUDO_PASS:-}" ]] || { echo leaked >> "$log"; exit 1; }
exec "\$@"
EOF
cat > "$tmp/bin/systemctl" <<EOF
#!/usr/bin/env bash
echo "systemctl \$*" >> "$log"
case "\$*" in
    "restart cortetsu-signal.socket") touch "$tmp/active" ;;
    "disable --now"*) rm -f "$tmp/active" ;;
    "is-active"*) [[ -e "$tmp/active" ]] ;;
esac
EOF
printf '#!/bin/sh\necho "me:x:%s:%s::%s:/bin/sh"\n' "$(id -u)" "$(id -g)" "$tmp/home" > "$tmp/bin/getent"
chmod +x "$tmp/bin"/*
if [[ $(id -u) == 0 ]]; then
    # The script refuses root: its checks need an ordinary user.
    echo "SKIP: signal setup tests need an unprivileged user"; exit 0
fi
export PATH="$tmp/bin:$PATH" HOME="$tmp/home"
unset CORTETSU_DATA_ROOT XDG_DATA_HOME CORTETSU_SUDO_PASS
setup() { bash "$bundle/cortetsu-signal-setup" "$@"; }
helper="$sys/usr/local/libexec/cortetsu/cortetsu-signal-helper" units="$sys/etc/systemd/system"
files() { find "$sys" -type f | wc -l; }

# sudo wants a password and there is none: nothing changes, and it says so.
! setup install > "$tmp/out" 2>&1 || fail "install without sudo reports success"
grep -q CORTETSU_SUDO_PASS "$tmp/out" || fail "no way out offered: $(cat "$tmp/out")"
[[ $(files) == 0 ]] || fail "a refused install left files"

# With the password: through the pipe, never in an argument or the environment.
CORTETSU_SUDO_PASS=s3cret setup install >/dev/null || fail "install with a password"
[[ $(files) == 3 ]] || fail "install leaves three files: $(find "$sys" -type f)"
! grep -Eq 's3cret|leaked' "$log" || fail "the password reached a command line or the environment"
grep -qx "SocketUser=$(id -u)" "$units/cortetsu-signal.socket" || fail "socket owner"
grep -qx 'SocketMode=0600' "$units/cortetsu-signal.socket" || fail "socket mode"
grep -qx "ExecStart=/usr/local/libexec/cortetsu/cortetsu-signal-helper $(id -u)" "$units/cortetsu-signal.service" || fail "allowed uid"
grep -qx 'CapabilityBoundingSet=CAP_KILL' "$units/cortetsu-signal.service" || fail "capabilities"
grep -qx "User=$(id -u)" "$units/cortetsu-signal.service" || fail "the helper runs as root"
grep -qx 'NoNewPrivileges=yes' "$units/cortetsu-signal.service" || fail "the helper could gain privileges"
grep -qx 'AmbientCapabilities=CAP_KILL' "$units/cortetsu-signal.service" || fail "the helper cannot signal other users"
! grep -Eq '^(Protect(System|Home|Kernel|Control|Hostname)|Private)' "$units/cortetsu-signal.service" || fail "private mounts are back: a cold start goes over 50 ms"
grep -qx 'StartLimitIntervalSec=0' "$units/cortetsu-signal.service" || fail "repeated starts would close the socket"
grep -qx 'TriggerLimitIntervalSec=0' "$units/cortetsu-signal.socket" || fail "repeated triggers would close the socket"
grep -q 'enable --quiet cortetsu-signal.socket' "$log" || fail "socket not enabled"
setup status | grep -q 'a la escucha' || fail "status after install"

# Up to date: no privileged step. A new binary: installed again.
touch "$tmp/nopasswd"; : > "$log"
setup install | grep -q 'al día' || fail "second install"
! grep -q '^sudo' "$log" || fail "an up-to-date helper asked for root"
echo binary-2 > "$bundle/cortetsu-signal-helper"
! setup status >/dev/null || fail "an outdated helper passes as current"
setup install >/dev/null && cmp -s "$bundle/cortetsu-signal-helper" "$helper" || fail "upgrade"

# Another HOME or data root is a test or a realm: the system is not touched.
: > "$log"
HOME="$tmp" setup remove --own-install-only >/dev/null
CORTETSU_DATA_ROOT="$tmp/other" setup remove --own-install-only >/dev/null
[[ $(files) == 3 && ! -s "$log" ]] || fail "a foreign installation reached the system"

# Without sudo, a removal that did not happen is an error.
rm "$tmp/nopasswd"
! setup remove --own-install-only >"$tmp/out" 2>&1 || fail "a failed removal reports success"
grep -q "$bundle/cortetsu-signal-setup remove" "$tmp/out" || fail "the way out depends on the recovered CLI"
touch "$tmp/nopasswd"

# The updater's helper in the same directory stays.
touch "$sys/usr/local/libexec/cortetsu/cortetsu-system-update"
setup remove >/dev/null || fail "remove"
[[ $(files) == 1 && -e "$sys/usr/local/libexec/cortetsu/cortetsu-system-update" ]] || fail "remove leaves: $(find "$sys" -type f)"
[[ ! -e "$tmp/active" ]] || fail "the socket still listens"
setup remove | grep -q 'no está instalado' || fail "removing twice"

# `cortetsu rollback` and `cortetsu system rollback` end in that remove; a
# rollback that failed does not get there.
cp "$root/scripts/cortetsu" "$bundle/cortetsu"
printf '#!/bin/sh\n[ ! -e "%s/broken" ]\n' "$tmp" > "$bundle/cortetsu-platform"
chmod +x "$bundle"/*
for command in "rollback" "system rollback"; do
    setup install >/dev/null
    # shellcheck disable=SC2086
    (cd "$tmp" && bash "$bundle/cortetsu" $command >/dev/null 2>&1) || fail "$command"
    [[ $(files) == 1 ]] || fail "$command left the helper"
done
setup install >/dev/null; touch "$tmp/broken"
! (cd "$tmp" && bash "$bundle/cortetsu" rollback >/dev/null 2>&1) || fail "a broken rollback reports success"
[[ $(files) == 4 ]] || fail "a rollback that did not happen removed the helper"
# One that moves the generation and then fails its verification does.
data="$tmp/home/.local/share/cortetsu/helpers"
mkdir -p "$data/builds/new" "$data/builds/old"; ln -s builds/new "$data/current"
printf '#!/bin/sh\nln -sfn builds/old "%s/current"\nexit 1\n' "$data" > "$bundle/cortetsu-platform"
! (cd "$tmp" && bash "$bundle/cortetsu" rollback >/dev/null 2>&1) || fail "a rollback without verification reports success"
[[ $(files) == 1 ]] || fail "a rollback that moved and failed left the helper"

# `cortetsu kill` reaches the owner with its own --json, without the
# repository or the platform binary.
printf '#!/bin/sh\necho "$@"\n' > "$bundle/cortetsu-hardware-runtime"; chmod +x "$bundle/cortetsu-hardware-runtime"
rm "$bundle/cortetsu-platform"
[[ $(cd "$tmp" && bash "$bundle/cortetsu" kill 42 --signal KILL --json) == "cortetsu-kill 42 --signal KILL --json" ]] || fail "kill dispatch"
echo "PASS: signal helper setup"
