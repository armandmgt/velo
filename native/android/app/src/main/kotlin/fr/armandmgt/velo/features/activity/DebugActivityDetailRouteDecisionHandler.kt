package fr.armandmgt.velo.features.activity

import android.content.Context
import android.net.Uri
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.routing.Router

/**
 * Debug builds only: maps `/activities/:id` to the native detail screen when
 * [DebugSwitches.nativeActivityDetail] is on. The served path configuration
 * never wires the route (#39); release builds do not register this handler.
 *
 * Enable it with
 * `adb shell run-as fr.armandmgt.velo sh -c 'mkdir -p shared_prefs && echo "<map><boolean name=\"native_activity_detail\" value=\"true\"/></map>" > shared_prefs/debug_switches.xml'`
 * and restart the app.
 */
class DebugActivityDetailRouteDecisionHandler(private val context: Context) : Router.RouteDecisionHandler {
    override val name = "debug-native-activity-detail"

    override fun matches(location: String, configuration: NavigatorConfiguration): Boolean =
        DebugSwitches.nativeActivityDetail(context) && activityId(location) != null

    override fun handle(
        location: String,
        configuration: NavigatorConfiguration,
        activity: HotwireActivity,
    ): Router.Decision {
        val id = activityId(location) ?: return Router.Decision.NAVIGATE
        activity.startActivity(ActivityDetailActivity.intent(activity, id))
        return Router.Decision.CANCEL
    }

    companion object {
        private val DETAIL_PATH = Regex("^/activities/(\\d+)/?$")

        /** The id of an `/activities/:id` location, or null for anything else (`/new`, `/edit`, the index…). */
        fun activityId(location: String): Long? =
            DETAIL_PATH.matchEntire(Uri.parse(location).path.orEmpty())?.groupValues?.get(1)?.toLongOrNull()
    }
}
