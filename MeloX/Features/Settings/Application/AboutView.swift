import SwiftUI

struct AboutView: View {
    @Environment(\.openURL) private var openURL
    @Environment(AppSettings.self) private var settings
    @Environment(AppReleaseNotesStore.self) private var releaseNotes

    @State private var isCheckingUpdate = false
    @State private var updateAlert: AppUpdateAlert?

    var body: some View {
        @Bindable var settings = settings

        List {
            Section {
                identityPanel
                    .id("about-identity")
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }

            Section("ui.about.melox.section") {
                Text("ui.about.description")
                    .font(.body.weight(.medium))
                ProjectAttribution()
                    .id("about-attribution")
            }

            Section {
                NavigationLink {
                    ReleaseNotesView(
                        releaseNotes: releaseNotes.currentReleaseNotes,
                        currentVersion: releaseNotes.currentVersion
                    )
                } label: {
                    Label("ui.about.release_notes", systemImage: "doc.text")
                }

                Toggle("ui.about.check_updates_on_launch", isOn: $settings.checksUpdatesOnLaunch)
                    .id("ui.about.check_updates_on_launch")

                Button {
                    Task {
                        await checkForUpdates()
                    }
                } label: {
                    HStack {
                        Label(
                            isCheckingUpdate
                                ? L10n.string("ui.about.checking_updates")
                                : L10n.string("ui.about.check_updates"),
                            systemImage: "arrow.triangle.2.circlepath"
                        )

                        Spacer()

                        if isCheckingUpdate {
                            ProgressView()
                        }
                    }
                }
                .id("ui.about.check_updates")
                .disabled(isCheckingUpdate)
            } header: {
                Text("ui.about.updates.section")
            } footer: {
                Text("ui.about.updates.footer")
            }

            Section("ui.about.upstream_author") {
                Text("洛汐聚合体 · youshen2")
                    .id("upstream-author")
            }

            Section("ui.about.community.section") {
                communityLink(
                    "ui.about.overtone_website", address: "www.aritxonly.top/overtone",
                    systemImage: "globe", url: officialWebsiteURL
                )
                .id("ui.about.overtone_website")
            }

            Section {
                NavigationLink {
                    ProjectLicensesView()
                } label: {
                    Label("ui.about.licenses", systemImage: "doc.text")
                }
            } header: {
                Text("ui.about.open_source.section")
            } footer: {
                Text("ui.about.open_source.footer")
            }

            Section("ui.about.disclaimer.section") {
                Text("ui.about.disclaimer")
                    .id("ui.about.disclaimer.section")
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("ui.common.about")
        .navigationBarTitleDisplayMode(.inline)
        .alert(item: $updateAlert) { alert in
            if let releaseURL = alert.releaseURL {
                Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    primaryButton: .default(Text("ui.about.open_release_page")) {
                        openURL(releaseURL)
                    },
                    secondaryButton: .cancel(Text("ui.common.ok"))
                )
            } else {
                Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    dismissButton: .default(Text("ui.common.ok"))
                )
            }
        }
    }

    private var identityPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(UIApplication.shared.alternateIconName == "AppIconClassic" ? "MeloXLogo" : "MeloXSettingsLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) { brandNames }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 3) { brandNames }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 16)
            Text("ui.about.tagline")
                .font(.body)
                .foregroundStyle(.secondary)
                .padding(.top, 3)

            Text(verbatim: "AritxOnly")
                .font(.subheadline.weight(.medium))

            Divider()
                .padding(.vertical, 14)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 30) { versionFields }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 12) { versionFields }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(alignment: .topTrailing) {
            // The cropped grooves echo the open loop in the Overtone mark.
            ZStack {
                ForEach(0..<5) { index in
                    let diameter = CGFloat(90 + index * 32)
                    Circle()
                        .strokeBorder(settings.accent.color.opacity(0.14), lineWidth: 1)
                        .frame(width: diameter, height: diameter)
                }
            }
            .offset(x: 84, y: -46)
            .accessibilityHidden(true)
        }
        .background(
            LinearGradient(
                colors: [.clear, settings.accent.color.opacity(0.12)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(.rect(cornerRadius: 26))
    }

    @ViewBuilder
    private var brandNames: some View {
        Text("ui.app.name").font(.largeTitle.bold())
        Text("ui.about.alternate_name")
            .font(.system(.title3, design: .serif).italic())
            .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var versionFields: some View {
        versionField("ui.about.version", value: releaseVersion)
        versionField("ui.about.build", value: buildNumber)
    }

    private func versionField(_ title: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(verbatim: value)
                .font(.headline.monospacedDigit())
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func communityLink(
        _ title: LocalizedStringKey, address: String, systemImage: String, url: URL
    ) -> some View {
        Link(destination: url) {
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .foregroundStyle(.primary)
                    Text(verbatim: address)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: systemImage)
                    .foregroundStyle(.tint)
            }
            .padding(.vertical, 2)
        }
    }

    private var buildNumber: String {
        Bundle.main.appBuildNumber
    }

    private var releaseVersion: String {
        Bundle.main.appReleaseVersion
    }

    private let officialWebsiteURL = URL(string: "https://www.aritxonly.top/overtone/")!
    @MainActor
    private func checkForUpdates() async {
        guard !isCheckingUpdate else { return }

        isCheckingUpdate = true
        defer {
            isCheckingUpdate = false
        }

        do {
            let result = try await AppUpdateService.checkLatestRelease(
                currentVersion: releaseVersion
            )

            if result.hasUpdate {
                updateAlert = AppUpdateAlert(
                    title: L10n.string("ui.about.update_available.title"),
                    message: L10n.format(
                        "ui.about.update_available.message",
                        result.currentVersion,
                        result.latestVersion
                    ),
                    releaseURL: result.releaseURL
                )
            } else {
                updateAlert = AppUpdateAlert(
                    title: L10n.string("ui.about.up_to_date.title"),
                    message: L10n.format(
                        "ui.about.up_to_date.message",
                        result.currentVersion
                    ),
                    releaseURL: nil
                )
            }
        } catch {
            updateAlert = AppUpdateAlert(
                title: L10n.string("ui.about.update_check_failed.title"),
                message: error.localizedDescription,
                releaseURL: nil
            )
        }
    }
}

private struct AppUpdateAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let releaseURL: URL?
}
