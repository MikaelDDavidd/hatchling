import CoreGraphics

/// Where the bar may draw on a display with a real notch.
///
/// The cutout hides whatever is behind it, so the bar is two equal wings pinned to its sides
/// and nothing in between. Letting one side grow past its half pushes it under the black.
enum NotchBarLayout {
    /// Air between a wing's content and the cutout.
    static let margin: CGFloat = 4
    /// The panel's window is this wide, so the bar can't grow past it.
    static let maxPanelWidth: CGFloat = 660

    // What each state needs on its wider side, outer padding included.
    /// Hatch and the YOLO badge.
    static let badgeWing: CGFloat = 66
    /// "Claude 5h: 100%".
    static let alertWing: CGFloat = 100
    /// The four buttons of the hovered idle marker.
    static let idleHoveredWing: CGFloat = 124
    /// Hatch and the tabs, with the longest tab name open.
    static let headerWing: CGFloat = 206

    /// The bar's width once both wings fit beside the notch.
    static func barWidth(proposed: CGFloat, notchWidth: CGFloat, wing: CGFloat) -> CGFloat {
        max(proposed, notchWidth + 2 * (wing + margin))
    }

    /// Room for content on each side of the notch.
    static func wingWidth(barWidth: CGFloat, notchWidth: CGFloat) -> CGFloat {
        max(0, (barWidth - notchWidth) / 2 - margin)
    }
}
