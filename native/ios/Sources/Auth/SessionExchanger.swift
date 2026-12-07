import Foundation

/// `GET /session.json`: the bearer token for the signed-in webview session.
struct SessionExchangeResponse: Decodable {
    let token: String
}

enum ExchangeResult: Equatable {
    case token(String)
    /// No webview cookie, or the server refused it: the user must sign in again.
    case cookieRejected
    /// The server answered 426: this build is too old.
    case upgradeRequired
    /// Network or server trouble. Says nothing about the session.
    case failed
}

/// Swaps the webview cookie for a bearer token. Single-flight: concurrent callers
/// share one request. A caller whose `staleToken` no longer matches the stored
/// one (someone else already exchanged) takes the stored token without calling
/// the server.
///
/// `session` must not attach a bearer token: the endpoint refuses bearer callers.
actor SessionExchanger {
    private let baseURL: URL
    private let session: URLSession
    private let cookies: CookieSource
    private let store: TokenStore
    private let userAgent: String
    private var inFlight: Task<ExchangeResult, Never>?

    init(baseURL: URL, session: URLSession, cookies: CookieSource, store: TokenStore, userAgent: String) {
        self.baseURL = baseURL
        self.session = session
        self.cookies = cookies
        self.store = store
        self.userAgent = userAgent
    }

    func exchange(staleToken: String?) async -> ExchangeResult {
        if let current = store.read(), current != staleToken { return .token(current) }
        if let inFlight { return await inFlight.value }

        let task = Task { await performExchange() }
        inFlight = task
        let result = await task.value
        inFlight = nil
        return result
    }

    private func performExchange() async -> ExchangeResult {
        let url = baseURL.appending(path: "session.json")
        guard let cookie = await cookies.cookieHeader(for: url) else { return .cookieRejected }

        var request = URLRequest(url: url)
        request.setValue(cookie, forHTTPHeaderField: "Cookie")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.httpShouldHandleCookies = false

        guard let (data, response) = try? await session.data(for: request),
              let status = (response as? HTTPURLResponse)?.statusCode else { return .failed }
        switch status {
        case 200:
            guard let token = try? JSONDecoder().decode(SessionExchangeResponse.self, from: data).token else {
                return .failed
            }
            store.write(token)
            return .token(token)
        case 401: return .cookieRejected
        case 426: return .upgradeRequired
        default: return .failed
        }
    }
}
