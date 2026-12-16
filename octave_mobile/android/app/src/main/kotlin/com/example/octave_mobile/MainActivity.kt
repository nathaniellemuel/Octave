package com.example.octave_mobile

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val TAG = "OctaveYtDlp"
    }

    private val downloadExecutor = Executors.newFixedThreadPool(2)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ytDlpInitialized = AtomicBoolean(false)
    private val ytDlpUpdatedOnce = AtomicBoolean(false)
    private val canceledIds = mutableSetOf<String>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableHighRefreshRate()
    }

    private fun enableHighRefreshRate() {
        try {
            val currentDisplay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display
            } else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            } ?: return
            val currentMode = currentDisplay.mode
            val bestMode = currentDisplay.supportedModes
                .filter {
                    it.physicalWidth == currentMode.physicalWidth &&
                        it.physicalHeight == currentMode.physicalHeight
                }
                .maxByOrNull { it.refreshRate } ?: return
            val params = window.attributes
            params.preferredDisplayModeId = bestMode.modeId
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                params.preferredRefreshRate = bestMode.refreshRate
            }
            window.attributes = params
        } catch (_: Throwable) {
        }
    }

    private fun ensureYtDlpInit() {
        if (ytDlpInitialized.get()) return
        synchronized(this) {
            if (!ytDlpInitialized.get()) {
                YoutubeDL.getInstance().init(applicationContext)
                ytDlpInitialized.set(true)
            }
        }
    }

    private fun tryUpdateYtDlp() {
        try {
            YoutubeDL.getInstance().updateYoutubeDL(
                applicationContext,
                YoutubeDL.UpdateChannel.STABLE
            )
        } catch (t: Throwable) {
            Log.w(TAG, "yt-dlp self-update skipped: ${t.message}")
        }
    }

    private fun resolveDownloadedFile(outputPathBase: String, stdout: String?): String? {
        if (!stdout.isNullOrBlank()) {
            val lines = stdout.lines().map { it.trim() }.filter { it.isNotEmpty() }
            for (line in lines.asReversed()) {
                val f = File(line)
                if (f.exists() && f.length() > 0) {
                    return f.absolutePath
                }
            }
        }
        val exts = listOf("m4a", "webm", "opus", "mp4", "mp3", "ogg")
        for (ext in exts) {
            val f = File("$outputPathBase.$ext")
            if (f.exists() && f.length() > 0) {
                return f.absolutePath
            }
        }
        return null
    }

    private fun cleanupPartFiles(outputPathBase: String?) {
        if (outputPathBase.isNullOrEmpty()) return
        try {
            val baseFile = File(outputPathBase)
            val parent = baseFile.parentFile ?: return
            val prefix = baseFile.name
            parent.listFiles()?.forEach { f ->
                if (f.name.startsWith(prefix) && f.name.endsWith(".part")) {
                    f.delete()
                }
            }
        } catch (_: Throwable) {
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "octave/power")
            .setMethodCallHandler { call, result ->
                val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
                when (call.method) {
                    "isIgnoringBatteryOptimizations" -> {
                        val ignoring = pm?.isIgnoringBatteryOptimizations(packageName) ?: false
                        result.success(ignoring)
                    }
                    "requestIgnoreBatteryOptimizations" -> {
                        try {
                            val ignoring = pm?.isIgnoringBatteryOptimizations(packageName) ?: false
                            if (!ignoring) {
                                val intent = Intent(
                                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                    Uri.parse("package:$packageName")
                                )
                                startActivity(intent)
                            } else {
                                startActivity(
                                    Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                                )
                            }
                            result.success(true)
                        } catch (_: Throwable) {
                            try {
                                startActivity(
                                    Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                                )
                                result.success(true)
                            } catch (e: Throwable) {
                                result.error("POWER_ERR", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "octave/share")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "shareToInstagramStory" -> {
                        val imagePath = call.argument<String>("imagePath")
                        val topColor = call.argument<String>("topColor") ?: "#121212"
                        val bottomColor = call.argument<String>("bottomColor") ?: "#000000"
                        if (imagePath.isNullOrEmpty() || !File(imagePath).exists()) {
                            result.error("MISSING_FILE", "Image file not found", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val file = File(imagePath)
                            val uri = FileProvider.getUriForFile(
                                applicationContext,
                                "${applicationContext.packageName}.octave.fileprovider",
                                file
                            )
                            val storyIntent = Intent("com.instagram.share.ADD_TO_STORY").apply {
                                setDataAndType(uri, "image/png")
                                putExtra("top_background_color", topColor)
                                putExtra("bottom_background_color", bottomColor)
                                putExtra("source_application", applicationContext.packageName)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            val resolved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                packageManager.queryIntentActivities(
                                    storyIntent,
                                    PackageManager.ResolveInfoFlags.of(0)
                                )
                            } else {
                                @Suppress("DEPRECATION")
                                packageManager.queryIntentActivities(storyIntent, 0)
                            }
                            if (resolved.isNotEmpty()) {
                                grantUriPermission(
                                    "com.instagram.android",
                                    uri,
                                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                                )
                                startActivity(storyIntent)
                                result.success("instagram")
                            } else {
                                val fallback = Intent(Intent.ACTION_SEND).apply {
                                    type = "image/png"
                                    putExtra(Intent.EXTRA_STREAM, uri)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                                startActivity(Intent.createChooser(fallback, "Share Wrapped"))
                                result.success("chooser")
                            }
                        } catch (t: Throwable) {
                            result.error("SHARE_FAILED", t.message ?: "Unable to share image", null)
                        }
                    }

                    "shareImage" -> {
                        val imagePath = call.argument<String>("imagePath")
                        if (imagePath.isNullOrEmpty() || !File(imagePath).exists()) {
                            result.error("MISSING_FILE", "Image file not found", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val file = File(imagePath)
                            val uri = FileProvider.getUriForFile(
                                applicationContext,
                                "${applicationContext.packageName}.octave.fileprovider",
                                file
                            )
                            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "image/png"
                                putExtra(Intent.EXTRA_STREAM, uri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(Intent.createChooser(sendIntent, "Share Wrapped"))
                            result.success(true)
                        } catch (t: Throwable) {
                            result.error("SHARE_FAILED", t.message ?: "Unable to share image", null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "octave/media")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scanFile" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrEmpty()) {
                            result.error("INVALID_ARG", "Missing file path", null)
                        } else {
                            MediaScannerConnection.scanFile(
                                applicationContext,
                                arrayOf(path),
                                null,
                                null
                            )
                            result.success(true)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        val ytdlpChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "octave/ytdlp"
        )

        ytdlpChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "downloadAudio" -> {
                    val videoId = call.argument<String>("videoId") ?: ""
                    val outputPathBase = call.argument<String>("outputPathBase") ?: ""
                    val quality = call.argument<String>("quality") ?: "high"
                    val cookiesPath = call.argument<String>("cookiesPath")

                    if (videoId.isEmpty() || outputPathBase.isEmpty()) {
                        result.error("INVALID_ARG", "Missing videoId or outputPathBase", null)
                        return@setMethodCallHandler
                    }

                    synchronized(canceledIds) { canceledIds.remove(videoId) }

                    downloadExecutor.execute {
                        fun emitProgress(progress: Double, eta: Long, line: String) {
                            mainHandler.post {
                                ytdlpChannel.invokeMethod(
                                    "progress",
                                    mapOf(
                                        "videoId" to videoId,
                                        "progress" to progress,
                                        "eta" to eta,
                                        "line" to line
                                    )
                                )
                            }
                        }

                        fun runOnce(): String {
                            val req = YoutubeDLRequest("https://music.youtube.com/watch?v=$videoId")
                            val formatSpec = if (quality == "saver") {
                                "worstaudio[ext=m4a]/worstaudio/bestaudio"
                            } else {
                                "bestaudio[ext=m4a]/bestaudio"
                            }
                            req.addOption("-f", formatSpec)
                            req.addOption("-o", "$outputPathBase.%(ext)s")
                            req.addOption("--no-playlist")
                            req.addOption("--no-mtime")
                            req.addOption("--force-overwrites")
                            req.addOption("--print", "after_move:filepath")
                            if (!cookiesPath.isNullOrEmpty() && File(cookiesPath).exists()) {
                                req.addOption("--cookies", cookiesPath)
                            }

                            val response = YoutubeDL.getInstance().execute(req, videoId) { progress, etaInSeconds, line ->
                                emitProgress(progress.toDouble(), etaInSeconds, line ?: "")
                            }

                            val finalPath = resolveDownloadedFile(outputPathBase, response.out)
                                ?: throw IllegalStateException("Download completed but output file was not found.")
                            return finalPath
                        }

                        try {
                            emitProgress(-1.0, 0L, "Preparing download engine...")
                            ensureYtDlpInit()

                            val finalPath = try {
                                emitProgress(-1.0, 0L, "Fetching audio stream...")
                                runOnce()
                            } catch (firstErr: Throwable) {
                                val wasCanceled = synchronized(canceledIds) { canceledIds.contains(videoId) }
                                if (wasCanceled) throw firstErr
                                if (ytDlpUpdatedOnce.compareAndSet(false, true)) {
                                    emitProgress(-1.0, 0L, "Updating download engine...")
                                    tryUpdateYtDlp()
                                    emitProgress(-1.0, 0L, "Retrying download...")
                                    runOnce()
                                } else {
                                    throw firstErr
                                }
                            }

                            MediaScannerConnection.scanFile(
                                applicationContext,
                                arrayOf(finalPath),
                                null,
                                null
                            )
                            mainHandler.post { result.success(finalPath) }
                        } catch (t: Throwable) {
                            cleanupPartFiles(outputPathBase)
                            val wasCanceled = synchronized(canceledIds) { canceledIds.remove(videoId) }
                            mainHandler.post {
                                if (wasCanceled) {
                                    result.error("CANCELED", "Download canceled", null)
                                } else {
                                    result.error(
                                        "DOWNLOAD_FAILED",
                                        t.message ?: t.cause?.message ?: "Failed to download audio",
                                        null
                                    )
                                }
                            }
                        }
                    }
                }

                "cancelDownload" -> {
                    val videoId = call.argument<String>("videoId") ?: ""
                    val outputPathBase = call.argument<String>("outputPathBase")
                    if (videoId.isNotEmpty()) {
                        synchronized(canceledIds) { canceledIds.add(videoId) }
                        try {
                            YoutubeDL.getInstance().destroyProcessById(videoId)
                        } catch (_: Throwable) {
                        }
                        cleanupPartFiles(outputPathBase)
                    }
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        downloadExecutor.shutdownNow()
        super.onDestroy()
    }
}
