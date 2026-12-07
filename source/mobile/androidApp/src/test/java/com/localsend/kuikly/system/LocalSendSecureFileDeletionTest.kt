package com.localsend.kuikly.system

import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.nio.channels.SeekableByteChannel
import java.nio.file.*
import java.nio.file.attribute.*

class LocalSendSecureFileDeletionTest {
    private class Directory(var kind: String = "file") : SecureDirectoryStream<Path> {
        var deletes = 0
        var closes = 0
        var beforeDelete: (() -> Unit)? = null
        var child: Directory? = null
        override fun close() { closes++ }
        override fun iterator(): MutableIterator<Path> = mutableListOf<Path>().iterator()
        override fun newDirectoryStream(path: Path, vararg options: LinkOption): SecureDirectoryStream<Path> {
            assertTrue(options.contains(LinkOption.NOFOLLOW_LINKS))
            return child ?: throw NoSuchFileException(path.toString())
        }
        override fun newByteChannel(path: Path, options: MutableSet<out OpenOption>, vararg attrs: FileAttribute<*>): SeekableByteChannel =
            throw UnsupportedOperationException()
        override fun deleteFile(path: Path) {
            deletes++; beforeDelete?.invoke()
            if (kind == "directory") throw FileSystemException(path.toString(), null, "Is a directory")
            if (kind == "missing") throw NoSuchFileException(path.toString())
            kind = "missing"
        }
        override fun deleteDirectory(path: Path) { fail("Directory removal is never allowed") }
        override fun move(source: Path, target: SecureDirectoryStream<Path>, targetPath: Path) { throw UnsupportedOperationException() }
        override fun <V : FileAttributeView> getFileAttributeView(type: Class<V>): V? = null
        override fun <V : FileAttributeView> getFileAttributeView(path: Path, type: Class<V>, vararg options: LinkOption): V? {
            assertTrue(options.contains(LinkOption.NOFOLLOW_LINKS))
            val view = object : BasicFileAttributeView {
                override fun name() = "basic"
                override fun setTimes(modified: FileTime?, access: FileTime?, created: FileTime?) { throw UnsupportedOperationException() }
                override fun readAttributes(): BasicFileAttributes {
                    if (kind == "missing") throw NoSuchFileException(path.toString())
                    val observed = kind
                    return object : BasicFileAttributes {
                        override fun isRegularFile() = observed == "file"
                        override fun isDirectory() = observed == "directory"
                        override fun isSymbolicLink() = observed == "link"
                        override fun isOther() = false
                        override fun size() = 0L
                        override fun fileKey(): Any? = null
                        override fun lastModifiedTime() = FileTime.fromMillis(0)
                        override fun lastAccessTime() = FileTime.fromMillis(0)
                        override fun creationTime() = FileTime.fromMillis(0)
                    }
                }
            }
            return type.cast(view)
        }
    }

    @Test fun replacementWithAnEmptyDirectoryIsNeverDeleted() {
        val directory = Directory()
        directory.beforeDelete = { directory.kind = "directory" }
        try {
            LocalSendSecureFileDeletion.removeRelative(directory, listOf(Paths.get("received.txt")))
            fail("Strict unlink must refuse the replacement directory")
        } catch (_: FileSystemException) { }
        assertEquals("directory", directory.kind)
        assertEquals(1, directory.deletes)
        assertEquals(1, directory.closes)
    }

    @Test fun observedDirectoriesAndLinksAreRefusedAndMissingFilesAreIdempotent() {
        for (kind in listOf("directory", "link")) {
            val directory = Directory(kind)
            try { LocalSendSecureFileDeletion.removeRelative(directory, listOf(Paths.get("item"))); fail("Not a regular file") }
            catch (_: IllegalArgumentException) { }
            assertEquals(0, directory.deletes)
            assertEquals(1, directory.closes)
        }
        val missing = Directory("missing")
        LocalSendSecureFileDeletion.removeRelative(missing, listOf(Paths.get("item")))
        assertEquals(0, missing.deletes)
        assertEquals(1, missing.closes)
    }

    @Test fun childTraversalUsesNoFollowAndAllOwnedStreamsClose() {
        val root = Directory()
        val child = Directory()
        root.child = child
        LocalSendSecureFileDeletion.removeRelative(root, listOf(Paths.get("folder"), Paths.get("received.txt")))
        assertEquals(1, root.closes)
        assertEquals(1, child.closes)
        assertEquals(1, child.deletes)
    }

    @Test fun aFileThatDisappearsBetweenObservationAndUnlinkIsAccepted() {
        val directory = Directory()
        directory.beforeDelete = { directory.kind = "missing" }
        LocalSendSecureFileDeletion.removeRelative(directory, listOf(Paths.get("received.txt")))
        assertEquals(1, directory.closes)
    }

    @Test fun unsupportedHostProviderFailsClosedAndPreservesTheExactFile() {
        val base = Files.createTempDirectory("localsend-secure-delete-").toFile()
        val root = base.resolve("received").apply { mkdir() }
        val file = root.resolve("keep.txt").apply { writeText("owned fixture") }
        try {
            val secure = Files.newDirectoryStream(base.toPath()).use { it is SecureDirectoryStream<*> }
            if (secure) {
                LocalSendSecureFileDeletion.remove(file, root)
                assertFalse(file.exists())
            } else {
                try { LocalSendSecureFileDeletion.remove(file, root); fail("Unsupported provider must not delete") }
                catch (_: UnsupportedOperationException) { }
                assertEquals("owned fixture", file.readText())
            }
        } finally {
            val temporaryDirectory = File(checkNotNull(System.getProperty("java.io.tmpdir"))).canonicalFile
            check(base.canonicalFile.parentFile == temporaryDirectory &&
                base.name.startsWith("localsend-secure-delete-"))
            base.deleteRecursively()
        }
    }
}
