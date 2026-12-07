#!/usr/bin/env sh
# Launch a terminal app after replaying Cortetsu's terminal colour sequences,
# so it opens already themed. A missing sequences file is not an error.
sequences="${XDG_STATE_HOME:-$HOME/.local/state}/cortetsu/sequences.txt"
[ -r "$sequences" ] && cat "$sequences"
exec "$@"
