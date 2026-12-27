import SwiftUI

enum StudioAppearance: String {
  case system, light, dark
  var scheme: ColorScheme? {
    switch self {
    case .system: return nil
    case .light: return .light
    case .dark: return .dark
    }
  }
}

enum Theme {
  static func chipBackground(_ color: Color) -> Color { color.opacity(0.09) }
  static func primaryFill(pressed: Bool) -> Color { accent.opacity(pressed ? 0.65 : 1) }
  static let scrollFade = gradient([.clear, .black])

  private static func pair(_ day: Int, _ night: Int) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        let n = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? night : day
        func v(_ bits: Int) -> CGFloat { CGFloat((n >> bits) & 255) / 255 }
        return NSColor(srgbRed: v(16), green: v(8), blue: v(0), alpha: 1)
      })
  }
  static let canvas = pair(0xF3F1EC, 0x0B0C0E)
  static let surface = pair(0xFFFFFF, 0x14161A)
  static let ink = pair(0x1E1D1B, 0xF5F6F8)
  static let muted = pair(0x6E6A63, 0x8E929B)
  static let accent = pair(0x3649C7, 0x6E85FF)
  static let signal = pair(0xD98A1E, 0xF5B95C)
  static let positive = pair(0x317557, 0x88CFAC)
  static let violet = pair(0x725288, 0xCAA9EB)
  static let warm = pair(0x945317, 0xF5B95C)
  static let problem = pair(0xAD332B, 0xFF988D)
  static let graphite = pair(0x2B2620, 0x14161A)
  static let selection = accent.opacity(0.105)
  static let hover = accent.opacity(0.045)
  static let scrim = Color.black.opacity(0.14)
  static let field = ink.opacity(0.055)
  static let pastActivity = accent.opacity(0.32)
  static let grid = ink.opacity(0.06)
  static let completionTrack = accent.opacity(0.08)
  static let wire = muted.opacity(0.34)
  static let section = Font.system(size: 16, weight: .semibold)
  static let body = Font.system(size: 14)
  static let meta = Font.system(size: 12)
  static let metric = Font.system(size: 72, weight: .regular, design: .rounded).monospacedDigit()
  static let title = Font.system(size: 30, weight: .medium)
  static let onAccent = pair(0xFFFFFF, 0x0B0C0E)
  static func gradient(_ colors: [Color]) -> LinearGradient {
    LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
  }
  static func chip(_ value: String) -> Color {
    switch value {
    case "我", "Codex": return warm
    case "已完成", "Done": return positive
    default: return value.utf8.reduce(0) { $0 + Int($1) } % 2 == 0 ? accent : violet
    }
  }
  static let inkTemplate = NSColor.black
}

struct Glaze: View {
  var radius: CGFloat = 20
  var selected = false
  @Environment(\.colorScheme) private var scheme
  @Environment(\.displayScale) private var scale
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    if scheme == .light {
      shape.fill(
        Theme.gradient([
          .white,
          Color(nsColor: NSColor(srgbRed: 247 / 255, green: 246 / 255, blue: 242 / 255, alpha: 1)),
        ])
      )
      .overlay(shape.stroke(Theme.graphite.opacity(0.06), lineWidth: 0.5))
      .overlay(
        shape.strokeBorder(
          Theme.gradient([.white.opacity(0.95), .white.opacity(0.30), Theme.graphite.opacity(0.03)]
          ), lineWidth: 1)
      )
      .shadow(color: Theme.graphite.opacity(0.06), radius: 3, y: 1)
      .shadow(color: Theme.graphite.opacity(0.05), radius: 26, y: 12)
    } else {
      shape.fill(Theme.surface)
        .overlay(
          shape.fill(
            Theme.gradient([
              .white.opacity(selected ? 0.092 : 0.024), .white.opacity(selected ? 0.04 : 0),
            ]))
        )
        .overlay(
          shape.strokeBorder(
            Theme.gradient([.white.opacity(0.14), .white.opacity(0.03)]), lineWidth: 1 / scale))
    }
  }
}

struct ControlGlass: View {
  @Environment(\.colorScheme) var scheme
  @Environment(\.displayScale) var scale
  @Environment(\.accessibilityReduceTransparency) var opaque
  var body: some View {
    Group {
      if opaque {
        Capsule().fill(Theme.surface)
      } else {
        #if compiler(>=6.2)
          if #available(macOS 26.0, *) {
            Capsule().fill(Theme.surface.opacity(scheme == .light ? 0.36 : 0.42))
              .glassEffect(.regular, in: Capsule())
          } else {
            Capsule().fill(.ultraThinMaterial)
          }
        #else
          Capsule().fill(.ultraThinMaterial)
        #endif
      }
    }
    .overlay(
      Capsule().strokeBorder(
        Theme.gradient([.white.opacity(scheme == .light ? 0.95 : 0.18), .white.opacity(0.03)]),
        lineWidth: 1 / scale)
    )
    .shadow(color: Theme.graphite.opacity(scheme == .light ? 0.08 : 0), radius: 8, y: 4)
  }
}
struct PorcelainNode: View {
  let human: Bool
  @Environment(\.colorScheme) var scheme
  var body: some View {
    let tint = human ? Theme.signal : Theme.accent
    let day = scheme == .light
    Circle().fill(tint)
      .overlay(
        Circle().fill(
          RadialGradient(
            colors: [.white.opacity(day ? 0.55 : 0.14), .clear, .black.opacity(day ? 0.18 : 0)],
            center: UnitPoint(x: 0.35, y: 0.22), startRadius: 0, endRadius: 14))
      )
      .overlay(Circle().strokeBorder(.white.opacity(day ? 0.85 : 0.13), lineWidth: day ? 1.5 : 0.5))
      .frame(width: day ? 21 : 16, height: day ? 21 : 16)
      .shadow(color: tint.opacity(day ? 0.22 : 0.18), radius: day ? 5 : 9, y: day ? 2 : 0)
      .frame(width: 26, height: 26)
  }
}
struct Mark: View {
  let checked: Bool
  var body: some View {
    Circle().strokeBorder(Theme.ink.opacity(checked ? 0.3 : 0.52), lineWidth: 1)
      .background(Circle().fill(checked ? Theme.field : .clear))
      .overlay {
        if checked {
          Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).transition(
            .scale)
        }
      }
      .frame(width: 19, height: 19)
  }
}
