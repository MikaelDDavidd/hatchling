import XCTest
@testable import CodeIslandCore

final class TaskListTests: XCTestCase {
    private var sessions: [String: SessionSnapshot] = [:]

    private func send(_ payload: [String: Any]) throws {
        var p = payload
        p["session_id"] = "s1"
        p["cwd"] = "/tmp/projeto"
        let event = try XCTUnwrap(HookEvent(from: try JSONSerialization.data(withJSONObject: p)))
        _ = reduceEvent(sessions: &sessions, event: event, maxHistory: 10)
    }

    private func create(_ id: String, _ subject: String) throws {
        try send(["hook_event_name": "PostToolUse", "tool_name": "TaskCreate",
                  "tool_input": ["subject": subject, "description": "d", "activeForm": "Fazendo \(subject)"],
                  "tool_response": ["task": ["id": id, "subject": subject]]])
    }

    private func update(_ id: String, _ status: String) throws {
        try send(["hook_event_name": "PostToolUse", "tool_name": "TaskUpdate",
                  "tool_input": ["taskId": id, "status": status]])
    }

    func testTheChecklistFollowsTaskCreateAndUpdate() throws {
        try create("1", "um")
        try create("2", "dois")
        try create("3", "tres")
        XCTAssertEqual(sessions["s1"]?.taskProgress, TaskProgress(done: 0, total: 3, hasCurrent: false, label: "um"))

        try update("1", "completed")
        try update("2", "in_progress")
        XCTAssertEqual(sessions["s1"]?.taskProgress, TaskProgress(done: 1, total: 3, hasCurrent: true, label: "Fazendo dois"))

        try update("3", "deleted")
        try update("2", "completed")
        XCTAssertNil(sessions["s1"]?.taskProgress)

        try send(["hook_event_name": "UserPromptSubmit", "prompt": "outra coisa"])
        XCTAssertEqual(sessions["s1"]?.tasks, [])
    }

    func testTodoWriteReplacesTheWholeList() throws {
        try send(["hook_event_name": "PostToolUse", "tool_name": "TodoWrite", "tool_input": ["todos": [
            ["content": "a", "status": "completed", "activeForm": "A"],
            ["content": "b", "status": "in_progress", "activeForm": "Fazendo b"],
        ]]])
        XCTAssertEqual(sessions["s1"]?.taskProgress, TaskProgress(done: 1, total: 2, hasCurrent: true, label: "Fazendo b"))
    }

    func testEffortComesFromTheMainAgentOnly() throws {
        try send(["hook_event_name": "PreToolUse", "tool_name": "Bash", "effort": ["level": "xhigh"]])
        try send(["hook_event_name": "PreToolUse", "tool_name": "Bash", "agent_id": "sub", "effort": ["level": "low"]])
        XCTAssertEqual(sessions["s1"]?.effort, "xhigh")
    }

    func testQuietHoursCrossMidnight() {
        let at = { (hour: Int, minute: Int) in
            QuietHours.contains(minute: hour * 60 + minute, start: 22 * 60, end: 8 * 60)
        }
        XCTAssertTrue(at(22, 0))
        XCTAssertTrue(at(3, 0))
        XCTAssertFalse(at(8, 0))
        XCTAssertFalse(at(12, 0))
        XCTAssertTrue(QuietHours.contains(minute: 13 * 60, start: 12 * 60, end: 14 * 60))
        XCTAssertFalse(QuietHours.contains(minute: 0, start: 600, end: 600))
    }
}
