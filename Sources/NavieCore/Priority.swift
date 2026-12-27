import Foundation

public enum TaskPriority: String, Codable, CaseIterable {
  case highest, high, medium, low, none
  public var label: String {
    switch self {
    case .highest: return "最高"
    case .high: return "高"
    case .medium: return "中"
    case .low: return "低"
    case .none: return "无"
    }
  }
  public var rank: Int {
    switch self {
    case .highest: return 4
    case .high: return 3
    case .medium: return 2
    case .low: return 1
    case .none: return 0
    }
  }
  public static func parse(_ raw: String) throws -> Self {
    guard let p = Self(rawValue: raw) else {
      throw LabError("优先级应为 highest、high、medium、low 或 none")
    }
    return p
  }
}

extension Entry {
  // Only recognize the old task convention. Never rewrite stored history during a read.
  private var legacyTag: (String, TaskPriority)? {
    guard kind == .task, priority == nil, title.hasPrefix("【") else { return nil }
    for (tag, value) in [
      ("【最高】", TaskPriority.highest), ("【高】", .high),
      ("【中】", .medium), ("【低中】", .low), ("【低】", .low),
    ] {
      if title.hasPrefix(tag), title.count > tag.count { return (tag, value) }
    }
    return nil
  }

  public var effectivePriority: TaskPriority { priority ?? legacyTag?.1 ?? .none }
  public var displayTitle: String {
    guard let tag = legacyTag else { return title }
    return String(title.dropFirst(tag.0.count)).trimmingCharacters(in: .whitespaces)
  }
  public mutating func setPriority(_ newValue: TaskPriority) {
    title = displayTitle
    priority = newValue
  }
  public mutating func editTitle(_ value: String) {
    if legacyTag != nil { priority = effectivePriority }
    title = value
  }
}
