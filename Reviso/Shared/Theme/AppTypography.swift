import SwiftUI

// MARK: - Type scale

extension Font {
    static func appCaption(_ weight: Font.Weight = .regular) -> Font { .system(size: 12, weight: weight) }
    static func appLabel(_ weight: Font.Weight = .regular) -> Font { .system(size: 13, weight: weight) }
    static func appBody(_ weight: Font.Weight = .regular) -> Font { .system(size: 14, weight: weight) }
    static func appBodyLarge(_ weight: Font.Weight = .regular) -> Font { .system(size: 15, weight: weight) }
    static func appHeading(_ weight: Font.Weight = .bold) -> Font { .system(size: 20, weight: weight) }
    static func appTitle(_ weight: Font.Weight = .bold) -> Font { .system(size: 28, weight: weight) }
}
