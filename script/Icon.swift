import AppKit

// Local, resolution-independent application mark: a folded N with a north star.
func draw(_ size: Int, _ file: String) throws {
  let pixels = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: pixels)
  let t = NSAffineTransform()
  t.scale(by: CGFloat(size) / 1024)
  t.concat()
  let frame = NSBezierPath(
    roundedRect: NSRect(x: 98, y: 98, width: 828, height: 828), xRadius: 192, yRadius: 192)
  NSGradient(colors: [
    NSColor(srgbRed: 0.35, green: 0.82, blue: 1, alpha: 1),
    NSColor(srgbRed: 0.16, green: 0.42, blue: 0.95, alpha: 1),
    NSColor(srgbRed: 0.32, green: 0.16, blue: 0.83, alpha: 1),
  ])!.draw(in: frame, angle: -60)
  NSColor.white.withAlphaComponent(0.35).setStroke()
  frame.lineWidth = 6
  frame.stroke()
  let a = NSBezierPath()
  a.move(to: NSPoint(x: 308, y: 318))
  a.line(to: NSPoint(x: 308, y: 695))
  a.curve(
    to: NSPoint(x: 391, y: 708), controlPoint1: NSPoint(x: 308, y: 747),
    controlPoint2: NSPoint(x: 366, y: 754))
  a.line(to: NSPoint(x: 604, y: 333))
  a.curve(
    to: NSPoint(x: 689, y: 352), controlPoint1: NSPoint(x: 630, y: 283),
    controlPoint2: NSPoint(x: 689, y: 290))
  a.line(to: NSPoint(x: 689, y: 519))
  a.lineWidth = 100
  a.lineCapStyle = .round
  NSColor.white.setStroke()
  a.stroke()
  let star = NSBezierPath()
  star.move(to: NSPoint(x: 693, y: 815))
  star.curve(
    to: NSPoint(x: 809, y: 700), controlPoint1: NSPoint(x: 710, y: 731),
    controlPoint2: NSPoint(x: 725, y: 717))
  star.curve(
    to: NSPoint(x: 693, y: 585), controlPoint1: NSPoint(x: 725, y: 683),
    controlPoint2: NSPoint(x: 710, y: 669))
  star.curve(
    to: NSPoint(x: 577, y: 700), controlPoint1: NSPoint(x: 676, y: 669),
    controlPoint2: NSPoint(x: 661, y: 683))
  star.curve(
    to: NSPoint(x: 693, y: 815), controlPoint1: NSPoint(x: 661, y: 717),
    controlPoint2: NSPoint(x: 676, y: 731))
  NSColor.white.setFill()
  star.fill()
  NSGraphicsContext.restoreGraphicsState()
  try pixels.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
}
for n in [16, 32, 128, 256, 512] {
  for s in [1, 2] {
    try draw(n * s, ".build/AppIcon.iconset/icon_\(n)x\(n)" + (s == 1 ? "" : "@2x") + ".png")
  }
}

func chunk(_ key: String, _ body: Data) -> Data {
  var length = UInt32(body.count + 8).bigEndian
  var data = Data(key.utf8)
  withUnsafeBytes(of: &length) { data.append(contentsOf: $0) }
  data.append(body)
  return data
}
var icons = Data()
for (tag, name) in [
  ("icp4", "16x16"), ("ic11", "16x16@2x"), ("icp5", "32x32"), ("ic12", "32x32@2x"),
  ("ic07", "128x128"), ("ic13", "128x128@2x"), ("ic08", "256x256"), ("ic14", "256x256@2x"),
  ("ic09", "512x512"), ("ic10", "512x512@2x"),
] {
  let png = try Data(
    contentsOf: URL(fileURLWithPath: ".build/AppIcon.iconset/icon_" + name + ".png"))
  icons.append(chunk(tag, png))
}
try chunk("icns", icons).write(to: URL(fileURLWithPath: ".build/AppIcon.icns"))
