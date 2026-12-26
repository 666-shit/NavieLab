import Foundation
import NavieCore

let help = """
  Navie Lab 0.1 · 本地 Agent 入口（JSON 输出）
  navie status [--home DIR]
  navie list [task|project|idea|knowledge|prompt|note|milestone] [--query 文本] [--phase todo|active|review|done] [--archived]
  navie show ID | history ID
  navie add KIND --title 标题 --agent 名称 [字段]
  navie edit ID --rev 当前版本 --agent 名称 [字段]
  navie archive ID | restore ID  另需 --rev 当前版本 --agent 名称
  字段：--title --body --detail --phase --progress 0..100 --due yyyy-MM-dd --project ID --note 交接信息
        --body - 从标准输入读取。--project "" 解除关联。--agent 也可以用 NAVIE_AGENT。
  navie import 文件路径 [--apply]   默认只预览，应用前备份
  navie backup | export [--markdown]
  所有命令支持 --home DIR，默认与 App 共享设置。时间为 Unix 毫秒。错误写入 stderr，退出码 1。
  """
func output<T: Encodable>(_ value: T) throws { print(try Codec.encode(value)) }
func run() throws {
  let args = Array(CommandLine.arguments.dropFirst())
  if args.isEmpty || args.first == "help" || args.first == "--help"
    || args.last == "--help" && args.count == 2
  {
    print(help)
    return
  }
  let command = args[0]
  let write = ["add", "edit", "archive", "restore"].contains(command)
  var options: [String: String] = [:]
  var params: [String] = []
  var allowed: Set<String> = ["--home"]
  if write { allowed.formUnion(["--note", "--agent"]) }
  if write && command != "add" { allowed.insert("--rev") }
  if command == "edit" || command == "add" {
    allowed.formUnion([
      "--title", "--body", "--detail", "--phase", "--progress", "--due", "--project",
    ])
  }
  if command == "list" { allowed.formUnion(["--query", "--phase", "--archived"]) }
  if command == "import" { allowed.insert("--apply") }
  if command == "export" { allowed.insert("--markdown") }
  var iter = args.dropFirst().makeIterator()
  while let key = iter.next() {
    if !key.hasPrefix("--") {
      params.append(key)
      continue
    }
    guard allowed.contains(key), options[key] == nil else { throw LabError("未知或重复选项：\(key)") }
    if ["--apply", "--archived", "--markdown"].contains(key) {
      options[key] = "yes"
    } else {
      guard let value = iter.next() else { throw LabError("缺少参数：\(key)") }
      options[key] = value
    }
  }
  let arity = [
    "status": 0, "backup": 0, "export": 0, "list": 0, "show": 1, "history": 1, "import": 1,
    "add": 1, "edit": 1, "archive": 1, "restore": 1,
  ]
  guard arity[command] == params.count || (command == "list" && params.count == 1) else {
    throw LabError("命令或参数错误，请执行 navie --help")
  }
  let arg = params.first ?? ""
  let url =
    try options["--home"].map { URL(fileURLWithPath: $0, isDirectory: true) } ?? Workspace.current()
  let db = try Store(url)
  var phase: Phase?
  if let raw = options["--phase"] {
    guard let p = Phase(rawValue: raw) else { throw LabError("无效状态") }
    phase = p
  }
  switch command {
  case "status":
    let s = try db.snapshot()
    struct Status: Codable {
      let home: String
      let counts: [String: Int]
      let tasks: [String: Int]
    }
    try output(
      Status(
        home: url.path,
        counts: Dictionary(grouping: s.visible, by: { $0.kind.rawValue }).mapValues(\.count),
        tasks: Dictionary(grouping: s.tasks, by: { $0.phase.rawValue }).mapValues(\.count)))
  case "list":
    let kind = Kind(rawValue: arg)
    if !arg.isEmpty && kind == nil { throw LabError("未知类型") }
    let entries = try db.snapshot().items.filter {
      $0.archived == (options["--archived"] != nil) && (kind == nil || $0.kind == kind)
        && (phase == nil || ($0.kind.tracks && $0.phase == phase))
        && $0.matches(options["--query"] ?? "")
    }
    struct Summary: Codable {
      let id: String, title: String, kind: Kind, revision: Int, actor: String, phase: Phase?,
        progress: Int?, due: String, projectID: String?
    }
    try output(
      entries.map {
        Summary(
          id: $0.id, title: $0.title, kind: $0.kind, revision: $0.revision, actor: $0.actor,
          phase: $0.kind.tracks ? $0.phase : nil, progress: $0.kind.tracks ? $0.progress : nil,
          due: $0.due, projectID: $0.projectID)
      })
  case "show": try output(db.get(arg))
  case "history":
    _ = try db.get(arg)
    try output(db.events(for: arg))
  case "backup": try output(["backup": db.backup().path])
  case "import": try output(db.legacy(URL(fileURLWithPath: arg), apply: options["--apply"] != nil))
  case "export":
    let items = try db.snapshot().items
    if options["--markdown"] != nil {
      for item in items {
        print(
          "# \(item.title)\n\n\(item.kind.label) · \(item.archived ? "已归档":item.actor) · \(item.updated.ISO8601Format())\n"
        )
        if item.kind.tracks { print("\(item.phase.label) · \(item.progress)%  \(item.due)\n") }
        print("\(item.body)\n\n\(item.kind.field)：\(item.detail)\n\n---\n")
      }
    } else {
      try output(items)
    }
  default:
    guard let actor = options["--agent"] ?? ProcessInfo.processInfo.environment["NAVIE_AGENT"]
    else { throw LabError("请指定 --agent") }
    var e: Entry
    if command == "add" {
      guard let kind = Kind(rawValue: arg) else { throw LabError("未知类型") }
      e = Entry(kind)
    } else {
      e = try db.get(arg)
      guard Int(options["--rev"] ?? "") == e.revision else { throw LabError("请重新读取记录，传入最新 --rev") }
      if command == "archive" { e.archived = true }
      if command == "restore" { e.archived = false }
    }
    if let title = options["--title"] { e.title = title }
    if let text = options["--body"] {
      e.body =
        text == "-"
        ? String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self) : text
    }
    if let detail = options["--detail"] { e.detail = detail }
    if let due = options["--due"] { e.due = due }
    if let pid = options["--project"] { e.projectID = pid.isEmpty ? nil : pid }
    if let phase {
      e.phase = phase
      if phase != .done && e.progress == 100 { e.progress = 0 }
    }
    if let raw = options["--progress"] {
      guard let p = Int(raw), (0...100).contains(p) else { throw LabError("无效进度") }
      if phase == nil { e.phase = p == 100 ? .done : .active }
      guard (e.phase != .todo || p == 0) && (e.phase != .done || p == 100) else {
        throw LabError("状态与进度不符")
      }
      e.progress = p
    }
    try output(db.save(e, by: actor, note: options["--note"] ?? ""))
  }
}

do { try run() } catch {
  let json = (try? Codec.encode(["error": error.localizedDescription])) ?? "{}"
  FileHandle.standardError.write(Data((json + "\n").utf8))
  exit(1)
}
