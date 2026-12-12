import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerStore.self) private var player
    @Environment(AppReleaseNotesStore.self) private var releaseNotes

    @State private var searchText = ""
    @FocusState private var isSearchFocused: Bool
    @State private var selectedResult: SettingsSearchResult?
    @State private var loginMethod: NeteaseLoginView.Method?
    @State private var showsResetConfirmation = false
    @State private var isResettingSettings = false

    var body: some View {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = query.isEmpty ? [] : SettingsSearchIndex.results(
            matching: query, settings: settings, releaseNotes: releaseNotes.currentReleaseNotes
        )
        let loginChoices = query.isEmpty || library.isLoggedIn ? [] : NeteaseLoginView.Method.allCases.filter { $0.matches(query) }
        let showsAccount = SettingsCatalog.matches(query, values: [
            L10n.string("ui.settings.account.netease_account"),
            L10n.string(library.isLoggedIn ? "ui.settings.account.logout" : "ui.settings.account.login"),
        ])
        let showsReset = query.isEmpty || SettingsCatalog.matchesReset(query)

        List {
            if query.isEmpty {
                SettingsAccountSection { loginMethod = .sms }
                ForEach(SettingsCatalog.sections) { section in
                    SettingsHomeSection(section: section)
                }
            } else {
                if !results.isEmpty || !loginChoices.isEmpty {
                    Section {
                        ForEach(results) { result in
                            Button {
                                isSearchFocused = false
                                selectedResult = result
                            } label: {
                                HStack {
                                    resultLabel(result.title, path: result.path)
                                    Image(systemName: "chevron.forward")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                        .accessibilityHidden(true)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        ForEach(loginChoices) { method in
                            Button {
                                isSearchFocused = false
                                loginMethod = method
                            } label: {
                                resultLabel(method.searchTitle, path: [
                                    L10n.string("ui.settings.account.netease_account"),
                                    L10n.string("ui.settings.account.login"),
                                ])
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if showsAccount {
                    SettingsAccountSection { loginMethod = .sms }
                }
            }

            if showsReset {
                SettingsResetSection(isResetting: isResettingSettings) {
                    showsResetConfirmation = true
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if !query.isEmpty && results.isEmpty && loginChoices.isEmpty && !showsAccount && !showsReset {
                ContentUnavailableView.search(text: searchText)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("ui.settings.title")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        .searchable(text: $searchText, placement: .toolbar, prompt: "ui.settings.search.prompt")
        .searchFocused($isSearchFocused)
        .toolbar {
            DefaultToolbarItem(kind: .search, placement: .bottomBar)
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                }
                .accessibilityLabel("ui.common.close")
                .accessibilityHint("ui.settings.close.hint")
                .tint(.primary)
            }
        }
        .navigationDestination(for: SettingsRoute.self) { route in
            route.destination
                .toolbar(.visible, for: .navigationBar)
        }
        .navigationDestination(item: $selectedResult) { result in
            SettingsSearchDestination(result: result)
                .toolbar(.visible, for: .navigationBar)
        }
        .onDisappear { isSearchFocused = false }
        .sheet(item: $loginMethod) { method in
            NavigationStack { NeteaseLoginView(initialMethod: method) }
        }
        .task(id: settings.cookie) {
            await library.refresh()
        }
        .confirmationDialog(
            "ui.settings.reset.confirmation.title",
            isPresented: $showsResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("ui.settings.reset.action", role: .destructive) {
                resetPlayerSettings()
            }
            Button("ui.common.cancel", role: .cancel) {}
        } message: {
            Text(
                AppFeatureAvailability.downloads
                    ? L10n.string("ui.settings.reset.message.downloads")
                    : L10n.string("ui.settings.reset.message")
            )
        }
    }

    private func resultLabel(_ title: String, path: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            Text(path.joined(separator: " › "))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private func resetPlayerSettings() {
        guard !isResettingSettings else { return }
        isResettingSettings = true

        Task { @MainActor in
            await PlayerSettingsResetter.reset(
                settings: settings,
                player: player
            )
            isResettingSettings = false
        }
    }
}
