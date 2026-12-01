package fr.armandmgt.velo.features.activity

import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.lifecycleScope
import dev.hotwire.core.config.Hotwire
import fr.armandmgt.velo.BuildConfig
import fr.armandmgt.velo.VeloApplication
import fr.armandmgt.velo.main.MainActivity
import fr.armandmgt.velo.ui.theme.VeloTheme
import kotlinx.coroutines.launch

/**
 * The native activity detail (#71): header, metrics, map and elevation profile.
 * Reached only through [DebugActivityDetailRouteDecisionHandler] until the last
 * section has landed on both platforms (build sequencing, #39).
 */
class ActivityDetailActivity : ComponentActivity() {
    private var state by mutableStateOf<ActivityDetailState>(ActivityDetailState.Loading)

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val id = intent.getLongExtra(EXTRA_ACTIVITY_ID, -1L)
        setContent {
            VeloTheme {
                ActivityDetailScreen(
                    state = state,
                    mapSlot = { map, modifier -> MapLibreActivityMap(map, modifier) },
                    onGearClick = ::openGear,
                    router = { path -> openPath(path) },
                    onRetry = { load(id) },
                    modifier = Modifier.safeDrawingPadding(),
                )
            }
        }
        load(id)
    }

    private fun load(id: Long) {
        state = ActivityDetailState.Loading
        val api = ActivityApi((application as VeloApplication).authSession.client, BuildConfig.BASE_URL)
        lifecycleScope.launch {
            state = when (val result = api.load(id)) {
                is ActivityLoad.Loaded ->
                    ActivityDetailState.Loaded(ActivityDetailModel.from(result.document, result.streams))
                ActivityLoad.NotFound -> ActivityDetailState.NotFound
                ActivityLoad.Failed -> ActivityDetailState.Failed
            }
        }
    }

    /** The gear page stays a Hotwire page: hand its URL to the tabs' navigator. */
    private fun openGear(gear: GearLine) = openPath(gear.path())

    private fun openPath(path: String) {
        startActivity(
            Intent(this, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_ROUTE_URL, BuildConfig.BASE_URL + path),
        )
    }

    companion object {
        const val EXTRA_ACTIVITY_ID = "activity_id"

        fun intent(context: Context, id: Long) =
            Intent(context, ActivityDetailActivity::class.java).putExtra(EXTRA_ACTIVITY_ID, id)
    }
}

/** Debug-only switches. Release builds never read them. */
object DebugSwitches {
    private const val PREFS = "debug_switches"
    private const val NATIVE_ACTIVITY_DETAIL = "native_activity_detail"

    fun nativeActivityDetail(context: Context): Boolean =
        BuildConfig.DEBUG && prefs(context).getBoolean(NATIVE_ACTIVITY_DETAIL, false)

    fun setNativeActivityDetail(context: Context, enabled: Boolean) {
        if (BuildConfig.DEBUG) prefs(context).edit().putBoolean(NATIVE_ACTIVITY_DETAIL, enabled).apply()
    }

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}
