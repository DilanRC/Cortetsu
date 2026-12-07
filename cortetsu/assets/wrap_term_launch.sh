#!/usr/bin/env sh
# SPDX-License-Identifier: GPL-3.0-only
# Derived from Caelestia Shell v2.4.0 (caelestia-dots/shell@24aa15ee); see docs/PROVENANCE.md.

cat "${XDG_STATE_HOME:-$HOME/.local/state}/cortetsu/sequences.txt" 2>/dev/null

exec "$@"
