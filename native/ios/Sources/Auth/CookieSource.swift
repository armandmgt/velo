import Foundation
import WebKit

/// The webview's cookie jar, behind a protocol so tests can fake it.
protocol CookieSource: Sendable {
    /// The `Cookie` header value the webview would send to `url`, if any.
    func cookieHeader(for url: URL) async -> String?

    /// Drops every webview cookie, persisted ones included.
    func clear() async
}

struct WebViewCookieSource: CookieSource {
    func cookieHeader(for url: URL) async -> String? {
        await withCheckedContinuation { continuation in
            WebSessionCookies.headerFields(for: url) { fields in
                continuation.resume(returning: fields["Cookie"].flatMap { $0.isEmpty ? nil : $0 })
            }
        }
    }

    @MainActor
    func clear() async {
        await WKWebsiteDataStore.default().removeData(
            ofTypes: [WKWebsiteDataTypeCookies],
            modifiedSince: .distantPast
        )
    }
}
