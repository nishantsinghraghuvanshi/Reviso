import SwiftUI

struct MainShellView: View {
    @Environment(AppStore.self) private var store
    @Environment(VoiceAssistantManager.self) private var voice
    @State private var showProfile = false
    @State private var showSearch = false
    @State private var bannerText: String?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { shellProxy in
            let onHome = voice.screenContext == .home && store.selectedTab == .home && !showProfile
            let useSideBySide = onHome && voice.isHUDExpanded && shellProxy.size.width >= 900

            HStack(spacing: 0) {
                ZStack(alignment: .bottomTrailing) {
                    NavigationStack {
                        GeometryReader { proxy in
                            let isCompact = proxy.size.width < 820
                            ZStack(alignment: .top) {
                                AiryBackground()

                                VStack(spacing: 0) {
                                    topNavigationBar(isCompact: isCompact)
                                        .padding(.top, 20)
                                        .padding(.horizontal, AppSpacing.screenMargin(isCompact: isCompact))
                                        .overlay { if store.isPickerOverlayShown { Color.black.opacity(0.32).ignoresSafeArea().allowsHitTesting(true) } }

                                    Group {
                                        switch store.selectedTab {
                                        case .home:
                                            DashboardView()
                                                .onAppear { voice.screenContext = .home }
                                        case .library:
                                            LibraryView()
                                                .onAppear { voice.screenContext = .library }
                                        case .practice:
                                            PracticeView()
                                                .onAppear { voice.screenContext = .practiceSetup }
                                        }
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                }
                            }
                        }
                        .navigationBarHidden(true)
                        .navigationDestination(isPresented: $showProfile) {
                            ProfileView(onBack: { showProfile = false })
                                .navigationBarHidden(true)
                                .onAppear { voice.screenContext = .profile }
                        }
                        .sheet(isPresented: $showSearch) {
                            SearchSyllabusSheet()
                        }
                    }
                    .id(store.libraryRootNonce)
                    .onChange(of: store.voiceProfileNonce) { _, _ in
                        showProfile = true
                    }
                    .onChange(of: store.voiceNavigationNonce) { _, _ in
                        if showProfile { showProfile = false }
                    }

                    // Buddy lives on Home only. Other screens keep their own controls (voice sessions show a small bar).
                    if !onHome {
                        EmptyView()
                    } else if !voice.isHUDExpanded {
                        VoiceAssistantOverlay()
                    } else if !useSideBySide {
                        StudyBuddyPanelView()
                            .frame(width: min(380, max(300, shellProxy.size.width - 32)))
                            .frame(maxHeight: min(640, max(360, shellProxy.size.height - 40)))
                            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.primary.opacity(0.08), lineWidth: 0.5))
                            .shadow(color: .black.opacity(0.18), radius: 24, x: 0, y: 10)
                            .padding(16)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if useSideBySide {
                    StudyBuddyPanelView()
                        .frame(width: 370)
                        .transition(.move(edge: .trailing))
                }
            }
            .animation(.easeInOut(duration: 0.22), value: voice.isHUDExpanded)
            .overlay(alignment: .top) {
                if let bannerText {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles").font(.appLabel(.semibold)).foregroundStyle(Color.appPrimaryDeep)
                        Text(bannerText).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Color.appHeading).lineLimit(2)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.12), radius: 10, x: 0, y: 4)
                    .padding(.top, 10).padding(.horizontal, 24)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .onChange(of: voice.replyToastNonce) { _, _ in
                // Buddy's panel lives on Home. If the command moved the student elsewhere, show what Buddy said for a few seconds.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(700))
                    guard voice.screenContext != .home || store.selectedTab != .home, let text = voice.replyToast else { return }
                    withAnimation { bannerText = text }
                    try? await Task.sleep(for: .seconds(6))
                    withAnimation { bannerText = nil }
                }
            }
            .onAppear { if scenePhase == .active { voice.restartStandbyAfterDelay() } }
            .onChange(of: scenePhase) { _, phase in
                // "Hey Buddy" listens only while the app is open on screen.
                if phase == .active { voice.restartStandbyAfterDelay() } else { voice.suspendStandby(); if voice.isListening { voice.stopListening() } }
            }
        }
    }

    private func topNavigationBar(isCompact: Bool) -> some View {
        ZStack {
            // Logo on the left, profile (and Library search) on the right.
            HStack(spacing: 14) {
                RevisoLogoMark(size: 44)

                Spacer(minLength: 8)

                // Search lives in the Library only.
                if store.selectedTab == .library {
                    Button {
                        showSearch = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.appBody(.regular))
                            .foregroundStyle(Color.appHeading)
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(Color.appSurface.opacity(0.92)))
                            .overlay(Circle().stroke(Color.white.opacity(0.8), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Search Chapters")
                }

                Button {
                    showProfile = true
                } label: {
                    StudentAvatarView(
                        avatar: store.selectedAvatar,
                        customPhotoData: store.customPhotoData,
                        size: 42
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open Profile & Preferences")
            }

            // Tab bar stays centred on the screen.
            tabBar(isCompact: isCompact)
        }
        .frame(height: 48)
    }

    private func tabBar(isCompact: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(MainTab.allCases) { tab in
                let isSelected = store.selectedTab == tab
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        if tab == .library {
                            store.openLibraryRoot()
                        } else {
                            store.selectedTab = tab
                        }
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: tab.iconName)
                            .font(.system(size: 12.5, weight: .medium))
                        Text(tab.rawValue)
                            .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                    }
                    .foregroundStyle(isSelected ? Color.white : Color.appHeading)
                    .frame(width: isCompact ? 96 : 112, height: 38)
                    .background {
                        if isSelected {
                            Capsule().fill(Color.appPrimaryDeep)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(Capsule().fill(Color.appSurface.opacity(0.92)))
        .overlay(Capsule().stroke(Color.white.opacity(0.8), lineWidth: 1))
        .shadow(color: Color.appShadowTint.opacity(0.10), radius: 12, x: 0, y: 5)
    }
}

private struct SearchSyllabusSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private struct ChapterResult: Identifiable {
        let id: String
        let subject: SubjectItem
        let book: BookItem
        let chapter: ChapterItem
    }

    private var filteredResults: [ChapterResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var items: [ChapterResult] = []
        for subject in store.activeSubjects {
            for book in store.books(for: subject) {
                for chapter in book.chapters {
                    let matches = trimmed.isEmpty
                        || chapter.title.lowercased().contains(trimmed)
                        || subject.name.lowercased().contains(trimmed)
                        || book.bookTitle.lowercased().contains(trimmed)
                        || chapter.topics.contains(where: { $0.title.lowercased().contains(trimmed) })
                    if matches {
                        items.append(ChapterResult(
                            id: chapter.id,
                            subject: subject,
                            book: book,
                            chapter: chapter
                        ))
                    }
                }
            }
        }
        return items
    }

    var body: some View {
        NavigationStack {
            List(filteredResults) { item in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.chapter.title)
                            .font(.appBodyLarge(.bold))
                            .foregroundStyle(Color.appHeading)
                        Text("\(item.subject.name) · \(item.book.bookTitle)")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.appSecondaryText)
                    }
                    Spacer()
                    Button("Library") {
                        store.openLibraryRoot()
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                    .tint(Color.appPrimaryDeep)
                }
                .padding(.vertical, 4)
            }
            .searchable(text: $query, prompt: "Search subjects, books, chapters, or topics")
            .navigationTitle("Search \(store.studentClass.fullLabel)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
