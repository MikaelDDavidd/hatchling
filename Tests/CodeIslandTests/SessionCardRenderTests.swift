import AppKit
@testable import CodeIslandCore
import SwiftUI
import XCTest
@testable import CodeIsland

/// Draws the card with and without a checklist. Set CARD_SHOTS to a folder to look at them.
@MainActor
final class SessionCardRenderTests: XCTestCase {
    func testAChecklistAddsItsRowToTheCard() throws {
        var session = SessionSnapshot()
        session.status = .running
        session.cwd = "/Users/dev/curral_tech"
        session.effort = "xhigh"
        session.model = "claude-opus-5-5"
        let plain = try render(session, "card-sem-lista")
        session.tasks = (1...5).map {
            AgentTask(id: "\($0)", subject: "Passo \($0)", activeForm: "Portando o leitor do Gemini",
                      status: $0 <= 2 ? "completed" : ($0 == 3 ? "in_progress" : "pending"))
        }
        let listed = try render(session, "card-com-lista")
        XCTAssertGreaterThanOrEqual(listed - plain, 18)
    }

    private func render(_ session: SessionSnapshot, _ name: String) throws -> CGFloat {
        let card = SessionCard(sessionId: "s", session: session, appState: AppState())
            .frame(width: 563).padding(.vertical, 6).background(.black)
            .environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: card)
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        host.layoutSubtreeIfNeeded()
        if let folder = ProcessInfo.processInfo.environment["CARD_SHOTS"] {
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])?
                .write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
        }
        return host.fittingSize.height
    }
}
