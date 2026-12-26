#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source script/env.sh
spm test
spm build --product navie
cli="$(spm build --show-bin-path)/navie"
dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT
export NAVIE_AGENT="Tester"
"$cli" status --home "$dir"
pids=()
for n in {1..12}; do
  "$cli" add task --title "并发任务 $n" --home "$dir" > "$dir/$n.json" &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid"; done
test "$(sqlite3 -readonly "$dir/navie.sqlite3" 'SELECT COUNT(*) FROM entries')" = 12
id="$(plutil -extract id raw -o - "$dir/1.json")"
"$cli" edit "$id" --rev 1 --phase done --note "完成" --home "$dir" >/dev/null
if "$cli" edit "$id" --rev 1 --phase review --home "$dir" 2>/dev/null; then exit 1; fi
"$cli" list task --phase done --home "$dir" | grep -q "$id"
"$cli" export --markdown --home "$dir" | grep "并发任务 1" >/dev/null
echo "CLI: concurrent writes, conflict, filter and export passed."
