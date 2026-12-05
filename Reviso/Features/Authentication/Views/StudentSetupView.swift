import SwiftUI

struct StudentSetupView: View {
    @Environment(AppStore.self) private var store
    let onBack: () -> Void

    @State private var fullName: String = ""
    @State private var selectedClass: StudentClass = .class10
    @State private var selectedStream: AcademicStream? = nil
    @State private var selectedSubjectIDs: Set<String> = []
    @State private var selectedMathTier: MathCourseTier? = nil

    private var canSaveProfile: Bool {
        let hasName = !fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasName && (!selectedClass.hasSubjects || !selectedSubjectIDs.isEmpty)
    }

    var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()

            GeometryReader { proxy in
                let columnWidth = min(640, max(320, proxy.size.width - 48))

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        topHeader
                            .padding(.horizontal, 40)
                            .padding(.top, 8)

                        VStack(alignment: .leading, spacing: 0) {
                            heading
                            nameField.padding(.top, 26)
                            classField.padding(.top, 20)
                            if selectedClass.hasSubjects {
                                selectionSection.padding(.top, 24)
                            }
                            saveProfileButton.padding(.top, selectedClass.hasSubjects ? 24 : 28)
                        }
                        .frame(width: columnWidth, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 12)
                        .padding(.bottom, 40)
                    }
                    .frame(width: proxy.size.width)
                }
            }
        }
    }

    private var topHeader: some View {
        HStack(alignment: .top) {
            // Going back signs the student out and returns to Sign in.
            RevisoBackButton(label: "Back to sign in", action: onBack)

            Spacer()

            VStack(alignment: .leading, spacing: 8) {
                Text("Step 2 of 2")
                    .font(.appLabel(.semibold))
                    .foregroundStyle(Color.appSecondaryText)

                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.appPrimary)
                        .frame(width: 76, height: 4)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.appPrimary)
                        .frame(width: 76, height: 4)
                }
            }
            .padding(.top, 4)
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Let\u{2019}s set up your profile")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(Color.appHeading)
            Text("Tell us a little about yourself to personalise your study experience.")
                .font(.appBodyLarge(.regular))
                .foregroundStyle(Color.appBody)
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Full name")
                .font(.appBody(.medium))
                .foregroundStyle(Color.appBody)

            TextField("", text: $fullName, prompt: Text("Enter your full name").foregroundStyle(Color.appSecondaryText))
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(Color.appHeading)
                .padding(.leading, 16)
                .padding(.trailing, 12)
                .frame(height: 52)
                .surfaceCard(12)
        }
    }

    private var classField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Class")
                .font(.appBody(.medium))
                .foregroundStyle(Color.appBody)

            HStack(spacing: 0) {
                ForEach(StudentClass.allCases) { item in
                    let isSelected = selectedClass == item
                    Button {
                        switchClass(to: item)
                    } label: {
                        Text(item.shortLabel)
                            .font(.system(size: 16, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.appBackground : Color.appBody)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isSelected ? Color.appHeading : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .surfaceCard(14)
        }
    }

    @ViewBuilder
    private var selectionSection: some View {
        if !selectedClass.hasSubjects {
            EmptyView()
        } else if !selectedClass.requiresStream {
            lowerClassSubjectsPanel
        } else if let stream = selectedStream {
            streamSubjectsPanel(stream: stream)
        } else {
            chooseStreamPanel
        }
    }

    private let subjectColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Color.appHeading)
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12.5, weight: .regular))
            .foregroundStyle(Color.appBody)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Class 9 & 10 Subjects Panel

    private var lowerClassSubjectsPanel: some View {
        let subjects = SubjectCatalogue.allAvailableSubjects(for: selectedClass, stream: nil)
        let mathSelected = selectedSubjectIDs.contains("low_mathematics")
        return VStack(alignment: .leading, spacing: 0) {
            sectionTitle("Select your Class \(selectedClass.rawValue) subjects")

            LazyVGrid(columns: subjectColumns, spacing: 12) {
                ForEach(subjects) { subject in
                    SubjectCard(
                        subject: subject,
                        isSelected: selectedSubjectIDs.contains(subject.id),
                        onTap: {
                            if subject.id == "low_mathematics" {
                                toggleMathematics()
                            } else {
                                toggleSubject(subject.id)
                            }
                        }
                    )
                }
            }
            .padding(.top, 12)

            if mathSelected {
                HStack(spacing: 8) {
                    Text("Mathematics level")
                        .font(.appLabel(.medium))
                        .foregroundStyle(Color.appBody)

                    ForEach([MathCourseTier.standard, MathCourseTier.basic]) { tier in
                        let isSelected = selectedMathTier == tier
                        Button {
                            selectedMathTier = tier
                        } label: {
                            Text(tier.rawValue)
                                .font(.appLabel(.semibold))
                                .foregroundStyle(isSelected ? Color.appBackground : Color.appHeading)
                                .padding(.horizontal, 14)
                                .frame(height: 32)
                                .background(Capsule().fill(isSelected ? Color.appHeading : Color.appSurface))
                                .overlay(Capsule().stroke(isSelected ? Color.clear : Color.appBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 12)
            }
        }
    }

    private func toggleMathematics() {
        let id = "low_mathematics"
        if selectedSubjectIDs.contains(id) {
            selectedSubjectIDs.remove(id)
            selectedMathTier = nil
        } else {
            selectedSubjectIDs.insert(id)
            if selectedMathTier == nil { selectedMathTier = .standard }
        }
    }

    // MARK: - Class 11 & 12 Stream Picker

    private var chooseStreamPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                sectionTitle("Choose your stream")
                Text("Select your academic stream to explore your subjects.")
                    .font(.appBody(.regular))
                    .foregroundStyle(Color.appBody)
            }

            HStack(alignment: .top, spacing: 12) {
                ForEach(AcademicStream.allCases) { stream in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedStream = stream
                            selectedSubjectIDs.removeAll()
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            Image(stream.iconName)
                                .resizable()
                                .renderingMode(.template)
                                .scaledToFit()
                                .frame(width: 28, height: 28)
                                .foregroundStyle(Color.appHeading)

                            Text(stream.title)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color.appHeading)

                            Text(stream.description)
                                .font(.appLabel(.regular))
                                .foregroundStyle(Color.appBody)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .surfaceCard(14)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 12)

            footnote("These streams are only suggestions, not official CBSE groups. Your school decides which subjects you can take.")
                .padding(.top, 12)
        }
    }

    // MARK: - Stream Subjects Panel

    private func streamSubjectsPanel(stream: AcademicStream) -> some View {
        let subjects = SubjectCatalogue.subjects(for: selectedClass, stream: stream)

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                sectionTitle("\(stream.title) subjects")
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedStream = nil
                        selectedSubjectIDs.removeAll()
                    }
                } label: {
                    Text("Change stream")
                        .font(.appLabel(.semibold))
                        .foregroundStyle(Color(red: 0x54 / 255, green: 0x68 / 255, blue: 0xD4 / 255))
                }
                .buttonStyle(.plain)
            }

            if stream == .science {
                HStack(spacing: 8) {
                    Text("Quick select")
                        .font(.appLabel(.regular))
                        .foregroundStyle(Color.appBody)

                    ForEach(SciencePreset.allCases) { preset in
                        let isPresetActive = preset.subjectIDs.isSubset(of: selectedSubjectIDs)
                        Button {
                            selectedSubjectIDs = preset.subjectIDs
                        } label: {
                            Text(preset.rawValue)
                                .font(.appLabel(.semibold))
                                .foregroundStyle(isPresetActive ? Color.appBackground : Color.appHeading)
                                .padding(.horizontal, 14)
                                .frame(height: 32)
                                .background(Capsule().fill(isPresetActive ? Color.appHeading : Color.appSurface))
                                .overlay(Capsule().stroke(isPresetActive ? Color.clear : Color.appBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 10)
            }

            LazyVGrid(columns: subjectColumns, spacing: 12) {
                ForEach(subjects) { subject in
                    SubjectCard(
                        subject: subject,
                        isSelected: selectedSubjectIDs.contains(subject.id),
                        onTap: { toggleStreamSubject(subject.id, stream: stream) }
                    )
                }
            }
            .padding(.top, stream == .science ? 12 : 10)

            footnote(
                stream == .commerce
                    ? "Only subjects Reviso has content for are listed. Choose Mathematics or Applied Mathematics, not both. You only need one of English or Hindi. Your school handles your actual subject registration."
                    : "Only subjects Reviso has content for are listed. You only need one of English or Hindi. Your school handles your actual subject registration."
            )
            .padding(.top, 12)
        }
    }

    private var saveProfileButton: some View {
        Button {
            store.completeOnboarding(
                fullName: fullName,
                studentClass: selectedClass,
                stream: selectedStream,
                subjectIDs: selectedSubjectIDs,
                mathTier: selectedMathTier
            )
        } label: {
            Text("Save profile")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(canSaveProfile ? Color.appBackground : Color.appSecondaryText)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(Capsule().fill(canSaveProfile ? Color.appHeading : Color.appBorder))
        }
        .buttonStyle(.plain)
        .disabled(!canSaveProfile)
    }

    // MARK: - Helpers

    private func switchClass(to newClass: StudentClass) {
        selectedClass = newClass
        selectedSubjectIDs.removeAll()
        selectedMathTier = nil
        if !newClass.requiresStream {
            selectedStream = nil
        }
    }

    private func toggleSubject(_ id: String) {
        if selectedSubjectIDs.contains(id) {
            selectedSubjectIDs.remove(id)
        } else {
            selectedSubjectIDs.insert(id)
        }
    }

    private func toggleStreamSubject(_ id: String, stream: AcademicStream) {
        if selectedSubjectIDs.contains(id) {
            selectedSubjectIDs.remove(id)
            return
        }
        if stream == .commerce {
            if id == "com_mathematics" {
                selectedSubjectIDs.remove("com_applied_math")
            } else if id == "com_applied_math" {
                selectedSubjectIDs.remove("com_mathematics")
            }
        }
        selectedSubjectIDs.insert(id)
    }
}

private struct SubjectCard: View {
    let subject: SubjectItem
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                Image(subject.iconAssetName)
                    .resizable()
                    .renderingMode(.template)
                    .scaledToFit()
                    .frame(width: 26, height: 26)
                    .foregroundStyle(isSelected ? Color.appHeading : Color.appSecondaryText)

                Text(subject.name)
                    .font(.system(size: 15, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(Color.appHeading)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                if subject.hasHindiGlyph {
                    Text("\u{0939}\u{093F}")
                        .font(.appCaption(.semibold))
                        .foregroundStyle(Color.appBody)
                }

                Spacer(minLength: 0)

                ZStack {
                    if isSelected {
                        Circle().fill(Color.appHeading)
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.appBackground)
                    } else {
                        Circle().strokeBorder(Color.appBorder, lineWidth: 1.5)
                    }
                }
                .frame(width: 22, height: 22)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.appSurface))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? Color.appHeading : Color.appBorder, lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}
