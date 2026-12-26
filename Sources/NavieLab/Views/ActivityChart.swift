import Charts
import NavieCore
import SwiftUI

struct ActivityChart: View {
  let tasks: [Entry]
  let days: Int
  let today: Date
  @State private var selected: Int?
  var body: some View {
    let cal = Calendar.current
    let groups = Dictionary(
      grouping: tasks.compactMap(\.completed), by: { cal.startOfDay(for: $0) })
    let dates = (1 - days...0).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
    let counts = dates.map { groups[$0]?.count ?? 0 }
    let highlight = min(days - 1, max(0, selected ?? (days - 1)))
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text("共完成 \(counts.reduce(0,+)) 项")
        Spacer()
        Text("\(dates[highlight].formatted(.dateTime.month().day())) · \(counts[highlight]) 项")
      }.font(Theme.meta).foregroundStyle(Theme.muted)
      Chart(Array(dates.indices), id: \.self) { i in
        BarMark(x: .value("日期", i), y: .value("完成", counts[i]), width: .ratio(0.62))
          .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
          .foregroundStyle(Theme.accent.opacity(i == highlight || i == days - 1 ? 1 : 0.32))
          .accessibilityLabel(dates[i].formatted(.dateTime.month().day()))
      }
      .chartXScale(domain: -0.5...(Double(days) - 0.5))
      .chartYScale(domain: 0...max(1, counts.max() ?? 1))
      .chartXAxis {
        AxisMarks(values: Array(stride(from: 0, to: days - 2, by: days == 7 ? 1 : 6)) + [days - 1])
        { v in
          if let i = v.as(Int.self), dates.indices.contains(i) {
            AxisValueLabel {
              Text(i == days - 1 ? "今天" : dates[i].formatted(.dateTime.day())).font(Theme.meta)
            }
          }
        }
      }
      .chartYAxis {
        AxisMarks(values: .automatic(desiredCount: 3)) { _ in
          AxisGridLine().foregroundStyle(Theme.ink.opacity(0.06))
        }
      }
      .chartXSelection(value: $selected)
      .chartOverlay { proxy in
        GeometryReader { geo in
          Rectangle().fill(.clear).contentShape(Rectangle()).onContinuousHover { phase in
            if case .active(let p) = phase, let plot = proxy.plotFrame {
              selected = proxy.value(atX: p.x - geo[plot].minX, as: Int.self)
            } else {
              selected = nil
            }
          }
        }
      }
    }
  }
}
