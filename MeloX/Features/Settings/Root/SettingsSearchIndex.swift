import SwiftUI

extension SettingsRoute {
    @ViewBuilder
    var destination: some View {
        switch self {
        case .general: GeneralSettingsView()
        case .homeLayout: HomeLayoutSettingsView()
        case .playback: PlaybackSettingsView()
        case .bluetoothDeviceMappings: BluetoothDeviceMappingsView()
        case .playerAppearance: PlayerAppearanceSettingsView()
        case .contentFeatures: ContentFeatureSettingsView()
        case .lyrics: LyricsSettingsView()
        case .systemPlayback: SystemPlaybackSettingsView()
        case .skylineLyrics: SkylineLyricsSettingsView()
        case .floatingLyrics: FloatingLyricsSettingsView()
        case .content: ContentSettingsView()
        case .storage: StorageManagementView()
        case .about: AboutView()
        case .developer: DeveloperSettingsView()
        }
    }
}

private enum SettingsSearchPage: Hashable {
    case root(SettingsRoute)
    case equalizer
    case autoMix
    case lyricsAppearance
    case lyricsContent
    case lyricsInteraction
    case lyricsAnimation
    case textPV
    case notification
    case liveActivity
    case downloads
    case releaseNotes
    case licenses
}

struct SettingsSearchResult: Identifiable, Hashable {
    fileprivate let page: SettingsSearchPage
    fileprivate let anchor: String?
    let title: String
    let path: [String]

    struct ID: Hashable {
        fileprivate let page: SettingsSearchPage
        fileprivate let anchor: String?
    }
    var id: ID { ID(page: page, anchor: anchor) }
}

struct SettingsSearchDestination: View {
    let result: SettingsSearchResult
    @Environment(AppReleaseNotesStore.self) private var releaseNotes

    var body: some View {
        ScrollViewReader { proxy in
            destination
                .onGeometryChange(for: Bool.self) { geometry in
                    geometry.size.height > 0
                } action: { hasLayout in
                    if hasLayout, let anchor = result.anchor {
                        proxy.scrollTo(anchor, anchor: .center)
                    }
                }
        }
    }

    @ViewBuilder
    private var destination: some View {
        switch result.page {
        case .root(let route): route.destination
        case .equalizer: EqualizerSettingsView()
        case .autoMix: AutoMixSettingsView()
        case .lyricsAppearance: LyricsAppearanceSettingsView()
        case .lyricsContent: LyricsContentSettingsView()
        case .lyricsInteraction: LyricsInteractionSettingsView()
        case .lyricsAnimation: LyricsAnimationSettingsView()
        case .textPV: TextPVSettingsView()
        case .notification: LyricsNotificationSettingsView()
        case .liveActivity: LyricsLiveActivitySettingsView()
        case .downloads: DownloadsView()
        case .releaseNotes:
            ReleaseNotesView(releaseNotes: releaseNotes.currentReleaseNotes, currentVersion: releaseNotes.currentVersion)
        case .licenses: ProjectLicensesView()
        }
    }
}

enum SettingsSearchIndex {
    private struct Field {
        let title: String
        let anchor: String
        let group: String?
        var keywords: [String] = []
    }

    static func results(
        matching searchText: String, settings: AppSettings, releaseNotes: AppReleaseNotes?
    ) -> [SettingsSearchResult] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        var matches: [(rank: Int, result: SettingsSearchResult)] = []

        func visit(
            _ page: SettingsSearchPage, title: String, path: [String],
            keywords: [String] = []
        ) {
            func append(_ title: String, _ path: [String], anchor: String?, keywords: [String]) {
                let rank: Int
                if title.localizedCaseInsensitiveCompare(query) == .orderedSame {
                    rank = 0
                } else if SettingsCatalog.matches(query, values: [title]) {
                    rank = 1
                } else if SettingsCatalog.matches(query, values: keywords) {
                    rank = 2
                } else if SettingsCatalog.matches(query, values: path + [title] + keywords) {
                    rank = 3
                } else {
                    return
                }

                matches.append((rank, SettingsSearchResult(
                    page: page, anchor: anchor, title: title, path: path
                )))
            }

            append(title, path, anchor: nil, keywords: keywords)
            let parent = path + [title]
            for field in fields(on: page, settings: settings, releaseNotes: releaseNotes) {
                var breadcrumb = parent
                if let group = field.group, group != title && group != field.title {
                    breadcrumb.append(group)
                }
                append(field.title, breadcrumb, anchor: field.anchor, keywords: field.keywords)
            }

            func child(_ page: SettingsSearchPage, _ key: String) {
                visit(page, title: L10n.string(key), path: parent)
            }
            switch page {
            case .root(.playback):
                child(.equalizer, "ui.settings.equalizer.title")
                child(.autoMix, "ui.settings.automix.title")
            case .root(.lyrics):
                child(.lyricsAppearance, "ui.settings.lyrics.appearance.title")
                child(.lyricsContent, "ui.settings.lyrics.content.title")
                child(.lyricsInteraction, "ui.settings.lyrics.interaction.title")
                child(.lyricsAnimation, "ui.settings.lyrics.animation.title")
            case .lyricsAppearance where settings.lyricsStyle == .textPV:
                child(.textPV, "ui.settings.text_pv.title")
            case .root(.systemPlayback):
                if settings.lyricsNotifications.isEnabled {
                    child(.notification, "ui.settings.lyrics_notification.settings")
                }
                if settings.lyricsLiveActivityEnabled {
                    child(.liveActivity, "ui.settings.live_activity.settings")
                }
            case .root(.storage) where AppFeatureAvailability.downloads:
                child(.downloads, "ui.settings.storage.downloads_cache")
            case .root(.about):
                child(.releaseNotes, "ui.about.release_notes")
                child(.licenses, "ui.about.licenses")
            default:
                break
            }
        }

        for section in SettingsCatalog.sections {
            for item in section.items {
                visit(.root(item.route), title: item.title, path: [section.title],
                      keywords: item.keywords + [item.subtitle])
            }
        }
        return matches.sorted { $0.rank < $1.rank }.map(\.result)
    }

    private static func optionTitles(for key: String) -> [String] {
        switch key {
        case "ui.settings.language.picker": AppLanguage.allCases.map(\.title)
        case "ui.settings.general.theme.picker": AppAppearance.allCases.map(\.title)
        case "ui.settings.playback.wifi_quality", "ui.settings.playback.cellular_quality", "ui.downloads.automatic_cache_quality":
            MusicQuality.allCases.map(\.title)
        case "ui.settings.playback.volume_control": PlayerVolumeControlMode.allCases.map(\.title)
        case "ui.settings.equalizer.preset": AudioEqualizerPreset.allCases.map(\.title)
        case "ui.settings.automix.transition_mode": AutoMixMode.allCases.map(\.title)
        case "ui.settings.player_appearance.background_style": PlayerBackgroundStyle.allCases.map(\.title)
        case "ui.settings.player_appearance.screen_awake": PlayerScreenAwakeMode.allCases.map(\.title)
        case "ui.settings.lyrics.appearance.style": LyricsStyle.allCases.map(\.title)
        case "ui.settings.lyrics.appearance.motion_preset": AppleMusicLyricsMotionPreset.allCases.map(\.title)
        case "ui.settings.lyrics.appearance.body_font_size": [L10n.string("ui.settings.lyrics.appearance.font_size")]
        case "ui.settings.lyrics.content.default_source": LyricSourcePreference.allCases.map(\.title)
        case "ui.recognition.source": SongRecognitionAudioSource.availableCases.map(\.title)
        default: []
        }
    }

    private static func fields(
        on page: SettingsSearchPage, settings: AppSettings, releaseNotes: AppReleaseNotes?
    ) -> [Field] {
        var fields: [Field] = []
        func add(_ keys: String..., group: String? = nil) {
            let groupTitle = group.map { L10n.string($0) }
            for key in keys {
                fields.append(Field(title: L10n.string(key), anchor: key, group: groupTitle, keywords: optionTitles(for: key)))
            }
        }

        switch page {
        case .root(.general):
            add("ui.settings.language.picker", group: "ui.settings.language.section")
            add(
                "ui.settings.general.theme.picker",
                "ui.settings.appearance.accent",
                "ui.settings.appearance.app_icon",
                group: "ui.settings.general.appearance.section"
            )
            add("ui.settings.general.clipboard_recognition", group: "ui.settings.general.clipboard.section")
            add("ui.settings.general.search_suggestions", group: "ui.navigation.search")
            add("ui.settings.general.cache_page_content")
            add("ui.sources.default", "ui.sources.import", group: "ui.sources.title")
            for source in MusicSourceLibrary.shared.packages {
                fields.append(Field(title: source.manifest.name, anchor: "plugin-" + source.id,
                                    group: L10n.string("ui.sources.title")))
            }
        case .root(.homeLayout):
            add("ui.settings.home_layout.reset")
            for section in settings.homeSectionOrder {
                fields.append(Field(title: section.title, anchor: "home-" + section.id,
                                    group: L10n.string("ui.settings.home_layout.sections")))
            }
            for action in settings.homeQuickActionOrder {
                fields.append(Field(title: action.title, anchor: "quick-" + action.id,
                                    group: L10n.string("ui.settings.home_layout.quick_actions")))
            }
        case .root(.playback):
            add(
                "ui.settings.playback.wifi_quality",
                "ui.settings.playback.cellular_quality",
                "ui.settings.playback.volume_control",
                group: "ui.settings.playback.section.playback"
            )
            add(
                "ui.settings.playback.start_heart_mode",
                "ui.settings.playback.remember_page",
                "ui.settings.playback.previous_restarts",
                group: "ui.settings.playback.section.behavior"
            )
        case .equalizer:
            add("ui.settings.equalizer.enabled", "ui.settings.equalizer.bands.section")
            add(
                "ui.settings.equalizer.preset",
                "ui.settings.equalizer.preamp",
                group: "ui.settings.equalizer.gain.section"
            )
        case .autoMix:
            add(
                "ui.settings.automix.enabled",
                "ui.settings.automix.transition_mode",
                group: "ui.settings.automix.section.mode"
            )
            if settings.autoMix.mode == .smart {
                add(
                    "ui.settings.automix.transition_length",
                    "ui.settings.automix.previous_end_position",
                    "ui.settings.automix.match_tempo",
                    "ui.settings.automix.skip_quiet_opening",
                    "ui.settings.automix.minimum_confidence",
                    "ui.settings.automix.analyze_streaming",
                    group: "ui.settings.automix.section.smart_analysis"
                )
            }
            if settings.autoMix.mode == .smart && settings.autoMix.tempoMatchingEnabled {
                add("ui.settings.automix.maximum_tempo_adjustment", group: "ui.settings.automix.section.smart_analysis")
            }
            if settings.autoMix.mode == .fixed || settings.autoMix.fallbackBehavior == .crossfade {
                add("ui.settings.automix.crossfade_duration", group: "ui.settings.playback.section.playback")
            }
            add(
                "ui.settings.automix.preload_lead_time",
                "ui.settings.automix.fade_curve",
                group: "ui.settings.playback.section.playback"
            )
            if settings.autoMix.mode == .smart {
                add("ui.settings.automix.analysis_unavailable", group: "ui.settings.automix.section.failure_strategy")
            }
        case .root(.bluetoothDeviceMappings):
            let devices = PlaybackAudioOutput.current.filter { $0.isBluetooth && !$0.id.isEmpty }
            let activeIDs = Set(devices.map(\.id))
            for device in devices {
                fields.append(Field(title: device.name, anchor: "device-" + device.id,
                                    group: L10n.string("ui.settings.bluetooth_devices.current")))
            }
            for (id, mapping) in settings.bluetoothDeviceMappings.sorted(by: { $0.value.name < $1.value.name })
                where !activeIDs.contains(id) {
                fields.append(Field(title: mapping.name, anchor: "device-" + id,
                                    group: L10n.string("ui.settings.bluetooth_devices.saved")))
            }
        case .root(.playerAppearance):
            add(
                "ui.settings.player_appearance.background_style",
                "ui.settings.player_appearance.saturation",
                "ui.settings.player_appearance.motion_artwork",
                "ui.settings.player_appearance.shrink_paused_artwork",
                group: "ui.settings.player_appearance.background.section"
            )
            if settings.playerBackgroundStyle != .blurredArtwork {
                add(
                    "ui.settings.player_appearance.motion_speed",
                    group: "ui.settings.player_appearance.background.section"
                )
            }
            if settings.playerBackgroundStyle == .flowingLight {
                add(
                    "ui.settings.player_appearance.beat_vignette",
                    group: "ui.settings.player_appearance.background.section"
                )
            }
            if settings.playerBackgroundStyle != .blurredArtwork && settings.playerBackgroundStyle != .flowingLight {
                add(
                    "ui.settings.player_appearance.audio_response",
                    group: "ui.settings.player_appearance.background.section"
                )
            }
            if settings.playerBackgroundStyle == .blurredArtwork {
                add("ui.settings.player_appearance.blur", group: "ui.settings.player_appearance.background.section")
            }
            add("ui.settings.player_appearance.screen_awake", group: "ui.settings.player_appearance.screen.section")
        case .root(.contentFeatures):
            add("ui.settings.background_mix.always.title", group: "ui.settings.background_mix.title")
        case .lyricsAppearance:
            let appleMusic = settings.lyricsStyle == .appleMusic
            let customMotion = appleMusic && settings.appleMusicLyrics.motionPreset == .custom
            add("ui.settings.lyrics.appearance.style", group: "ui.settings.lyrics.appearance.section.style")
            if appleMusic {
                add("ui.settings.lyrics.appearance.melisma", "ui.settings.lyrics.appearance.motion_preset", group: "ui.settings.lyrics.appearance.section.style")
            }
            if settings.appleMusicLyrics.usesAppleMusic26Motion && appleMusic {
                add(
                    "ui.settings.lyrics.appearance.body_font_size",
                    "ui.settings.lyrics.appearance.font_weight",
                    group: "ui.settings.lyrics.appearance.section.typography"
                )
            }
            if !(settings.appleMusicLyrics.usesAppleMusic26Motion && appleMusic) {
                add(
                    "ui.settings.lyrics.appearance.font_size",
                    "ui.settings.lyrics.appearance.font_weight",
                    group: "ui.settings.lyrics.appearance.section.typography"
                )
            }
            if appleMusic {
                add(
                    "ui.settings.lyrics.appearance.intro_interlude",
                    group: "ui.settings.lyrics.appearance.section.apple_music_layout"
                )
            }
            if appleMusic && settings.lyricsInterlude.mode == .automatic {
                add(
                    "ui.settings.lyrics.appearance.minimum_lrc_gap",
                    group: "ui.settings.lyrics.appearance.section.apple_music_layout"
                )
            }
            if customMotion {
                add(
                    "ui.settings.lyrics.appearance.current_line_scale",
                    "ui.settings.lyrics.appearance.line_spacing",
                    "ui.settings.lyrics.appearance.focus_vertical_position",
                    group: "ui.settings.lyrics.appearance.section.apple_music_layout"
                )
            }
            if appleMusic && !customMotion {
                add(
                    "ui.settings.lyrics.appearance.unfocused_scale",
                    "ui.settings.lyrics.appearance.line_spacing",
                    "ui.settings.lyrics.appearance.paragraph_spacing",
                    "ui.settings.lyrics.appearance.first_line_position",
                    "ui.settings.lyrics.appearance.focus_vertical_position",
                    group: "ui.settings.lyrics.appearance.section.apple_music_layout"
                )
            }
            if customMotion {
                add(
                    "ui.settings.lyrics.appearance.base_blur",
                    "ui.settings.lyrics.appearance.distance_blur_scale",
                    "ui.settings.lyrics.appearance.hidden_ui_blur_scale",
                    "ui.settings.lyrics.appearance.unfocused_dimming",
                    group: "ui.settings.lyrics.appearance.section.apple_music_focus"
                )
            }
            if appleMusic && !customMotion {
                add(
                    "ui.settings.lyrics.appearance.unfocused_blur",
                    "ui.settings.lyrics.appearance.maximum_blur",
                    "ui.settings.lyrics.appearance.unfocused_text",
                    "ui.settings.lyrics.appearance.upcoming_text",
                    group: "ui.settings.lyrics.appearance.section.apple_music_focus"
                )
            }
            if appleMusic && settings.appleMusicLyrics.usesAppleMusic26Motion {
                add(
                    "ui.settings.lyrics.appearance.clear_blur_browsing",
                    group: "ui.settings.lyrics.appearance.section.apple_music_focus"
                )
            }
            if appleMusic && !settings.appleMusicLyrics.usesAppleMusic26Motion {
                add(
                    "ui.settings.lyrics.appearance.uniform_dimming_browsing",
                    group: "ui.settings.lyrics.appearance.section.apple_music_focus"
                )
            }
        case .textPV:
            add("ui.settings.text_pv.style", group: "ui.settings.text_pv.template.section")
            add(
                "ui.settings.text_pv.intensity",
                "ui.settings.text_pv.speed",
                group: "ui.settings.text_pv.playback.section"
            )
            add("ui.settings.text_pv.reset")
        case .lyricsContent:
            let wordByWord = settings.lyricsWordByWord || settings.lyricsPseudoWordByWord
            let appleMusic26 = settings.lyricsStyle == .appleMusic && settings.appleMusicLyrics.usesAppleMusic26Motion
            let customLyricsMotion = settings.lyricsStyle == .appleMusic && !settings.appleMusicLyrics.usesAppleMusic26Motion
            add(
                "ui.settings.lyrics.content.show_romanization",
                "ui.settings.lyrics.content.show_translation",
                group: "ui.settings.lyrics.content.section.translation_pronunciation"
            )
            if customLyricsMotion && settings.lyricsRomanizationEnabled {
                add(
                    "ui.settings.lyrics.content.romanization_display_range",
                    group: "ui.settings.lyrics.content.section.translation_pronunciation"
                )
            }
            if customLyricsMotion && settings.lyricsTranslationEnabled {
                add(
                    "ui.settings.lyrics.content.translation_display_range",
                    group: "ui.settings.lyrics.content.section.translation_pronunciation"
                )
            }
            if customLyricsMotion && settings.lyricsRomanizationEnabled {
                add(
                    "ui.settings.lyrics.content.romanization_size",
                    "ui.settings.lyrics.content.romanization_brightness",
                    group: "ui.settings.lyrics.content.section.romanization_style"
                )
            }
            if customLyricsMotion && settings.lyricsTranslationEnabled {
                add(
                    "ui.settings.lyrics.content.translation_size",
                    "ui.settings.lyrics.content.translation_brightness",
                    group: "ui.settings.lyrics.content.section.translation_style"
                )
            }
            add(
                "ui.settings.lyrics.content.default_source",
                "ui.settings.lyrics.content.amll_source",
                "ui.settings.lyrics.content.qq_source",
                group: "ui.settings.lyrics.content.section.source"
            )
            add("ui.settings.lyrics.content.duet_layout", group: "ui.settings.lyrics.content.section.performer_layout")
            add(
                "ui.settings.lyrics.content.official_word_by_word",
                "ui.settings.lyrics.content.pseudo_word_by_word",
                group: "ui.settings.lyrics.content.section.word_by_word"
            )
            if wordByWord && appleMusic26 {
                add(
                    "ui.settings.lyrics.content.highlight_gradient",
                    "ui.settings.lyrics.content.syllable_lift",
                    "ui.settings.lyrics.content.glow_radius",
                    "ui.settings.lyrics.content.long_tone_maximum_emphasis",
                    "ui.settings.lyrics.content.netease_yrc_long_tone_threshold",
                    group: "ui.settings.lyrics.content.section.apple_music_word_by_word"
                )
            }
            if wordByWord && !appleMusic26 {
                add(
                    "ui.settings.lyrics.content.lift_mode",
                    "ui.settings.lyrics.content.highlight_gradient_width",
                    "ui.settings.lyrics.content.gradient_reduction",
                    group: "ui.settings.lyrics.content.section.highlight"
                )
            }
            if wordByWord && !appleMusic26 {
                add(
                    "ui.settings.lyrics.content.long_tone_detection",
                    "ui.settings.lyrics.content.long_tone_threshold",
                    "ui.settings.lyrics.content.long_tone_expansion",
                    "ui.settings.lyrics.content.glow_effect",
                    group: "ui.settings.lyrics.content.section.long_tone_glow"
                )
            }
            if wordByWord && !appleMusic26 && settings.lyricsGlowEnabled {
                add(
                    "ui.settings.lyrics.content.glow_long_tones_only",
                    "ui.settings.lyrics.content.glow_intensity",
                    group: "ui.settings.lyrics.content.section.long_tone_glow"
                )
            }
            add("ui.custom_lyrics.add", group: "ui.lyrics.source.custom")
            for source in settings.customLyrics.sources {
                fields.append(Field(title: source.name, anchor: "lyrics-source-" + source.id.uuidString,
                                    group: L10n.string("ui.lyrics.source.custom")))
            }
        case .lyricsInteraction:
            add(
                "ui.settings.lyrics.interaction.tap_to_seek",
                "ui.settings.lyrics.interaction.auto_follow",
                group: "ui.settings.lyrics.interaction.section.browse_seek"
            )
            if settings.lyricsStyle == .appleMusic {
                add(
                    "ui.settings.lyrics.interaction.long_press_share",
                    group: "ui.settings.lyrics.interaction.section.browse_seek"
                )
            }
            if settings.lyricsAutoFollow {
                add(
                    "ui.settings.lyrics.interaction.follow_delay",
                    group: "ui.settings.lyrics.interaction.section.browse_seek"
                )
            }
            add(
                "ui.settings.lyrics.interaction.advance_time",
                "ui.settings.lyrics.interaction.advance_word_by_word",
                group: "ui.settings.lyrics.interaction.section.sync"
            )
            if settings.lyricsStyle == .appleMusic {
                add(
                    "ui.settings.lyrics.interaction.controls_auto_hide",
                    "ui.settings.lyrics.interaction.scroll_hide_threshold",
                    group: "ui.settings.lyrics.interaction.section.apple_music_interface"
                )
            }
        case .lyricsAnimation:
            let appleMusic = settings.lyricsStyle == .appleMusic
            let customMotion = appleMusic && settings.appleMusicLyrics.motionPreset == .custom
            add("ui.settings.lyrics.animation.refresh_rate", group: "ui.settings.lyrics.animation.section.performance")
            if customMotion {
                add(
                    "ui.settings.lyrics.animation.base_cascade_delay",
                    "ui.settings.lyrics.animation.cascade_increment",
                    "ui.settings.lyrics.animation.following_delay",
                    "ui.settings.lyrics.animation.catch_up_ratio",
                    "ui.settings.lyrics.animation.chase_speed_gradient",
                    "ui.settings.lyrics.animation.settle_duration",
                    "ui.settings.lyrics.animation.snap_threshold",
                    group: "ui.settings.lyrics.animation.section.movement"
                )
            }
            if customMotion {
                add(
                    "ui.settings.lyrics.animation.enable_movement_bounce",
                    "ui.settings.lyrics.animation.enable_scale_bounce",
                    "ui.settings.lyrics.animation.focus_color_lead",
                    group: "ui.settings.lyrics.animation.section.bounce_focus"
                )
            }
            if customMotion && settings.lyricsFocusCascadeBounceEnabled {
                add(
                    "ui.settings.lyrics.animation.maximum_bounce",
                    "ui.settings.lyrics.animation.bounce_gradient",
                    group: "ui.settings.lyrics.animation.section.bounce_focus"
                )
            }
            if customMotion && settings.lyricsFocusScaleBounceEnabled {
                add(
                    "ui.settings.lyrics.animation.scale_bounce_duration",
                    "ui.settings.lyrics.animation.scale_bounce_elasticity",
                    group: "ui.settings.lyrics.animation.section.bounce_focus"
                )
            }
            if appleMusic && !customMotion {
                add(
                    "ui.settings.lyrics.animation.forward_line_delay",
                    "ui.settings.lyrics.animation.reverse_line_delay",
                    "ui.settings.lyrics.animation.line_change_spring",
                    "ui.settings.lyrics.animation.precise_word_line",
                    group: "ui.settings.lyrics.animation.section.apple_music_parameters"
                )
            }
        case .root(.systemPlayback):
            add("ui.settings.system_lyrics.enabled", group: "ui.settings.system_lyrics.now_playing.section")
            if settings.systemNowPlayingLyricsEnabled {
                add(
                    "ui.settings.system_lyrics.title_format",
                    "ui.settings.system_lyrics.subtitle_format",
                    group: "ui.settings.system_lyrics.now_playing.section"
                )
            }
            add("ui.settings.lyrics_notification.title", group: "ui.settings.lyrics_notification.title")
            add("ui.settings.live_activity.enabled_experimental", group: "ui.settings.live_activity.section")
        case .notification:
            add(
                "ui.settings.system_lyrics.title_format",
                "ui.settings.lyrics_notification.show_subtitle",
                "ui.settings.lyrics_notification.show_artwork",
                "ui.settings.lyrics_notification.body_content",
                "ui.settings.lyrics_notification.fallback_song_info",
                group: "ui.settings.lyrics_notification.content.section"
            )
            if settings.lyricsNotifications.showsSubtitle {
                add(
                    "ui.settings.system_lyrics.subtitle_format",
                    group: "ui.settings.lyrics_notification.content.section"
                )
            }
            add(
                "ui.settings.lyrics_notification.show_foreground",
                "ui.settings.lyrics_notification.show_background",
                group: "ui.settings.lyrics_notification.scene.section"
            )
            add(
                "ui.settings.lyrics_notification.dismiss_on_pause",
                group: "ui.settings.lyrics_notification.behavior.section"
            )
            add("ui.settings.lyrics_notification.send_test")
        case .liveActivity:
            add(
                "ui.settings.system_lyrics.title_format",
                "ui.settings.system_lyrics.subtitle_format",
                "ui.settings.live_activity.compact_format",
                group: "ui.settings.lyrics_format.section"
            )
            add(
                "ui.settings.live_activity.show_artwork",
                "ui.settings.live_activity.text_size",
                "ui.settings.live_activity.auto_scroll",
                group: "ui.settings.live_activity.compact.section"
            )
            if settings.lyricsLiveActivityScrollsCompactText {
                add(
                    "ui.settings.live_activity.scroll_speed",
                    "ui.settings.live_activity.start_pause",
                    group: "ui.settings.live_activity.compact.section"
                )
            }
            add(
                "ui.settings.live_activity.show_next",
                "ui.settings.live_activity.show_progress",
                group: "ui.settings.live_activity.expanded.section"
            )
        case .root(.skylineLyrics):
            add("ui.settings.skyline.keep_screen_awake", "ui.settings.skyline.reset")
            add(
                "ui.settings.skyline.current_font_size",
                "ui.settings.skyline.maximum_word_scale",
                "ui.settings.skyline.center_width",
                group: "ui.settings.skyline.section.current_lyric"
            )
            add(
                "ui.settings.skyline.next_font_size",
                "ui.settings.skyline.next_brightness",
                "ui.settings.skyline.center_spacing",
                group: "ui.settings.skyline.section.next_lyric"
            )
            add(
                "ui.settings.skyline.ambient_font_size",
                "ui.settings.skyline.maximum_characters_per_group",
                "ui.settings.skyline.visible_text_limit",
                "ui.settings.skyline.ambient_brightness",
                "ui.settings.skyline.ambient_blur",
                group: "ui.settings.skyline.section.ambient_lyrics"
            )
            add(
                "ui.settings.skyline.maximum_tilt",
                "ui.settings.skyline.drift_amount",
                group: "ui.settings.skyline.section.ambient_motion"
            )
        case .root(.floatingLyrics):
            add(
                "ui.settings.floating_lyrics.show_translation",
                "ui.settings.floating_lyrics.show_next",
                "ui.settings.floating_lyrics.text_size",
                group: "ui.common.display"
            )
        case .root(.content):
            add(
                "ui.settings.content.album_region",
                "ui.settings.content.show_play_count",
                group: "ui.settings.content.section.discovery"
            )
            add(
                "ui.recognition.source",
                "ui.settings.content.recognition_duration",
                group: "ui.settings.content.section.recognition"
            )
        case .downloads:
            add("ui.downloads.automatic_cache", group: "ui.downloads.section.automatic_cache")
            if settings.automaticallyCachesFrequentlyPlayedSongs {
                add("ui.downloads.trigger_count", "ui.downloads.automatic_cache_quality", group: "ui.downloads.section.automatic_cache")
            }
        case .root(.storage):
            add(
                "ui.settings.storage.network_cache",
                "ui.settings.storage.temporary_files",
                "ui.settings.storage.database",
                group: "ui.settings.storage.section.items"
            )
            add(
                "ui.settings.storage.clear_all_caches",
                "ui.settings.storage.clear_network_cache",
                "ui.settings.storage.clear_temporary_files",
                group: "ui.settings.storage.section.cache_cleanup"
            )
            if AppFeatureAvailability.downloads {
                add(
                    "ui.settings.storage.repair_downloads",
                    "ui.settings.storage.reset_cache_history",
                    group: "ui.settings.storage.section.maintenance"
                )
            }
            add("ui.settings.storage.optimize_database", group: "ui.settings.storage.section.maintenance")
            if AppFeatureAvailability.downloads {
                add("ui.settings.storage.delete_all_downloads", group: "ui.settings.storage.section.destructive")
            }
        case .root(.about):
            fields.append(Field(title: L10n.string("ui.about.version"), anchor: "about-identity", group: nil,
                                keywords: [L10n.string("ui.about.build"), Bundle.main.appReleaseVersion, Bundle.main.appBuildNumber]))
            fields.append(Field(title: L10n.string("ui.about.melox.section"), anchor: "about-attribution", group: nil,
                                keywords: ["MeloX", "Overtone", "AritxOnly", L10n.string("ui.about.description")]))
            fields.append(Field(title: "洛汐聚合体 · youshen2", anchor: "upstream-author", group: L10n.string("ui.about.upstream_author")))
            fields.append(Field(title: L10n.string("ui.about.overtone_website"), anchor: "ui.about.overtone_website",
                                group: L10n.string("ui.about.community.section"), keywords: ["www.aritxonly.top/overtone"]))
            add("ui.about.disclaimer.section")
            add("ui.about.check_updates_on_launch", "ui.about.check_updates", group: "ui.about.updates.section")
        case .root(.developer):
            add("ui.sync.title", group: "ui.settings.developer.debug.section")
            add("ui.settings.developer.beatnet_panel", group: "ui.settings.developer.debug.section")
        case .releaseNotes:
            for (index, text) in ReleaseNotesView.visibleEntries(in: releaseNotes).enumerated() {
                fields.append(Field(title: text, anchor: "release-note-" + String(index),
                                    group: L10n.string("ui.release_notes.section.changes")))
            }
            add("ui.release_notes.reset.action", group: "ui.release_notes.section.tuning")
        case .licenses:
            for document in LegalDocument.allCases {
                fields.append(Field(title: document.projectTitle, anchor: document.id,
                                    group: L10n.string("ui.legal.section.licenses"), keywords: [document.licenseName, document.title]))
            }
        case .root(.lyrics):
            break
        }
        return fields
    }
}
