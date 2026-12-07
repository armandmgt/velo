import HotwireNative
import SwiftUI
import UIKit

/// The window root follows `AuthSession.state`: the tabs when signed in, the
/// unauthenticated navigator (start location `/session/new`) when signed out,
/// the update screen on a 426. A stored token opens straight on the tabs.
/// Without one, the sign-in page's `bridge--authentication` connect message
/// (`AuthenticationComponent`) exchanges the webview cookie for a token, which
/// signs in. A still-valid cookie redirects `/session/new` straight there, so
/// cookie-only installs migrate silently. On logout, the path configuration
/// marks `/session/new` with `is_after_sign_out_path: true`; intercepting that
/// proposal signs out locally.
class SceneDelegate: UIResponder, UIWindowSceneDelegate, NavigatorDelegate {
    var window: UIWindow?

    private lazy var unauthenticatedNavigator = Navigator(
        configuration: .init(
            name: "unauthenticated",
            startLocation: AppConfig.baseURL.appendingPathComponent("session/new")
        ),
        delegate: self
    )

    private var tabs: AppTabsController?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        window = UIWindow(windowScene: windowScene)
        let auth = AuthSession.shared
        auth.onStateChange = { [weak self] in self?.show($0) }
        show(auth.state)
        window?.makeKeyAndVisible()
    }

    // MARK: NavigatorDelegate

    func handle(proposal: VisitProposal, from navigator: Navigator) -> ProposalResult {
        // File exports (e.g. GPX) are served as attachments WKWebView can't
        // render. Download them natively — reusing the webview's session
        // cookies — and offer a share sheet instead of pushing a doomed visit.
        if proposal.url.pathExtension == "gpx" {
            FileDownloader.download(from: proposal.url, presentingFrom: navigator)
            return .reject
        }

        // The sign-out path-property only signals an *authenticated* webview
        // bouncing back to the login screen. The unauthenticated navigator's
        // own initial route to /session/new also carries this property —
        // accepting it there is required, otherwise nothing renders.
        let isSignOut = proposal.properties["is_after_sign_out_path"] as? Bool == true
        let fromTabBar = navigator !== unauthenticatedNavigator
        if isSignOut && fromTabBar {
            Task { await AuthSession.shared.signOutLocally() }
            return .reject
        }

        // Cross-tab routing. Each bottom tab owns a section of the app, but by
        // default a tapped link pushes onto whatever tab's stack it came from —
        // so an activity opened from the dashboard feed would land in the
        // dashboard stack, duplicating what the Activités tab owns. The server's
        // path-configuration tags each section with the tab that owns it; when a
        // proposal names a *different* tab than the one showing, switch to it and
        // route there, then reject so the originating navigator doesn't also
        // push it. Modals present over the current tab, so they're left alone.
        if fromTabBar,
           proposal.properties["context"] as? String != "modal",
           let tabs,
           let tab = (proposal.properties["tab"] as? String).flatMap(AppTab.init(rawValue:)),
           tab != tabs.model.selection {
            tabs.route(proposal.url, inTab: tab)
            return .reject
        }

        return .accept
    }

    /// The review modal is terminal by design, which would trap a rider whose
    /// page can't load — and a ride ends where signal is worst. On a failed visit,
    /// hand back the Fermer we otherwise withhold.
    func visitableDidFailRequest(_ visitable: Visitable, error: HotwireNativeError, retryHandler: RetryBlock?) {
        let viewController = visitable.visitableViewController
        if let modal = viewController.navigationController,
           modal.isModalInPresentation,
           visitable.initialVisitableURL.path == "/activities/new" {
            modal.isModalInPresentation = false
            viewController.navigationItem.leftBarButtonItem = UIBarButtonItem(
                title: "Fermer",
                primaryAction: UIAction { [weak modal] _ in
                    modal?.presentingViewController?.dismiss(animated: true)
                }
            )
        }

        if let errorPresenter = visitable as? ErrorPresenter {
            errorPresenter.presentError(error, retryHandler: retryHandler)
        }
    }

    // MARK: Auth transitions

    private func show(_ state: AuthState) {
        switch state {
        case .signedIn:
            guard !(window?.rootViewController is AppTabsController) else { return }
            let tabs = AppTabsController(navigatorDelegate: self)
            self.tabs = tabs
            window?.rootViewController = tabs
        case .signedOut:
            tabs = nil
            window?.rootViewController = unauthenticatedNavigator.rootViewController
            if unauthenticatedNavigator.rootViewController.viewControllers.isEmpty {
                unauthenticatedNavigator.start()
            } else {
                unauthenticatedNavigator.rootViewController.popToRootViewController(animated: false)
                unauthenticatedNavigator.reload()
            }
        case .updateRequired:
            tabs = nil
            window?.rootViewController = UIHostingController(rootView: UpdateRequiredView())
        }
    }
}
