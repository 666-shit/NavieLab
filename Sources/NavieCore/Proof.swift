import CryptoKit
import Foundation
import ImageIO

public struct Proof: Codable, Identifiable {
  public let id, entryID: String
  public let eventID: Int
  public let actor, kind, ref, command: String
  public let exitCode: Int?
  public let output, sha256: String
  public let verifiedAt: Int?
  public let state: String
  public let created: Int
  public let attachment: String
  init(_ r: [String]) {
    id = r[0]
    entryID = r[1]
    eventID = Int(r[2]) ?? 0
    actor = r[3]
    kind = r[4]
    ref = r[5]
    command = r[6]
    exitCode = Int(r[7])
    output = r[8]
    sha256 = r[9]
    verifiedAt = Int(r[10])
    state = r[11]
    created = Int(r[12]) ?? 0
    attachment = r[13]
  }
  public func file(in home: URL) -> URL? {
    let name = (attachment as NSString).lastPathComponent
    guard UUID(uuidString: id) != nil, !name.isEmpty, name != ".", name != "..",
      attachment == "Attachments/\(id)/\(name)"
    else { return nil }
    let url = home.appendingPathComponent(attachment)
    return url.resolvingSymlinksInPath().path
      == home.resolvingSymlinksInPath().appendingPathComponent(attachment).path ? url : nil
  }
}
extension Store {
  public func proofs(_ id: String) throws -> [Proof] {
    try requireEntry(id)
    return try db.run("SELECT * FROM proofs WHERE entry_id=? ORDER BY event_id DESC", [id]).map(
      Proof.init)
  }
  public func prove(
    _ id: String, rev: Int, actor: String, kind: String, ref: String, command: String = "",
    exit: Int? = nil, outputFile: URL? = nil, file: URL? = nil
  ) throws -> Proof {
    _ = try task(id, rev: rev)
    guard ["commit", "test", "build", "file", "url", "screenshot"].contains(kind), !ref.isEmpty
    else { throw LabError("无效证据") }
    let key = UUID().uuidString.lowercased()
    var output = ""
    var hash = ""
    var path = ""
    if let outputFile {
      guard try outputFile.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
        throw LabError("输出必须为普通文件")
      }
      let f = try FileHandle(forReadingFrom: outputFile)
      defer { try? f.close() }
      output = String(decoding: try f.read(upToCount: 2048) ?? Data(), as: UTF8.self)
        .replacingOccurrences(of: "\0", with: "")
      while output.utf8.count > 2048 { output.removeLast() }
    }
    let fm = FileManager.default
    let base = home.appendingPathComponent("Attachments")
    let folder = base.appendingPathComponent(key)
    var cleanup = false
    defer { if cleanup { try? fm.removeItem(at: folder) } }
    if let source = file ?? (kind == "screenshot" ? URL(fileURLWithPath: ref) : nil) {
      let props = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
      guard props.isRegularFile == true, props.isSymbolicLink != true else {
        throw LabError("仅支持普通文件")
      }
      try fm.createDirectory(
        at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      guard
        base.resolvingSymlinksInPath().path
          == home.resolvingSymlinksInPath().appendingPathComponent("Attachments").path
      else { throw LabError("附件目录无效") }
      try fm.createDirectory(
        at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
      cleanup = true
      let dest = folder.appendingPathComponent(source.lastPathComponent)
      try fm.copyItem(at: source, to: dest)
      if kind == "screenshot" {
        guard let image = CGImageSourceCreateWithURL(dest as CFURL, nil),
          CGImageSourceGetCount(image) > 0
        else { throw LabError("无法读取截图") }
      }
      let f = try FileHandle(forReadingFrom: dest)
      defer { try? f.close() }
      var digest = SHA256()
      while let data = try f.read(upToCount: 65536), !data.isEmpty { digest.update(data: data) }
      hash = digest.finalize().map { String(format: "%02x", $0) }.joined()
      path = "Attachments/\(key)/\(source.lastPathComponent)"
    }
    let proof = try db.transaction {
      let task = try task(id, rev: rev)
      let event = try record(task, actor, "提交证据", kind + " · " + ref)
      let state = hash.isEmpty && exit == nil && output.isEmpty ? "claimed" : "evidenced"
      try db.run(
        "INSERT INTO proofs VALUES(?,?,?,?,?,?,?,NULLIF(?,''),?,?,NULL,?,?,?)",
        [
          key, id, String(event), actor, kind, ref, command, exit.map(String.init) ?? "", output,
          hash, state, String(millis()), path,
        ])
      return Proof(try db.run("SELECT * FROM proofs WHERE id=?", [key])[0])
    }
    cleanup = false
    return proof
  }
}

extension Store {
  // Even --progress 100 must not turn a submission into human approval.
  func needsApproval(_ e: Entry, previous: Entry?) -> Bool {
    e.kind == .task && e.phase == .done && previous?.phase != .done
  }
  public func adjudicate(_ id: String, rev: Int, accept: Bool) throws -> Entry {
    try settle(id, rev: rev, accept: accept, actor: "我", note: nil, reviewer: nil)
  }
  // CLI delegation on the user's explicit behalf. reviewer is the delegating agent's own
  // name, used only for the self-review check; nil marks the user's own App action.
  public func delegatedAdjudicate(
    _ id: String, rev: Int, accept: Bool, actor: String, note: String, userApproved: Bool
  ) throws -> Entry {
    guard userApproved else {
      throw LabError("缺少用户授权：仅在用户明确要求代为验收时设置 NAVIE_USER_APPROVED=1")
    }
    let basis = note.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !basis.isEmpty else {
      throw LabError(accept ? "请用 --note 写明核验依据" : "请用 --note 写明退回理由")
    }
    let name = actor.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { throw LabError("请指定 --agent") }
    let label = name == "我" ? "我" : name + "（用户授权代验）"
    guard label.count <= 80 else { throw LabError("操作者应为 1 至 80 字") }
    return try settle(
      id, rev: rev, accept: accept, actor: label, note: basis, reviewer: name == "我" ? nil : name)
  }
  private func settle(
    _ id: String, rev: Int, accept: Bool, actor: String, note: String?, reviewer: String?
  ) throws -> Entry {
    try db.transaction {
      var e = try task(id, rev: rev)
      guard e.phase == .review else { throw LabError("请先提交验收") }
      if accept {
        guard
          try db.run(
            "SELECT 1 FROM decisions WHERE entry_id=? AND blocking=1 AND status='open'", [id]
          ).isEmpty
        else { throw LabError("请先处理阻塞性问题") }
        guard
          try db.run(
            "SELECT 1 FROM proofs WHERE entry_id=? AND state IN ('claimed','evidenced')", [id]
          ).first != nil
        else { throw LabError("请先补充证据") }
        // Any pending proof by the reviewer counts, ignoring case and surrounding spaces.
        if let reviewer,
          try db.run(
            "SELECT actor FROM proofs WHERE entry_id=? AND state IN ('claimed','evidenced')", [id]
          ).contains(where: {
            $0[0].trimmingCharacters(in: .whitespacesAndNewlines)
              .caseInsensitiveCompare(reviewer) == .orderedSame
          })
        {
          throw LabError("不能自验自己提交的证据")
        }
      }
      if accept {
        try db.run(
          "UPDATE decisions SET status='withdrawn',answer=NULL WHERE entry_id=? AND status='open' AND blocking=0",
          [id])
      }
      e.phase = accept ? .done : .active
      try db.run(
        "UPDATE handoffs SET claimed_by=NULL,claimed_at=NULL,lease_until=NULL WHERE entry_id=?",
        [id])
      let result = try write(
        e, actor, note ?? (accept ? "验收通过" : "退回修改"),
        actionName: accept ? "验收" : "退回修改", approved: accept)
      try db.run(
        "UPDATE proofs SET state=?,verified_at=? WHERE entry_id=? AND state IN ('claimed','evidenced')",
        [accept ? "accepted" : "rejected", String(millis()), id])
      return result
    }
  }
  // Undo only the latest human acceptance: the task returns to review with its
  // pre-acceptance progress and proofs, and the history keeps every version.
  public func undoAdjudicate(_ id: String, rev: Int) throws -> Entry {
    try db.transaction {
      let latest = try get(id)
      guard latest.kind == .task, latest.phase == .done, latest.revision == rev,
        latest.actor == "我" || latest.actor.hasSuffix("（用户授权代验）")
      else { throw LabError("只能撤销最近一次验收") }
      let last = try db.run("SELECT action FROM events WHERE entry_id=? ORDER BY id DESC LIMIT 1", [id])
      guard last.first?.first == "验收" else { throw LabError("只能撤销最近一次验收") }
      guard var previous = try version(of: id, revision: rev - 1), previous.phase == .review else {
        throw LabError("未找到待验收版本")
      }
      previous.revision = latest.revision
      let result = try write(previous, "我", "撤销验收", actionName: "撤销验收")
      try db.run(
        """
        UPDATE proofs SET state = CASE
          WHEN sha256 <> '' OR exit_code IS NOT NULL OR output <> '' THEN 'evidenced'
          ELSE 'claimed' END, verified_at=NULL
        WHERE entry_id=? AND state='accepted'
        """, [id])
      return result
    }
  }
}
