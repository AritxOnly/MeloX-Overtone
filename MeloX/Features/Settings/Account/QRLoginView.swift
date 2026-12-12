import CoreImage.CIFilterBuiltins
import SwiftUI

struct QRLoginView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(NeteaseAPI.self) private var api
    #if os(macOS)
    @Environment(DesktopAppModel.self) private var model
    #endif
    @State private var attempt = 0
    @State private var image: CGImage?
    @State private var status: LocalizedStringKey = "ui.watch.qr.generating"
    @State private var canRetry = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Group {
                    if let image {
                        Image(decorative: image, scale: 1, orientation: .up)
                            .resizable()
                            .interpolation(.none)
                            .scaledToFit()
                            .padding(24)
                            .background(.white, in: .rect(cornerRadius: 20))
                            .accessibilityLabel("ui.watch.qr.accessibility")
                    } else if canRetry {
                        Image(systemName: "qrcode").font(.largeTitle).foregroundStyle(.secondary)
                    } else {
                        ProgressView()
                    }
                }
                .frame(width: 248, height: 248)
                Text(status).font(.headline)
                if canRetry {
                    Button("ui.watch.qr.regenerate") { attempt += 1 }
                        .buttonStyle(.borderedProminent)
                } else {
                    Text(instructions)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .task(id: attempt) { await signIn() }
    }

    private var instructions: LocalizedStringKey {
        #if os(macOS)
        "ui.desktop.login.qr_instructions"
        #else
        "ui.account.qr.instructions"
        #endif
    }

    private func signIn() async {
        image = nil
        canRetry = false
        status = "ui.watch.qr.generating"
        do {
            let challenge = try await api.loginQRCodeURL()
            try Task.checkCancellation()
            let filter = CIFilter.qrCodeGenerator()
            filter.message = Data(challenge.url.absoluteString.utf8)
            filter.correctionLevel = "M"
            guard let code = filter.outputImage,
                  let rendered = CIContext().createCGImage(code, from: code.extent) else {
                throw APIError.invalidResponse
            }
            image = rendered
            status = "ui.watch.qr.waiting_scan"
            while !Task.isCancelled {
                try await Task.sleep(for: .seconds(2))
                #if os(macOS)
                guard NSApp.isActive else { continue }
                #else
                guard UIApplication.shared.applicationState == .active else { continue }
                #endif
                let state = try await api.qrLoginStatus(key: challenge.key)
                try Task.checkCancellation()
                switch state {
                case .waiting: status = "ui.watch.qr.waiting_scan"
                case .scanned: status = "ui.account.qr.confirm"
                case .expired:
                    image = nil
                    status = "ui.account.qr.expired"
                    canRetry = true
                    return
                case .authorized(let cookie):
                    settings.cookie = cookie
                    #if os(macOS)
                    await model.accountCookieDidChange()
                    #endif
                    dismiss()
                    return
                }
            }
        } catch {
            guard !Task.isCancelled else { return }
            status = image == nil ? "ui.watch.qr.generation_failed" : "ui.watch.qr.status_check_failed"
            image = nil
            canRetry = true
        }
    }
}
