import NavieCore
import SwiftUI

struct PulseTrack: View {
  let compact: Bool
  let events: [Pulse]
  let open: (String) -> Void
  let log: () -> Void

  var body: some View {
    if events.isEmpty {
      Button(action: log) { Text("近 14 天暂无活动").font(Theme.body).foregroundStyle(Theme.muted) }
    } else {
      GeometryReader { geo in
        let width = max(1, geo.size.width)
        let limit = max(1, Int(width / 108))
        let points = Array(events.prefix(limit).reversed())
        let step = min(158, width / CGFloat(points.count))
        let details = !compact && width >= 480
        VStack(spacing: 9) {
          HStack {
            Text("协作脉冲").font(Theme.meta.weight(.medium))
            Spacer()
            Button(action: log) {
              Text("近 14 天 · \(events.count) 次 ›").monospacedDigit()
            }.help("查看活动日志")
          }.font(Theme.meta).foregroundStyle(Theme.muted)
          ZStack(alignment: .top) {
            if points.count > 1 {
              Rectangle().fill(Theme.wire)
                .frame(width: step * CGFloat(points.count - 1), height: 1).offset(y: 13)
            }
            HStack(alignment: .top, spacing: 0) {
              ForEach(points) { event in
                point(event, step: step, details: details)
              }
            }
          }
        }.frame(width: width)
      }.frame(height: compact ? 116 : 148)
    }
  }

  private func point(_ event: Pulse, step: CGFloat, details: Bool) -> some View {
    Button {
      open(event.entryID)
    } label: {
      VStack(spacing: 4) {
        PorcelainNode(human: event.actor == "我")
        Text(event.date.formatted(date: .omitted, time: .shortened))
          .font(.system(size: 12, design: .monospaced))
        Text(event.actor).lineLimit(1).font(Theme.meta.weight(.medium))
        Text(event.action).lineLimit(1).font(Theme.meta).foregroundStyle(Theme.muted)
        if details {
          Text(event.title).lineLimit(2).font(.caption).foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
        }
      }.padding(.horizontal, 6).frame(width: step).clipped().contentShape(Rectangle())
    }.buttonStyle(.plain)
      .help(event.date.stamp + "  " + event.actor + " · " + event.action + "\n" + event.title)
      .accessibilityLabel(event.actor + " " + event.action + " " + event.title)
  }
}
