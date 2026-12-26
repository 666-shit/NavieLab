import NavieCore
import SwiftUI

struct Dashboard: View {
  @EnvironmentObject private var lab: LabModel
  var open: (Entry) -> Void
  var jump: (Page, Phase?) -> Void
  @State private var days = 7
  private var tasks: [Entry] { lab.snapshot.tasks }
  private func count(_ phase: Phase) -> Int { tasks.filter { $0.phase == phase }.count }
  private var ratio: Double { Double(count(.done)) / Double(max(1, tasks.count)) }
  private var queue: [Entry] {
    [.review, .active, .todo].flatMap { p in tasks.filter { $0.phase == p } }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 22) {
        HStack(alignment: .firstTextBaseline) {
          Text("工作概览").font(.system(size: 27, weight: .bold))
          Spacer()
          Text(
            Date.now.formatted(
              .dateTime.locale(Locale(identifier: "zh_CN")).year().month().day().weekday(.wide))
          ).foregroundStyle(.secondary)
        }
        if lab.snapshot.items.isEmpty {
          HStack(spacing: 15) {
            Image(systemName: "tray.and.arrow.down").font(.title).foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 5) {
              Text("开始使用 Navie Lab").font(.headline)
              Text("在设置中导入旧工作台，或复制智能体接入说明。").foregroundStyle(.secondary)
            }
            Spacer()
            SettingsLink { Text("打开设置") }
            Button("新建任务") { open(Entry(.task)) }.buttonStyle(.borderedProminent)
          }.panel()
        }
        HStack(spacing: 16) {
          VStack(alignment: .leading, spacing: 18) {
            Text("任务进度").font(.title3.bold())
            HStack(spacing: 16) {
              ZStack {
                Circle().stroke(.primary.opacity(0.07), lineWidth: 10)
                Circle().trim(from: 0, to: ratio).stroke(
                  AngularGradient(colors: [.blue, .indigo, .cyan, .blue], center: .center),
                  style: StrokeStyle(lineWidth: 10, lineCap: .round)
                ).rotationEffect(.degrees(-90))
                VStack(spacing: 1) {
                  Text(ratio, format: .percent.precision(.fractionLength(0))).font(
                    .system(size: 24, weight: .semibold, design: .rounded))
                  Text("完成率").foregroundStyle(.secondary).font(.caption)
                }
              }.frame(width: 102, height: 102).padding(5)
              VStack(spacing: 8) {
                ForEach([Phase.done, .active, .review, .todo]) { p in
                  Button {
                    jump(.kind(.task), p)
                  } label: {
                    HStack(spacing: 7) {
                      Circle().fill(p.color).frame(width: 7, height: 7)
                      Text(p.label).font(.callout).fixedSize()
                      Spacer(minLength: 8)
                      Text("\(count(p))").monospacedDigit().fontWeight(.medium)
                    }.contentShape(Rectangle())
                  }.buttonStyle(.plain).help("查看" + p.label + "的任务")
                }
              }
            }
            Spacer(minLength: 0)
          }.frame(minWidth: 224, maxWidth: 290, alignment: .leading).panel()
          VStack(alignment: .leading, spacing: 9) {
            HStack {
              Text("完成趋势").font(.title3.bold())
              Spacer()
              Picker("天数", selection: $days) {
                Text("7 天").tag(7)
                Text("30 天").tag(30)
              }.labelsHidden().pickerStyle(.segmented).frame(width: 116)
            }
            ActivityChart(tasks: tasks, days: days)
          }.frame(minWidth: 222, maxWidth: .infinity).panel()
        }.frame(height: 208)
        HStack(alignment: .top, spacing: 26) {
          VStack(alignment: .leading, spacing: 12) {
            header("待办任务", .kind(.task))
            if queue.isEmpty {
              Text(tasks.isEmpty ? "暂无任务" : "所有任务已完成").foregroundStyle(.secondary).padding(
                .vertical, 8)
            }
            ForEach(queue.prefix(5)) { item in
              Button {
                open(item)
              } label: {
                VStack(alignment: .leading, spacing: 9) {
                  HStack {
                    Image(systemName: item.phase.symbol).foregroundStyle(item.phase.color)
                    Text(item.title).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                  }
                  HStack {
                    Text(item.actor)
                    if item.phase == .active {
                      ProgressView(value: Double(item.progress), total: 100).controlSize(.small)
                      Text("\(item.progress)%").monospacedDigit()
                    } else {
                      Text(item.phase.label).foregroundStyle(item.phase.color)
                    }
                  }.font(.caption).foregroundStyle(.secondary).padding(.leading, 22)
                }.padding(.vertical, 2).frame(maxWidth: .infinity, alignment: .leading)
                  .contentShape(Rectangle())
              }.buttonStyle(.plain)
              Divider()
            }
            header("成长历程", .kind(.milestone)).padding(.top, 5)
            if let latest = lab.snapshot.visible.first(where: { $0.kind == .milestone }) {
              Button {
                open(latest)
              } label: {
                Label(latest.title, systemImage: "leaf.fill").lineLimit(2)
              }.buttonStyle(.plain)
            } else {
              Text("记录你掌握的技能和修正的判断。").foregroundStyle(.secondary)
              Button("添加成长记录") { open(Entry(.milestone)) }.buttonStyle(.link)
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
          VStack(alignment: .leading, spacing: 12) {
            header("最近活动", .log)
            if lab.snapshot.events.isEmpty { Text("保存记录后，操作会显示在这里。").foregroundStyle(.secondary) }
            ForEach(lab.snapshot.events.prefix(6)) { event in
              EventRow(event: event) {
                if let current = lab.snapshot.items.first(where: { $0.id == event.entry.id }) {
                  open(current)
                }
              }
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
      }.padding(.horizontal, 28).padding(.vertical, 23).frame(maxWidth: 1260)
    }
  }
  func header(_ title: String, _ page: Page) -> some View {
    HStack {
      Text(title).font(.system(size: 17, weight: .semibold))
      Spacer()
      Button("查看全部") { jump(page, nil) }.buttonStyle(.link).font(.callout)
    }.padding(.bottom, 2)
  }
}
extension View {
  func panel() -> some View {
    padding(19).background(.background, in: RoundedRectangle(cornerRadius: 18))
      .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.09)))
  }
}
