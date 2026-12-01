package fr.armandmgt.velo.features.activity

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * `GET /activities/:id.json` (docs/native-json-api.md). SI units, ISO 8601
 * timestamps, no display strings. Only what this section reads is declared;
 * zones and efforts belong to the next section and are ignored here.
 */
@Serializable
data class ActivityDocument(
    val id: Long,
    val name: String? = null,
    val sport: String,
    @SerialName("sport_category") val sportCategory: String? = null,
    @SerialName("start_time") val startTime: String,
    val location: String? = null,
    /** Metres. */
    val distance: Double? = null,
    /** Seconds. */
    @SerialName("moving_time") val movingTime: Int? = null,
    @SerialName("elapsed_time") val elapsedTime: Int? = null,
    @SerialName("total_elevation_gain") val totalElevationGain: Double? = null,
    /** Metres per second. */
    @SerialName("avg_speed") val avgSpeed: Double? = null,
    @SerialName("max_speed") val maxSpeed: Double? = null,
    @SerialName("avg_heart_rate") val avgHeartRate: Int? = null,
    @SerialName("max_heart_rate") val maxHeartRate: Int? = null,
    @SerialName("avg_power") val avgPower: Int? = null,
    @SerialName("normalized_power") val normalizedPower: Double? = null,
    @SerialName("max_power") val maxPower: Int? = null,
    @SerialName("avg_cadence") val avgCadence: Int? = null,
    val description: String? = null,
    @SerialName("map_hidden") val mapHidden: Boolean = false,
    val gear: GearRef? = null,
    val track: Track? = null,
    @SerialName("effort_score") val effortScore: EffortScoreJson? = null,
    @SerialName("heart_rate_zones") val heartRateZones: List<ZoneJson>? = null,
    @SerialName("power_zones") val powerZones: List<ZoneJson>? = null,
) {
    companion object {
        fun decode(body: String): ActivityDocument = ApiJson.decodeFromString(body)
    }
}

@Serializable
data class GearRef(val id: Long, val name: String, val kind: String? = null)

/** `effort_score`: `band` is one of `much_easier` .. `much_harder`, or null. */
@Serializable
data class EffortScoreJson(val value: Double, val band: String? = null, val source: String? = null)

/** One row of `heart_rate_zones` (bpm bounds) or `power_zones` (watt bounds). `max_*` is null on the open top zone. */
@Serializable
data class ZoneJson(
    val zone: Int,
    @SerialName("min_bpm") val minBpm: Int? = null,
    @SerialName("max_bpm") val maxBpm: Int? = null,
    @SerialName("min_watts") val minWatts: Int? = null,
    @SerialName("max_watts") val maxWatts: Int? = null,
    val seconds: Int = 0,
    val percent: Double = 0.0,
)

/** A GeoJSON LineString: `[lng, lat]` pairs. */
@Serializable
data class Track(val type: String = "LineString", val coordinates: List<List<Double>> = emptyList())

/**
 * `GET /activities/:id/streams.json`: aligned, downsampled series. Index `i` of
 * every array is the same moment; values the activity lacks are null.
 */
@Serializable
data class ActivityStreams(
    @SerialName("elapsed_s") val elapsedS: List<Int?> = emptyList(),
    val distance: List<Double?> = emptyList(),
    /** `[lng, lat]` or null. */
    val coordinate: List<List<Double>?> = emptyList(),
    val altitude: List<Double?> = emptyList(),
    val speed: List<Double?> = emptyList(),
    val cadence: List<Double?> = emptyList(),
    val power: List<Double?> = emptyList(),
    @SerialName("heart_rate") val heartRate: List<Double?> = emptyList(),
) {
    companion object {
        fun decode(body: String): ActivityStreams = ApiJson.decodeFromString(body)
    }
}

/** The server may add fields at any time ("additive only"). */
internal val ApiJson = Json { ignoreUnknownKeys = true }
