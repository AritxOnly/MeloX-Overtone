import AppKit
import SwiftUI

struct DesktopSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(DesktopAppModel.self) private var model
    @State private var selection: DesktopSettingsTab = .general
    @State private var showsResetConfirmation = false
    @State private var isResettingSettings = false

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $selection) {
                DesktopGeneralSettingsView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .tabItem { Label("ui.desktop.settings.tab.general", systemImage: "gearshape") }
                .tag(DesktopSettingsTab.general)
                DesktopContentFeatureSettingsView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .tabItem { Label("ui.desktop.settings.tab.features", systemImage: "switch.2") }
                    .tag(DesktopSettingsTab.features)
                DesktopPlaybackAndLyricsSettingsView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .tabItem { Label("ui.settings.playback.section.playback", systemImage: "play.circle") }
                    .tag(DesktopSettingsTab.playback)
                DesktopFileSettingsView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .tabItem { Label("ui.desktop.settings.tab.files", systemImage: "folder") }
                    .tag(DesktopSettingsTab.files)
                DesktopAdvancedSettingsView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .tabItem { Label("ui.desktop.settings.tab.advanced", systemImage: "gearshape.2") }
                    .tag(DesktopSettingsTab.advanced)
            }
            .tabViewStyle(.automatic)
            .toggleStyle(.switch)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: DesktopSettingsRoute.shared.requestID, initial: true) { _, _ in
                if DesktopSettingsRoute.shared.destination == .menuBarLyrics {
                    selection = .playback
                }
            }

            Divider()

            HStack(spacing: 12) {
                Button {
                    openWindow(id: "about")
                } label: {
                    Image(systemName: "questionmark")
                        .font(.body.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .help(L10n.string("ui.desktop.commands.about_melox"))

                Button("ui.desktop.settings.restore_defaults_ellipsis", role: .destructive) {
                    showsResetConfirmation = true
                }
                .disabled(isResettingSettings)

                Spacer()

                Button("ui.common.cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("ui.common.ok") { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .tint(model.settings.accent.color)
            }
            .controlSize(.regular)
            .padding(.horizontal, 20)
            .frame(height: 58)
        }
        .frame(width: Self.windowWidth, height: Self.windowHeight)
        .alert(
            L10n.string("ui.desktop.settings.restore_defaults.confirmation"),
            isPresented: $showsResetConfirmation
        ) {
            Button("ui.desktop.settings.restore_defaults", role: .destructive) {
                resetPlayerSettings()
            }
            Button("ui.common.cancel", role: .cancel) {}
        } message: {
            Text("ui.desktop.settings.restore_defaults.message")
        }
    }

    private static let windowWidth: CGFloat = 700
    private static let windowHeight: CGFloat = 700

    private func resetPlayerSettings() {
        guard !isResettingSettings else { return }
        isResettingSettings = true

        Task { @MainActor in
            await DesktopPlayerSettingsResetter.reset(model: model)
            isResettingSettings = false
        }
    }
}

private enum DesktopSettingsTab: Hashable {
    case general
    case features
    case playback
    case files
    case advanced
}

private struct DesktopPlaybackAndLyricsSettingsView: View {
    @State private var page: Page = .playback

    var body: some View {
        VStack(spacing: 0) {
            Picker("ui.settings.playback.title", selection: $page) {
                Text("ui.settings.playback.section.playback").tag(Page.playback)
                Text("ui.common.lyrics").tag(Page.lyrics)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 180)
            .padding(.top, 12)

            Group {
                switch page {
                case .playback:
                    DesktopPlaybackSettingsView()
                case .lyrics:
                    DesktopLyricsSettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: DesktopSettingsRoute.shared.requestID, initial: true) { _, _ in
            if DesktopSettingsRoute.shared.destination == .menuBarLyrics {
                page = .lyrics
            }
        }
    }

    private enum Page: Hashable {
        case playback
        case lyrics
    }
}

private struct DesktopGeneralSettingsView: View {
    @State private var editingSource: MusicSourcePackage?
    @AppStorage("motionArtworkEnabled") private var motionArtworkEnabled = true
    @Environment(DesktopAppModel.self) private var model

    var body: some View {
        @Bindable var settings = model.settings
        @Bindable var recognition = model.settings.songRecognition

        Form {
            Section {
                Picker(
                    "ui.settings.language.picker",
                    selection: Binding(
                        get: { settings.appLanguage },
                        set: settings.setAppLanguage
                    )
                ) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.title)
                            .tag(language)
                    }
                }
            } header: {
                Text("ui.settings.language.section")
            } footer: {
                Text("ui.settings.language.footer")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            MusicSourceSettingsSection { editingSource = $0 }

            Section("ui.desktop.settings.appearance") {
                Picker("ui.desktop.settings.appearance", selection: $settings.appearance) {
                    ForEach(AppAppearance.allCases) { appearance in
                        Label(appearance.title, systemImage: appearance.systemImage)
                            .tag(appearance)
                    }
                }
                .pickerStyle(.segmented)

                Picker("ui.settings.appearance.accent", selection: $settings.accent) {
                    Text("ui.settings.appearance.classic").tag(AppAccent.classic)
                    Text("ui.desktop.appearance.blue").tag(AppAccent.blue)
                }

                Picker("ui.settings.appearance.app_icon", selection: $settings.classicDockIcon) {
                    Text("ui.settings.appearance.classic").tag(true)
                    Text("ui.desktop.appearance.modern").tag(false)
                }

                Toggle("ui.desktop.appearance.motion", isOn: $motionArtworkEnabled)
                Text("ui.desktop.appearance.dock_note").font(.caption).foregroundStyle(.secondary)
            }

            DisclosureGroup("ui.settings.home_layout.title") {
                Section("ui.settings.home_layout.sections") {
                    ForEach(settings.homeSectionOrder) { item in
                        homeOrderRow(item.title, item: item, items: $settings.homeSectionOrder)
                    }
                }
                Section("ui.settings.home_layout.quick_actions") {
                    ForEach(settings.homeQuickActionOrder) { item in
                        homeOrderRow(item.title, item: item, items: $settings.homeQuickActionOrder)
                    }
                }
                Button("ui.settings.home_layout.reset") {
                    settings.homeSectionOrder = HomeSection.defaultOrder
                    settings.homeQuickActionOrder = DesktopHomeQuickAction.allCases
                }
            }
            Section("ui.desktop.settings.content") {
                Toggle("ui.settings.content.show_play_count", isOn: $settings.showPlayCount)

                Picker("ui.settings.content.album_region", selection: $settings.musicArea) {
                    Text("ui.category.all").tag("ALL")
                    Text("ui.category.chinese").tag("ZH")
                    Text("ui.category.europe_america").tag("EA")
                    Text("ui.category.korean").tag("KR")
                    Text("ui.category.japanese").tag("JP")
                }
            }

            Section {
                Picker("ui.desktop.recognition.source", selection: $recognition.audioSource) {
                    ForEach(SongRecognitionAudioSource.allCases) { source in
                        Label(source.title, systemImage: source.systemImage).tag(source)
                    }
                }
                Picker("ui.settings.content.recognition_duration", selection: $recognition.duration) {
                    ForEach(SongRecognitionDuration.allCases) { duration in
                        Text(
                            L10n.joined(
                                [duration.title, duration.detail],
                                separatorKey:
                                    "ui.common.metadata_separator"
                            )
                        )
                        .tag(duration)
                    }
                }
            } header: {
                Text("ui.recognition.title")
            } footer: {
                Text(recognition.audioSource.detail)
            }

            Section("ui.desktop.settings.account") {
                HStack(spacing: 12) {
                    DesktopArtworkView(
                        url: model.library.profile?.artworkURL,
                        cornerRadius: 999
                    )
                    .frame(width: 42, height: 42)
                    .clipShape(.circle)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.library.profile?.nickname ?? L10n.string("ui.account.not_signed_in"))
                            .font(.headline)
                        Text(
                            model.library.isLoggedIn
                                ? L10n.string("ui.desktop.settings.account.synced")
                                : L10n.string("ui.desktop.settings.account.sign_in_message")
                        )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(
                        model.library.isLoggedIn
                            ? L10n.string("ui.desktop.settings.account.details")
                            : L10n.string("ui.common.login")
                    ) {
                        model.ui.sheet = model.library.isLoggedIn ? .account : .login
                    }
                }
            }

            Section("ui.desktop.settings.launch") {
                Toggle("ui.about.check_updates_on_launch", isOn: $settings.checksUpdatesOnLaunch)
                Toggle("ui.desktop.settings.launch.clipboard", isOn: $settings.recognizesClipboardLinksOnLaunch)
                Toggle("ui.settings.general.search_suggestions", isOn: $settings.searchSuggestionsEnabled)
                Toggle("ui.settings.playback.start_heart_mode", isOn: $settings.startsHeartModeOnLaunch)
            }
        }
        .formStyle(.grouped)
        .sheet(item: $editingSource) { package in
            NavigationStack { MusicSourceEditor(package: package) }
                .frame(minWidth: 420, minHeight: 380)
        }
        .onChange(of: settings.musicArea) { _, _ in
            Task {
                await model.home.load(force: true)
            }
        }
    }
    private func homeOrderRow<Item: Equatable>(_ title: String, item: Item, items: Binding<[Item]>) -> some View {
        HStack {
            Text(title)
            Spacer()
            if let index = items.wrappedValue.firstIndex(of: item) {
                ForEach([-1, 1], id: \.self) { step in
                    Button {
                        items.wrappedValue.swapAt(index, index + step)
                    } label: {
                        Image(systemName: step < 0 ? "chevron.up" : "chevron.down")
                    }
                    .disabled(!items.wrappedValue.indices.contains(index + step))
                    .accessibilityLabel(Text(step < 0 ? "ui.desktop.home.move_up" : "ui.desktop.home.move_down"))
                }
            }
        }
    }

}

private struct DesktopPlaybackSettingsView: View {
    @Environment(DesktopAppModel.self) private var model

    var body: some View {
        @Bindable var settings = model.settings
        @Bindable var equalizer = model.settings.equalizer
        @Bindable var autoMix = model.settings.autoMix

        Form {
            Section("ui.desktop.settings.quality_controls") {
                Picker("ui.player.playback_quality", selection: qualityBinding) {
                    ForEach(MusicQuality.allCases) { quality in
                        Text(quality.title).tag(quality)
                    }
                }
                Picker("ui.settings.playback.volume_control", selection: $settings.playerVolumeControlMode) {
                    ForEach(PlayerVolumeControlMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                Toggle("ui.settings.playback.previous_restarts", isOn: $settings.previousRestartsCurrentSong)
            }

            Section {
                Picker("ui.desktop.settings.mode", selection: $settings.spatialAudioMode) {
                    ForEach(SpatialAudioMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
            } header: {
                Text("ui.desktop.settings.spatial_audio")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    SettingsNote(text: settings.spatialAudioMode.description)
                    SettingsNote("ui.desktop.settings.spatial_audio.footer")
                }
            }

            Section {
                Picker("ui.settings.player_appearance.background_style", selection: $settings.playerBackgroundStyle) {
                    ForEach(PlayerBackgroundStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                Slider(
                    value: $settings.playerBackgroundMotionIntensity,
                    in: AppSettings.playerBackgroundMotionIntensityRange,
                    step: 0.1,
                    label: { Text("ui.desktop.settings.background_motion") },
                    minimumValueLabel: { Text("ui.desktop.settings.motion.still") },
                    maximumValueLabel: { Text("ui.desktop.settings.motion.strong") }
                )
                if settings.playerBackgroundStyle == .flowingLight {
                    Toggle(
                        "ui.settings.player_appearance.beat_vignette",
                        isOn: $settings.playerBackgroundBeatEffectsEnabled
                    )
                }
                if settings.playerBackgroundStyle == .appleMusicBackdrop {
                    Picker(
                        selection: $settings.playerBackgroundRenderQuality
                    ) {
                        ForEach(PlayerBackgroundRenderQuality.allCases) { quality in
                            Text(quality.title).tag(quality)
                        }
                    } label: {
                        SettingsControlLabel(
                            "ui.desktop.settings.background_quality",
                            subtitle: settings.playerBackgroundRenderQuality.detail
                        )
                    }
                }
            } header: {
                Text("ui.player.now_playing")
            } footer: {
                if settings.playerBackgroundStyle == .appleMusicBackdrop {
                    SettingsNote("ui.desktop.settings.apple_music_backdrop.footer")
                }
            }

            Section {
                Toggle("ui.settings.player_appearance.shrink_paused_artwork", isOn: $settings.shrinksPausedArtwork)
                Toggle(
                    isOn: $settings.rememberNowPlayingPage
                ) {
                    SettingsControlLabel(
                        "ui.settings.playback.remember_page",
                        subtitle: settings.rememberNowPlayingPage
                            ? L10n.string("ui.desktop.settings.remember_page.enabled")
                            : L10n.string("ui.desktop.settings.remember_page.disabled")
                    )
                }
                Picker("ui.settings.player_appearance.screen_awake", selection: $settings.playerScreenAwakeMode) {
                    ForEach(
                        PlayerScreenAwakeMode.allCases.filter {
                            $0 != .hiddenLyricsInterface
                        }
                    ) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
            } header: {
                Text("ui.settings.playback.section.behavior")
            }

            Section("ui.settings.bluetooth_devices.title") {
                let active = model.playbackVolume.bluetoothOutput
                if let active {
                    bluetoothPicker(id: active.id, name: active.name)
                } else {
                    Text("ui.settings.bluetooth_devices.empty").foregroundStyle(.secondary)
                }
                ForEach(settings.bluetoothDeviceMappings.keys.filter { $0 != active?.id }.sorted(), id: \.self) { id in
                    if let mapping = settings.bluetoothDeviceMappings[id] {
                        bluetoothPicker(id: id, name: mapping.name)
                    }
                }
                Text("ui.settings.bluetooth_devices.footer").font(.caption).foregroundStyle(.secondary)
            }
            Section("ui.settings.equalizer.title") {
                Toggle("ui.settings.equalizer.enabled", isOn: $equalizer.isEnabled)
                Picker(
                    "ui.settings.equalizer.preset",
                    selection: Binding(
                        get: { equalizer.selectedPreset },
                        set: { equalizer.apply($0) }
                    )
                ) {
                    ForEach(AudioEqualizerPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                HStack {
                    Text("ui.settings.equalizer.preamp")
                    Slider(
                        value: Binding(
                            get: { equalizer.preamp },
                            set: { equalizer.setPreamp($0) }
                        ),
                        in: AudioEqualizerPreferences.preampRange
                    )
                    Text(
                        equalizer.preamp.formatted(
                            .number
                                .precision(.fractionLength(1))
                                .locale(L10n.locale)
                        ) + " dB"
                    )
                        .monospacedDigit()
                        .frame(width: 66, alignment: .trailing)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(AudioEqualizerBand.allCases) { band in
                            VStack(spacing: 6) {
                                Slider(
                                    value: Binding(
                                        get: { equalizer.gain(for: band) },
                                        set: { equalizer.setGain($0, for: band) }
                                    ),
                                    in: AudioEqualizerPreferences.bandGainRange
                                )
                                .rotationEffect(.degrees(-90))
                                .frame(width: 78, height: 90)
                                Text(band.title)
                                    .font(.caption2)
                            }
                            .frame(width: 58)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }

            Section("ui.settings.automix.title") {
                Picker("ui.settings.automix.transition_mode", selection: $autoMix.mode) {
                    ForEach(AutoMixMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                Picker("ui.settings.automix.transition_length", selection: $autoMix.transitionBars) {
                    ForEach(AutoMixTransitionBars.allCases) { value in
                        Text(value.title).tag(value)
                    }
                }
                Picker("ui.settings.automix.previous_end_position", selection: $autoMix.tailCutBars) {
                    ForEach(AutoMixTailCutBars.allCases) { value in
                        Text(value.title).tag(value)
                    }
                }
                Toggle("ui.settings.automix.match_tempo", isOn: $autoMix.tempoMatchingEnabled)
                Toggle("ui.settings.automix.skip_quiet_opening", isOn: $autoMix.skipsQuietOpening)
                Toggle("ui.settings.automix.analyze_streaming", isOn: $autoMix.analyzesStreamingTracks)
                Picker("ui.settings.automix.analysis_unavailable", selection: $autoMix.fallbackBehavior) {
                    ForEach(AutoMixFallbackBehavior.allCases) { behavior in
                        Text(behavior.title).tag(behavior)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: settings.playerVolumeControlMode) { _, _ in
            model.playbackVolume.applyControlMode()
        }
        .onChange(of: settings.spatialAudioMode) { _, _ in
            model.player.applySpatialAudioSettings()
        }
        .onChange(
            of: equalizer.configuration,
            initial: true
        ) { _, _ in
            model.player.applyEqualizerSettings()
        }
        .onChange(of: autoMix.configuration) { _, _ in
            model.player.applyAutoMixSettings()
        }
    }

    private var qualityBinding: Binding<MusicQuality> {
        Binding(
            get: { model.settings.quality },
            set: { model.player.selectPlaybackQuality($0) }
        )
    }
    private func bluetoothPicker(id: String, name: String) -> some View {
        Picker(name, selection: Binding<BluetoothDeviceType?>(
            get: { model.settings.bluetoothDeviceMappings[id]?.type },
            set: { type in
                model.settings.bluetoothDeviceMappings[id] = type.map { BluetoothDeviceMapping(name: name, type: $0) }
            }
        )) {
            Text("ui.settings.bluetooth_devices.automatic").tag(nil as BluetoothDeviceType?)
            ForEach(BluetoothDeviceType.allCases) { type in Text(type.title).tag(Optional(type)) }
        }
    }

}

private struct DesktopFileSettingsView: View {
    @Environment(DesktopAppModel.self) private var model
    @State private var usage = ManagedStorageUsage.empty
    @State private var isWorking = false
    @State private var statusMessage: String?

    var body: some View {
        @Bindable var settings = model.settings

        Form {
            Section("ui.settings.storage.title") {
                LabeledContent("ui.settings.storage.downloads_cache") { Text(bytes(usage.downloadsBytes)) }
                LabeledContent("ui.settings.storage.network_cache") { Text(bytes(usage.networkCacheBytes)) }
                LabeledContent("ui.settings.storage.temporary_files") { Text(bytes(usage.temporaryFilesBytes)) }
                LabeledContent("ui.settings.storage.database") { Text(bytes(usage.databaseBytes)) }
                LabeledContent("ui.settings.storage.managed_content") {
                    Text(bytes(usage.totalManagedBytes)).fontWeight(.semibold)
                }
            }

            Section {
                LabeledContent("ui.desktop.settings.downloaded_songs") {
                    Text(model.downloads.downloads.count.formatted(.number.locale(L10n.locale)))
                        .foregroundStyle(.secondary)
                }
                LabeledContent("ui.desktop.settings.download_directory") {
                    HStack(spacing: 8) {
                        Text(AppStorageLocations.downloadsDirectory().path)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .foregroundStyle(.secondary)
                        Button("ui.desktop.settings.show_in_finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([
                                AppStorageLocations.downloadsDirectory()
                            ])
                        }
                        .buttonStyle(.borderless)
                        .help("ui.desktop.settings.show_in_finder")
                    }
                }
                SettingsActionRow(
                    "ui.settings.storage.repair_downloads",
                    subtitle: L10n.string("ui.settings.storage.repair_downloads.subtitle"),
                    button: "ui.desktop.settings.button.repair"
                ) {
                    _ = model.downloads.repairStorage()
                    Task { await refreshUsage() }
                }
            } header: {
                Text("ui.common.download")
            }

            Section("ui.desktop.settings.automatic_cache") {
                Toggle("ui.desktop.settings.automatic_cache.enabled", isOn: $settings.automaticallyCachesFrequentlyPlayedSongs)
                Picker(
                    "ui.desktop.settings.automatic_cache.threshold",
                    selection: $settings.automaticCachePlaybackThreshold
                ) {
                    ForEach(
                        AppSettings.automaticCachePlaybackThresholdOptions,
                        id: \.self
                    ) { count in
                        Text(L10n.format("ui.desktop.settings.automatic_cache.after_plays", count)).tag(count)
                    }
                }
                Picker("ui.desktop.settings.automatic_cache.quality", selection: $settings.automaticCacheQuality) {
                    ForEach(MusicQuality.allCases) { quality in
                        Text(quality.title).tag(quality)
                    }
                }
            }

            Section {
                SettingsActionRow(
                    "ui.settings.storage.clear_network_cache",
                    subtitle: L10n.string("ui.settings.storage.clear_network_cache.subtitle"),
                    button: "ui.desktop.settings.button.clear"
                ) {
                    StorageMaintenance.clearNetworkAndArtworkCaches()
                    Task { await refreshUsage() }
                }
                SettingsActionRow(
                    "ui.settings.storage.clear_temporary_files",
                    subtitle: L10n.string(
                        model.downloads.activeDownloads.isEmpty
                            ? "ui.settings.storage.clear_temporary_files.subtitle"
                            : "ui.settings.storage.clear_temporary_files.subtitle.downloads"
                    ),
                    button: "ui.desktop.settings.button.clear"
                ) {
                    Task { await clearTemporaryFiles() }
                }
                .disabled(isWorking)
            } header: {
                Text("ui.desktop.settings.cleanup")
            } footer: {
                if let statusMessage {
                    SettingsNote(text: statusMessage)
                }
            }
        }
        .formStyle(.grouped)
        .task { await refreshUsage() }
    }

    private func refreshUsage() async {
        usage = await StorageMaintenance.usage()
    }

    private func clearTemporaryFiles() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let reclaimed = try await StorageMaintenance.clearTemporaryFiles(
                preservingDownloadTransfers: !model.downloads.activeDownloads.isEmpty
            )
            statusMessage = L10n.format("ui.settings.storage.operation.cleared_approximately", bytes(reclaimed))
            await refreshUsage()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func bytes(_ value: Int64) -> String {
        L10n.byteCount(value)
    }
}

private struct DesktopAdvancedSettingsView: View {
    @Environment(DesktopAppModel.self) private var model

    var body: some View {
        @Bindable var settings = model.settings

        Form {
            Section("ui.settings.system_lyrics.now_playing.section") {
                Toggle("ui.settings.system_lyrics.enabled", isOn: $settings.systemNowPlayingLyricsEnabled)
                TextField("ui.settings.system_lyrics.title_format", text: $settings.systemNowPlayingLyricsTitleFormat)
                TextField("ui.settings.system_lyrics.subtitle_format", text: $settings.systemNowPlayingLyricsSubtitleFormat)
            }

            Section("ui.desktop.settings.player_debug") {
                PlaybackSyncDiagnosticsButton(api: model.api, settings: settings)
                Toggle("ui.settings.developer.beatnet_panel", isOn: $settings.beatNetDebugEnabled)
                Slider(
                    value: $settings.playerBackgroundBlur,
                    in: AppSettings.playerBackgroundBlurRange,
                    step: 5,
                    label: { Text("ui.settings.player_appearance.blur") }
                )
                Slider(
                    value: $settings.playerBackgroundSaturation,
                    in: AppSettings.playerBackgroundSaturationRange,
                    step: 0.05,
                    label: { Text("ui.settings.player_appearance.saturation") }
                )
            }

            Section {
                SettingsActionRow(
                    "ui.desktop.settings.show_onboarding_again",
                    button: "ui.desktop.settings.button.show"
                ) {
                    settings.hasCompletedOnboarding = false
                    model.ui.sheet = .onboarding
                }
                SettingsActionRow(
                    "ui.desktop.settings.refresh_all_content",
                    button: "ui.common.refresh"
                ) {
                    Task { await model.refreshAll() }
                }
                SettingsActionRow(
                    "ui.settings.storage.optimize_database".isEmpty ? "" : "ui.settings.storage.optimize_database",
                    subtitle: L10n.string("ui.settings.storage.optimize_database.subtitle"),
                    button: "ui.desktop.settings.button.optimize"
                ) {
                    model.downloads.optimizeStorageDatabase()
                }
                SettingsActionRow(
                    "ui.settings.storage.reset_cache_history",
                    subtitle: L10n.string("ui.settings.storage.reset_cache_history.subtitle"),
                    button: "ui.desktop.settings.button.reset"
                ) {
                    model.downloads.resetAutomaticCacheHistory()
                }
            } header: {
                Text("ui.desktop.settings.maintenance")
            }

            Section {
                // Signed in: the note and the logout action share one row.
                // Signed out: only the note remains, as the section footer.
                if model.library.isLoggedIn {
                    HStack(spacing: 12) {
                        SettingsNote("ui.desktop.settings.privacy.message")
                        Spacer(minLength: 0)
                        Button("ui.settings.account.logout", role: .destructive) {
                            model.logOut()
                            Task { await NeteaseWebCookieStore.clear() }
                        }
                    }
                }
            } header: {
                Text("ui.desktop.settings.privacy")
            } footer: {
                if !model.library.isLoggedIn {
                    SettingsNote("ui.desktop.settings.privacy.message")
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: settings.systemNowPlayingLyricsEnabled) { _, _ in
            model.player.applySystemNowPlayingLyricsPreference()
        }
        .onChange(of: settings.systemNowPlayingLyricsTitleFormat) { _, _ in
            model.player.applySystemNowPlayingLyricsPreference()
        }
        .onChange(of: settings.systemNowPlayingLyricsSubtitleFormat) { _, _ in
            model.player.applySystemNowPlayingLyricsPreference()
        }
    }
}
