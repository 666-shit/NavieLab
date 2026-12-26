#!/bin/bash
# Separate checkout of a committed revision. No model launcher, secrets, or live data.
set -euo pipefail
cd "$(dirname "$0")/.."
name="${1:-}"
if [[ ! "$name" =~ ^[a-z0-9][a-z0-9-]{0,40}$ ]]; then
  echo "usage: script/experiment.sh short-name" >&2
  exit 2
fi
git rev-parse --verify HEAD >/dev/null
folder="$PWD/.build/experiments/$name"
mkdir -p "$PWD/.build/experiments"
git worktree add -b "experiment/$name" "$folder" HEAD
printf 'cd %q\n./script/test.sh\n' "$folder"
