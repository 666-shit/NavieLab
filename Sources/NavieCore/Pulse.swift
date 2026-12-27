import Foundation

/// Read-only projection. A busy day can exceed the activity feed's 80-row limit.
public struct Pulse: Identifiable {
  public let id: Int
  public let actor, title, action, entryID, project: String
  public let date: Date
  public let live: Bool
}

extension Store {
  public func pulses(since start: Date) throws -> [Pulse] {
    try db.run(
      """
      SELECT e.id, json_extract(e.data,'$.actor'), json_extract(e.data,'$.title'), e.action, e.entry_id,
        CASE WHEN json_extract(e.data,'$.kind')='project' THEN e.entry_id ELSE json_extract(e.data,'$.projectID') END,
        json_extract(e.data,'$.updated'), e.data = t.data AND json_extract(t.data,'$.phase') IN ('active','review') AND NOT json_extract(t.data,'$.archived')
      FROM events e JOIN entries t ON e.entry_id=t.id
      WHERE json_extract(e.data,'$.updated') >= CAST(? AS REAL) AND e.action != '导入'
      ORDER BY e.id DESC
      """, [String(start.timeIntervalSince1970 * 1000)]
    ).compactMap { r in
      guard let id = Int(r[0]), let ms = Double(r[6]) else { return nil }
      return Pulse(
        id: id, actor: r[1], title: r[2], action: r[3], entryID: r[4], project: r[5],
        date: Date(timeIntervalSince1970: ms / 1000), live: r[7] == "1")
    }
  }
}
