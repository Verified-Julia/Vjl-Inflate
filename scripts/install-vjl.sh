#!/bin/sh
# Copyright (c) 2026 Kamila Szewczyk
# SPDX-License-Identifier: AGPL-3.0-only

set -eu
root=$(CDPATH='' cd -P -- "$(dirname -- "$0")/.." && pwd)
vjl=$root/.vjl

usage() {
    cat <<EOF
usage: scripts/install-vjl.sh [REVISION]

Clones VJL into .vjl, unless it is there, and installs it with the Mathlib modules
that the proofs in vjl/ import. With REVISION, a branch, tag or commit, it fetches and
checks out that revision first.

Environment: VJL_URL (default https://github.com/Verified-Julia/Vjl.git).
EOF
}

case ${1-} in -h | --help) usage; exit 0 ;; esac
[ $# -le 1 ] || { usage >&2; exit 2; }

[ -e "$vjl" ] || git clone "${VJL_URL:-https://github.com/Verified-Julia/Vjl.git}" "$vjl"
if [ $# -eq 1 ]; then
    git -C "$vjl" fetch origin "$1"
    git -C "$vjl" checkout --detach FETCH_HEAD
fi
"$vjl/scripts/install.sh" --install-elan --no-mathlib-cache
PATH=${ELAN_HOME:-$HOME/.elan}/bin:$PATH
export PATH
cd "$vjl"
grep -rhoE '^import Mathlib[^ ]*' "$root/vjl" | cut -d' ' -f2 | sort -u | xargs lake exe cache get
echo "VJL $(git log -1 --format='%h, %cs') is installed in $vjl"
