package dz.ocasionet.core

import dz.ocasionet.core.data.AlgeriaGeographyCatalog
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AlgeriaGeographyCatalogTest {

    @Test
    fun `official catalog contains all 69 wilayas and 1541 communes`() {
        assertEquals((1..69).toList(), AlgeriaGeographyCatalog.wilayas.map { it.code })
        assertEquals(1541, AlgeriaGeographyCatalog.communes.size)
        assertEquals(1541, AlgeriaGeographyCatalog.communes.map { it.id }.distinct().size)
        assertEquals(69, AlgeriaGeographyCatalog.communes.map { it.wilayaCode }.distinct().size)
        assertTrue(AlgeriaGeographyCatalog.communes.all { it.id >= 9_000_000 })
        assertTrue(AlgeriaGeographyCatalog.communes.all { commune ->
            AlgeriaGeographyCatalog.wilayas.any { it.code == commune.wilayaCode }
        })
    }

    @Test
    fun `commune counts match the 2026 official administrative dataset`() {
        val expected = mapOf(
            1 to 16,
            2 to 35,
            3 to 12,
            4 to 29,
            5 to 53,
            6 to 52,
            7 to 22,
            8 to 11,
            9 to 25,
            10 to 45,
            11 to 5,
            12 to 24,
            13 to 49,
            14 to 36,
            15 to 67,
            16 to 57,
            17 to 18,
            18 to 28,
            19 to 60,
            20 to 16,
            21 to 38,
            22 to 52,
            23 to 12,
            24 to 34,
            25 to 12,
            26 to 43,
            27 to 32,
            28 to 24,
            29 to 47,
            30 to 7,
            31 to 26,
            32 to 15,
            33 to 4,
            34 to 34,
            35 to 32,
            36 to 24,
            37 to 2,
            38 to 22,
            39 to 22,
            40 to 21,
            41 to 26,
            42 to 28,
            43 to 32,
            44 to 36,
            45 to 12,
            46 to 28,
            47 to 10,
            48 to 38,
            49 to 10,
            50 to 2,
            51 to 6,
            52 to 10,
            53 to 3,
            54 to 2,
            55 to 14,
            56 to 2,
            57 to 8,
            58 to 3,
            59 to 12,
            60 to 8,
            61 to 5,
            62 to 4,
            63 to 4,
            64 to 6,
            65 to 10,
            66 to 8,
            67 to 21,
            68 to 23,
            69 to 7
        )
        val actual = AlgeriaGeographyCatalog.communes.groupingBy { it.wilayaCode }.eachCount()
        assertEquals(expected, actual)
    }

    @Test
    fun `wilaya lookup returns communes only from the selected wilaya`() {
        val setif = AlgeriaGeographyCatalog.communesForWilaya(19)
        assertEquals(60, setif.size)
        assertTrue(setif.all { it.wilayaCode == 19 })
    }
}
