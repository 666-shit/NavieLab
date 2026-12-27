import Foundation

/// Due dates are local calendar days, never UTC instants. The default window
/// includes today and the following six days, even across a DST transition.
public struct DueWindow {
  public enum Bucket: String { case overdue, today, upcoming, later }
  public let today: String
  public let endExclusive: String

  public init(now: Date = Date(), days: Int = 7, timeZone: TimeZone = .current) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    func key(_ date: Date) -> String {
      let parts = calendar.dateComponents([.year, .month, .day], from: date)
      return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
    today = key(now)
    endExclusive = key(calendar.date(byAdding: .day, value: days, to: now) ?? now)
  }

  public static func valid(_ day: String) -> Bool {
    guard day.utf8.count == 10 else { return false }
    let parts = day.split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
      let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
      y > 0, m > 0, d > 0, String(format: "%04d-%02d-%02d", y, m, d) == day
    else { return false }
    let calendar = Calendar(identifier: .gregorian)
    return DateComponents(year: y, month: m, day: d).isValidDate(in: calendar)
  }

  public func bucket(for item: Entry) -> Bucket? {
    guard item.kind == .task, !item.archived, item.phase != .done, Self.valid(item.due)
    else { return nil }
    if item.due < today { return .overdue }
    if item.due == today { return .today }
    return item.due < endExclusive ? .upcoming : .later
  }

  public func reminders(in items: [Entry]) -> [Entry] {
    items.filter { entry in
      guard let bucket = bucket(for: entry) else { return false }
      return bucket != .later
    }.sorted(by: Self.earlier)
  }

  public static func earlier(_ lhs: Entry, _ rhs: Entry) -> Bool {
    if lhs.due.isEmpty != rhs.due.isEmpty { return !lhs.due.isEmpty }
    if lhs.due != rhs.due { return lhs.due < rhs.due }
    if lhs.updated != rhs.updated { return lhs.updated > rhs.updated }
    return lhs.id < rhs.id
  }
}

public struct SearchHit {
  public let field: String
  public let snippet: String
}

extension Entry {
  /// Use character boundaries so excerpts never split emoji or combining marks.
  public func hit(for query: String) -> SearchHit? {
    guard !query.isEmpty else { return nil }
    for (name, text) in [
      ("title", title), ("body", body), ("detail", detail), ("actor", actor),
      ("author", author), ("id", id),
    ] {
      guard
        let found = text.range(
          of: query, options: [.caseInsensitive, .diacriticInsensitive],
          locale: .current)
      else { continue }
      let left = text[..<found.lowerBound].suffix(30)
      let right = text[found.upperBound...].prefix(30)
      let match = text[found].prefix(60)
      let excerpt =
        (left.startIndex == text.startIndex ? "" : "…") + String(left) + String(match)
        + (match.endIndex == found.upperBound ? String(right) : "…")
        + (right.endIndex == text.endIndex ? "" : "…")
      return SearchHit(
        field: name, snippet: excerpt.split(whereSeparator: \.isWhitespace).joined(separator: " "))
    }
    return nil
  }
}

extension Store {
  /// List/status callers do not need the last 80 full revisions. Avoid loading
  /// large text fields for unfiltered summaries as well.
  public func records(includingText: Bool) throws -> [Entry] {
    let sql =
      includingText
      ? "SELECT data FROM entries"
      : "SELECT json_replace(data,'$.body','','$.detail','') FROM entries"
    return try db.run(sql).map { try Codec.decode($0[0]) }.sorted {
      $0.updated == $1.updated ? $0.id < $1.id : $0.updated > $1.updated
    }
  }

  public func projectTitle(for item: Entry) throws -> String? {
    guard let id = item.projectID else { return nil }
    return try db.run("SELECT json_extract(data,'$.title') FROM entries WHERE id=?", [id]).first?
      .first
  }
}
