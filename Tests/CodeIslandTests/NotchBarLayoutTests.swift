import AppKit
import SwiftUI
import XCTest
@testable import CodeIsland

@MainActor
final class NotchBarLayoutTests: XCTestCase {
    /// Points, from the default resolution of a 14" to the largest "more space" one.
    private let notchWidths: [CGFloat] = [185, 200, 220]

    func testWingsNeverReachTheNotch() {
        for notch in notchWidths {
            for wing in [NotchBarLayout.badgeWing, NotchBarLayout.alertWing, NotchBarLayout.idleHoveredWing, NotchBarLayout.headerWing] {
                let bar = NotchBarLayout.barWidth(proposed: 0, notchWidth: notch, wing: wing)
                XCTAssertLessThanOrEqual(bar, NotchBarLayout.maxPanelWidth)
                XCTAssertGreaterThanOrEqual(NotchBarLayout.wingWidth(barWidth: bar, notchWidth: notch), wing)
            }
        }
    }

    func testAWiderBarGivesTheExtraRoomToBothWings() {
        let normal = NotchBarLayout.wingWidth(barWidth: 368, notchWidth: 185)
        let wider = NotchBarLayout.wingWidth(barWidth: 408, notchWidth: 185)
        XCTAssertEqual(wider - normal, 20)
    }

    func testEveryTabNameFitsBesideTheNotch() {
        let l10n = L10n.shared
        let language = l10n.language
        let tab = UserDefaults.standard.string(forKey: SettingsKey.selectedPanelTab)
        defer {
            l10n.language = language
            UserDefaults.standard.set(tab, forKey: SettingsKey.selectedPanelTab)
        }
        // Outer padding, Hatch and the gaps around it.
        let beforeTabs: CGFloat = 6 + 30 + 2 + 6
        for code in ["en", "zh", "tr", "pt"] {
            l10n.language = code
            for tab in PanelTab.allCases {
                UserDefaults.standard.set(tab.rawValue, forKey: SettingsKey.selectedPanelTab)
                let width = NSHostingView(rootView: PanelTabSelector()).fittingSize.width
                XCTAssertGreaterThan(width, 0)
                XCTAssertLessThanOrEqual(beforeTabs + width, NotchBarLayout.headerWing, "\(code) \(tab.rawValue)")
            }
        }
    }
}
