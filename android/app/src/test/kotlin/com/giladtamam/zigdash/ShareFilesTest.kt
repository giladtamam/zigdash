package com.giladtamam.zigdash

import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ShareFilesTest {
    private val cache: File = Files.createTempDirectory("cache").toFile()

    @Test
    fun aPlainNameLandsInTheShareFolder() {
        val file = ShareFiles.resolve(cache, "network-map.png")
        assertEquals(File(File(cache, "share").canonicalFile, "network-map.png"), file)
    }

    @Test
    fun anythingThatIsNotAPlainNameIsRefused() {
        for (name in listOf(
            null, "", ".", "..", "../x", "../../databases/app.db", "a/b.png",
            "/etc/passwd", "a\\b.png", "x\u0000.png",
        )) {
            assertNull("name: $name", ShareFiles.resolve(cache, name))
        }
    }

    @Test
    fun aLinkOutOfTheFolderIsRefused() {
        val folder = File(cache, "share").apply { mkdirs() }
        val outside = File(cache, "secret.txt").apply { writeText("x") }
        val link = File(folder, "link.png")
        Files.createSymbolicLink(link.toPath(), outside.toPath())
        assertNull(ShareFiles.resolve(cache, "link.png"))
    }
}
