import NavieCore
import XCTest

@testable import NavieLab

final class WorkflowTests: XCTestCase {
  func testDirtyDraftGuard() async {
    await MainActor.run {
      let desk = Desk()
      desk.open(Entry(.task, "标题"))
      desk.draft?.body = "未保存内容"
      desk.before {}
      XCTAssertTrue(desk.protect)
      XCTAssertEqual(desk.draft?.body, "未保存内容")
      desk.go(.kind(.note))
      XCTAssertEqual(desk.page, .home)
      XCTAssertTrue(desk.protect)
      desk.reset()
      desk.open(Entry(.task))
      desk.note = "未保存交接"
      desk.before {}
      XCTAssertTrue(desk.protect)
    }
  }

  func testFilteredNavigationAndGrowth() async {
    await MainActor.run {
      let desk = Desk()
      var data = WorkspaceRead()
      var done = Entry(.task, "完成")
      done.phase = .done
      let active = Entry(.task, "未完成")
      var old = Entry(.milestone, "旧")
      old.created = .distantPast
      old.updated = .distantFuture
      let new = Entry(.milestone, "新")
      data.snapshot.items = [done, active, old, new]
      desk.go(.kind(.task), onlyOpen: true)
      XCTAssertEqual(desk.records(data, kind: .task), [active])
      desk.go(.kind(.milestone))
      XCTAssertEqual(desk.records(data, kind: .milestone), [new, old])
      XCTAssertEqual(MainTab.allCases.map { $0.rawValue }, ["Today", "Projects", "Knowledge"])
    }
  }

  func testLinkedKeyboardRows() async {
    await MainActor.run {
      let desk = Desk()
      var data = WorkspaceRead()
      let project = Entry(.project, "项目")
      var task = Entry(.task, "任务")
      var note = Entry(.note, "资料")
      task.projectID = project.id
      note.projectID = project.id
      var hidden = Entry(.task, "归档")
      hidden.projectID = project.id
      hidden.archived = true
      data.snapshot.items = [note, hidden, task, project]
      desk.go(.kind(.project))
      desk.expansions.insert(project.id)
      XCTAssertEqual(desk.keyboardRows(data).map { $0.key }, [project.id, task.id, note.id])
    }
  }
}
