package com.localsend.kuikly.system

import android.app.Activity
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import java.io.File
import java.net.URI
import java.util.Locale

/** System viewers and SAF navigation; received handles remain provider-owned URIs. */
internal class LocalSendFileActions(private val context: Context) {
    private val resolver get() = context.contentResolver

    fun open(path: String, share: Boolean) {
        val source = Uri.parse(path)
        val file = if (source.scheme == "content") null else LocalSendFileOpenRules.localFile(path)
        val uri = if (file == null) source else FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        val name = file?.name ?: runCatching {
            resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) it.getString(0) else null
            }
        }.getOrNull()
        val mime = LocalSendFileOpenRules.mimeType(runCatching { resolver.getType(uri) }.getOrNull(), name,
            if (share) "application/octet-stream" else "*/*") {
            MimeTypeMap.getSingleton().getMimeTypeFromExtension(it)
        }
        val intent = if (share) Intent(Intent.ACTION_SEND).setType(mime).putExtra(Intent.EXTRA_STREAM, uri)
            else Intent(Intent.ACTION_VIEW).setDataAndType(uri, mime)
        intent.clipData = ClipData.newRawUri(null, uri)
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(if (share) Intent.createChooser(intent, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) else intent)
    }

    fun openDirectory(path: String) {
        check(context is Activity && !context.isFinishing && !context.isDestroyed) { "host_unavailable" }
        require(path.isNotBlank()) { "directory_unavailable" }
        val source = Uri.parse(path)
        val initial = if (source.scheme == "content") {
            if (DocumentsContract.isDocumentUri(context, source)) source else mediaDirectory(source)
        } else {
            val file = LocalSendFileOpenRules.localFile(path).canonicalFile
            val directory = if (file.isDirectory) file else file.parentFile ?: error("directory_unavailable")
            val root = Environment.getExternalStorageDirectory().canonicalFile
            require(directory == root || directory.path.startsWith(root.path + File.separator)) { "directory_unavailable" }
            val relative = if (directory == root) "" else directory.path.removePrefix(root.path + File.separator)
            DocumentsContract.buildDocumentUri(EXTERNAL_DOCUMENTS, "primary:$relative")
        }
        // A non-directory document is supported here: DocumentsUI locates its parent.
        // Document IDs are opaque, so never derive a parent by slicing a provider's ID.
        // Start from the host Activity so each request reads its initial URI instead of
        // resuming an existing DocumentsUI task at the user's last browsed directory.
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*").addCategory(Intent.CATEGORY_OPENABLE)
        if (Build.VERSION.SDK_INT >= 26) intent.putExtra(DocumentsContract.EXTRA_INITIAL_URI, initial)
        context.startActivity(intent)
    }

    private fun mediaDirectory(uri: Uri): Uri {
        require(uri.authority == MediaStore.AUTHORITY && Build.VERSION.SDK_INT >= 29) { "directory_unavailable" }
        runCatching { MediaStore.getDocumentUri(context, uri) }.getOrNull()?.let { return it }
        // Use the item's real volume and relative directory, never its numeric row ID
        // or a guessed filesystem path. Other volumes/providers need a document URI.
        val id = resolver.query(uri, arrayOf(MediaStore.MediaColumns.RELATIVE_PATH, MediaStore.MediaColumns.VOLUME_NAME),
            null, null, null)?.use {
            if (it.moveToFirst()) LocalSendFileOpenRules.primaryDirectoryDocumentId(it.getString(0), it.getString(1)) else null
        } ?: throw IllegalArgumentException("directory_unavailable")
        return DocumentsContract.buildDocumentUri(EXTERNAL_DOCUMENTS, id)
    }

    private companion object {
        const val EXTERNAL_DOCUMENTS = "com.android.externalstorage.documents"
    }
}

/** Pure metadata rules, also used by JVM tests without an Android runtime. */
internal object LocalSendFileOpenRules {
    fun localFile(path: String): File {
        require(path.isNotBlank()) { "file_unavailable" }
        // Plain absolute paths may contain spaces, '#' or '%' without URI escaping.
        val file = if (path.startsWith('/')) File(path) else {
            val uri = URI(path)
            require(uri.scheme.equals("file", ignoreCase = true)) { "unsupported_file_uri" }
            File(uri)
        }
        require(file.isAbsolute) { "unsupported_file_uri" }
        return file
    }

    fun mimeType(providerType: String?, displayName: String?, fallbackType: String = "application/octet-stream",
        extensionType: (String) -> String?): String {
        val provided = providerType?.trim()?.takeIf { it.isNotEmpty() }
        if (provided != null && provided !in setOf("application/octet-stream", "binary/octet-stream", "*/*")) return provided
        val extension = displayName?.substringAfterLast('.', "")?.lowercase(Locale.ROOT).orEmpty()
        return extensionType(extension).takeIf { extension.isNotEmpty() } ?: provided ?: fallbackType
    }

    fun primaryDirectoryDocumentId(relativePath: String?, volumeName: String?): String? {
        if (volumeName != "external_primary" || relativePath.isNullOrBlank()) return null
        val relative = relativePath.trimEnd('/')
        if (relative.startsWith('/') || relative.contains('\\') || relative.any { it.isISOControl() } ||
            relative.split('/').any { it.isEmpty() || it == "." || it == ".." }) return null
        return "primary:$relative"
    }
}
