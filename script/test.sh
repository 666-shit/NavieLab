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
"$cli" edit "$id" --rev 1 --phase review --note "提交" --home "$dir" >/dev/null
if "$cli" edit "$id" --rev 1 --phase review --home "$dir" 2>/dev/null; then exit 1; fi
"$cli" list task --phase review --home "$dir" | grep -q "$id"
"$cli" export --markdown --home "$dir" | grep "并发任务 1" >/dev/null
project="$("$cli" add project --title "筛选" --home "$dir" | plutil -extract id raw -o - -)"
"$cli" edit "$id" --rev 2 --project "$project" --home "$dir" >/dev/null
filtered="$("$cli" list task --project "$project" --phase review --home "$dir")"
test "$(plutil -extract 0.id raw -o - - <<<"$filtered")" = "$id"
test "$("$cli" list --project "$project" --phase todo --home "$dir")" = "[]"
test "$(plutil -extract 0.projectTitle raw -o - - <<<"$filtered")" = "筛选"
echo "CLI: concurrent writes, conflict, filter and export passed."
test "$("$cli" show "$id" --home "$dir" | plutil -extract projectTitle raw -o - -)" = "筛选"
"$cli" history "$id" --brief --limit 1 --home "$dir" > "$dir/page.json"
cursor=$(plutil -extract 0.id raw -o - "$dir/page.json")
test "$("$cli" history "$id" --brief --before "$cursor" --limit 1 --home "$dir" | plutil -extract 0.revision raw -o - -)" = 2
if "$cli" edit "$id" --rev 2 --title "过期" --home "$dir" 2>"$dir/error.json"; then exit 1; fi
test "$(plutil -extract code raw -o - "$dir/error.json")" = revision_conflict
test "$(plutil -extract currentRevision raw -o - "$dir/error.json")" = 3
test "$(plutil -extract changedFields.0 raw -o - "$dir/error.json")" = projectID
test "$("$cli" show "$id" --home "$dir" | plutil -extract title raw -o - -)" = "并发任务 1"
printf '归档检索' | "$cli" add task --title "限期" --body - --due 2001-01-01 --home "$dir" >/dev/null
test "$("$cli" list --query 检索 --fields snippet --overdue --sort due --due-before 2001-01-02 --home "$dir" | plutil -extract 0.snippet raw -o - -)" = 归档检索
test "$("$cli" due --days 1 --fields dueState --home "$dir" | plutil -extract 0.dueState raw -o - -)" = overdue
echo "CLI: field projection, search, overdue, conflict details and history cursor passed."
long_id="$(printf '%03000d命中线索' 0 | "$cli" add task --title "长文" --body - --due 2001-01-02 --home "$dir" | plutil -extract id raw -o - -)"
"$cli" history "$long_id" --home "$dir" > "$dir/full.json"
"$cli" history "$long_id" --brief --home "$dir" > "$dir/brief.json"
test "$(wc -c < "$dir/brief.json")" -lt 1000
grep -q '命中线索' "$dir/full.json"
hits="$("$cli" list task --query 命中线索 --fields matched,snippet --home "$dir")"
test "$(plutil -extract 0.matched raw -o - - <<<"$hits")" = body
test "$(plutil -extract 0.snippet raw -o - - <<<"$hits")" = "$(printf '…%030d命中线索' 0)"
sorted="$("$cli" list task --overdue --fields title --sort due --home "$dir")"
test "$(plutil -extract 0.title raw -o - - <<<"$sorted")" = 限期
test "$(plutil -extract 1.title raw -o - - <<<"$sorted")" = 长文
"$cli" status --home "$dir" > "$dir/status.json"
test "$(plutil -extract review raw -o - "$dir/status.json")" = 1
test "$(plutil -extract overdue raw -o - "$dir/status.json")" = 2
plutil -extract lastUpdated raw -o - "$dir/status.json" >/dev/null
echo "CLI: project titles, changedFields, stale-write protection, body snippet, due order and status passed."
echo "CLI: history bytes $(wc -c < "$dir/full.json") full, $(wc -c < "$dir/brief.json") brief."
priority_id=$("$cli" add task --title "优先任务" --priority highest --home "$dir" | plutil -extract id raw -o - -)
test "$("$cli" list task --sort priority --limit 1 --fields id --home "$dir" | plutil -extract 0.id raw -o - -)" = "$priority_id"
test "$("$cli" list task --priority highest --fields priority --home "$dir" | plutil -extract 0.priority raw -o - -)" = highest
"$cli" edit "$priority_id" --rev 1 --priority none --home "$dir" >/dev/null
test "$("$cli" show "$priority_id" --home "$dir" | plutil -extract priority raw -o - -)" = none
if "$cli" add note --title "笔记" --priority high --home "$dir" 2>/dev/null; then exit 1; fi
if "$cli" list task --priority invalid --home "$dir" 2>/dev/null; then exit 1; fi
echo "CLI: task priority, sorting, filtering, clearing and validation passed."
if "$cli" add task --title "" --agent T --home "$dir" 2>"$dir/err.json"; then exit 1; fi
test "$(plutil -extract error raw -o - "$dir/err.json")" = "标题不能为空"
if "$cli" add task --title "操作者" --agent "   " --home "$dir" 2>"$dir/err.json"; then exit 1; fi
test "$(plutil -extract error raw -o - "$dir/err.json")" = "操作者应为 1 至 80 字"
if "$cli" add task --title "备注" --agent T --note "$(printf 'x%.0s' {1..8001})" --home "$dir" 2>"$dir/err.json"; then exit 1; fi
test "$(plutil -extract error raw -o - "$dir/err.json")" = "交接信息限 8000 字且不能包含空字符"
for pair in "--phase:todo" "--progress:10" "--due:2026-12-31"; do
  flag="${pair%%:*}"; value="${pair#*:}"
  if "$cli" add milestone --title "成长" --agent T "$flag" "$value" --home "$dir" 2>"$dir/err.json"; then exit 1; fi
  test "$(plutil -extract error raw -o - "$dir/err.json")" = "成长记录不支持 $flag"
done
"$cli" --help | grep -q "大正文必须用 --body -"
echo "CLI: field-specific errors, non-track flag rejection and large-body guidance passed."
bash script/collaboration_test.sh
bash script/board_test.sh
bash script/maintenance_test.sh "$cli"
