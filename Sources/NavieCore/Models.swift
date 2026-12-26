import Foundation

public struct LabError: LocalizedError {
  public let errorDescription: String?
  public init(_ text: String) { errorDescription = text }
}

public enum Workspace {
  public static var settings: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Navie Lab", isDirectory: true)
  }
  public static var standard: URL {
    settings.appendingPathComponent("Workspace", isDirectory: true)
  }
  public static func current() throws -> URL {
    let file = settings.appendingPathComponent("location.txt")
    guard FileManager.default.fileExists(atPath: file.path) else { return standard }
    let path = try String(contentsOf: file, encoding: .utf8)
    guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path + "/navie.sqlite3")
    else {
      throw LabError("工作目录不可用，请检查磁盘连接或在设置中重新选择。")
    }
    return URL(fileURLWithPath: path, isDirectory: true)
  }
  public static func select(_ url: URL) throws {
    try FileManager.default.createDirectory(
      at: settings, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try url.path.write(
      to: settings.appendingPathComponent("location.txt"), atomically: true, encoding: .utf8)
  }
}

public enum Kind: String, CaseIterable, Codable, Identifiable {
  case task, project, milestone, knowledge, idea, prompt, note
  public var id: String { rawValue }
  public var tracks: Bool { self == .task || self == .project }
  public var label: String {
    switch self {
    case .task: return "任务"
    case .project: return "项目"
    case .milestone: return "成长记录"
    case .knowledge: return "知识"
    case .idea: return "灵感"
    case .prompt: return "提示词"
    case .note: return "笔记"
    }
  }
  public var field: String {
    switch self {
    case .knowledge: return "来源"
    case .idea: return "标签"
    case .prompt: return "分类"
    case .milestone: return "实践证据"
    default: return "参考资料"
    }
  }
}

public enum Phase: String, CaseIterable, Codable, Identifiable {
  case todo, active, review, done
  public var id: String { rawValue }
  public var label: String {
    switch self {
    case .todo: return "待开始"
    case .active: return "进行中"
    case .review: return "待确认"
    case .done: return "已完成"
    }
  }
}

public struct Entry: Codable, Identifiable, Equatable {
  public var id = UUID().uuidString.lowercased()
  public var kind: Kind
  public var title: String
  public var body = ""
  public var detail = ""
  public var due = ""
  public var projectID: String?
  public var phase: Phase = .todo
  public var progress = 0
  public var archived = false
  public var revision = 0
  public var author = ""
  public var actor = ""
  public var created = Date()
  public var updated = Date()
  public var completed: Date?
  public var legacyID: String?
  public init(_ kind: Kind, _ title: String = "") {
    self.kind = kind
    self.title = title
  }
  public func matches(_ s: String) -> Bool {
    s.isEmpty
      || [title, body, detail, actor, author, id].contains {
        $0.localizedCaseInsensitiveContains(s)
      }
  }
}

public struct Event: Codable, Identifiable {
  public let id: Int
  public let action: String
  public let note: String
  public let entry: Entry
}

public struct Snapshot: Codable {
  public var items: [Entry] = []
  public var events: [Event] = []
  public init() {}
  public var visible: [Entry] { items.filter { !$0.archived } }
  public var tasks: [Entry] { visible.filter { $0.kind == .task } }
}

public enum Codec {
  public static func encode<T: Encodable>(_ value: T) throws -> String {
    let e = JSONEncoder()
    e.dateEncodingStrategy = .millisecondsSince1970
    e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return String(decoding: try e.encode(value), as: UTF8.self)
  }
  static func decode(_ text: String) throws -> Entry {
    let d = JSONDecoder()
    d.dateDecodingStrategy = .millisecondsSince1970
    return try d.decode(Entry.self, from: Data(text.utf8))
  }
}
