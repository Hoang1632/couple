package com.albumcapdoi.poc.nearby_book

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

internal class NearbyBookPluginTest {
    @Test
    fun framerRoundTripSmallMtu() {
        val framer = GattPacketFramer()
        val payload = ByteArray(140) { (it * 7).toByte() }
        val frames = framer.encode(payload, mtu = 23)
        assertTrue(frames.size > 5)

        var decoded: ByteArray? = null
        for (frame in frames) {
            decoded = framer.decodeFrame(frame)
        }
        assertNotNull(decoded)
        assertContentEquals(payload, decoded)
    }

    @Test
    fun framerRejectsInvalidMagicAndOversizedPayload() {
        val framer = GattPacketFramer(maxPayloadSize = 64)
        assertTrue(framer.encode(ByteArray(65), mtu = 100).isEmpty())
        assertNull(framer.decodeFrame(byteArrayOf(0x00, 1, 1, 0, 42)))
        assertEquals(0, framer.encode(ByteArray(0), mtu = 100).size)
    }
}
