import SwiftUI
import UIKit

/// The app logo: the onboarding illustration (notebook, books and pencil) on a round disc.
struct RevisoLogoMark: View {
    var size: CGFloat = 44

    var body: some View {
        // The illustration is drawn on a 420 x 260 canvas; scale it to sit inside the disc.
        let scale = size / 250 * 0.88
        ZStack {
            Circle().fill(Color.appSurface)
            OnboardingIllustrationView()
                .scaleEffect(scale)
                .offset(x: -7.5 * scale, y: 13 * scale)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.appBorder, lineWidth: 1))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Reviso")
    }
}

struct RevisoBrandMark: View {
    var iconSize: CGFloat = 24
    var fontSize: CGFloat = 22

    var body: some View {
        HStack(spacing: 10) {
            RevisoLogoMark(size: iconSize + 9)
            Text("Reviso")
                .font(.system(size: fontSize, weight: .bold))
                .foregroundStyle(Color.appHeading)
        }
    }
}

private struct BackCircleIcon: View {
    var body: some View {
        Image(systemName: "chevron.left")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color.appHeading)
            .frame(width: 44, height: 44)
            .background(
                Circle()
                    .fill(Color.appSurface)
                    .shadow(color: .black.opacity(0.06), radius: 6, x: 0, y: 2)
            )
            .overlay(
                Circle()
                    .stroke(Color.appBorder, lineWidth: 1)
            )
    }
}

struct NativeBackCircleButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            BackCircleIcon()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
    }
}

/// Back control used on every screen: a round chevron button with a short "Back to ..." label
/// that names the screen it returns to.
struct RevisoBackButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "chevron.left")
                    .font(.appBodyLarge(.semibold))
                Text(destination)
                    .font(.appBody(.semibold))
            }
            .foregroundStyle(Color.appHeading)
            .padding(.leading, 14)
            .padding(.trailing, 18)
            .frame(height: 44)
            .background(
                Capsule()
                    .fill(Color.appSurface)
                    .shadow(color: .black.opacity(0.06), radius: 6, x: 0, y: 2)
            )
            .overlay(Capsule().stroke(Color.appBorder, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .zIndex(1)
        .accessibilityLabel(label)
    }

    /// "Back to subjects" reads as "Subjects" next to the arrow; other labels are used as written.
    private var destination: String {
        let prefix = "Back to "
        guard label.hasPrefix(prefix) else { return label }
        let rest = String(label.dropFirst(prefix.count))
        return rest.prefix(1).uppercased() + rest.dropFirst()
    }
}

struct OnboardingIllustrationView: View {
    var body: some View {
        ZStack {
            Image("OnboardingNotebook")
                .resizable()
                .scaledToFit()
                .frame(width: 164, height: 205)
                .rotationEffect(.degrees(8))
                .offset(x: 24, y: -12)

            Image("OnboardingBooks")
                .resizable()
                .scaledToFit()
                .frame(width: 210, height: 66)
                .offset(x: -18, y: 66)

            Image("OnboardingPencil")
                .resizable()
                .scaledToFit()
                .frame(width: 36, height: 96)
                .rotationEffect(.degrees(17))
                .offset(x: 118, y: 38)
        }
        .frame(width: 420, height: 260)
    }
}

struct StudentAvatarView: View {
    let avatar: StudentAvatar
    let customPhotoData: Data?
    var size: CGFloat = 40
    var showBorder: Bool = false

    var body: some View {
        ZStack {
            Circle()
                .fill(avatar.backgroundColor)

            if let customPhotoData, let uiImage = UIImage(data: customPhotoData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .clipShape(Circle())
            } else {
                Image(avatar.assetName)
                    .resizable()
                    .scaledToFit()
                    .padding(.top, size * 0.16)
                    .padding(.horizontal, size * 0.12)
                    .clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
        .overlay {
            if showBorder {
                Circle()
                    .stroke(avatar.ringColor, lineWidth: max(2, size * 0.055))
            } else {
                Circle()
                    .stroke(Color.appBorder, lineWidth: 1)
            }
        }
    }
}
