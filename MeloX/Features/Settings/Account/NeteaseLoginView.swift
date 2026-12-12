import SwiftUI
import WebKit

struct NeteaseLoginView: View {
    enum Method: String, Identifiable, CaseIterable {
        case sms, qr, web
        var id: Self { self }

        var searchTitle: String { L10n.string("ui.settings.login_method." + rawValue) }

        func matches(_ query: String) -> Bool {
            SettingsCatalog.matches(query, values: [searchTitle] + L10n.keywords("ui.settings.login_method." + rawValue + ".keywords"))
        }
    }
    @Environment(\.dismiss) private var dismiss
    @State private var method: Method
    @State private var sms = SMSLoginFields()

    init(initialMethod: Method = .sms) {
        _method = State(initialValue: initialMethod)
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("ui.account.login.method", selection: $method) {
                Text("ui.account.login.sms").tag(Method.sms)
                Text("ui.account.login.qr").tag(Method.qr)
                Text("ui.account.login.web").tag(Method.web)
            }
            .pickerStyle(.segmented)
            .padding()

            switch method {
            case .sms: SMSLoginView(fields: $sms)
            case .qr: QRLoginView()
            case .web: WebLoginView()
            }
        }
        .navigationTitle("ui.settings.account.login")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("ui.common.cancel", role: .cancel) { dismiss() }
            }
        }
    }
}

private struct WebLoginView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @State private var session = Session()
    @State private var attempt = 0
    @State private var loadFailed = false

    private struct Session {
        let store = WKWebsiteDataStore.nonPersistent()
        let page: WebPage

        init() {
            var config = WebPage.Configuration()
            config.websiteDataStore = store
            config.defaultNavigationPreferences.preferredContentMode = .desktop
            page = WebPage(configuration: config)
        }
    }

    var body: some View {
        WebView(session.page)
            .webViewBackForwardNavigationGestures(.enabled)
            .overlay(alignment: .top) {
                if session.page.isLoading {
                    ProgressView(value: session.page.estimatedProgress)
                } else if loadFailed {
                    Button("ui.common.reload") { attempt += 1 }
                        .buttonStyle(.borderedProminent)
                }
            }
            .task(id: attempt) {
                loadFailed = false
                do {
                    for try await _ in session.page.load(URL(string: "https://music.163.com/#/login")) {}
                } catch {
                    if !Task.isCancelled { loadFailed = true }
                }
            }
            .task {
                while !Task.isCancelled {
                    let cookies = await session.store.httpCookieStore.allCookies()
                    guard !Task.isCancelled else { return }
                    if let header = musicSessionHeader(from: cookies) {
                        settings.cookie = header
                        dismiss()
                        return
                    }
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }
}

// Clear cookies left by installations that used web sign-in before upgrading.
@MainActor
enum NeteaseWebCookieStore {
    private static let dataStore = WKWebsiteDataStore.default()

    static func clear() async {
        for cookie in await allCookies() where isNeteaseCookie(cookie) {
            await dataStore.httpCookieStore.deleteCookie(cookie)
        }
    }

    private static func allCookies() async -> [HTTPCookie] {
        await withCheckedContinuation { continuation in
            dataStore.httpCookieStore.getAllCookies { cookies in
                continuation.resume(returning: cookies)
            }
        }
    }

    private static func isNeteaseCookie(_ cookie: HTTPCookie) -> Bool {
        let domain = cookie.domain
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
        return domain == "163.com" || domain.hasSuffix(".163.com")
    }
}
