import SwiftUI

// MARK: - Airy design system
// Soft blue-grey canvas, translucent glass cards, thin large typography,
// pastel gradient hero cards, dark pill primary actions.

/// Full-screen soft gradient canvas.
struct AiryBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color.appBackground
            if scheme == .light {
                RadialGradient(colors: [Color.appGlowBlue.opacity(0.95), .clear],
                               center: .bottomLeading, startRadius: 0, endRadius: 760)
                RadialGradient(colors: [Color.appGlowLavender, .clear],
                               center: .topTrailing, startRadius: 0, endRadius: 640)
                RadialGradient(colors: [Color.white.opacity(0.95), .clear],
                               center: .topLeading, startRadius: 0, endRadius: 700)
            } else {
                RadialGradient(colors: [Color.appGlowBlue.opacity(0.7), .clear],
                               center: .bottomLeading, startRadius: 0, endRadius: 760)
                RadialGradient(colors: [Color.appGlowLavender, .clear],
                               center: .topTrailing, startRadius: 0, endRadius: 640)
            }
        }
        .ignoresSafeArea()
    }
}

/// Translucent glass card.
struct AiryCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var radius: CGFloat = 28
    var padding: CGFloat? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding ?? 0)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color.appSurface.opacity(scheme == .dark ? 0.9 : 0.88),
                                 Color.appSurface.opacity(scheme == .dark ? 0.7 : 0.55)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Color.white.opacity(scheme == .dark ? 0.07 : 0.85), lineWidth: 1.2)
            )
            .shadow(color: Color.appShadowTint.opacity(scheme == .dark ? 0.0 : 0.12), radius: 18, x: 0, y: 8)
    }
}

extension View {
    func airyCard(radius: CGFloat = 28, padding: CGFloat? = nil) -> some View {
        modifier(AiryCardModifier(radius: radius, padding: padding))
    }
}

/// Large screen title in one bold, upright style: "Good afternoon, Aarav".
/// The optional accent continues the same line in the same style.
struct AiryTitle: View {
    let lead: String
    var accent: String? = nil
    var size: CGFloat = 32

    var body: some View {
        let base = Text(lead).font(.system(size: size, weight: .bold)).foregroundStyle(Color.appHeading)
        if let accent, !accent.isEmpty {
            base + Text(" ") + Text(accent).font(.system(size: size, weight: .bold)).foregroundStyle(Color.appHeading)
        } else {
            base
        }
    }
}

/// Dark pill primary action.
struct AiryPrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 52
    var fullWidth: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.appBodyLarge(.semibold))
            .foregroundStyle(Color.white)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .padding(.horizontal, fullWidth ? 0 : 26)
            .frame(height: height)
            .background(Capsule().fill(Color.appPrimaryDeep))
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

/// White pill secondary action.
struct AirySecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 52
    var fullWidth: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.appBodyLarge(.medium))
            .foregroundStyle(Color.appHeading)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .padding(.horizontal, fullWidth ? 0 : 26)
            .frame(height: height)
            .background(Capsule().fill(Color.appSurface.opacity(0.95)))
            .overlay(Capsule().stroke(Color.appBorder, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

/// Periwinkle accent pill.
struct AiryAccentButtonStyle: ButtonStyle {
    var height: CGFloat = 52

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.appBodyLarge(.semibold))
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(Capsule().fill(Color.appPrimary))
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

/// Pastel gradient hero card (periwinkle -> blush) with a soft circle.
struct AiryHeroCard<Content: View>: View {
    var colors: [Color] = [Color.appHeroStart, Color.appHeroEnd]
    var radius: CGFloat = 30
    /// Optional dark layer between the gradient and the text (Figma "hero text backing").
    var scrim: Color? = nil
    @ViewBuilder var content: Content

    var body: some View {
        content
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    if let scrim { scrim }
                }
            }
            .overlay(alignment: .topTrailing) {
                Circle()
                    .fill(Color.white.opacity(0.2))
                    .frame(width: 280, height: 280)
                    .offset(x: 90, y: -100)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: Color.appShadowAccent.opacity(0.22), radius: 18, x: 0, y: 10)
    }
}

/// Small pill chip. Selected = dark, otherwise white.
struct AiryChip: View {
    let title: String
    var selected: Bool = false
    var tinted: Bool = false

    var body: some View {
        Text(title)
            .font(.system(size: 13.5, weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? Color.white : (tinted ? Color.appChipTintText : Color.appHeading))
            .padding(.horizontal, 18)
            .frame(height: 38)
            .background(Capsule().fill(selected ? Color.appPrimaryDeep : (tinted ? Color.appPrimaryTint : Color.appSurface.opacity(0.95))))
            .overlay(Capsule().stroke(Color.appBorder, lineWidth: selected ? 0 : 1))
    }
}

/// Solid readiness bar: a light track with a dark fill that rises to the value.
/// The fill turns red when the value is low.
struct ReadinessBar: View {
    var fraction: Double
    var isLow: Bool = false
    var width: CGFloat = 44
    var height: CGFloat = 110

    var body: some View {
        let clamped = CGFloat(min(max(fraction, 0), 1))
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.appPrimaryTint)
            .frame(width: width, height: height)
            .overlay(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isLow ? Color.revisoDanger : Color.appPrimaryDeep)
                    .frame(width: width, height: max(10, height * clamped))
            }
    }
}

extension View {
    /// Standard white surface with a hairline border, used for list rows, panels and form fields.
    func surfaceCard(_ radius: CGFloat = 16) -> some View {
        background(Color.appSurface, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Color.appBorder, lineWidth: 1))
    }
}
