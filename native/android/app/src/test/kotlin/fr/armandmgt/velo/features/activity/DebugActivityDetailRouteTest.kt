package fr.armandmgt.velo.features.activity

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class DebugActivityDetailRouteTest {
    private fun id(location: String) = DebugActivityDetailRouteDecisionHandler.activityId(location)

    @Test
    fun `only the detail page maps to the native screen`() {
        assertEquals(42L, id("http://10.0.2.2:3000/activities/42"))
        assertEquals(42L, id("https://velo.armandmgt.fr/activities/42/"))
        assertNull(id("http://10.0.2.2:3000/activities"))
        assertNull(id("http://10.0.2.2:3000/activities/new"))
        assertNull(id("http://10.0.2.2:3000/activities/42/edit"))
        assertNull(id("http://10.0.2.2:3000/activities/42/streams"))
    }
}
