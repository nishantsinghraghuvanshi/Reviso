import PhotosUI
import SwiftUI

struct EditProfileView: View {
    @Environment(AppStore.self) private var store
    @Binding var isPresented: Bool

    @State private var draftName: String = ""
    @State private var draftClass: StudentClass = .class10
    @State private var draftAvatar: StudentAvatar = .purple
    @State private var draftPhotoData: Data? = nil
    @State private var selectedPhotoItem: PhotosPickerItem? = nil

    private var isSwitchingClass: Bool {
        draftClass != store.studentClass
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.36)
                    .ignoresSafeArea()
                    .onTapGesture {
                        isPresented = false
                    }

                VStack(alignment: .leading, spacing: 0) {
                    // Modal header
                    HStack {
                        Text("Edit Profile")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(Color.appHeading)

                        Spacer()

                        Button {
                            isPresented = false
                        } label: {
                            Image(systemName: "xmark")
                                .font(.appLabel(.semibold))
                                .foregroundStyle(Color.appSecondaryText)
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(Color.appBackground))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.bottom, 18)

                    Divider()
                        .overlay(Color.appBorder)

                    // Profile photo & avatars
                    HStack(alignment: .center, spacing: 18) {
                        StudentAvatarView(
                            avatar: draftAvatar,
                            customPhotoData: draftPhotoData,
                            size: 76,
                            showBorder: true
                        )

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Profile Photo")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(Color.appHeading)

                            Text("Upload a photo or choose a student avatar")
                                .font(.system(size: 12))
                                .foregroundStyle(Color.appSecondaryText)

                            HStack(spacing: 10) {
                                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                    HStack(spacing: 5) {
                                        Image(systemName: "arrow.up")
                                            .font(.system(size: 10.5, weight: .bold))
                                        Text("Upload Photo")
                                            .font(.appCaption(.bold))
                                    }
                                    .foregroundStyle(Color.appPrimaryDeep)
                                    .frame(width: 124, height: 32)
                                    .background(Capsule().fill(Color.appPrimaryTint))
                                }
                                .buttonStyle(.plain)

                                ForEach(StudentAvatar.allCases) { avatar in
                                    let isChosen = draftPhotoData == nil && draftAvatar == avatar
                                    Button {
                                        draftPhotoData = nil
                                        draftAvatar = avatar
                                    } label: {
                                        StudentAvatarView(
                                            avatar: avatar,
                                            customPhotoData: nil,
                                            size: 33,
                                            showBorder: isChosen
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(.top, 20)

                    // Full Name field
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Full Name")
                            .font(.appLabel(.bold))
                            .foregroundStyle(Color.appHeading)

                        HStack {
                            TextField("Full Name", text: $draftName)
                                .font(.system(size: 14.5))
                                .foregroundStyle(Color.appHeading)

                            if !draftName.isEmpty {
                                Button {
                                    draftName = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 16))
                                        .foregroundStyle(Color.appSecondaryText)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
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
                    .padding(.top, 20)

                    // Class selector
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Class")
                            .font(.appLabel(.bold))
                            .foregroundStyle(Color.appHeading)

                        HStack(spacing: 12) {
                            ForEach(StudentClass.allCases) { studentClass in
                                let isSelected = draftClass == studentClass
                                Button {
                                    withAnimation(.easeInOut(duration: 0.18)) {
                                        draftClass = studentClass
                                    }
                                } label: {
                                    Text(studentClass.fullLabel)
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundStyle(isSelected ? .white : Color.appBody)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 40)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(isSelected ? Color.appPrimaryDeep : Color.appSurface)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(isSelected ? Color.appPrimaryDeep : Color.appBorder, lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.top, 18)

                    // Start Fresh warning when switching classes
                    if isSwitchingClass {
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.appDestructiveTint)
                                    .frame(width: 46, height: 46)
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(Color.appDestructive)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Start Fresh")
                                    .font(.system(size: 14.5, weight: .bold))
                                    .foregroundStyle(Color.appHeading)

                                Text("Switching classes will permanently delete your previous class data and start your new class.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Color.appSecondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.appBackground)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.appBorder, lineWidth: 1)
                        )
                        .padding(.top, 20)
                    }

                    Divider()
                        .overlay(Color.appBorder)
                        .padding(.top, 22)

                    // Footer actions
                    HStack(spacing: 20) {
                        Button {
                            isPresented = false
                        } label: {
                            Text("Cancel")
                                .font(.appBody(.bold))
                                .foregroundStyle(Color.appBody)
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

                        Button {
                            store.updateProfile(
                                fullName: draftName,
                                newClass: draftClass,
                                avatar: draftAvatar,
                                photoData: draftPhotoData
                            )
                            isPresented = false
                        } label: {
                            Text(isSwitchingClass ? "Reset Data" : "Save Changes")
                                .font(.appBody(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isSwitchingClass ? Color.appResetBlue : Color.appPrimaryDeep)
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(.top, 18)
                }
                .padding(32)
                .frame(width: min(560, max(320, proxy.size.width - 40)))
                .background(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color.appSurface)
                        .shadow(color: .black.opacity(0.18), radius: 30, x: 0, y: 16)
                )
            }
        }
        .onAppear {
            draftName = store.fullName
            draftClass = store.studentClass
            draftAvatar = store.selectedAvatar
            draftPhotoData = store.customPhotoData
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    await MainActor.run {
                        draftPhotoData = data
                    }
                }
            }
        }
    }
}
