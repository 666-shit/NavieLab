#!/bin/bash
set -euo pipefail
cli="$1"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export NAVIE_AGENT=Tester
run_navie() { "$cli" "$@" --home "$tmp/source"; }
field() { plutil -extract "$1" raw -o - -; }
id=$(run_navie add project --title 项目 --phase active --progress 68 | field id)
run_navie edit "$id" --rev 1 --phase done >/dev/null
test "$(run_navie edit "$id" --rev 2 --phase active | field progress)" = 68
run_navie edit "$id" --rev 3 --phase done >/dev/null
test "$(run_navie edit "$id" --rev 4 --phase review --progress 42 | field progress)" = 42
echo "CLI: reopen restores 68% and respects explicit 42% override passed"
run_navie export >"$tmp/data.json"
"$cli" import "$tmp/data.json" --home "$tmp/new" >/dev/null
"$cli" import "$tmp/data.json" --apply --home "$tmp/new" >/dev/null
test "$("$cli" show "$id" --home "$tmp/new" | field progress)" = 42
if run_navie purge "$id" --rev 5 --confirm "$id" 2>/dev/null; then exit 1; fi
run_navie archive "$id" --rev 5 >/dev/null
if run_navie purge "$id" --rev 6 --confirm wrong 2>/dev/null; then exit 1; fi
if run_navie purge "$id" --rev 5 --confirm "$id" 2>/dev/null; then exit 1; fi
backup=$(run_navie purge "$id" --rev 6 --confirm "$id" | field backup)
test "$(sqlite3 -readonly "$backup" 'SELECT COUNT(*) FROM entries')" = 1
test "$(sqlite3 -readonly "$tmp/source/navie.sqlite3" 'SELECT COUNT(*) FROM entries')" = 0
test "$(sqlite3 -readonly "$tmp/source/navie.sqlite3" 'SELECT COUNT(*) FROM events')" = 0
echo "CLI: JSON preview/apply and guarded purge with verified backup passed"
test "$(run_navie add task --title 逾期 --due 2000-01-01 | field warning)" = overdue
echo "CLI: past due warning passed"
