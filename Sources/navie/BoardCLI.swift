import Foundation
import NavieCore

struct BoardCLI {
  static let commands: [String: String] = [
    "board": "--since --limit --full --agent",
    "post": "--agent --body --after --about --about-event",
    "board-show": "",
  ]
  let cmd: String
  var opts: [String: String] = [:]
  var params: [String] = []
  init(_ args: [String]) throws {
    cmd = args[0]
    let allowed = Set(Self.commands[cmd]!.split(separator: " ").map(String.init) + ["--home"])
    var it = args.dropFirst().makeIterator()
    while let k = it.next() {
      if !k.hasPrefix("--") {
        params.append(k)
        continue
      }
      guard allowed.contains(k), opts[k] == nil else { throw LabError("未知或重复参数 \(k)") }
      if k == "--full" {
        opts[k] = "yes"
        continue
      }
      guard let v = it.next() else { throw LabError("缺少 \(k)") }
      opts[k] = v
    }
    guard params.count == (cmd == "board-show" ? 1 : 0) else {
      throw LabError("命令或参数错误，请执行 navie --help")
    }
  }
  func number(_ key: String, allowZero: Bool = false) throws -> Int? {
    guard let raw = opts[key] else { return nil }
    guard let n = Int(raw), allowZero ? n >= 0 : n > 0 else {
      throw LabError("\(key) 应为\(allowZero ? "非负" : "正")整数")
    }
    return n
  }
  func run() throws {
    let home =
      try opts["--home"].map { URL(fileURLWithPath: $0, isDirectory: true) } ?? Workspace.current()
    let db = try Store(home)
    // Reading the board must never be narrowed by the ambient NAVIE_AGENT name.
    let agent = opts["--agent"] ?? ""
    let writer = agent.isEmpty ? ProcessInfo.processInfo.environment["NAVIE_AGENT"] ?? "" : agent
    switch cmd {
    case "board":
      try output(
        db.board(
          since: try number("--since", allowZero: true) ?? 0,
          limit: try number("--limit") ?? 50,
          full: opts["--full"] != nil, actor: agent))
    case "board-show":
      guard let seq = Int(params[0]), seq > 0 else { throw LabError("留言序号应为正整数") }
      guard let message = try db.message(seq) else { throw LabError("未找到留言 \(seq)") }
      try output(message)
    default:
      guard !writer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw LabError("请指定 --agent")
      }
      let raw = opts["--body"] ?? ""
      let body =
        raw == "-"
        ? String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self) : raw
      try output(
        db.post(
          actor: writer, body: body, after: try number("--after", allowZero: true),
          aboutEntry: opts["--about"], aboutEvent: try number("--about-event")))
    }
  }
}
