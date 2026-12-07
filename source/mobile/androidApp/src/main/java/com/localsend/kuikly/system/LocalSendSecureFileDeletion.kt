package com.localsend.kuikly.system

import android.annotation.TargetApi
import java.io.File
import java.nio.file.Files
import java.nio.file.LinkOption
import java.nio.file.NoSuchFileException
import java.nio.file.Path
import java.nio.file.Paths
import java.nio.file.SecureDirectoryStream
import java.nio.file.attribute.BasicFileAttributeView

/** Android's UnixSecureDirectoryStream.deleteFile uses unlinkat(flags=0), never rmdir. */
@TargetApi(26)
internal object LocalSendSecureFileDeletion {
    fun remove(target: File, root: File) {
        val rootPath = root.canonicalFile.toPath()
        val components = target.absolutePath.removePrefix(root.absolutePath + File.separator)
            .split(File.separatorChar).map { Paths.get(it) }
        try {
            val parentPath = rootPath.parent ?: throw UnsupportedOperationException("delete_unsupported")
            val directory = Files.newDirectoryStream(parentPath).use { parent ->
                val secure = parent as? SecureDirectoryStream<Path> ?: throw UnsupportedOperationException("delete_unsupported")
                secure.newDirectoryStream(rootPath.fileName, LinkOption.NOFOLLOW_LINKS)
            }
            removeRelative(directory, components)
        } catch (_: NoSuchFileException) { /* An already removed exact file is an idempotent success. */ }
    }

    /** Owns and closes the supplied stream; every traversal remains relative to live descriptors. */
    internal fun removeRelative(directory: SecureDirectoryStream<Path>, components: List<Path>) {
        var parent = directory
        try {
            require(components.isNotEmpty() && components.all {
                !it.isAbsolute && it.nameCount == 1 && it.toString() !in setOf("", ".", "..")
            }) { "invalid_received_file_path" }
            for (part in components.dropLast(1)) {
                val child = parent.newDirectoryStream(part, LinkOption.NOFOLLOW_LINKS)
                val previous = parent; parent = child; previous.close()
            }
            val leaf = components.last()
            val attributes = parent.getFileAttributeView(leaf, BasicFileAttributeView::class.java, LinkOption.NOFOLLOW_LINKS)
                ?: throw UnsupportedOperationException("delete_unsupported")
            val stat = attributes.readAttributes()
            require(stat.isRegularFile && !stat.isSymbolicLink) { "received_file_not_regular" }
            // Do not use Files.delete, File.delete or Os.remove: those may remove an empty directory.
            parent.deleteFile(leaf)
        } catch (_: NoSuchFileException) { /* Missing after observation or during deletion is safe. */ }
        finally { parent.close() }
    }
}
