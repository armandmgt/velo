import HotwireNative
import UIKit

/// Mounted by `sessions/_meta` whenever the Rails layout is rendered for an
/// authenticated user. While signed out, its "connect" message is the shell's
/// signal that the webview is past the auth wall: swap the cookie for a bearer
/// token, which switches the scene to the tabs.
final class AuthenticationComponent: BridgeComponent {
    override class var name: String { "authentication" }

    override func onReceive(message: Message) {
        guard message.event == "connect" else { return }
        Task { @MainActor in
            let auth = AuthSession.shared
            guard auth.state == .signedOut else { return }
            await auth.signIn()
        }
    }
}
