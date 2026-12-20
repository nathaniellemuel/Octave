package com.example.octave_mobile

import android.Manifest
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.media.MediaScannerConnection
import android.media.audiofx.AudioEffect
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.StatFs
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import androidx.core.content.ContextCompat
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
    private var equalizer: Equalizer? = null
    private var bassBoost: BassBoost? = null
    private var eqEnabled: Boolean = false
    private var bassStrength: Int = 0

    private fun ensureAudioEffects(): Boolean {
        if (equalizer != null) return true
        return try {
            val eq = Equalizer(0, 0)
            eq.enabled = false
            equalizer = eq
            try {
                val bb = BassBoost(0, 0)
                bb.enabled = false
                bassBoost = bb
            } catch (_: Throwable) {
                bassBoost = null
            }
            true
        } catch (t: Throwable) {
            Log.w(TAG, "Equalizer init unavailable: ${t.message}")
            equalizer = null
            bassBoost = null
            false
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableHighRefreshRate()
    }

    override fun onResume() {
        super.onResume()
        enableHighRefreshRate()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            enableHighRefreshRate()
        }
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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "octave/equalizer")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "init" -> {
                        val ok = ensureAudioEffects()
                        val eq = equalizer
                        if (!ok || eq == null) {
                            result.success(mapOf("supported" to false))
                            return@setMethodCallHandler
                        }
                        try {
                            val numBands = eq.numberOfBands.toInt()
                            val range = eq.bandLevelRange
                            val minMb = range[0].toInt()
                            val maxMb = range[1].toInt()
                            val bands = (0 until numBands).map { idx ->
                                mapOf(
                                    "index" to idx,
                                    "centerFreqHz" to (eq.getCenterFreq(idx.toShort()) / 1000),
                                    "minLevelMb" to minMb,
                                    "maxLevelMb" to maxMb,
                                    "levelMb" to eq.getBandLevel(idx.toShort()).toInt()
                                )
                            }
                            result.success(
                                mapOf(
                                    "supported" to true,
                                    "enabled" to eq.enabled,
                                    "bands" to bands,
                                    "bassBoost" to (bassBoost?.roundedStrength?.toInt() ?: 0)
                                )
                            )
                        } catch (t: Throwable) {
                            result.success(mapOf("supported" to false))
                        }
                    }

                    "setEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        eqEnabled = enabled
                        if (ensureAudioEffects()) {
                            try {
                                equalizer?.enabled = enabled
                                bassBoost?.enabled = enabled && bassStrength > 0
                                result.success(true)
                            } catch (_: Throwable) {
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    }

                    "setBandLevel" -> {
                        val band = call.argument<Int>("band") ?: 0
                        val levelMb = call.argument<Int>("levelMb") ?: 0
                        val eq = equalizer
                        if (eq != null) {
                            try {
                                val range = eq.bandLevelRange
                                val clamped = levelMb.coerceIn(range[0].toInt(), range[1].toInt())
                                eq.setBandLevel(band.toShort(), clamped.toShort())
                                result.success(true)
                            } catch (_: Throwable) {
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    }

                    "setBassBoost" -> {
                        val strength = (call.argument<Int>("strength") ?: 0).coerceIn(0, 1000)
                        bassStrength = strength
                        val bb = bassBoost
                        if (bb != null) {
                            try {
                                val scaled = (strength * 0.22).toInt().coerceIn(0, 220)
                                bb.setStrength(scaled.toShort())
                                bb.enabled = eqEnabled && strength > 0
                                result.success(true)
                            } catch (_: Throwable) {
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    }

                    "openSystemEqualizer" -> {
                        try {
                            val intent = Intent(AudioEffect.ACTION_DISPLAY_AUDIO_EFFECT_CONTROL_PANEL).apply {
                                putExtra(AudioEffect.EXTRA_PACKAGE_NAME, packageName)
                                putExtra(AudioEffect.EXTRA_CONTENT_TYPE, AudioEffect.CONTENT_TYPE_MUSIC)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Throwable) {
                            result.success(false)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "octave/updater")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppInfo" -> {
                        try {
                            val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                packageManager.getPackageInfo(
                                    packageName,
                                    PackageManager.PackageInfoFlags.of(0)
                                )
                            } else {
                                @Suppress("DEPRECATION")
                                packageManager.getPackageInfo(packageName, 0)
                            }
                            result.success(
                                mapOf(
                                    "version" to (pkgInfo.versionName ?: "0.4.0"),
                                    "abis" to Build.SUPPORTED_ABIS.toList()
                                )
                            )
                        } catch (t: Throwable) {
                            result.success(
                                mapOf(
                                    "version" to "0.4.0",
                                    "abis" to Build.SUPPORTED_ABIS.toList()
                                )
                            )
                        }
                    }

                    "canInstallPackages" -> {
                        val allowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                            packageManager.canRequestPackageInstalls()
                        result.success(allowed)
                    }

                    "requestInstallPermission" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                !packageManager.canRequestPackageInstalls()
                            ) {
                                val permIntent = Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName")
                                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(permIntent)
                                result.success(false)
                            } else {
                                result.success(true)
                            }
                        } catch (_: Throwable) {
                            result.success(false)
                        }
                    }

                    "installApk" -> {
                        val filePath = call.argument<String>("filePath")
                        if (filePath.isNullOrEmpty() || !File(filePath).exists()) {
                            result.error("MISSING_APK", "APK file not found", null)
                            return@setMethodCallHandler
                        }
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                !packageManager.canRequestPackageInstalls()
                            ) {
                                val permIntent = Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName")
                                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(permIntent)
                                result.success("permission_required")
                                return@setMethodCallHandler
                            }

                            val file = File(filePath)
                            val uri = FileProvider.getUriForFile(
                                applicationContext,
                                "${applicationContext.packageName}.octave.fileprovider",
                                file
                            )
                            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(installIntent)
                            result.success("launched")
                        } catch (t: Throwable) {
                            result.error("INSTALL_FAILED", t.message ?: "Unable to launch installer", null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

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
                    "getStorageOverview" -> {
                        try {
                            val stat = StatFs(Environment.getDataDirectory().path)
                            result.success(
                                mapOf(
                                    "totalBytes" to stat.totalBytes,
                                    "availableBytes" to stat.availableBytes
                                )
                            )
                        } catch (_: Throwable) {
                            result.success(
                                mapOf(
                                    "totalBytes" to 0L,
                                    "availableBytes" to 0L
                                )
                            )
                        }
                    }
                    "vibratePop" -> {
                        try {
                            val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                                vm?.defaultVibrator
                            } else {
                                @Suppress("DEPRECATION")
                                getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                            }
                            if (vibrator != null && vibrator.hasVibrator()) {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                    vibrator.vibrate(
                                        VibrationEffect.createOneShot(42L, 235)
                                    )
                                } else {
                                    @Suppress("DEPRECATION")
                                    vibrator.vibrate(42L)
                                }
                            }
                            result.success(true)
                        } catch (_: Throwable) {
                            result.success(false)
                        }
                    }
                    "getLastLocation" -> {
                        val forceFresh = call.argument<Boolean>("forceFresh") ?: false
                        val hasCoarse = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.ACCESS_COARSE_LOCATION
                        ) == PackageManager.PERMISSION_GRANTED
                        val hasFine = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.ACCESS_FINE_LOCATION
                        ) == PackageManager.PERMISSION_GRANTED
                        if (!hasCoarse && !hasFine) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        try {
                            val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                            if (lm == null) {
                                result.success(null)
                                return@setMethodCallHandler
                            }
                            var best: Location? = null
                            val providers = listOf(
                                LocationManager.NETWORK_PROVIDER,
                                LocationManager.GPS_PROVIDER,
                                LocationManager.PASSIVE_PROVIDER
                            )
                            for (provider in providers) {
                                try {
                                    val loc = lm.getLastKnownLocation(provider)
                                    if (loc != null && (best == null || loc.time > best!!.time)) {
                                        best = loc
                                    }
                                } catch (_: Throwable) {
                                }
                            }
                            val nowMs = System.currentTimeMillis()
                            val isFresh = best != null &&
                                (nowMs - best!!.time) <= 10L * 60L * 1000L &&
                                best!!.accuracy <= 2500f

                            if (!forceFresh && isFresh) {
                                result.success(
                                    mapOf(
                                        "lat" to best!!.latitude,
                                        "lon" to best!!.longitude
                                    )
                                )
                            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                                val targetProvider = when {
                                    lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER) ->
                                        LocationManager.NETWORK_PROVIDER
                                    lm.isProviderEnabled(LocationManager.GPS_PROVIDER) ->
                                        LocationManager.GPS_PROVIDER
                                    else -> null
                                }
                                if (targetProvider == null) {
                                    if (best != null) {
                                        result.success(
                                            mapOf("lat" to best!!.latitude, "lon" to best!!.longitude)
                                        )
                                    } else {
                                        result.success(null)
                                    }
                                } else {
                                    val replied = AtomicBoolean(false)
                                    val cancelSignal = CancellationSignal()
                                    val fallback = best
                                    val timeoutRunnable = Runnable {
                                        if (replied.compareAndSet(false, true)) {
                                            try {
                                                cancelSignal.cancel()
                                            } catch (_: Throwable) {
                                            }
                                            if (fallback != null) {
                                                result.success(
                                                    mapOf("lat" to fallback.latitude, "lon" to fallback.longitude)
                                                )
                                            } else {
                                                result.success(null)
                                            }
                                        }
                                    }
                                    mainHandler.postDelayed(timeoutRunnable, 5000L)
                                    try {
                                        lm.getCurrentLocation(targetProvider, cancelSignal, mainExecutor) { loc ->
                                            mainHandler.removeCallbacks(timeoutRunnable)
                                            if (replied.compareAndSet(false, true)) {
                                                val chosen = loc ?: fallback
                                                if (chosen != null) {
                                                    result.success(
                                                        mapOf(
                                                            "lat" to chosen.latitude,
                                                            "lon" to chosen.longitude
                                                        )
                                                    )
                                                } else {
                                                    result.success(null)
                                                }
                                            }
                                        }
                                    } catch (_: Throwable) {
                                        mainHandler.removeCallbacks(timeoutRunnable)
                                        if (replied.compareAndSet(false, true)) {
                                            if (fallback != null) {
                                                result.success(
                                                    mapOf("lat" to fallback.latitude, "lon" to fallback.longitude)
                                                )
                                            } else {
                                                result.success(null)
                                            }
                                        }
                                    }
                                }
                            } else if (best != null) {
                                result.success(
                                    mapOf(
                                        "lat" to best!!.latitude,
                                        "lon" to best!!.longitude
                                    )
                                )
                            } else {
                                result.success(null)
                            }
                        } catch (_: Throwable) {
                            result.success(null)
                        }
                    }
                    "vibrateTick" -> {
                        try {
                            val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                                vm?.defaultVibrator
                            } else {
                                @Suppress("DEPRECATION")
                                getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                            }
                            if (vibrator != null && vibrator.hasVibrator()) {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                    vibrator.vibrate(
                                        VibrationEffect.createOneShot(18L, 90)
                                    )
                                } else {
                                    @Suppress("DEPRECATION")
                                    vibrator.vibrate(18L)
                                }
                            }
                            result.success(true)
                        } catch (_: Throwable) {
                            result.success(false)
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
                        val asSticker = call.argument<Boolean>("asSticker") ?: false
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
                                if (asSticker) {
                                    type = "image/png"
                                    putExtra("interactive_asset_uri", uri)
                                } else {
                                    setDataAndType(uri, "image/png")
                                }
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
                        val text = call.argument<String>("text")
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
                                if (!text.isNullOrEmpty()) {
                                    putExtra(Intent.EXTRA_TEXT, text)
                                }
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(Intent.createChooser(sendIntent, "Share"))
                            result.success(true)
                        } catch (t: Throwable) {
                            result.error("SHARE_FAILED", t.message ?: "Unable to share image", null)
                        }
                    }

                    "shareToPackage" -> {
                        val imagePath = call.argument<String>("imagePath")
                        val targetPkg = call.argument<String>("packageName")
                        val text = call.argument<String>("text")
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
                            val directIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "image/png"
                                putExtra(Intent.EXTRA_STREAM, uri)
                                if (!text.isNullOrEmpty()) {
                                    putExtra(Intent.EXTRA_TEXT, text)
                                }
                                if (!targetPkg.isNullOrEmpty()) {
                                    setPackage(targetPkg)
                                }
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            val resolved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                packageManager.queryIntentActivities(
                                    directIntent,
                                    PackageManager.ResolveInfoFlags.of(0)
                                )
                            } else {
                                @Suppress("DEPRECATION")
                                packageManager.queryIntentActivities(directIntent, 0)
                            }
                            if (resolved.isNotEmpty() && !targetPkg.isNullOrEmpty()) {
                                grantUriPermission(
                                    targetPkg,
                                    uri,
                                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                                )
                                startActivity(directIntent)
                                result.success("direct")
                            } else {
                                directIntent.setPackage(null)
                                startActivity(Intent.createChooser(directIntent, "Share"))
                                result.success("chooser")
                            }
                        } catch (t: Throwable) {
                            result.error("SHARE_FAILED", t.message ?: "Unable to share image", null)
                        }
                    }

                    "saveImageToGallery" -> {
                        val imagePath = call.argument<String>("imagePath")
                        val fileName = call.argument<String>("fileName") ?: "octave_share.png"
                        if (imagePath.isNullOrEmpty() || !File(imagePath).exists()) {
                            result.error("MISSING_FILE", "Image file not found", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val srcFile = File(imagePath)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                                val values = ContentValues().apply {
                                    put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                                    put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                                    put(
                                        MediaStore.Images.Media.RELATIVE_PATH,
                                        "${Environment.DIRECTORY_PICTURES}/Octave"
                                    )
                                }
                                val uri = contentResolver.insert(
                                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                                    values
                                ) ?: throw IllegalStateException("Could not create MediaStore entry")
                                contentResolver.openOutputStream(uri)?.use { out ->
                                    srcFile.inputStream().use { input -> input.copyTo(out) }
                                }
                                result.success(true)
                            } else {
                                @Suppress("DEPRECATION")
                                val dir = File(
                                    Environment.getExternalStoragePublicDirectory(
                                        Environment.DIRECTORY_PICTURES
                                    ),
                                    "Octave"
                                )
                                if (!dir.exists()) dir.mkdirs()
                                val dest = File(dir, fileName)
                                srcFile.copyTo(dest, overwrite = true)
                                MediaScannerConnection.scanFile(
                                    applicationContext,
                                    arrayOf(dest.absolutePath),
                                    arrayOf("image/png"),
                                    null
                                )
                                result.success(true)
                            }
                        } catch (t: Throwable) {
                            result.error("SAVE_FAILED", t.message ?: "Unable to save image", null)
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

        val widgetChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "octave/widget"
        )
        OctaveWidgetProvider.commandHandler = { cmd ->
            mainHandler.post {
                try {
                    widgetChannel.invokeMethod("command", cmd)
                } catch (_: Throwable) {
                }
            }
        }
        widgetChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "updateWidget" -> {
                    val title = call.argument<String>("title") ?: ""
                    val artist = call.argument<String>("artist") ?: ""
                    val artUrl = call.argument<String>("artUrl") ?: ""
                    val isPlaying = call.argument<Boolean>("isPlaying") ?: false
                    val accentColor = (call.argument<Number>("accentColor")?.toInt())
                        ?: 0xFF4285F4.toInt()
                    OctaveWidgetProvider.saveAndRefresh(
                        applicationContext,
                        title = title,
                        artist = artist,
                        artUrl = artUrl,
                        isPlaying = isPlaying,
                        accentColor = accentColor
                    )
                    result.success(true)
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
        OctaveWidgetProvider.commandHandler = null
        try {
            equalizer?.release()
            bassBoost?.release()
        } catch (_: Throwable) {
        }
        equalizer = null
        bassBoost = null
        downloadExecutor.shutdownNow()
        super.onDestroy()
    }
}
