import SwiftUI

enum Theme {
  private static func pair(_ light: Int, _ dark: Int) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        func channel(_ shift: Int) -> CGFloat { CGFloat((hex >> shift) & 255) / 255 }
        return NSColor(srgbRed: channel(16), green: channel(8), blue: channel(0), alpha: 1)
      })
  }
  static let canvas = pair(0xF5F6F8, 0x141624)
  static let surface = pair(0xFFFFFF, 0x1D2033)
  static let ink = pair(0x171A2B, 0xECEEF8)
  static let muted = pair(0x646A80, 0x9A9FB8)
  static let accent = pair(0x3D4EDB, 0x8491FF)
  static let signal = pair(0xF2A93B, 0xF5B95C)
  static let positive = pair(0x1F9E89, 0x4CC9B0)
  static let onAccent = pair(0xFFFFFF, 0x141624)
  static let problem = Color(nsColor: .systemRed)
  static let outline = Color.white.opacity(0.07)
  static let shadow = Color.black.opacity(0.04)
  static let title = Font.system(size: 26, weight: .semibold)
  static let section = Font.system(size: 15, weight: .semibold)
  static let body = Font.system(size: 13)
  static let meta = Font.system(size: 11)
  static let metric = Font.system(size: 30, weight: .semibold, design: .rounded).monospacedDigit()
}
