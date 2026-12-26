import SwiftUI

struct SurfaceCard<Content: View>: View {
  @Environment(\.colorScheme) private var scheme
  @ViewBuilder let content: Content
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
    content.padding(16)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(Theme.surface, in: shape)
      .overlay(
        shape.strokeBorder(
          scheme == .dark ? Theme.outline : Color.primary.opacity(0.06), lineWidth: 1)
      )
      .shadow(color: Theme.shadow.opacity(scheme == .light ? 1 : 0), radius: 6, y: 2)
  }
}

struct HoverRowModifier: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduce
  @State private var hovered = false
  func body(content: Content) -> some View {
    content.padding(.horizontal, 8).frame(height: 40)
      .background(Theme.accent.opacity(hovered ? 0.045 : 0), in: RoundedRectangle(cornerRadius: 8))
      .contentShape(Rectangle())
      .onHover { hovered = $0 }
      .animation(reduce ? nil : .easeOut(duration: 0.14), value: hovered)
  }
}
struct PrimaryAction: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(Theme.body.weight(.semibold)).foregroundStyle(Theme.onAccent)
      .frame(maxWidth: .infinity, minHeight: 32)
      .background(Theme.accent, in: RoundedRectangle(cornerRadius: 8))
      .opacity(configuration.isPressed ? 0.8 : 1)
      .contentShape(Rectangle())
  }
}
struct Proportions<L: View, R: View>: View {
  let share: CGFloat
  @ViewBuilder let left: L
  @ViewBuilder let right: R
  var body: some View {
    Split(share: share) {
      left
      right
    }
  }
  private struct Split: Layout {
    let share: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
      let w = proposal.width ?? 820
      let h =
        subviews.enumerated().map { i, v in
          v.sizeThatFits(
            .init(width: (w - 16) * (i == 0 ? share : 1 - share), height: proposal.height)
          ).height
        }.max() ?? 0
      return CGSize(width: w, height: proposal.height ?? h)
    }
    func placeSubviews(
      in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
      let a = (bounds.width - 16) * share
      for (i, v) in subviews.enumerated() {
        v.place(
          at: CGPoint(x: bounds.minX + (i == 0 ? 0 : a + 16), y: bounds.minY), anchor: .topLeading,
          proposal: .init(width: i == 0 ? a : bounds.width - a - 16, height: bounds.height))
      }
    }
  }
}
