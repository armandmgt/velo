package fr.armandmgt.velo.features.planner

import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import okhttp3.Call
import okhttp3.Callback
import okhttp3.HttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import java.io.IOException
import kotlin.coroutines.resume

/**
 * `POST /planned_routes/preview` through the shared bearer-token client (#60).
 * Every failure comes back as a [PreviewResult.Failure]; only coroutine
 * cancellation throws.
 */
class PlannerApi(private val client: OkHttpClient, private val baseUrl: HttpUrl) : PreviewSource {
    override suspend fun preview(sport: String, waypoints: List<Coord>): PreviewResult {
        val body = buildJsonObject {
            put("sport", sport)
            put("waypoints", JsonArray(waypoints.map { JsonArray(listOf(JsonPrimitive(it.lng), JsonPrimitive(it.lat))) }))
        }
        val request = Request.Builder()
            .url(baseUrl.resolve("/planned_routes/preview")!!)
            .header("Accept", "application/json")
            .post(body.toString().toRequestBody(JSON))
            .build()
        return try {
            client.newCall(request).await().use { response -> decode(response.code, response.body.string()) }
        } catch (_: IOException) {
            PreviewResult.Failure(CODE_NETWORK, "Impossible de joindre le serveur.")
        }
    }

    companion object {
        const val CODE_NETWORK = "network"
        private val JSON = "application/json".toMediaType()
        private val parser = Json { ignoreUnknownKeys = true }

        /** Decodes a preview response: the success body, or the error envelope. */
        fun decode(status: Int, text: String): PreviewResult {
            val json = runCatching { parser.parseToJsonElement(text).jsonObject }.getOrNull()
            if (status in 200..299 && json != null) {
                runCatching { route(json) }.getOrNull()?.let { return PreviewResult.Success(it) }
            }
            val error = json?.get("error") as? JsonObject
            val code = error?.get("code")?.jsonPrimitive?.contentOrNull ?: "http_$status"
            val message = error?.get("message")?.jsonPrimitive?.contentOrNull ?: "Le tracé n’a pas pu être calculé."
            return PreviewResult.Failure(code, message)
        }

        private fun route(json: JsonObject) = PreviewRoute(
            coordinates = json.getValue("coordinates").jsonArray.map(::coord),
            distanceMeters = json.getValue("distance_meters").jsonPrimitive.double,
            elevationGainMeters = json.getValue("elevation_gain_meters").jsonPrimitive.double,
            elevationSamples = json["elevation_samples"]?.jsonArray.orEmpty().map {
                it.jsonArray[0].jsonPrimitive.double to it.jsonArray[1].jsonPrimitive.double
            },
        )

        private fun coord(e: JsonElement) = Coord(e.jsonArray[0].jsonPrimitive.double, e.jsonArray[1].jsonPrimitive.double)
    }
}

private suspend fun Call.await(): Response = suspendCancellableCoroutine { cont ->
    cont.invokeOnCancellation { cancel() }
    enqueue(object : Callback {
        override fun onResponse(call: Call, response: Response) = cont.resume(response)
        override fun onFailure(call: Call, e: IOException) {
            if (!cont.isCancelled) cont.resumeWith(Result.failure(e))
        }
    })
}
