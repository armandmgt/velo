package fr.armandmgt.velo.features.planner

import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.platform.LocalContext
import fr.armandmgt.velo.BuildConfig
import fr.armandmgt.velo.VeloApplication
import fr.armandmgt.velo.ui.theme.VeloTheme
import okhttp3.HttpUrl.Companion.toHttpUrl

/**
 * Hosts the native route planner. Not yet reachable from the app's navigation:
 * the sheet, save, import and edit sections land next, and per #39 a screen
 * stays unwired until its last section has.
 */
class PlannerActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val auth = (application as VeloApplication).authSession
        setContent {
            VeloTheme {
                val scope = rememberCoroutineScope()
                val model = remember { PlannerModel(scope, PlannerApi(auth.client, BuildConfig.BASE_URL.toHttpUrl())) }
                val projection = remember { MapLibreProjection() }
                PlannerScreen(
                    model = model,
                    projection = projection,
                    cameraTick = { projection.tick },
                    onClose = ::finish,
                    showSummary = BuildConfig.DEBUG,
                ) { state, onTap, onLongPress ->
                    PlannerMapView(
                        state = state,
                        projection = projection,
                        onTap = onTap,
                        onLongPress = onLongPress,
                        onFitHandled = model::fitHandled,
                        bottomInsetPx = 0,
                    )
                }
            }
        }
    }

    companion object {
        fun intent(context: Context) = Intent(context, PlannerActivity::class.java)
    }
}
