import Foundation

public enum CommandMatch {
  /// Prefer literal titles, then aliases, then characters occurring in order.
  public static func rank(_ query: String, in title: String, aliases: String = "") -> Int? {
    func normal(_ text: String) -> String {
      text.lowercased().filter { $0.isLetter || $0.isNumber }
    }
    let key = normal(query)
    guard !key.isEmpty else { return nil }
    let words = [title] + aliases.split(separator: " ").map(String.init)
    var best: Int?
    for (i, word) in words.enumerated() {
      let candidate = normal(word)
      var score = 0
      if candidate == key {
        score = 0
      } else if candidate.hasPrefix(key) {
        score = 10
      } else if candidate.contains(key) {
        score = 20
      } else {
        var rest = candidate[...]
        for c in key {
          guard let idx = rest.firstIndex(of: c) else {
            score = -1
            break
          }
          rest = rest[rest.index(after: idx)...]
        }
        if score < 0 { continue }
        score = 30 + candidate.count - key.count
      }
      let value = score + (i == 0 ? 0 : 2)
      best = min(best ?? value, value)
    }
    return best
  }
}
