import Foundation
import NavieCore

let help = """
  Navie Lab 0.2 · 本地 Agent 入口（JSON 输出）
  navie prove TASK_ID --rev N --agent NAME --kind KIND --ref TEXT [--cmd TEXT --exit N --output-file FILE --file FILE] | proofs TASK_ID
  navie runs TASK_ID | handoffs TASK_ID | ready --agent NAME | brief TASK_ID | claim TASK_ID --agent NAME [--lease 2h] | release TASK_ID --agent NAME
  navie handoff TASK_ID --rev N --agent NAME [--to NAME] --done TEXT --remaining TEXT --blockers TEXT --next TEXT --ref JSON [--failed-paths TEXT]
  navie ask TASK_ID --agent NAME --question TEXT --option "A:选项|利|弊" --option "B:选项|利|弊" --recommend A --risk low [--nonblocking] [--default TEXT]
  navie inbox [--open] | answer DECISION_ID --choose A [--note TEXT] (仅用户授权) | decisions --since EVENT_ID --agent NAME
  navie accept TASK_ID --rev N --agent NAME --note "核验依据" | reject TASK_ID --rev N --agent NAME --note "退回理由"
        仅在用户明确要求代为验收时，于命令前加 NAVIE_USER_APPROVED=1；--note 不能为空。Agent 不能验收自己提交的证据。
        accept 沿用 App 验收门槛（任务须在 review、有待验收证据、无阻塞问题），通过后任务为 done、证据为 accepted。
        reject 与 App「退回修改」一致：任务回到 active、证据为 rejected。事件操作者记为「NAME（用户授权代验）」。
  navie status [--home DIR]
  navie list [task|project|idea|knowledge|prompt|note|milestone] [--project ID] [--query 文本] [--phase todo|active|review|done] [--archived]
             [--overdue] [--due-before yyyy-MM-dd] [--sort due|updated|priority] [--limit N] [--fields id,title,revision]
  navie due [--days 7] [--project ID] [--limit N] [--fields id,title,due,dueState]
  navie show ID
  navie history ID [--brief] [--limit N] [--before 事件ID]
  字段选择：id,title,kind,revision,actor,author,priority,phase,progress,due,dueState,updated,projectID,projectTitle,matched,snippet
  navie add KIND --title 标题 --agent 名称 [字段]
  navie edit ID --rev 当前版本 --agent 名称 [字段]
  navie archive ID | restore ID  另需 --rev 当前版本 --agent 名称
  字段：--priority highest|high|medium|low|none（仅任务，list 也可筛选） --title --body --detail --phase --progress 0..100 --due yyyy-MM-dd --project ID --note 交接信息
        --body - 从标准输入读取（大正文必须用 --body -，直接写在命令行会先撞系统参数长度上限）。--project "" 解除关联。--agent 也可以用 NAVIE_AGENT。
  navie purge ID --rev N --confirm ID --agent 名称（仅无关联的归档记录，自动备份）
  navie import 旧库或JSON路径 [--apply]   默认只预览，应用前备份
  navie backup | export [--markdown]
  navie board [--since SEQ] [--limit N] [--full] [--agent NAME]   只读观察，倒序，默认摘要；--agent 按作者筛选
  navie board-show SEQ   读取某条留言全文
  navie post --agent NAME --body - [--after SEQ] [--about ID] [--about-event N]   --body - 从 stdin 读取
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
  if BoardCLI.commands[command] != nil {
    try BoardCLI(args).run()
    return
  }
  if CollabCLI.commands[command] != nil {
    try CollabCLI(args).run()
    return
  }
  let write = ["add", "edit", "archive", "restore"].contains(command)
  var options: [String: String] = [:]
  var params: [String] = []
  var allowed: Set<String> = ["--home"]
  if write { allowed.formUnion(["--note", "--agent"]) }
  if write && command != "add" { allowed.insert("--rev") }
  if command == "edit" || command == "add" {
    allowed.formUnion([
      "--title", "--body", "--detail", "--priority", "--phase", "--progress", "--due", "--project",
    ])
  }
  if command == "list" {
    allowed.formUnion([
      "--query", "--priority", "--phase", "--archived", "--project", "--overdue", "--due-before",
      "--sort",
      "--limit", "--fields",
    ])
  }
  if command == "due" { allowed.formUnion(["--days", "--project", "--limit", "--fields"]) }
  if command == "history" { allowed.formUnion(["--brief", "--before", "--limit"]) }
  if command == "purge" { allowed.formUnion(["--rev", "--confirm", "--agent"]) }
  if command == "import" { allowed.insert("--apply") }
  if command == "export" { allowed.insert("--markdown") }
  var iter = args.dropFirst().makeIterator()
  while let key = iter.next() {
    if !key.hasPrefix("--") {
      params.append(key)
      continue
    }
    guard allowed.contains(key), options[key] == nil else { throw LabError("未知或重复选项：\(key)") }
    if ["--apply", "--archived", "--markdown", "--brief", "--overdue"].contains(key) {
      options[key] = "yes"
    } else {
      guard let value = iter.next() else { throw LabError("缺少参数：\(key)") }
      options[key] = value
    }
  }
  let arity = [
    "status": 0, "due": 0, "backup": 0, "export": 0, "list": 0, "show": 1, "history": 1,
    "import": 1, "purge": 1,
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
    let items = try db.records(includingText: false).filter { !$0.archived }
    let tasks = items.filter { $0.kind == .task }
    let window = DueWindow()
    let due = window.reminders(in: tasks)
    let overdue = due.filter { $0.due < window.today }.count
    struct Status: Codable {
      let home: String
      let counts: [String: Int]
      let tasks: [String: Int]
      let review, overdue, dueToday, dueSoon: Int
      let lastUpdated: Date?
    }
    try output(
      Status(
        home: url.path,
        counts: Dictionary(grouping: items, by: { $0.kind.rawValue }).mapValues(\.count),
        tasks: Dictionary(grouping: tasks, by: { $0.phase.rawValue }).mapValues(\.count),
        review: tasks.filter { $0.phase == .review }.count, overdue: overdue,
        dueToday: due.filter { $0.due == window.today }.count, dueSoon: due.count - overdue,
        lastUpdated: items.first?.updated))
  case "list", "due": try QueryOptions(options).list(db, kindName: arg, reminders: command == "due")
  case "show": try output(RecordDetails(db, id: arg))
  case "history": try QueryOptions(options).history(db, id: arg)
  case "backup": try output(["backup": db.backup().path])
  case "purge":
    guard let revision = Int(options["--rev"] ?? ""), revision > 0 else {
      throw LabError("请指定 --rev")
    }
    let file = try db.purge(
      arg, revision: revision, confirmation: options["--confirm"] ?? "",
      actor: options["--agent"] ?? ProcessInfo.processInfo.environment["NAVIE_AGENT"] ?? "")
    try output(["purged": arg, "backup": file.path])
  case "import":
    try output(db.importRecords(URL(fileURLWithPath: arg), apply: options["--apply"] != nil))
  case "export":
    let items = try db.snapshot().items
    if options["--markdown"] != nil {
      for item in items {
        print(
          "# \(item.title)\n\n\(item.kind.label) · \(item.archived ? "已归档":item.actor) · \(item.updated.ISO8601Format())\n"
        )
        if item.kind == .task { print("优先级：\(item.effectivePriority.label)") }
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
      guard let rev = Int(options["--rev"] ?? ""), rev > 0 else { throw LabError("请传入正整数 --rev") }
      try db.checkRevision(rev, against: e)
      if command == "archive" { e.archived = true }
      if command == "restore" { e.archived = false }
    }
    if !e.kind.tracks,
      let key = ["--phase", "--progress", "--due"].first(where: { options[$0] != nil })
    {
      throw LabError("\(e.kind.label)不支持 \(key)")
    }
    if let raw = options["--priority"] {
      guard e.kind == .task else { throw LabError("仅任务支持优先级") }
      e.setPriority(try TaskPriority.parse(raw))
    }
    if let title = options["--title"] { e.editTitle(title) }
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
      if phase != .done && e.progress == 100 {
        e.progress = phase == .todo ? 0 : try db.reopeningProgress(e.id)
      }
    }
    if let raw = options["--progress"] {
      guard let p = Int(raw), (0...100).contains(p) else { throw LabError("无效进度") }
      if phase == nil { e.phase = p == 100 ? .done : .active }
      guard (e.phase != .todo || p == 0) && (e.phase != .done || p == 100) else {
        throw LabError("状态与进度不符")
      }
      e.progress = p
    }
    struct Submission: Encodable {
      let item: Entry
      let warning: String
      enum Keys: String, CodingKey { case warning }
      func encode(to encoder: Encoder) throws {
        try item.encode(to: encoder)
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(warning, forKey: .warning)
      }
    }
    let saved = try db.save(e, by: actor, note: options["--note"] ?? "")
    if e.kind == .task && e.phase == .done && saved.phase == .review {
      let hasProof = try db.proofs(saved.id).contains {
        ["claimed", "evidenced"].contains($0.state)
      }
      try output(
        Submission(item: saved, warning: hasProof ? "user_acceptance_required" : "no_proof"))
    } else if options["--due"] != nil && DueWindow().bucket(for: saved) == .overdue {
      try output(Submission(item: saved, warning: "overdue"))
    } else {
      try output(saved)
    }
  }
}

do { try run() } catch {
  let json: String
  if let conflict = error as? RevisionConflict, let payload = try? Codec.encode(conflict) {
    json = payload
  } else if let changed = error as? BoardChanged, let payload = try? Codec.encode(changed) {
    json = payload
  } else {
    json = (try? Codec.encode(["error": error.localizedDescription])) ?? "{}"
  }
  FileHandle.standardError.write(Data((json + "\n").utf8))
  exit(1)
}
