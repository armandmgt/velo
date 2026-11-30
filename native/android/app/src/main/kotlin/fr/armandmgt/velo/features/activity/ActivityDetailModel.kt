package fr.armandmgt.velo.features.activity

data class MetricModel(val label: String, val value: String)

data class GearLine(val id: Long, val name: String, val kind: String?) {
    /** The Hotwire gear page the line pushes. */
    fun path() = "/gears/$id"
}

/** Altitude over distance, ready to draw. Only the samples that have an altitude. */
data class ElevationProfile(
    /** Metres from the start. */
    val distances: List<Double>,
    val altitudes: List<Double>,
) {
    val minAltitude get() = altitudes.min()
    val maxAltitude get() = altitudes.max()
    val totalDistance get() = distances.max()
}

/**
 * Everything the detail screen renders, already formatted. Built from the two
 * JSON documents, so the show/hide rules live here and are testable without a
 * screen: no map without GPS, no chart without data, no metric without a value.
 */
data class ActivityDetailModel(
    val id: Long,
    val sport: String,
    val title: String,
    /** `samedi 10 janvier 2026 · Paris` */
    val subtitle: String,
    val gear: GearLine?,
    val description: String?,
    val metrics: List<MetricModel>,
    val elevation: ElevationProfile?,
    val map: ActivityMapModel?,
) {
    companion object {
        fun from(document: ActivityDocument, streams: ActivityStreams): ActivityDetailModel {
            val running = document.sportCategory == "running"
            return ActivityDetailModel(
                id = document.id,
                sport = document.sport,
                title = document.name?.takeIf { it.isNotBlank() } ?: "Activité",
                subtitle = listOfNotNull(
                    ActivityFormat.date(document.startTime),
                    document.location?.takeIf { it.isNotBlank() },
                ).joinToString(" · "),
                gear = document.gear?.let { GearLine(it.id, it.name, it.kind) },
                description = document.description?.takeIf { it.isNotBlank() },
                metrics = metrics(document, running),
                elevation = elevation(streams),
                map = ActivityMapModel.from(document, streams),
            )
        }

        private fun metrics(a: ActivityDocument, running: Boolean): List<MetricModel> = buildList {
            a.distance?.let { add(MetricModel("Distance", ActivityFormat.distance(it))) }
            a.movingTime?.let { add(MetricModel("Durée de déplacement", ActivityFormat.duration(it))) }
            a.totalElevationGain?.let { add(MetricModel("Dénivelé positif", ActivityFormat.elevation(it))) }
            if (running) {
                a.avgSpeed?.let { speed -> ActivityFormat.pace(speed)?.let { add(MetricModel("Allure moyenne", it)) } }
            } else {
                a.avgSpeed?.let { add(MetricModel("Vitesse moyenne", ActivityFormat.speed(it))) }
            }
            a.maxSpeed?.let { add(MetricModel("Vitesse max", ActivityFormat.speed(it))) }
            a.avgHeartRate?.let { add(MetricModel("FC moyenne", ActivityFormat.heartRate(it))) }
            a.maxHeartRate?.let { add(MetricModel("FC max", ActivityFormat.heartRate(it))) }
            a.avgPower?.let { add(MetricModel("Puissance moyenne", ActivityFormat.power(it))) }
            a.normalizedPower?.let { add(MetricModel("Puissance pondérée", ActivityFormat.power(it))) }
            a.maxPower?.let { add(MetricModel("Puissance max", ActivityFormat.power(it))) }
            a.avgCadence?.let { add(MetricModel("Cadence moyenne", ActivityFormat.cadence(it, running))) }
        }

        private fun elevation(streams: ActivityStreams): ElevationProfile? {
            val distances = ArrayList<Double>()
            val altitudes = ArrayList<Double>()
            streams.altitude.forEachIndexed { i, altitude ->
                val distance = streams.distance.getOrNull(i)
                if (altitude != null && distance != null) {
                    distances += distance
                    altitudes += altitude
                }
            }
            return if (altitudes.size >= 2) ElevationProfile(distances, altitudes) else null
        }
    }
}
