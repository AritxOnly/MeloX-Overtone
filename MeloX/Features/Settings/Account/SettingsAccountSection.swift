import SwiftUI

struct SettingsAccountSection: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LibraryStore.self) private var library

    let onLogin: () -> Void
    @State private var showsLogoutConfirmation = false

    var body: some View {
        Section("ui.settings.account.netease_account") {
            if library.isLoggedIn {
                if let profile = library.profile {
                    HStack(spacing: 12) {
                        ArtworkImage(url: profile.artworkURL, cornerRadius: 22, placeholderSymbol: "person.fill", rowSize: 44)
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(profile.nickname).font(.headline)
                            Text(accountSubtitle(profile))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                } else if case .failed = library.phase {
                    Label("ui.settings.account.unavailable", systemImage: "person.crop.circle.badge.exclamationmark")
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView("ui.settings.account.loading")
                }

                Button("ui.settings.account.logout", role: .destructive) {
                    showsLogoutConfirmation = true
                }
                .confirmationDialog(
                    "ui.settings.account.logout.confirmation",
                    isPresented: $showsLogoutConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("ui.settings.account.logout", role: .destructive, action: logout)
                    Button("ui.common.cancel", role: .cancel) {}
                } message: {
                    Text(
                        AppFeatureAvailability.downloads
                            ? L10n.string("ui.settings.account.logout.message.downloads")
                            : L10n.string("ui.settings.account.logout.message")
                    )
                }
            } else {
                Button(action: onLogin) {
                    Label {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("ui.settings.account.login")
                                .foregroundStyle(.primary)
                            Text("ui.settings.account.login.subtitle")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "person.crop.circle")
                            .font(.title2)
                            .foregroundStyle(.tint)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func accountSubtitle(_ profile: AccountProfile) -> String {
        if let detail = library.accountDetail, detail.level > 0 {
            return L10n.format("ui.settings.account.subtitle.level", detail.level, profile.id)
        }
        return L10n.format("ui.settings.account.subtitle", profile.id)
    }

    private func logout() {
        settings.clearAccount()
        library.clearAccountData()
        Task { await NeteaseWebCookieStore.clear() }
    }
}
