import Charts
import SwiftUI

struct ProfileView: View {
    @Environment(\.dismiss) private var dismiss
    /// Set by the host so Back works even when the environment dismiss action does nothing.
    var onBack: (() -> Void)?
    @Environment(AppStore.self) private var store

    @State private var selectedRange: AnalyticsRange = .thisWeek
    @State private var showEditProfile = false
    @State private var showTimePicker = false

    private var formattedReminderTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "hh:mm a"
        return formatter.string(from: store.reminderTime)
    }

    var body: some View {
        ZStack {
            Color.appBackground
                .ignoresSafeArea()

            GeometryReader { proxy in
                let isWide = proxy.size.width >= 940
                let horizontalPad: CGFloat = isWide ? 40 : 20
                let contentWidth = max(300, proxy.size.width - horizontalPad * 2)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 18) {
                            RevisoBackButton(label: "Back") {
                                if let onBack { onBack() } else { dismiss() }
                            }
                            RevisoBrandMark(iconSize: 19, fontSize: 18.5)
                            Spacer()
                        }
                        .padding(.top, 26)

                        Text("Profile & Preferences")
                            .font(.system(size: 27, weight: .bold))
                            .foregroundStyle(Color.appHeading)
                            .padding(.top, 22)

                        if isWide {
                            HStack(alignment: .top, spacing: 24) {
                                VStack(spacing: 20) {
                                    identityCard
                                    preferencesCard
                                }
                                .frame(width: min(430, contentWidth * 0.39))

                                analyticsCard
                                    .frame(maxWidth: .infinity)
                            }
                            .padding(.top, 26)
                            .padding(.bottom, 36)
                        } else {
                            VStack(spacing: 20) {
                                identityCard
                                preferencesCard
                                analyticsCard
                            }
                            .padding(.top, 22)
                            .padding(.bottom, 36)
                        }
                    }
                    .frame(width: contentWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }

            if showEditProfile {
                EditProfileView(isPresented: $showEditProfile)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showEditProfile)
    }

    // MARK: - Profile Identity Card

    private var identityCard: some View {
        VStack(spacing: 20) {
            HStack(spacing: 20) {
                ZStack(alignment: .bottomTrailing) {
                    StudentAvatarView(
                        avatar: store.selectedAvatar,
                        customPhotoData: store.customPhotoData,
                        size: 88,
                        showBorder: true
                    )

                    Button {
                        showEditProfile = true
                    } label: {
                        ZStack {
                            Circle()
                                .fill(Color.appSurface)
                                .frame(width: 30, height: 30)
                            Circle()
                                .fill(Color.appPrimaryDeep)
                                .frame(width: 26, height: 26)
                            Image(systemName: "camera.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                    }
                    .buttonStyle(.plain)
                    .offset(x: 2, y: 2)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(store.fullName.isEmpty ? "Student" : store.fullName)
                        .font(.appHeading(.bold))
                        .foregroundStyle(Color.appHeading)

                    Text("\(store.studentClass.fullLabel) · CBSE Board")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color.appPrimaryDeep)
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .background(Capsule().fill(Color.appPrimaryTint))
                }

                Spacer()
            }

            Divider()
                .overlay(Color.appBorder)

            Button {
                showEditProfile = true
            } label: {
                Text("Edit Profile")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(Color.appPrimaryDeep)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.appSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.appBorder, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.appSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.appBorder, lineWidth: 1)
        )
    }

    // MARK: - Preferences Card

    private var preferencesCard: some View {
        @Bindable var bindableStore = store
        return VStack(alignment: .leading, spacing: 18) {
            Text("Preferences")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color.appHeading)

            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.appPrimaryTint)
                        .frame(width: 40, height: 40)
                    Image(systemName: store.isDarkMode ? "moon.stars" : "sun.max")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Color.appPrimaryDeep)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("App Theme")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(Color.appHeading)
                    Text(store.isDarkMode ? "Switch to Light" : "Switch to Dark")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.appSecondaryText)
                }

                Spacer()

                Toggle("", isOn: $bindableStore.isDarkMode)
                    .labelsHidden()
                    .tint(Color.appPrimaryDeep)
            }

            Divider()
                .overlay(Color.appBorder)

            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.appPrimaryTint)
                        .frame(width: 40, height: 40)
                    Image(systemName: "bell")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color.appPrimaryDeep)
                }

                Text("Revision Reminder")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(Color.appHeading)

                Spacer()

                Toggle("", isOn: $bindableStore.remindersEnabled)
                    .labelsHidden()
                    .tint(Color.appPrimaryDeep)
            }

            if store.remindersEnabled {
                HStack(spacing: 10) {
                    Image(systemName: "clock")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Color.appPrimaryDeep)

                    Text("Daily reminder time")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.appBody)

                    Spacer()

                    Button {
                        showTimePicker.toggle()
                    } label: {
                        Text(formattedReminderTime)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(Color.appPrimaryDeep)
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.appSurface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(Color.appBorder, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showTimePicker) {
                        VStack(spacing: 12) {
                            DatePicker(
                                "Daily reminder time",
                                selection: $bindableStore.reminderTime,
                                displayedComponents: [.hourAndMinute]
                            )
                            .datePickerStyle(.wheel)
                            .labelsHidden()
                        }
                        .padding()
                        .frame(width: 280, height: 220)
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.appBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.appBorder, lineWidth: 1)
                )
            }

            Button {
                store.signOut()
            } label: {
                Text("Sign out")
                    .font(.appLabel(.bold))
                    .foregroundStyle(Color.appDestructive)
                    .padding(.top, 10)
            }
            .buttonStyle(.plain)
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.appSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.appBorder, lineWidth: 1)
        )
    }

    // MARK: - Study Analytics Card

    private var analyticsCard: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("Study Analytics")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.appHeading)

                Spacer()

                Menu {
                    ForEach(AnalyticsRange.allCases) { range in
                        Button(range.rawValue) {
                            selectedRange = range
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(selectedRange.rawValue)
                            .font(.system(size: 12.5, weight: .bold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(Color.appPrimaryDeep)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(Capsule().fill(Color.appPrimaryTint))
                }
            }

            HStack(spacing: 16) {
                kpiCard(title: "TOPICS REVISED", value: "\(store.topicsRevisedCount)")
                kpiCard(title: "RECALL SCORE", value: "\(store.overallRecallScore)%")
                kpiCard(title: "ACTIVE STREAK", value: "\(store.activeStreakDays)d")
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Revision Minutes")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(Color.appHeading)
                    Spacer()
                    Text("Avg. \(store.averageMinutesPerDay) mins / day")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.appSecondaryText)
                }

                // Each day is a light track (60 minutes, or the week's best if higher)
                // with a solid fill for the minutes studied, like the readiness bars on Home.
                let trackMinutes = max(60, store.weeklyMinutes.map(\.minutes).max() ?? 0)
                Chart(store.weeklyMinutes) { point in
                    BarMark(
                        x: .value("Day", point.dayLabel),
                        y: .value("Track", trackMinutes),
                        width: .fixed(44),
                        stacking: .unstacked
                    )
                    .foregroundStyle(Color.appPrimaryTint)
                    .cornerRadius(14)
                    .annotation(position: .top, spacing: 8) {
                        Text(point.minutes > 0 ? "\(point.minutes) m" : "—")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(point.minutes > 0 ? Color.appHeading : Color.appSecondaryText)
                    }

                    if point.minutes > 0 {
                        BarMark(
                            x: .value("Day", point.dayLabel),
                            y: .value("Minutes", max(point.minutes, trackMinutes / 10)),
                            width: .fixed(44),
                            stacking: .unstacked
                        )
                        .foregroundStyle(Color.appPrimaryDeep)
                        .cornerRadius(14)
                    }
                }
                .chartYScale(domain: 0...(trackMinutes + trackMinutes / 4))
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks { value in
                        AxisValueLabel {
                            if let day = value.as(String.self) {
                                let hasMinutes = store.weeklyMinutes.first(where: { $0.dayLabel == day })?.minutes ?? 0 > 0
                                Text(day)
                                    .font(.system(size: 11.5, weight: hasMinutes ? .bold : .regular))
                                    .foregroundStyle(hasMinutes ? Color.appPrimaryDeep : Color.appSecondaryText)
                            }
                        }
                    }
                }
                .frame(height: 196)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.appBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.appBorder, lineWidth: 1)
                )
            }

            Divider()
                .overlay(Color.appBorder)

            // Apple Intelligence & Siri Integration Status
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "apple.intelligence")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.appPrimaryDeep)
                    Text("Apple Intelligence & Siri")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(Color.appHeading)
                    Spacer()
                    Text(AppleIntelligenceService.engineBadgeTitle)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color.appPrimaryDeep)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Capsule().fill(Color.appPrimaryTint))
                }

                Text(AppleIntelligenceService.availabilityDescription)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.appSecondaryText)

                VStack(alignment: .leading, spacing: 6) {
                    Text("SIRI VOICE SHORTCUTS")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.appSecondaryText)

                    ForEach([
                        "\"Check my due cards in Reviso\"",
                        "\"Start flashcards in Reviso\"",
                        "\"Open Library in Reviso\"",
                        "\"Ask Reviso to explain a topic\""
                    ], id: \.self) { phrase in
                        HStack(spacing: 8) {
                            Image(systemName: "mic.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.appPrimaryDeep)
                            Text(phrase)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(Color.appHeading)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.appBackground))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.appBorder, lineWidth: 1))
            }
        }
        .padding(28)
        .frame(minHeight: 620, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.appSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.appBorder, lineWidth: 1)
        )
    }

    private func kpiCard(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.appCaption(.bold))
                .foregroundStyle(Color.appSecondaryText)
            Text(value)
                .font(.appTitle(.bold))
                .foregroundStyle(Color.appHeading)
        }
        .padding(18)
        .frame(maxWidth: 215, minHeight: 116, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.appBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.appBorder, lineWidth: 1)
        )
    }
}
