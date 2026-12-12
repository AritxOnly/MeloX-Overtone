import SwiftUI

struct DesktopAccountView: View {
    @Environment(DesktopAppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @State private var showsLogoutConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("ui.desktop.settings.account")
                .font(.system(size: 28, weight: .bold))
                .padding(.horizontal, 28)
                .padding(.top, 28)
                .padding(.bottom, 20)

            if let profile = model.library.profile {
                Button {
                    dismiss()
                    model.ui.navigate(to: .profile(profile))
                } label: {
                    HStack {
                        DesktopCircularArtworkView(url: profile.artworkURL).frame(width: 64, height: 64)
                        Text(profile.nickname).font(.title.bold())
                        Spacer()
                        Image(systemName: "chevron.right")
                    }.padding(.horizontal, 24)
                }.buttonStyle(.plain).padding(.bottom, 18)
                loggedInContent(profile)
            } else if model.library.isLoggedIn {
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .task { await model.library.refresh(force: true) }
            } else {
                ContentUnavailableView {
                    Label("ui.desktop.appearance.guest", systemImage: "person.crop.circle")
                } description: {
                    Text("ui.desktop.account.login_message")
                } actions: {
                    Button("ui.desktop.account.settings") { dismiss(); openSettings() }
                    Button("ui.common.login") { model.ui.sheet = .login }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            HStack {
                Spacer()
                doneButton
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .frame(width: 500, height: 600)
        .confirmationDialog(
            L10n.string("ui.settings.account.logout.confirmation"),
            isPresented: $showsLogoutConfirmation
        ) {
            Button("ui.settings.account.logout", role: .destructive) {
                model.logOut()
            }
            Button("ui.common.cancel", role: .cancel) {}
        }
    }

    private func loggedInContent(_ profile: AccountProfile) -> some View {
        Form {
            Section {
                Button("ui.messages.private.title") {
                    dismiss()
                    model.ui.navigate(to: .section(.messages))
                }
                if model.isSectionEnabled(.cloud) {
                    Button("ui.navigation.cloud") { dismiss(); model.ui.navigate(to: .section(.cloud)) }
                }
                if model.isSectionEnabled(.downloads) {
                    Button("ui.navigation.downloads") { dismiss(); model.ui.navigate(to: .section(.downloads)) }
                }
            }
            Section {
                Button("ui.desktop.account.settings") { dismiss(); openSettings() }
                Button("ui.settings.account.logout", role: .destructive) { showsLogoutConfirmation = true }
            }
        }
        .formStyle(.grouped)
    }

    private var doneButton: some View {
        Button("ui.common.done") { dismiss() }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
    }
}
