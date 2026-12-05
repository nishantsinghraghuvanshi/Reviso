import SwiftUI

enum AppSpacing {
    /// Side margin used by every top-level screen.
    static func screenMargin(isCompact: Bool) -> CGFloat { isCompact ? 20 : 36 }
}
