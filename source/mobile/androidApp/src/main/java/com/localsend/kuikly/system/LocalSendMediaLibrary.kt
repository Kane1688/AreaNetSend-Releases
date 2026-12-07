package com.localsend.kuikly.system

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.Settings
import com.localsend.kuikly.KuiklyRenderActivity
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.ConcurrentHashMap

/** OS media authorization and catalog only; shared owns selection, presentation and confirmation. */
class LocalSendMediaLibrary(private val context: Context, private val files: LocalSendFiles,
    private val host: () -> KuiklyRenderActivity?) {
    private val resolver get() = context.contentResolver
    private val preferences = context.getSharedPreferences("localsend-system", Context.MODE_PRIVATE)
    private var requesting = false
    private val preparations = ConcurrentHashMap<String, AndroidMediaPreparation>()
    @Volatile private var disposed = false
    private val collection get() = MediaStore.Files.getContentUri("external")

    private fun granted(permission: String): Boolean = if (Build.VERSION.SDK_INT >= 23) {
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
    } else context.packageManager.checkPermission(permission, context.packageName) == PackageManager.PERMISSION_GRANTED

    private fun scope(): String = androidMediaAccess(Build.VERSION.SDK_INT,
        granted(Manifest.permission.READ_EXTERNAL_STORAGE),
        Build.VERSION.SDK_INT >= 33 && granted(Manifest.permission.READ_MEDIA_IMAGES),
        Build.VERSION.SDK_INT >= 33 && granted(Manifest.permission.READ_MEDIA_VIDEO),
        Build.VERSION.SDK_INT >= 34 && granted(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED))

    private fun permissions(): Array<String> = when {
        Build.VERSION.SDK_INT >= 34 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES,
            Manifest.permission.READ_MEDIA_VIDEO, Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        Build.VERSION.SDK_INT >= 33 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VIDEO)
        else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    private fun accessResult(): Map<String, Any?> {
        val access = scope()
        val activity = host()
        val canRequest = Build.VERSION.SDK_INT >= 23 && (access == "limited" ||
            !preferences.getBoolean("mediaPermissionRequested", false) ||
            activity?.let { owner -> permissions().any { owner.shouldShowRequestPermissionRationale(it) } } == true)
        return mapOf("ok" to true, "access" to access, "canRequest" to canRequest)
    }

    /** Main thread. A passive query never presents consent or permanently caches permission state. */
    fun access(request: Boolean, completion: (Map<String, Any?>) -> Unit) {
        val current = accessResult()
        if (!request || current["access"] == "full" || current["canRequest"] != true) { completion(current); return }
        if (requesting) { completion(error("media_access_pending")); return }
        val activity = host() ?: run { completion(error("host_unavailable")); return }
        requesting = true
        preferences.edit().putBoolean("mediaPermissionRequested", true).apply()
        try {
            activity.requestSystemPermissions(permissions()) {
                requesting = false
                completion(accessResult())
            }
        } catch (_: Exception) {
            requesting = false
            completion(error("media_access_failed"))
        }
    }

    /** Main thread; the user changes permissions in the system, never through private AppOps. */
    fun openSettings(): Map<String, Any?> {
        context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", context.packageName, null)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        return mapOf("ok" to true)
    }

    fun page(data: JSONObject): Map<String, Any?> = guarded {
        val offset = data.optInt("offset", 0)
        val limit = data.optInt("limit", 80)
        val albumId = data.optString("albumId")
        require(offset in 0..1_000_000 && limit in 1..120) { "invalid_media_page" }
        require(albumId.isEmpty() || albumId.toLongOrNull() != null) { "invalid_media_album" }
        val assets = mutableListOf<Map<String, Any?>>()
        val (selection, arguments) = selection(albumId = albumId)
        query(assetColumns, selection, arguments).use { cursor ->
            cursor.moveToPosition(offset - 1)
            while (assets.size <= limit && cursor.moveToNext()) {
                checkInterrupted()
                assets += asset(cursor)
            }
        }
        val hasMore = assets.size > limit
        val visible = assets.take(limit)
        mapOf("ok" to true, "assets" to visible, "hasMore" to hasMore,
            "nextOffset" to offset + visible.size, "access" to scope())
    }

    fun albums(): Map<String, Any?> = guarded {
        val groups = linkedMapOf<String, Album>()
        val (selection, arguments) = selection()
        query(albumColumns, selection, arguments).use { cursor ->
            while (cursor.moveToNext()) {
                checkInterrupted()
                val id = cursor.string(MediaStore.Images.ImageColumns.BUCKET_ID).ifBlank { "0" }
                val group = groups.getOrPut(id) {
                    Album(id, cursor.string(MediaStore.Images.ImageColumns.BUCKET_DISPLAY_NAME), mediaUri(cursor).toString())
                }
                group.count++
            }
        }
        mapOf("ok" to true, "albums" to groups.values.map {
            mapOf("id" to it.id, "name" to it.name, "count" to it.count, "coverUri" to it.coverUri)
        }, "access" to scope())
    }

    /** Register before dispatch to the executor so a following cancel cannot race registration. */
    fun beginPreparation(id: String): Boolean = synchronized(preparations) {
        !disposed && id.matches(Regex("[A-Za-z0-9:_-]{1,128}")) && preparations.size < 8 &&
            preparations.putIfAbsent(id, AndroidMediaPreparation()) == null
    }

    fun cancel(id: String): Map<String, Any?> {
        preparations.remove(id)?.cancel()
        return mapOf("ok" to true)
    }

    fun commit(id: String): Map<String, Any?> {
        val task = preparations[id] ?: return error("media_preparation_unavailable")
        if (!task.commit()) return error("media_preparation_unavailable")
        preparations.remove(id, task)
        return mapOf("ok" to true)
    }

    fun dispose() = synchronized(preparations) {
        disposed = true
        preparations.values.forEach { it.cancel() }
        preparations.clear()
    }

    fun prepare(data: JSONObject): Map<String, Any?> {
        val id = data.optString("requestId")
        val task = preparations[id] ?: return error("media_preparation_unavailable")
        val result = guarded { prepareSelection(data, task) }
        if (result["ok"] == true && task.complete()) return result
        task.fail()
        preparations.remove(id, task)
        return if (result["ok"] == true) error("media_cancelled") else result
    }

    private fun prepareSelection(data: JSONObject, task: AndroidMediaPreparation): Map<String, Any?> {
        task.checkActive()
        val requested = data.optJSONArray("ids") ?: throw IllegalArgumentException("invalid_media_selection")
        require(requested.length() in 1..100) { "invalid_media_selection" }
        val keys = (0 until requested.length()).map {
            AndroidMediaKey.parse(requested.optString(it)) ?: throw IllegalArgumentException("invalid_media_id")
        }.distinct()
        val uris = keys.map { key ->
            task.checkActive()
            val (selection, arguments) = selection(key = key)
            query(arrayOf(MediaStore.MediaColumns._ID, MediaStore.Files.FileColumns.MEDIA_TYPE), selection, arguments).use { cursor ->
                if (!cursor.moveToFirst()) throw IOException("media_selection_unavailable")
                mediaUri(cursor).also { uri -> files.openInput(uri.toString()).use { } }
            }
        }
        return files.prepareMediaUris(uris, copySources = scope() != "full", onCached = task::own,
            checkActive = task::checkActive)
    }

    private fun query(columns: Array<String>, selection: String, args: Array<String>): Cursor =
        resolver.query(collection, columns, selection, args,
            "${MediaStore.MediaColumns.DATE_ADDED} DESC, ${MediaStore.MediaColumns._ID} DESC")
            ?: throw IOException("media_catalog_unavailable")

    private fun selection(albumId: String = "", key: AndroidMediaKey? = null): Pair<String, Array<String>> {
        val conditions = mutableListOf("${MediaStore.Files.FileColumns.MEDIA_TYPE} IN (?, ?)")
        val args = mutableListOf(MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE.toString(), MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO.toString())
        if (Build.VERSION.SDK_INT >= 29) conditions += "${MediaStore.MediaColumns.IS_PENDING}=0"
        if (Build.VERSION.SDK_INT >= 30) conditions += "${MediaStore.MediaColumns.IS_TRASHED}=0"
        if (albumId.isNotEmpty()) {
            conditions += "${MediaStore.Images.ImageColumns.BUCKET_ID}=?"; args += albumId
        }
        if (key != null) {
            conditions += "${MediaStore.MediaColumns._ID}=?"; args += key.id.toString()
            conditions += "${MediaStore.Files.FileColumns.MEDIA_TYPE}=?"
            args += if (key.type == "image") MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE.toString()
                else MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO.toString()
        }
        return conditions.joinToString(" AND ") to args.toTypedArray()
    }

    private fun mediaUri(cursor: Cursor): Uri {
        val base = if (cursor.long(MediaStore.Files.FileColumns.MEDIA_TYPE) == MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO.toLong())
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI else MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        return ContentUris.withAppendedId(base, cursor.long(MediaStore.MediaColumns._ID))
    }

    private fun asset(cursor: Cursor): Map<String, Any?> {
        val video = cursor.long(MediaStore.Files.FileColumns.MEDIA_TYPE) == MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO.toLong()
        val id = cursor.long(MediaStore.MediaColumns._ID)
        return mapOf("id" to "${if (video) "video" else "image"}:$id", "uri" to mediaUri(cursor).toString(),
            "name" to cursor.string(MediaStore.MediaColumns.DISPLAY_NAME),
            "mime" to cursor.string(MediaStore.MediaColumns.MIME_TYPE), "size" to cursor.long(MediaStore.MediaColumns.SIZE).coerceAtLeast(0),
            "durationMs" to if (video) cursor.long(MediaStore.Video.VideoColumns.DURATION).coerceAtLeast(0) else 0L,
            "albumId" to cursor.string(MediaStore.Images.ImageColumns.BUCKET_ID).ifBlank { "0" },
            "albumName" to cursor.string(MediaStore.Images.ImageColumns.BUCKET_DISPLAY_NAME))
    }

    private inline fun guarded(block: () -> Map<String, Any?>): Map<String, Any?> {
        if (scope() == "denied") return error("media_access_denied")
        return try { block() }
        catch (_: SecurityException) { error("media_access_denied", "denied") }
        catch (_: IllegalArgumentException) { error("invalid_media_request") }
        catch (_: Exception) { error("media_read_failed") }
    }

    private fun error(code: String, access: String = scope()): Map<String, Any?> = mapOf("ok" to false, "code" to code, "access" to access)
    private fun checkInterrupted() { if (Thread.currentThread().isInterrupted) throw IOException("media_cancelled") }
    private fun Cursor.string(column: String): String = getColumnIndex(column).let { if (it >= 0 && !isNull(it)) getString(it).orEmpty() else "" }
    private fun Cursor.long(column: String): Long = getColumnIndex(column).let { if (it >= 0 && !isNull(it)) getLong(it) else 0L }
    private data class Album(val id: String, val name: String, val coverUri: String, var count: Int = 0)

    companion object {
        private val albumColumns = arrayOf(MediaStore.MediaColumns._ID, MediaStore.Files.FileColumns.MEDIA_TYPE,
            MediaStore.Images.ImageColumns.BUCKET_ID, MediaStore.Images.ImageColumns.BUCKET_DISPLAY_NAME)
        private val assetColumns = albumColumns + arrayOf(MediaStore.MediaColumns.DISPLAY_NAME, MediaStore.MediaColumns.MIME_TYPE,
            MediaStore.MediaColumns.SIZE, MediaStore.Video.VideoColumns.DURATION)
    }
}
