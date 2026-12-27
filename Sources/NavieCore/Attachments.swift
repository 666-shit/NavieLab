import Foundation

extension Store {
  /// The source remains untouched. The per-entry directory makes duplicate names safe.
  /// Roll back only newly created copies if the batch fails before the DB commit.
  public func archiveFiles(_ sources: [URL], by actor: String) throws -> [Entry] {
    guard !sources.isEmpty else { throw LabError("请选择本地文件") }
    let fm = FileManager.default
    let base = home.appendingPathComponent("Attachments", isDirectory: true)
    try fm.createDirectory(
      at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    guard
      base.resolvingSymlinksInPath().deletingLastPathComponent().path
        == home.resolvingSymlinksInPath().path,
      try base.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true
    else {
      throw LabError("附件目录无效")
    }
    var copies: [URL] = []
    do {
      var items: [Entry] = []
      for source in sources {
        guard source.isFileURL,
          source.host == nil || source.host == "" || source.host == "localhost"
        else {
          throw LabError("仅支持本地文件")
        }
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let info = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true else {
          throw LabError("请拖入普通文件，文件夹和符号链接不支持归档。")
        }
        let name = source.lastPathComponent
        var entry = Entry(.note, name)
        let folder = base.appendingPathComponent(entry.id, isDirectory: true)
        try fm.createDirectory(
          at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        copies.append(folder)
        try fm.copyItem(at: source, to: folder.appendingPathComponent(name))
        entry.detail = "Attachments/\(entry.id)/\(name)"
        entry.archived = true
        items.append(entry)
      }
      return try saveBatch(items, by: actor, note: "文件归档 · 本地副本")
    } catch {
      for folder in copies { try? fm.removeItem(at: folder) }
      throw error
    }
  }

  public func saveBatch(_ entries: [Entry], by actor: String, note: String) throws -> [Entry] {
    try db.transaction { try entries.map { try write($0, actor, note) } }
  }

  public func attachment(for entry: Entry) -> URL? {
    guard entry.kind == .note, UUID(uuidString: entry.id) != nil else { return nil }
    let name = (entry.detail as NSString).lastPathComponent
    guard !name.isEmpty, name != ".", name != "..",
      entry.detail == "Attachments/\(entry.id)/\(name)"
    else { return nil }
    let url = home.appendingPathComponent(entry.detail)
    guard
      url.resolvingSymlinksInPath().path
        == home.resolvingSymlinksInPath().appendingPathComponent(entry.detail).path
    else { return nil }
    return url
  }
}
