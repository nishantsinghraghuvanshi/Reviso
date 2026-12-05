import SwiftUI

// MARK: - Colour tokens
// Colours live in Assets.xcassets (light + dark). Xcode generates a typed `Color.appHeading`-style
// symbol for each asset, so views use those instead of string names.

// MARK: - Hex Color Helper

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - Status colours (follow light / dark mode)

extension Color {
    static let revisoDanger = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.973, green: 0.443, blue: 0.443, alpha: 1)
        : UIColor(red: 0.863, green: 0.149, blue: 0.149, alpha: 1) })
    static let revisoDangerTint = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.231, green: 0.094, blue: 0.125, alpha: 1)
        : UIColor(red: 1.0, green: 0.945, blue: 0.949, alpha: 1) })
    static let revisoSuccess = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.204, green: 0.827, blue: 0.600, alpha: 1)
        : UIColor(red: 0.020, green: 0.588, blue: 0.412, alpha: 1) })
    static let revisoSuccessTint = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.071, green: 0.208, blue: 0.157, alpha: 1)
        : UIColor(red: 0.925, green: 0.992, blue: 0.961, alpha: 1) })
}
