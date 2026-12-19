import XCTest
@testable import CodeIsland
@testable import CodeIslandCore

final class UpstreamPortsTests: XCTestCase {
    func testCodexInsideTheChatGPTAppIsFoundAndToldApart() {
        let path = "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"
        XCTAssertEqual(CodexProcess.bundleRole(executablePath: path, arguments: [path, "app-server"]), .desktop)
        XCTAssertEqual(CodexProcess.bundleRole(executablePath: path, arguments: [path]), .cli)
        XCTAssertEqual(CodexProcess.bundleRole(executablePath: path, arguments: [path, "exec-server"]), .helper)
        XCTAssertEqual(CodexProcess.bundleRole(executablePath: "/Applications/Codex.app/Contents/Resources/codex", arguments: nil), .desktop)
        XCTAssertNil(CodexProcess.bundleRole(executablePath: "/opt/homebrew/bin/codex", arguments: nil))
    }

    func testOnlyAServerOnASocketIsTheSharedDaemon() {
        XCTAssertTrue(CodexProcess.isSharedDaemon(arguments: ["codex", "app-server", "--listen", "unix://"]))
        XCTAssertTrue(CodexProcess.isSharedDaemon(arguments: ["codex", "app-server", "--managed-daemon"]))
        XCTAssertFalse(CodexProcess.isSharedDaemon(arguments: ["codex", "app-server"]))
        XCTAssertFalse(CodexProcess.isSharedDaemon(arguments: ["codex", "app-server", "--listen=stdio://"]))
        XCTAssertFalse(CodexProcess.isSharedDaemon(arguments: ["codex"]))
    }

    func testCopilotEndsItsTurn() {
        XCTAssertEqual(EventNormalizer.normalize("agentStop"), "Stop")
        XCTAssertEqual(EventNormalizer.normalize("notification"), "Notification")
    }

    func testAGeminiJsonlChatIsReadWithItsEditsApplied() throws {
        let lines = [
            #"{"sessionId":"abc","projectHash":"h","startTime":"2026-12-19T10:00:00Z"}"#,
            #"{"id":"1","type":"user","content":"arruma o login"}"#,
            #"{"id":"2","type":"gemini","content":"olhando","model":"gemini-3-pro"}"#,
            #"{"id":"3","type":"info","content":"aviso do CLI"}"#,
            #"{"id":"2","type":"gemini","content":"pronto","model":"gemini-3-pro"}"#,
        ]
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("session-\(UUID().uuidString).jsonl")
        try lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }

        let (session, model, messages) = AppState.readRecentFromGeminiTranscript(path: file.path)

        XCTAssertEqual(session, "abc")
        XCTAssertEqual(model, "gemini-3-pro")
        XCTAssertEqual(messages.map(\.text), ["arruma o login", "pronto"])
    }
}
