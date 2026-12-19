import XCTest
@testable import CodeIslandCore

final class StopFailureTests: XCTestCase {
    func testAnApiErrorEndsTheTurnAndShowsTheReason() throws {
        var session = SessionSnapshot()
        session.status = .running
        session.currentTool = "Bash"
        var sessions = ["s1": session]
        let data = try JSONSerialization.data(withJSONObject: [
            "session_id": "s1", "cwd": "/tmp/projeto", "hook_event_name": "StopFailure",
            "error": "rate_limit", "last_assistant_message": "API Error: Rate limit reached"])

        let effects = reduceEvent(sessions: &sessions, event: try XCTUnwrap(HookEvent(from: data)), maxHistory: 10)

        XCTAssertEqual(sessions["s1"]?.status, .idle)
        XCTAssertNil(sessions["s1"]?.currentTool)
        XCTAssertEqual(sessions["s1"]?.lastAssistantMessage, "API Error: Rate limit reached")
        XCTAssertTrue(effects.contains { if case .enqueueCompletion = $0 { return true } else { return false } })
    }
}
