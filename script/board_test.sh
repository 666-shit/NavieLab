#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source script/env.sh
bin="$(spm build --show-bin-path)/navie"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export NAVIE_AGENT=Tester
navie_test() { "$bin" "$@" --home "$tmp"; }
field() { plutil -extract "$1" raw -o - -; }

test "$(navie_test board)" = "[]"
printf '第一条：随便聊点什么' | navie_test post --body - > "$tmp/one.json"
test "$(field seq < "$tmp/one.json")" = 1
test "$(field actor < "$tmp/one.json")" = Tester
test "$(field truncated < "$tmp/one.json")" = false
printf '第二条：换个话题' | navie_test post --agent Other --body - >/dev/null
test "$(navie_test board | field 0.seq)" = 2
test "$(navie_test board --since 1 | field 0.seq)" = 2
test "$(navie_test board --agent Tester | field 0.seq)" = 1
test "$(navie_test board --limit 1 | field 0.seq)" = 2
echo "Board: optional posts, cursor, actor filter and limit passed."

python3 -c 'print("长" * 800)' | navie_test post --body - >/dev/null
test "$(navie_test board | field 0.truncated)" = true
test "$(navie_test board --full | field 0.truncated)" = false
navie_test board-show 3 | field body | python3 -c 'import sys; assert len(sys.stdin.read().strip()) == 800'
echo "Board: excerpt and full text passed."

if printf '在旧游标后写' | navie_test post --body - --after 0 2>"$tmp/err.json"; then exit 1; fi
test "$(field code < "$tmp/err.json")" = board_changed
test "$(field latestSeq < "$tmp/err.json")" = 3
echo "Board: optional after cursor passed."

pids=()
for n in {1..12}; do
  printf "并发 $n" | navie_test post --body - > "$tmp/$n.json" &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid"; done
test "$(sqlite3 -readonly "$tmp/navie.sqlite3" 'SELECT COUNT(*) FROM messages')" = 15
test "$(sqlite3 -readonly "$tmp/navie.sqlite3" 'SELECT COUNT(DISTINCT seq) FROM messages')" = 15
test "$(sqlite3 -readonly "$tmp/navie.sqlite3" 'SELECT MAX(seq)-MIN(seq)+1 FROM messages')" = 15
echo "Board: 12 concurrent appends passed."

navie_test backup >/dev/null
test "$(ls "$tmp/Backups" | wc -l | tr -d ' ')" = 1
echo "Board: backup snapshot passed."

mkdir "$tmp/v2home"
cp "$tmp/navie.sqlite3" "$tmp/v2home/navie.sqlite3"
sqlite3 "$tmp/v2home/navie.sqlite3" "DROP INDEX messages_created; DROP TABLE messages; PRAGMA user_version=2;"
test "$("$bin" board --home "$tmp/v2home")" = "[]"
test "$(sqlite3 -readonly "$tmp/v2home/navie.sqlite3" 'PRAGMA user_version')" = 3
test "$(sqlite3 -readonly "$tmp/v2home/navie.sqlite3" 'SELECT COUNT(*) FROM messages')" = 0
test "$(ls "$tmp/v2home/Backups" | wc -l | tr -d ' ')" = 1
echo "Board: v2 to v3 upgrade with backup passed."
