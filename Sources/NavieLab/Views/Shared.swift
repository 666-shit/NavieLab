import NavieCore
import SwiftUI

struct HoverRowModifier: ViewModifier {
  @Environment(\.accessibilityReduceMotion) var reduce
  var item: Entry? = nil
  @EnvironmentObject private var desk: Desk
  @EnvironmentObject private var lab: LabModel
  @Environment(\.rowSelection) private var selected
  @State private var over = false
  func body(content: Content) -> some View {
    HStack(spacing: 0) {
      content
      if let item {
        HStack(spacing: 0) {
          Button {
            desk.open(item)
          } label: {
            Image(systemName: "pencil").frame(width: 28, height: 32)
          }.help("编辑").accessibilityLabel("编辑" + item.title)
          Button {
            desk.archive(item, lab: lab)
          } label: {
            Image(systemName: item.archived ? "arrow.uturn.backward" : "archivebox").frame(
              width: 28, height: 32)
          }
          .help(item.archived ? "恢复" : "归档").accessibilityLabel(
            (item.archived ? "恢复" : "归档") + item.title
          )
          .disabled(desk.dirty)
        }.opacity(over ? 1 : 0).allowsHitTesting(over).accessibilityHidden(!over)
      }
    }.padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle())
      .background(
        (item != nil && selected == item?.id) ? Theme.selection : (over ? Theme.hover : .clear),
        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
      )
      .accessibilityAddTraits(item != nil && selected == item?.id ? .isSelected : [])
      .onHover { over = $0 }.animation(reduce ? nil : .easeOut(duration: 0.14), value: over)
  }
}
struct Eyebrow: View {
  let text: String
  init(_ s: String) { text = s }
  var body: some View {
    Text(text).font(.system(size: 11, weight: .medium)).tracking(2.2).foregroundStyle(Theme.muted)
  }
}
struct Chip: View {
  let title: String
  var body: some View {
    let color = Theme.chip(title)
    Text(title).font(Theme.meta).lineLimit(1).foregroundStyle(color)
      .padding(.horizontal, 10).padding(.vertical, 4).background(
        Theme.chipBackground(color), in: Capsule())
  }
}
struct CaptionTime: View {
  let date: Date
  var body: some View {
    Text(
      Calendar.current.isDateInToday(date)
        ? date.formatted(.dateTime.locale(Locale(identifier: "en_GB")).hour().minute())
        : date.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
    )
    .font(Theme.meta).monospacedDigit().foregroundStyle(Theme.muted).frame(
      width: 56, alignment: .trailing)
  }
}
struct PrimaryAction: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.foregroundStyle(Theme.onAccent).padding(.horizontal, 16).padding(
      .vertical, 7
    )
    .background(Theme.primaryFill(pressed: configuration.isPressed), in: Capsule())
  }
}

extension Text {
  func flowTitle() -> some View {
    self.lineLimit(nil).multilineTextAlignment(.leading)
      .fixedSize(horizontal: false, vertical: true)
  }
}
