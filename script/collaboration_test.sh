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
id="$(navie_test add task --title 测试 | field id)"
rev() { navie_test show "$id" | field revision; }
ask() { navie_test ask "$id" --question '测试选项' --option 'A:构建|可复验|耗时' --option 'B:日志' --recommend A --risk low "$@" | field id; }
d=$(ask --nonblocking)
test "$(navie_test show "$id" | field phase)" = todo
navie_test answer "$d" --choose B >/dev/null
d=$(ask)
test "$(navie_test show "$id" | field phase)" = review
test "$(navie_test inbox --open | field 0.id)" = "$d"
cursor=$(navie_test inbox | field 0.eventID)
if navie_test answer "$d" --choose Z 2>/dev/null; then exit 1; fi
navie_test answer "$d" --choose A >/dev/null
test "$(navie_test decisions --since "$cursor" --agent Other | field 0.answer)" = A
test "$(navie_test inbox)" = '[]'
echo "Decision queue passed"
navie_test prove "$id" --rev "$(rev)" --kind commit --ref abcdef1 >/dev/null
printf '%03000d' 0 > "$tmp/log"
navie_test prove "$id" --rev "$(rev)" --kind test --ref build --cmd 'swift build' --exit 0 --output-file "$tmp/log" > "$tmp/test.json"
test "$(field output <"$tmp/test.json" |tr -d '\n'|wc -c)" -eq 2048
test "$(navie_test proofs "$id"|field 1.ref)" = abcdef1
echo "Proof output and references passed"
test "$(navie_test edit "$id" --rev "$(rev)" --phase done|field warning)" = user_acceptance_required
test "$(navie_test show "$id"|field phase)" = review
test "$(navie_test add task --title 未验证 --phase done |field warning)" = no_proof
test "$(navie_test add task --title 进度 --progress 100 |field phase)" = review
echo "Human approval gate passed"
d=$(ask)
if navie_test claim "$id" 2>/dev/null; then exit 1; fi
if navie_test ready | grep -q "$id"; then exit 1; fi
navie_test answer "$d" --choose respond --note "核对后继续" >/dev/null
navie_test handoff "$id" --rev "$(rev)" --to B --done 已构建 --remaining 待核对 --blockers 无 --next 验证 --ref '{"branch":"test"}' >/dev/null
navie_test claim "$id" --agent A >"$tmp/a" 2>"$tmp/e1" & a=$!
navie_test claim "$id" --agent B >"$tmp/b" 2>"$tmp/e2" & b=$!
wins=0
if wait "$a";then wins=$((wins+1));fi
if wait "$b";then wins=$((wins+1));fi
test "$wins" = 1
owner="$(navie_test brief "$id"|field claimedBy)"
test "$(navie_test brief "$id"|field handoff.refs.branch)" = test
if navie_test ready |grep -q "$id";then exit 1;fi
if navie_test release "$id" --agent Other 2>/dev/null; then exit 1; fi
navie_test release "$id" --agent "$owner" >/dev/null
navie_test ready |grep -q "$id"
navie_test claim "$id" --agent A --lease 1s >/dev/null
sleep 1.1
navie_test claim "$id" --agent B >/dev/null
test "$(navie_test brief "$id"|field claimedBy)" = B
echo "Atomic claim, blocked queue, handoff, release and expiry passed"
test "$(navie_test runs "$id"|field 0.handoff.nextStep)" = 验证
test "$(navie_test runs "$id"|field 0.goal)" = 测试
test "$(navie_test handoffs "$id"|field 0.done)" = 已构建
test "$(navie_test handoffs "$id"|field 0.nextStep)" = 验证
test "$(navie_test decisions --since "$cursor" --agent Other|field 1.answer)" = respond
d=$(ask --nonblocking)
cursor="$(navie_test inbox|field 0.eventID)"
navie_test answer "$d" --choose edit --note "A · 保留验证输出" >/dev/null
test "$(navie_test decisions --since "$cursor"|field 0.answerNote)" = "A · 保留验证输出"
echo "Runs, custom replies and edited options passed"

# Delegated acceptance: authorization flag, non-empty note, no self-review, proof required.
fails() { local want="$1"; shift; if "$@" 2>"$tmp/err.json"; then echo "unexpected success: $*" >&2; exit 1; fi; test "$(field error <"$tmp/err.json")" = "$want"; }
phase() { navie_test show "$1" | field phase; }
submit() { # submit TITLE by AGENT, with or without a proof; prints id
  local t; t=$(navie_test add task --title "$1" --agent "$2" | field id)
  if [ "$3" = proof ]; then navie_test prove "$t" --rev 1 --agent "$2" --kind test --ref script/test.sh --exit 0 >/dev/null; fi
  navie_test edit "$t" --rev "$(navie_test show "$t" | field revision)" --agent "$2" --phase review >/dev/null
  echo "$t"
}
t=$(submit 代验 Codex proof)
r=$(navie_test show "$t" | field revision)
test "$(navie_test edit "$t" --rev "$r" --agent Codex --phase done | field warning)" = user_acceptance_required
test "$(phase "$t")" = review
r=$(navie_test show "$t" | field revision)
fails "缺少用户授权：仅在用户明确要求代为验收时设置 NAVIE_USER_APPROVED=1" navie_test accept "$t" --rev "$r" --agent 码蛋 --note 已核对
fails "缺少用户授权：仅在用户明确要求代为验收时设置 NAVIE_USER_APPROVED=1" env NAVIE_USER_APPROVED=true "$bin" accept "$t" --rev "$r" --agent 码蛋 --note 已核对 --home "$tmp"
fails "请用 --note 写明核验依据" env NAVIE_USER_APPROVED=1 "$bin" accept "$t" --rev "$r" --agent 码蛋 --home "$tmp"
fails "请用 --note 写明核验依据" env NAVIE_USER_APPROVED=1 "$bin" accept "$t" --rev "$r" --agent 码蛋 --note '   ' --home "$tmp"
fails "不能自验自己提交的证据" env NAVIE_USER_APPROVED=1 "$bin" accept "$t" --rev "$r" --agent Codex --note 自验 --home "$tmp"
if NAVIE_USER_APPROVED=1 "$bin" accept "$t" --rev 1 --agent 码蛋 --note 旧版本 --home "$tmp" 2>"$tmp/err.json"; then exit 1; fi
grep -q revision_conflict "$tmp/err.json"
test "$(phase "$t")" = review
NAVIE_USER_APPROVED=1 navie_test accept "$t" --rev "$r" --agent 码蛋 --note "后台核对测试通过" >"$tmp/acc.json"
test "$(field phase <"$tmp/acc.json")" = done
test "$(field actor <"$tmp/acc.json")" = "码蛋（用户授权代验）"
test "$(navie_test proofs "$t" | field 0.state)" = accepted
navie_test history "$t" --brief >"$tmp/hist.json"
test "$(field 0.action <"$tmp/hist.json")" = 验收
test "$(field 0.actor <"$tmp/hist.json")" = "码蛋（用户授权代验）"
test "$(field 0.note <"$tmp/hist.json")" = "后台核对测试通过"
echo "Delegated accept: authorization, note, self-review and success passed"

n=$(submit 无证据 Codex noproof)
fails "请先补充证据" env NAVIE_USER_APPROVED=1 "$bin" accept "$n" --rev "$(navie_test show "$n" | field revision)" --agent 码蛋 --note 核对 --home "$tmp"
test "$(phase "$n")" = review

b=$(submit 退回 Codex proof)
fails "请用 --note 写明退回理由" env NAVIE_USER_APPROVED=1 "$bin" reject "$b" --rev "$(navie_test show "$b" | field revision)" --agent Codex --note '' --home "$tmp"
NAVIE_USER_APPROVED=1 navie_test reject "$b" --rev "$(navie_test show "$b" | field revision)" --agent Codex --note "测试未覆盖边界" >/dev/null
test "$(phase "$b")" = active
test "$(navie_test proofs "$b" | field 0.state)" = rejected
test "$(navie_test history "$b" --brief | field 0.action)" = 退回修改
test "$(navie_test show "$b" | field actor)" = "Codex（用户授权代验）"
echo "Delegated accept without proof refused; delegated reject passed"

# Case variants of the submitter's name cannot self-review; a blocked task cannot be accepted.
c=$(submit 大小写 Codex proof)
fails "不能自验自己提交的证据" env NAVIE_USER_APPROVED=1 "$bin" accept "$c" --rev "$(navie_test show "$c" | field revision)" --agent codex --note 自验 --home "$tmp"
k=$(submit 阻塞 Codex proof)
navie_test ask "$k" --agent Codex --question '选哪种' --option 'A:甲' --option 'B:乙' --recommend A --risk low >/dev/null
fails "请先处理阻塞性问题" env NAVIE_USER_APPROVED=1 "$bin" accept "$k" --rev "$(navie_test show "$k" | field revision)" --agent 码蛋 --note 核对 --home "$tmp"
test "$(phase "$k")" = review
fails "请先提交验收" env NAVIE_USER_APPROVED=1 "$bin" accept "$b" --rev "$(navie_test show "$b" | field revision)" --agent 码蛋 --note 核对 --home "$tmp"
echo "Delegated accept: case-insensitive self-review, blocking decision and non-review refusal passed"
