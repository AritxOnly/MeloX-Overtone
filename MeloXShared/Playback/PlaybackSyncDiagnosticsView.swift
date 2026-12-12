import SwiftUI

struct PlaybackSyncDiagnosticsButton: View {
    let api: NeteaseAPI
    let settings: AppSettings
    @State private var presented = false

    var body: some View {
        Button("ui.sync.title") { presented = true }
            .sheet(isPresented: $presented) {
                PlaybackSyncDiagnosticsView(api: api, settings: settings)
                    .id(settings.cookie)
            }
    }
}

private struct PlaybackSyncDiagnosticsView: View {
    @Environment(\.dismiss) private var dismiss
    let api: NeteaseAPI
    let settings: AppSettings
    @State private var reading = false
    @State private var confirmingClear = false

    private var observation: PlaybackSyncObservation { api.playbackObservation }
    private var window: PlaybackSyncObservation.Window? { observation.current(cookie: settings.cookie) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("ui.sync.instructions")
                    if let window {
                        LabeledContent("ui.sync.since", value: window.started.formatted())
                    }
                    if settings.cookie.isEmpty {
                        Text("ui.error.api.login_required")
                    } else {
                        Button(window == nil ? LocalizedStringKey("ui.sync.begin") : "ui.sync.refresh") {
                            reading = true
                        }
                        .disabled(reading)
                    }
                    if reading { ProgressView() }
                }
                if let window {
                    Section("ui.sync.local") {
                        LabeledContent("ui.sync.starts", value: "\(window.acceptedStarts) / \(window.starts)")
                        LabeledContent("ui.sync.durations", value: "\(window.acceptedDurations) / \(window.durations)")
                        LabeledContent("ui.sync.seconds", value: L10n.integer(window.acceptedSeconds))
                        LabeledContent("ui.sync.failures", value: L10n.integer(window.failed))
                        if let lastFailure = window.lastFailure { Text(lastFailure) }
                        LabeledContent("ui.sync.unresolved", value: L10n.integer(window.unresolved))
                    }
                    Section("ui.sync.remote") {
                        LabeledContent("ui.sync.baseline", value: raw(window.baseline))
                        LabeledContent("ui.sync.latest", value: raw(window.latest))
                        if let latest = window.latest {
                            LabeledContent("ui.sync.checked", value: latest.date.formatted())
                        }
                        if let baseline = window.baseline, let latest = window.latest,
                           latest.date > baseline.date {
                            let delta = latest.total - baseline.total
                            LabeledContent("ui.sync.delta", value: String(delta))
                            LabeledContent("ui.sync.at_read", value: L10n.integer(window.secondsAtLatestRead))
                            if window.secondsAtLatestRead > 0 && delta == 0 {
                                Text("ui.sync.no_growth")
                            }
                        }
                        if let error = window.readError {
                            Text(L10n.format("ui.sync.read_error", error))
                        }
                        Text("ui.sync.interpretation").font(.footnote).foregroundStyle(.secondary)
                    }
                    Button("ui.sync.clear", role: .destructive) { confirmingClear = true }
                        .disabled(reading)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("ui.sync.title")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("ui.common.done") { dismiss() }
                }
            }
            .confirmationDialog("ui.sync.clear", isPresented: $confirmingClear) {
                Button("ui.sync.clear", role: .destructive) {
                    if let window { observation.clear(id: window.id) }
                }
            }
            .task(id: reading) {
                if reading { await readTotal() }
            }
        }
        #if os(macOS)
        .frame(minWidth: 500, minHeight: 470)
        #endif
    }

    private func raw(_ sample: PlaybackSyncObservation.Sample?) -> String {
        sample.map { String($0.total) } ?? L10n.string("ui.sync.unavailable")
    }

    @MainActor
    private func readTotal() async {
        let cookie = settings.cookie
        let id = window?.id
        defer { reading = false }
        var sample: PlaybackSyncObservation.Sample?
        var failure: String?
        do {
            let total = try await api.listeningFootprintTotal()
            sample = .init(date: Date(), total: total)
        } catch {
            failure = error.localizedDescription
        }
        guard !Task.isCancelled, cookie == settings.cookie, window?.id == id else { return }
        if let id {
            observation.refresh(id: id, sample: sample, error: failure)
        } else {
            observation.begin(cookie: cookie, baseline: sample, error: failure)
        }
    }
}
