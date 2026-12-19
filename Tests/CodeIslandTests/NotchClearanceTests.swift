import AppKit
import CodeIslandCore
import SwiftUI
import XCTest
@testable import CodeIsland

/// Draws the bar as it sits on a MacBook and fails if anything lights up behind the cutout,
/// where the user could never see it.
@MainActor
final class NotchClearanceTests: XCTestCase {
    private let notchWidth: CGFloat = 185
    private let notchHeight: CGFloat = 32
    private let keys = [SettingsKey.collapsedWidthScale, SettingsKey.autoAcceptPermissions,
                        SettingsKey.showToolStatus, SettingsKey.selectedPanelTab]
    private var saved: [String: Any] = [:]
    private var language = ""

    override func setUp() async throws {
        for key in keys { saved[key] = UserDefaults.standard.object(forKey: key) }
        language = L10n.shared.language
        L10n.shared.language = "pt"
        UserDefaults.standard.set(true, forKey: SettingsKey.autoAcceptPermissions)
        UserDefaults.standard.set(true, forKey: SettingsKey.showToolStatus)
    }

    override func tearDown() async throws {
        for key in keys { UserDefaults.standard.set(saved[key], forKey: key) }
        L10n.shared.language = language
    }

    func testWorkingBarStaysOutOfTheNotchAtEveryWidth() throws {
        // No tool leaves the left side nearly empty, which is when the right one used to slide in.
        let tools: [String?] = [nil, "Bash", "mcp__playwright__browser_console_messages"]
        for scale in [50, 100, 150] {
            for tool in tools {
                UserDefaults.standard.set(scale, forKey: SettingsKey.collapsedWidthScale)
                let state = workingState()
                let host = panel(state)
                state.sessions["s"]?.currentTool = tool
                if tool != nil { state.sessions["s"]?.toolDescription = "UmNomeDeArquivoBemCompridoParaNaoCaber.swift" }
                try assertNotchIsClear(host, "\(scale)% \(tool ?? "no tool")")
            }
        }
    }

    func testOpenPanelHeaderStaysOutOfTheNotch() throws {
        for tab in PanelTab.allCases {
            UserDefaults.standard.set(tab.rawValue, forKey: SettingsKey.selectedPanelTab)
            let state = workingState()
            state.surface = .sessionList
            try assertNotchIsClear(panel(state), "open \(tab.rawValue)")
        }
    }

    func testHoveredIdleMarkerStaysOutOfTheNotch() throws {
        let bar = IdleIndicatorBar(mascotSize: 26, compactWingWidth: 40, notchW: notchWidth,
                                   notchHeight: notchHeight, hasNotch: true, hovered: true, onOpen: {})
            .frame(width: NotchBarLayout.barWidth(proposed: 0, notchWidth: notchWidth, wing: NotchBarLayout.idleHoveredWing))
            .background(.black)
        try assertNotchIsClear(host(VStack(spacing: 0) { bar; Spacer(minLength: 0) }.frame(maxWidth: .infinity)), "idle hovered")
    }

    private func workingState() -> AppState {
        let state = AppState()
        var session = SessionSnapshot()
        session.status = .running
        session.cwd = "/Users/dev/projeto"
        state.sessions["s"] = session
        state.activeSessionId = "s"
        return state
    }

    private func panel(_ state: AppState) -> NSView {
        host(NotchPanelView(appState: state, hasNotch: true, notchHeight: notchHeight,
                            notchW: notchWidth, screenWidth: 1512))
    }

    private func host(_ view: some View) -> NSView {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        host.frame = NSRect(x: 0, y: 0, width: NotchBarLayout.maxPanelWidth, height: 620)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        return host
    }

    private func assertNotchIsClear(_ host: NSView, _ name: String, line: UInt = #line) throws {
        RunLoop.main.run(until: Date().addingTimeInterval(0.9))
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if let folder = ProcessInfo.processInfo.environment["NOTCH_SHOTS"] {
            let file = URL(fileURLWithPath: folder).appendingPathComponent("\(name).png")
            try bitmap.representation(using: .png, properties: [:])?.write(to: file)
        }
        let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
        let notch = (host.bounds.midX - notchWidth / 2) * scale ..< (host.bounds.midX + notchWidth / 2) * scale
        var insideLit = 0, outsideLit = 0
        for y in 0..<Int(notchHeight * scale) {
            for x in 0..<bitmap.pixelsWide {
                guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), c.alphaComponent > 0.5,
                      max(c.redComponent, c.greenComponent, c.blueComponent) > 0.15 else { continue }
                if notch.contains(CGFloat(x)) { insideLit += 1 } else { outsideLit += 1 }
            }
        }
        XCTAssertGreaterThan(outsideLit, 50, "\(name): nothing was drawn", line: line)
        XCTAssertEqual(insideLit, 0, "\(name): content behind the notch", line: line)
    }
}
