import Foundation
import NavieCore

struct CollabCLI {
  static let commands: [String: String] = [
    "prove": "id --agent --rev --kind --ref --cmd --exit --output-file --file", "proofs": "id",
    "handoff": "id --agent --rev --to --done --remaining --blockers --next --ref --failed-paths",
    "handoffs": "id",
    "claim": "id --agent --lease", "release": "id --agent", "ready": "--agent", "brief": "id",
    "runs": "id",
    "ask": "id --agent --question --option --recommend --risk --nonblocking --default",
    "answer": "id --choose --note", "inbox": "--open", "decisions": "--agent --since",
    "accept": "id --agent --rev --note", "reject": "id --agent --rev --note",
  ]
  let cmd: String
  let id: String
  var opts: [String: String] = [:]
  var choices: [DecisionOption] = []
  init(_ args: [String]) throws {
    cmd = args[0]
    let allowed = Self.commands[cmd]!.split(separator: " ").map(String.init) + ["--home"]
    var it = args.dropFirst().makeIterator()
    id = allowed.contains("id") ? (it.next() ?? "") : ""
    if allowed.contains("id") && id.isEmpty { throw LabError("缺少 ID") }
    while let k = it.next() {
      guard k.hasPrefix("--"), allowed.contains(k), opts[k] == nil else {
        throw LabError("未知或重复参数 \(k)")
      }
      if ["--nonblocking", "--open"].contains(k) {
        opts[k] = "yes"
        continue
      }
      guard let v = it.next() else { throw LabError("缺少 \(k)") }
      if k == "--option" {
        if v.hasPrefix("{") {
          choices.append(try JSONDecoder().decode(DecisionOption.self, from: Data(v.utf8)))
        } else {
          let parts = v.components(separatedBy: "|")
          let pair = parts[0].split(separator: ":", maxSplits: 1).map(String.init)
          guard !pair.isEmpty, parts.count <= 3, choices.count < 26 else {
            throw LabError("选项格式 A:名称|优点|缺点")
          }
          choices.append(
            DecisionOption(
              key: pair.count == 2 ? pair[0] : String(UnicodeScalar(65 + choices.count)!),
              label: pair.last!, pros: parts.count > 1 ? parts[1] : "",
              cons: parts.count > 2 ? parts[2] : ""))
        }
      } else {
        opts[k] = v
      }
    }
  }
  func need(_ key: String) throws -> String {
    guard let s = opts[key], !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw LabError("请指定 \(key)")
    }
    return s
  }
  func number(_ key: String) throws -> Int {
    guard let n = Int(try need(key)), n >= 0 else { throw LabError("\(key) 应为非负整数") }
    return n
  }
  func run() throws {
    let home =
      try opts["--home"].map { URL(fileURLWithPath: $0, isDirectory: true) } ?? Workspace.current()
    let db = try Store(home)
    let agent = opts["--agent"] ?? ProcessInfo.processInfo.environment["NAVIE_AGENT"] ?? ""
    if Self.commands[cmd]!.contains("--agent")
      && agent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    {
      throw LabError("请指定 --agent")
    }
    switch cmd {
    case "proofs": try output(db.proofs(id))
    case "prove":
      let code = opts["--exit"].flatMap(Int.init)
      if opts["--exit"] != nil && code == nil { throw LabError("退出码应为整数") }
      try output(
        db.prove(
          id, rev: number("--rev"), actor: agent, kind: need("--kind"), ref: need("--ref"),
          command: opts["--cmd"] ?? "", exit: code,
          outputFile: opts["--output-file"].map { URL(fileURLWithPath: $0) },
          file: opts["--file"].map { URL(fileURLWithPath: $0) }))
    case "handoff":
      let refs = try JSONDecoder().decode(References.self, from: Data(need("--ref").utf8))
      try output(
        db.handoff(
          id, rev: number("--rev"), actor: agent, to: opts["--to"] ?? "", done: need("--done"),
          remaining: need("--remaining"), blockers: need("--blockers"), next: need("--next"),
          refs: refs, failed: opts["--failed-paths"] ?? ""))
    case "claim", "release":
      let raw = opts["--lease"] ?? "2h"
      let scale: [Character: Int] = ["s": 1, "m": 60, "h": 3600, "d": 86400]
      guard let unit = raw.last, let factor = scale[unit], let n = Int(raw.dropLast()), n > 0,
        n <= 31_536_000 / factor
      else { throw LabError("租期示例 30m、2h、1d") }
      _ = try db.claim(id, actor: agent, seconds: n * factor, release: cmd == "release")
      try output(db.brief(id))
    case "runs": try output(db.runs(id))
    case "handoffs": try output(db.handoffs(id))
    case "brief": try output(db.brief(id))
    case "ready": try output(db.ready())
    case "ask":
      try output(
        db.ask(
          id, actor: agent, question: need("--question"), options: choices,
          recommend: need("--recommend"), risk: need("--risk"),
          blocking: opts["--nonblocking"] == nil, fallback: opts["--default"] ?? ""))
    case "inbox": try output(db.inbox())
    case "answer": try output(db.answer(id, choose: need("--choose"), note: opts["--note"] ?? ""))
    case "decisions": try output(db.decisions(since: number("--since")))
    case "accept", "reject":
      guard let rev = Int(try need("--rev")), rev > 0 else { throw LabError("请传入正整数 --rev") }
      try output(
        db.delegatedAdjudicate(
          id, rev: rev, accept: cmd == "accept", actor: agent, note: opts["--note"] ?? "",
          userApproved: ProcessInfo.processInfo.environment["NAVIE_USER_APPROVED"] == "1"))
    default: throw LabError("未知命令")
    }
  }
}
