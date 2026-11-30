package fr.armandmgt.velo.features.activities

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ActivityFormatTest {
    @Test
    fun `formats SI values for display`() {
        assertEquals("42,5 km", ActivityFormat.distance(42500.5))
        assertNull(ActivityFormat.distance(null))
        assertEquals("1 h 50", ActivityFormat.duration(6600))
        assertEquals("45 min", ActivityFormat.duration(2700))
        assertEquals("320 m", ActivityFormat.elevation(320.0))
        assertNull(ActivityFormat.elevation(null))
        assertNull(ActivityFormat.elevation(0.0))
    }

    @Test
    fun `subtitle joins place and date, in the server's offset`() {
        val ride = ActivitySummary(1, "Sortie", "bike", "2026-01-10T09:00:00+01:00", location = "Paris")

        assertEquals("Paris · 10 janv. 2026", ActivityFormat.subtitle(ride))
        assertEquals("10 janv. 2026", ActivityFormat.subtitle(ride.copy(location = null)))
    }
}
