package fr.armandmgt.velo.main

import android.os.Bundle
import android.view.View
import androidx.activity.enableEdgeToEdge
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.util.applyDefaultImeWindowInsets
import fr.armandmgt.velo.BuildConfig
import fr.armandmgt.velo.R
import fr.armandmgt.velo.VeloApplication

/**
 * Unauthenticated root. Mirrors the iOS shell's `unauthenticatedNavigator`:
 * a single Hotwire fragment that starts at `/session/new`. When the
 * `bridge--authentication` controller (mounted by the Rails layout's
 * `sessions/_meta` partial for authenticated users) fires its "connect"
 * message, the [fr.armandmgt.velo.bridge.AuthenticationComponent] swaps in
 * [MainActivity] and finishes this one.
 */
class LoginActivity : HotwireActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_login)
        findViewById<View>(R.id.login_nav_host).applyDefaultImeWindowInsets()

        // A stored token goes straight to the tabs; a fresh sign-in (or an
        // upgrader whose webview cookie was still valid) lands here once the
        // AuthenticationComponent has exchanged the cookie.
        observeAuthState(
            (application as VeloApplication).authSession,
            signedOut = AuthDestination.Stay,
            signedIn = AuthDestination.Tabs,
        )
    }

    override fun navigatorConfigurations() = listOf(
        NavigatorConfiguration(
            name = "unauthenticated",
            startLocation = "${BuildConfig.BASE_URL}/session/new",
            navigatorHostId = R.id.login_nav_host
        )
    )
}
