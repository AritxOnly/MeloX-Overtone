// macOS: swiftc MeloXShared/Account/NeteaseLoginSession.swift Tests/Account/NeteaseQRLoginChecks.swift -o /tmp/netease-qr-checks && /tmp/netease-qr-checks
import Foundation

// Standalone harness: the production implementation normally gets this from the app target.
enum L10n { static func string(_ key: String) -> String { key } }

private class QRFixture: URLProtocol, @unchecked Sendable {
    var issuesToken: Bool { true }
    var accountID: Int { 42 }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, url.scheme == "https", url.host == "music.163.com" else {
            preconditionFailure("Unexpected origin")
        }
        var headers = ["Content-Type": "application/json"]
        let json: [String: Any]
        switch url.path {
        case "/api/login/qrcode/unikey":
            precondition(request.httpMethod == "POST")
            precondition(form()["type"] == "1")
            headers["Set-Cookie"] = "sDeviceId=fixture-device; Path=/; Secure"
            json = ["code": 200, "unikey": "fixture-key"]
        case "/api/login/qrcode/client/login":
            let fields = form()
            precondition(fields["key"] == "fixture-key" && fields["type"] == "1")
            precondition(request.value(forHTTPHeaderField: "X-loginMethod") == "QrCode")
            precondition(request.value(forHTTPHeaderField: "Cookie")?.contains("sDeviceId=fixture-device") == true)
            let chain = request.value(forHTTPHeaderField: "x-login-chain-id")!
            if issuesToken { headers["Set-Cookie"] = "MUSIC_U=fixture-\(chain); Path=/; Secure; HttpOnly" }
            json = ["code": 803]
        case "/api/w/nuser/account/get":
            precondition(request.value(forHTTPHeaderField: "Cookie")?.contains("MUSIC_U=fixture-v1_fixture-device_") == true)
            json = ["code": 200, "account": ["id": accountID]]
        default: preconditionFailure("Unexpected route")
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: json))
        client?.urlProtocolDidFinishLoading(self)
    }

    private func form() -> [String: String] {
        let body: Data
        if let data = request.httpBody { body = data }
        else if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1024)
            while true {
                let n = stream.read(&buffer, maxLength: buffer.count)
                precondition(n >= 0)
                if n == 0 { break }
                data.append(contentsOf: buffer.prefix(n))
            }
            body = data
        } else { preconditionFailure("Missing form") }
        var components = URLComponents()
        components.percentEncodedQuery = String(decoding: body, as: UTF8.self)
        return Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }
    override func stopLoading() {}
}

private final class NoCookie: QRFixture, @unchecked Sendable { override var issuesToken: Bool { false } }
private final class InvalidAccount: QRFixture, @unchecked Sendable { override var accountID: Int { 0 } }

@main enum QRChecks {
    @MainActor static func main() async throws {
        for fixture in [QRFixture.self, NoCookie.self, InvalidAccount.self] {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [fixture]
            let session = NeteaseLoginSession(configuration: configuration)
            let qr = try await session.makeQR()
            let query = URLComponents(url: qr.url, resolvingAgainstBaseURL: false)!.queryItems!
            precondition(qr.url.path == "/st/platform/scanlogin")
            precondition(query.contains(URLQueryItem(name: "codekey", value: qr.key)))
            precondition(query.contains(URLQueryItem(name: "chainId", value: qr.chainID)))
            precondition(qr.chainID.hasPrefix("v1_fixture-device_web_login_"))
            do {
                guard case let .signedIn(cookie) = try await session.poll(qr) else { preconditionFailure() }
                precondition(fixture == QRFixture.self && cookie == "MUSIC_U=fixture-\(qr.chainID)")
            } catch NeteaseLoginSession.LoginError.noSession {
                precondition(fixture != QRFixture.self)
            }
        }
        print("QR login fixtures passed")
    }
}
