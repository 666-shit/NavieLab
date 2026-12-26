import NavieCore
import SwiftUI

struct Dashboard: View {
  @EnvironmentObject private var lab: LabModel
  @Environment(\.accessibilityReduceMotion) private var reduce
  var open: (Entry) -> Void
  var jump: (Page, Phase?) -> Void
  @State private var mode = 0
  @State private var error: String?
  @State private var undo: Entry?
  private var tasks: [Entry] { lab.snapshot.tasks }
  private var queue: [Entry] {
    [Phase.review, .active, .todo].flatMap { p in tasks.filter { $0.phase == p } }
  }
  private var done: Int { tasks.count - queue.count }
  private var active: Int { tasks.filter { $0.phase == .active }.count }
  private var review: Int { tasks.filter { $0.phase == .review }.count }
  private var animation: Animation? { reduce ? nil : .snappy(duration: 0.22) }
  var body: some View {
    if lab.home == nil {
      if let message = lab.problem {
        ContentUnavailableView(
          "无法读取工作区", systemImage: "externaldrive.badge.exclamationmark", description: Text(message))
      } else {
        ProgressView("正在读取工作区")
      }
    } else {
      overview
    }
  }
  private var overview: some View {
    ScrollView {
      VStack(spacing: 16) {
        Proportions(share: 2.0 / 3.0) {
          SurfaceCard {
            VStack(spacing: 8) {
              HStack(spacing: 8) {
                Image(systemName: mode == 0 ? "waveform.path.ecg" : "chart.bar").foregroundStyle(
                  Theme.accent)
                Text(mode == 0 ? "协作脉冲" : "完成趋势").font(Theme.section).fixedSize()
                Spacer()
                Menu {
                  Picker("图表", selection: $mode) {
                    Text("协作脉冲 · 14 天").tag(0)
                    Text("完成趋势 · 7 天").tag(7)
                    Text("完成趋势 · 30 天").tag(30)
                  }
                } label: {
                  HStack(spacing: 4) {
                    Text("近 \(mode==0 ? 14:mode) 天")
                    Image(systemName: "chevron.down")
                  }.font(Theme.meta).foregroundStyle(Theme.muted)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                  .accessibilityLabel("切换协作脉冲与完成趋势")
              }
              if mode == 0 {
                PulseTrack(events: lab.pulses, today: lab.today)
              } else {
                ActivityChart(tasks: tasks, days: mode, today: lab.today).id(mode)
              }
            }
          }
        } right: {
          SurfaceCard { metrics }
        }.frame(height: 160).zIndex(1)
        Proportions(share: 0.6) {
          SurfaceCard { todo }
        } right: {
          VStack(spacing: 16) {
            SurfaceCard { recent }
            SurfaceCard { growth }
          }
        }
        if lab.snapshot.items.isEmpty {
          HStack {
            Text("可在设置中导入旧工作台，或从智能体页复制接入说明。").foregroundStyle(Theme.muted)
            SettingsLink { Text("打开设置") }.buttonStyle(.link)
          }
        }
      }.font(Theme.body).foregroundStyle(Theme.ink).monospacedDigit()
        .padding(24).frame(maxWidth: 1320)
    }
    .background(Theme.canvas)
    .alert("无法保存任务", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button("重新读取") { lab.refresh() }
    } message: {
      Text(error ?? "")
    }
  }
  private var metrics: some View {
    VStack(spacing: 12) {
      HStack(spacing: 4) {
        Button {
          jump(.kind(.task), .active)
        } label: {
          metric("进行中", active)
        }
        Button {
          jump(.log, nil)
        } label: {
          metric("今日协作", lab.pulses.filter { $0.date >= lab.today && $0.actor != "我" }.count)
        }.help("今天由智能体写入的操作次数，按操作者名称统计")
        Button {
          jump(.kind(.task), nil)
        } label: {
          metric("待处理", queue.count - active)
        }
        .help("待开始与待确认的任务")
      }.buttonStyle(.plain)
      Spacer(minLength: 0)
      Button {
        if review > 0 { jump(.kind(.task), .review) } else { open(Entry(.task)) }
      } label: {
        Label(review > 0 ? "处理待审（\(review)）" : "新建任务", systemImage: review > 0 ? "tray" : "plus")
      }.buttonStyle(PrimaryAction()).disabled(lab.home == nil)
    }
  }
  func metric(_ title: String, _ value: Int) -> some View {
    VStack(spacing: 4) {
      Text("\(value)").font(Theme.metric).lineLimit(1).minimumScaleFactor(0.65)
        .contentTransition(.numericText()).animation(animation, value: value)
      Text(title).font(Theme.meta).foregroundStyle(Theme.muted).fixedSize()
    }.frame(maxWidth: .infinity).contentShape(Rectangle())
  }
  private var todo: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 8) {
        Text("待办任务").font(Theme.section)
        Text("\(queue.count)").foregroundStyle(Theme.muted)
        Spacer()
        Button("全部任务") { jump(.kind(.task), nil) }.buttonStyle(.link).font(Theme.meta)
      }.padding(.bottom, 4)
      if queue.isEmpty {
        Label(tasks.isEmpty ? "还没有任务" : "所有任务已完成", systemImage: "checkmark.circle")
          .foregroundStyle(Theme.muted).padding(.vertical, 24)
      }
      ForEach(queue.prefix(8)) { e in
        HStack(spacing: 12) {
          Button {
            complete(e)
          } label: {
            Image(
              systemName: e.phase == .active
                ? "circle.dashed" : e.phase == .review ? "circle.dotted" : "circle"
            )
            .font(.system(size: 16)).foregroundStyle(e.phase == .todo ? Theme.muted : Theme.accent)
            .frame(width: 20, height: 32).contentShape(Rectangle())
          }.accessibilityLabel("完成任务，" + e.title).help("标记为已完成")
          Button {
            open(e)
          } label: {
            HStack(spacing: 8) {
              Text(e.title).font(Theme.body.weight(.medium)).lineLimit(1).truncationMode(.tail)
              Spacer(minLength: 4)
              Text(
                e.phase == .active
                  ? "\(e.progress)%" : e.phase == .review ? "待确认" : e.due.isEmpty ? e.actor : e.due
              )
              .lineLimit(1).font(Theme.meta).foregroundStyle(
                e.phase == .todo ? Theme.muted : Theme.accent
              ).fixedSize()
            }.contentShape(Rectangle())
          }.help(e.title)
        }.buttonStyle(.plain).modifier(HoverRowModifier())
      }
      Spacer(minLength: 4)
      Divider().opacity(0.55)
      HStack(spacing: 8) {
        let percent = Double(done) / Double(max(1, tasks.count))
        Button {
          jump(.kind(.task), .done)
        } label: {
          HStack(spacing: 8) {
            ZStack {
              Circle().stroke(Theme.accent.opacity(0.08), lineWidth: 6)
              Circle().trim(from: 0, to: percent).stroke(
                Theme.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round)
              ).rotationEffect(.degrees(-90))
            }.frame(width: 28, height: 28).padding(4)
            Text(
              "已完成 \(done) / \(tasks.count) · \(percent,format:.percent.precision(.fractionLength(0)))"
            ).font(Theme.meta)
          }
        }.buttonStyle(.plain).foregroundStyle(Theme.muted)
        Spacer()
        if let undo { Button("撤销勾选") { restore(undo) }.buttonStyle(.link).font(Theme.meta) }
      }
    }
  }
  func complete(_ item: Entry) {
    var copy = item
    copy.phase = .done
    do {
      try lab.save(copy, note: "总览勾选完成")
      undo = item
    } catch { self.error = error.localizedDescription }
  }
  func restore(_ item: Entry) {
    var copy = item
    copy.revision += 1
    do {
      try lab.save(copy, note: "撤销总览勾选")
      undo = nil
    } catch { self.error = error.localizedDescription }
  }
  private var recent: some View {
    VStack(alignment: .leading, spacing: 4) {
      header("最近活动", .log).padding(.bottom, 4)
      if lab.snapshot.events.isEmpty { Text("保存后将在这里显示活动。").foregroundStyle(Theme.muted) }
      ForEach(lab.snapshot.events.prefix(5)) { event in
        let e = event.entry
        let tint = e.phase == .done ? Theme.positive : Theme.accent
        Button {
          if let current = lab.snapshot.items.first(where: { $0.id == e.id }) { open(current) }
        } label: {
          HStack(spacing: 8) {
            Image(systemName: e.phase == .done ? "checkmark" : Page.kind(e.kind).symbol)
              .foregroundStyle(tint).frame(width: 28, height: 28).background(
                tint.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
              Text(e.title).lineLimit(1)
              HStack(spacing: 4) {
                Text(e.actor + " · " + event.action).lineLimit(1)
                Spacer()
                Text(
                  e.updated >= lab.today
                    ? e.updated.formatted(.dateTime.hour().minute()) : e.updated.stamp
                ).lineLimit(1)
              }.font(Theme.meta).foregroundStyle(Theme.muted)
            }
          }.contentShape(Rectangle())
        }.buttonStyle(.plain).modifier(HoverRowModifier()).help(e.title)
      }
    }
  }
  private var growth: some View {
    let moments = lab.snapshot.visible.filter { $0.kind == .milestone }
    return VStack(alignment: .leading, spacing: 8) {
      header("成长历程", .kind(.milestone))
      if moments.isEmpty {
        Text("记录亲自掌握的技能和修正的判断。").foregroundStyle(Theme.muted)
        Button("添加成长记录") { open(Entry(.milestone)) }.buttonStyle(.link)
      }
      ForEach(moments.prefix(3)) { item in
        Button {
          open(item)
        } label: {
          HStack(spacing: 8) {
            Circle().fill(Theme.accent).frame(width: 6, height: 6)
              .background {
                if item.id != moments.prefix(3).last?.id {
                  Rectangle().fill(Theme.accent.opacity(0.20)).frame(width: 1, height: 26).offset(
                    y: 16)
                }
              }
            Text(item.created.formatted(.dateTime.month().day())).font(Theme.meta).foregroundStyle(
              Theme.muted)
            Text(item.title).lineLimit(1)
            Spacer(minLength: 0)
          }.frame(height: 24).contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
    }
  }
  func header(_ label: String, _ page: Page) -> some View {
    HStack {
      Text(label).font(Theme.section)
      Spacer()
      Button("查看全部") { jump(page, nil) }.buttonStyle(.link).font(Theme.meta).accessibilityLabel(
        "查看全部" + label)
    }
  }
}
