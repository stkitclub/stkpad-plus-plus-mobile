package az.edu.adnsu.stk.itclub.stkpad_mobile

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

/**
 * Hosts the `stkpad/platform` channel:
 *  - SAF document open/create/read/write/rename so STKPad++ edits the user's
 *    original file in place instead of an app-private copy.
 *  - Storage permission status/requests for the optional direct workspace
 *    folder access (Android 6-10 runtime permission, Android 11+ All files access).
 */
@SuppressLint("NewApi")
class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "stkpad/platform"
        private const val REQ_OPEN_DOCUMENT = 4101
        private const val REQ_CREATE_DOCUMENT = 4102
        private const val REQ_LEGACY_PERMISSION = 4103
        private const val REQ_OPEN_TREE = 4104
    }

    private var pendingOpen: MethodChannel.Result? = null
    private var pendingCreate: MethodChannel.Result? = null
    private var pendingCreateBytes: ByteArray? = null
    private var pendingLegacy: MethodChannel.Result? = null
    private var pendingTree: MethodChannel.Result? = null
    private var channel: MethodChannel? = null
    private val pendingIncoming = mutableListOf<Map<String, Any?>>()

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        // v1.1: edge-to-edge rendering behind transparent status/navigation
        // bars; Flutter draws the content and screens apply SafeArea insets.
        WindowCompat.setDecorFitsSystemWindows(window, false)
        @Suppress("DEPRECATION")
        window.statusBarColor = Color.TRANSPARENT
        @Suppress("DEPRECATION")
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
            window.isNavigationBarContrastEnforced = false
        }
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = ch
        ch.setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (e: Exception) {
                result.error("platform_error", e.message, null)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    private fun handleIncomingIntent(intent: Intent?) {
        if (intent == null) return
        var added = false
        when (intent.action) {
            Intent.ACTION_VIEW -> {
                intent.data?.let {
                    enqueueUri(it)
                    added = true
                }
            }
            Intent.ACTION_SEND -> {
                val stream = streamUri(intent)
                if (stream != null) {
                    enqueueUri(stream)
                    added = true
                } else {
                    val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
                    if (!text.isNullOrEmpty()) {
                        enqueueText(text)
                        added = true
                    }
                }
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                val streams = streamUris(intent)
                for (uri in streams) {
                    enqueueUri(uri)
                    added = true
                }
            }
        }
        if (added) {
            // Let a running Dart side drain immediately; cold starts poll the
            // pending list from WorkspaceController.initialize instead.
            runCatching { channel?.invokeMethod("incomingAvailable", null) }
        }
    }

    private fun streamUri(intent: Intent): Uri? {
        return if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
        }
    }

    private fun streamUris(intent: Intent): List<Uri> {
        return if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java) ?: emptyList()
        } else {
            @Suppress("DEPRECATION")
            (intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: emptyList())
        }
    }

    private fun enqueueUri(uri: Uri) {
        if (uri.scheme == "content") {
            persistPermission(uri)
        }
        val name = if (uri.scheme == "content") {
            displayName(uri) ?: uri.lastPathSegment ?: "shared.txt"
        } else {
            uri.lastPathSegment ?: "shared.txt"
        }
        pendingIncoming.add(mapOf("uri" to uri.toString(), "name" to name))
    }

    private fun enqueueText(text: String) {
        pendingIncoming.add(
            mapOf(
                "uri" to "",
                "name" to "shared.txt",
                "text" to text
            )
        )
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "openDocument" -> launchOpenDocument(result)
            "createDocument" -> {
                val name = call.argument<String>("name") ?: "untitled.txt"
                val mime = call.argument<String>("mimeType") ?: "*/*"
                val bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0)
                launchCreateDocument(name, mime, bytes, result)
            }
            "readDocument" -> {
                val uri = call.argument<String>("uri")
                if (uri == null) {
                    result.error("bad_args", "Missing uri", null)
                } else {
                    result.success(documentMap(Uri.parse(uri)))
                }
            }
            "writeDocument" -> {
                val uri = call.argument<String>("uri")
                val bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0)
                if (uri == null) {
                    result.error("bad_args", "Missing uri", null)
                } else {
                    result.success(writeBytes(Uri.parse(uri), bytes))
                }
            }
            "renameDocument" -> {
                val uri = call.argument<String>("uri")
                val name = call.argument<String>("name")
                if (uri == null || name == null) {
                    result.error("bad_args", "Missing uri/name", null)
                } else {
                    val renamed = try {
                        DocumentsContract.renameDocument(contentResolver, Uri.parse(uri), name)
                    } catch (_: Exception) {
                        null
                    }
                    result.success(renamed?.toString())
                }
            }
            "openDocumentTree" -> launchOpenDocumentTree(result)
            "listTreeChildren" -> {
                val uri = call.argument<String>("uri")
                val parentId = call.argument<String>("parentId")
                if (uri == null) {
                    result.error("bad_args", "Missing uri", null)
                } else {
                    try {
                        result.success(listTreeChildren(Uri.parse(uri), parentId))
                    } catch (e: Exception) {
                        result.error("tree_failed", e.message, null)
                    }
                }
            }
            "storageStatus" -> result.success(storageStatus())
            "requestLegacyPermission" -> requestLegacy(result)
            "openAllFilesAccessSettings" -> result.success(openAllFilesSettings())
            "consumeIncomingDocuments" -> {
                val items = pendingIncoming.toList()
                pendingIncoming.clear()
                result.success(items)
            }
            else -> result.notImplemented()
        }
    }

    private fun launchOpenDocument(result: MethodChannel.Result) {
        if (pendingOpen != null) {
            result.error("busy", "Document picker already open", null)
            return
        }
        pendingOpen = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            )
        }
        try {
            startActivityForResult(intent, REQ_OPEN_DOCUMENT)
        } catch (e: Exception) {
            pendingOpen = null
            result.error("open_failed", e.message, null)
        }
    }

    private fun launchCreateDocument(
        name: String,
        mime: String,
        bytes: ByteArray,
        result: MethodChannel.Result
    ) {
        if (pendingCreate != null) {
            result.error("busy", "Document picker already open", null)
            return
        }
        pendingCreate = result
        pendingCreateBytes = bytes
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mime
            putExtra(Intent.EXTRA_TITLE, name)
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            )
        }
        try {
            startActivityForResult(intent, REQ_CREATE_DOCUMENT)
        } catch (e: Exception) {
            pendingCreate = null
            pendingCreateBytes = null
            result.error("create_failed", e.message, null)
        }
    }

    // SAF folder tree: the user picks a directory once, then Dart can expand
    // its children lazily through listTreeChildren without any broad storage
    // permission. The persisted tree grant covers every document below it.
    private fun launchOpenDocumentTree(result: MethodChannel.Result) {
        if (pendingTree != null) {
            result.error("busy", "Folder picker already open", null)
            return
        }
        pendingTree = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
            )
        }
        try {
            startActivityForResult(intent, REQ_OPEN_TREE)
        } catch (e: Exception) {
            pendingTree = null
            result.error("tree_failed", e.message, null)
        }
    }

    private fun listTreeChildren(treeUri: Uri, parentId: String?): List<Map<String, Any?>> {
        val parent = if (parentId.isNullOrEmpty()) {
            DocumentsContract.getTreeDocumentId(treeUri)
        } else {
            parentId
        }
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parent)
        val out = mutableListOf<Map<String, Any?>>()
        contentResolver.query(
            childrenUri,
            arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                DocumentsContract.Document.COLUMN_MIME_TYPE
            ),
            null,
            null,
            null
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                val docId = cursor.getString(0) ?: continue
                val name = cursor.getString(1) ?: docId
                val mime = cursor.getString(2) ?: ""
                out.add(
                    mapOf(
                        "uri" to DocumentsContract.buildDocumentUriUsingTree(treeUri, docId).toString(),
                        "documentId" to docId,
                        "name" to name,
                        "mimeType" to mime,
                        "isDirectory" to (mime == DocumentsContract.Document.MIME_TYPE_DIR)
                    )
                )
            }
        }
        out.sortWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it["name"] as String })
        return out
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        when (requestCode) {
            REQ_OPEN_DOCUMENT -> {
                val result = pendingOpen
                pendingOpen = null
                if (result == null) return
                if (uri == null) {
                    result.success(null)
                    return
                }
                try {
                    persistPermission(uri)
                    result.success(documentMap(uri))
                } catch (e: Exception) {
                    result.error("open_failed", e.message, null)
                }
            }
            REQ_OPEN_TREE -> {
                val result = pendingTree
                pendingTree = null
                if (result == null) return
                if (uri == null) {
                    result.success(null)
                    return
                }
                try {
                    persistPermission(uri)
                    result.success(
                        mapOf(
                            "uri" to uri.toString(),
                            "name" to (displayName(uri) ?: uri.lastPathSegment ?: "folder")
                        )
                    )
                } catch (e: Exception) {
                    result.error("tree_failed", e.message, null)
                }
            }
            REQ_CREATE_DOCUMENT -> {
                val result = pendingCreate
                pendingCreate = null
                val bytes = pendingCreateBytes
                pendingCreateBytes = null
                if (result == null) return
                if (uri == null) {
                    result.success(null)
                    return
                }
                try {
                    persistPermission(uri)
                    writeBytes(uri, bytes ?: ByteArray(0))
                    result.success(
                        mapOf(
                            "uri" to uri.toString(),
                            "name" to (displayName(uri) ?: "")
                        )
                    )
                } catch (e: Exception) {
                    result.error("create_failed", e.message, null)
                }
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_LEGACY_PERMISSION) {
            val result = pendingLegacy
            pendingLegacy = null
            result?.success(hasLegacyPermission())
        }
    }

    private fun persistPermission(uri: Uri) {
        val both = Intent.FLAG_GRANT_READ_URI_PERMISSION or
            Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        try {
            contentResolver.takePersistableUriPermission(uri, both)
        } catch (_: SecurityException) {
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            } catch (_: SecurityException) {
                // Provider does not offer persistable permissions.
            }
        } catch (_: Exception) {
            // Ignore providers that reject persistable grants.
        }
    }

    private fun documentMap(uri: Uri): Map<String, Any?> {
        val bytes = readBytes(uri)
        return mapOf(
            "uri" to uri.toString(),
            "name" to (displayName(uri) ?: uri.lastPathSegment ?: "document.txt"),
            "bytes" to bytes
        )
    }

    private fun readBytes(uri: Uri): ByteArray {
        val stream = contentResolver.openInputStream(uri)
            ?: throw IOException("Cannot open document for reading")
        stream.use { return it.readBytes() }
    }

    private fun writeBytes(uri: Uri, bytes: ByteArray): Boolean {
        val stream = try {
            contentResolver.openOutputStream(uri, "wt")
        } catch (_: Exception) {
            contentResolver.openOutputStream(uri, "w")
        } ?: throw IOException("Cannot open document for writing")
        stream.use {
            it.write(bytes)
            it.flush()
        }
        return true
    }

    private fun displayName(uri: Uri): String? {
        try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) return cursor.getString(idx)
                }
            }
        } catch (_: Exception) {
            // Fall back to the URI segment.
        }
        return null
    }

    private fun hasLegacyPermission(): Boolean {
        if (Build.VERSION.SDK_INT < 23) return true
        val read = checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
        if (Build.VERSION.SDK_INT > 29) return read
        val write = checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
        return read && write
    }

    private fun storageStatus(): Map<String, Any> {
        val sdk = Build.VERSION.SDK_INT
        val legacy = hasLegacyPermission()
        val allFiles = if (sdk >= 30) Environment.isExternalStorageManager() else true
        return mapOf(
            "sdkInt" to sdk,
            "legacyGranted" to legacy,
            "allFilesGranted" to allFiles
        )
    }

    private fun requestLegacy(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 23 || Build.VERSION.SDK_INT > 29) {
            result.success(hasLegacyPermission())
            return
        }
        if (hasLegacyPermission()) {
            result.success(true)
            return
        }
        if (pendingLegacy != null) {
            result.error("busy", "Permission request already active", null)
            return
        }
        pendingLegacy = result
        requestPermissions(
            arrayOf(
                Manifest.permission.READ_EXTERNAL_STORAGE,
                Manifest.permission.WRITE_EXTERNAL_STORAGE
            ),
            REQ_LEGACY_PERMISSION
        )
    }

    private fun openAllFilesSettings(): Boolean {
        if (Build.VERSION.SDK_INT < 30) return false
        return try {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                    Uri.parse("package:$packageName")
                )
            )
            true
        } catch (_: Exception) {
            try {
                startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                true
            } catch (_: Exception) {
                false
            }
        }
    }
}
