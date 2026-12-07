package com.localsend.kuikly.system

import org.junit.Assert.*
import org.junit.Test

class AndroidMediaAccessTest {
    @Test fun onlyPermissionsSupportedByTheCurrentOsCanGrantCatalogAccess() {
        assertEquals("denied", androidMediaAccess(32, false, true, true, true))
        assertEquals("full", androidMediaAccess(32, true, false, false, false))
        assertEquals("denied", androidMediaAccess(33, true, false, false, true))
        assertEquals("limited", androidMediaAccess(33, false, true, false, false))
        assertEquals("full", androidMediaAccess(33, false, true, true, false))
        assertEquals("limited", androidMediaAccess(34, false, false, false, true))
        assertEquals("denied", androidMediaAccess(35, false, false, false, false))
    }

    @Test fun mediaIdsRejectPathsOtherAuthoritiesAndInvalidNumericIds() {
        assertEquals(AndroidMediaKey("image", 123), AndroidMediaKey.parse("image:123"))
        assertEquals(AndroidMediaKey("video", Long.MAX_VALUE), AndroidMediaKey.parse("video:9223372036854775807"))
        for (value in listOf("image:0", "image:-1", "file:1", "image:1/../../secret", "content://media/1",
            "image:9223372036854775808", "image:01", "image:1?other=2", "image:1\n")) {
            assertNull(value, AndroidMediaKey.parse(value))
        }
    }
}
