package com.dishaanhitech.erp_mobile

import android.app.ActivityManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.view.WindowManager
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // The app's first picture is the same logo in the same place, so Android's
        // splash goes at once instead of fading (which showed the logo pale).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "erp/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "lowRam" -> result.success((getSystemService(ACTIVITY_SERVICE) as ActivityManager).isLowRamDevice)
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "erp/files")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pick" -> pick((call.arguments as Number).toLong(), result)
                    "open" -> result.success(open(call.arguments as String))
                    else -> result.notImplemented()
                }
            }
        // Only while an incoming call is ringing: show over the lock screen and
        // wake the screen, like a phone call. Switched off again right after,
        // so the ERP is never visible on a locked phone otherwise.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "erp/call_screen")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "ringing" -> { setRinging(call.arguments == true); result.success(null) }
                    "talking" -> {
                        val video = call.argument<Boolean>("video") == true
                        val service = Intent(this, OngoingCallService::class.java)
                            .putExtra("name", call.argument<String>("name")).putExtra("video", video)
                        try {
                            // the app is on screen now, so the plain start is allowed; the service puts itself in front
                            startService(service)
                        } catch (e: Exception) { /* the app is not on screen: the call goes on without it */ }
                        if (video) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        result.success(null)
                    }
                    "silent" -> {
                        stopService(Intent(this, OngoingCallService::class.java))
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // ── Documents for the chat ──────────────────────────────────────────────

    private var picking: MethodChannel.Result? = null
    private var limit = 0L

    /** The phone's own file chooser: needs no storage permission. */
    private fun pick(max: Long, result: MethodChannel.Result) {
        picking?.success(emptyList<Any>())
        picking = result
        limit = max
        val ask = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*").putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(ask, PICK)
        } catch (e: ActivityNotFoundException) {
            picking = null
            result.error("no_chooser", e.message, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val reply = picking ?: return
        picking = null
        val clip = data?.clipData
        val uris = when {
            resultCode != RESULT_OK -> emptyList()
            clip != null -> (0 until minOf(clip.itemCount, 10)).mapNotNull { clip.getItemAt(it).uri }
            else -> listOfNotNull(data?.data)
        }
        // copied in small pieces on another thread; the screen stays free
        thread {
            val files = try { Result.success(uris.map(::copy)) } catch (e: Exception) { Result.failure(e) }
            runOnUiThread {
                files.fold({ reply.success(it) }, { reply.error("read", it.message, null) })
            }
        }
    }

    private fun copy(uri: Uri): Map<String, Any?> {
        var name = "file"
        var size = -1L
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use {
            if (it.moveToFirst()) {
                if (!it.isNull(0)) name = it.getString(0)
                if (!it.isNull(1)) size = it.getLong(1)
            }
        }
        name = name.replace(Regex("[/\\\\\\x00-\\x1f]"), "_")
        if (size > limit) return mapOf("name" to name, "size" to size)
        val to = File(File(cacheDir, "chat/${System.nanoTime()}").apply { mkdirs() }, "file")
        var done = 0L
        (contentResolver.openInputStream(uri) ?: throw IOException("empty")).use { from ->
            to.outputStream().use { out ->
                val piece = ByteArray(64 * 1024)
                while (done <= limit) {
                    val n = from.read(piece)
                    if (n < 0) break
                    out.write(piece, 0, n)
                    done += n
                }
            }
        }
        if (done > limit) to.delete()
        return mapOf("path" to to.path, "name" to name, "size" to done)
    }

    /** Opens a file saved by the app with whichever app of the phone can show it. */
    private fun open(path: String): Boolean {
        val file = File(path)
        val type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(file.extension.lowercase()) ?: return false
        val uri = FileProvider.getUriForFile(this, "$packageName.files", file)
        return try {
            startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, type).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private companion object { const val PICK = 7301 }

    private fun setRinging(on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) window.addFlags(flags) else window.clearFlags(flags)
        }
    }
}
