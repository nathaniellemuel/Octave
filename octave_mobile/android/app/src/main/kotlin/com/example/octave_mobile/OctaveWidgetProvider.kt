package com.example.octave_mobile

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.os.Build
import android.view.KeyEvent
import android.widget.RemoteViews
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

class OctaveWidgetProvider : AppWidgetProvider() {

    companion object {
        const val ACTION_PREV = "com.octave.music.WIDGET_PREV"
        const val ACTION_PLAY_PAUSE = "com.octave.music.WIDGET_PLAY_PAUSE"
        const val ACTION_NEXT = "com.octave.music.WIDGET_NEXT"

        private const val PREFS_NAME = "octave_widget_prefs"
        private const val KEY_TITLE = "title"
        private const val KEY_ARTIST = "artist"
        private const val KEY_ART_URL = "art_url"
        private const val KEY_PLAYING = "is_playing"
        private const val KEY_ACCENT = "accent_color"
        private const val KEY_CACHED_ART_URL = "cached_art_url"

        private val artExecutor = Executors.newSingleThreadExecutor()

        @Volatile
        var commandHandler: ((String) -> Unit)? = null

        fun saveAndRefresh(
            context: Context,
            title: String,
            artist: String,
            artUrl: String,
            isPlaying: Boolean,
            accentColor: Int
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit()
                .putString(KEY_TITLE, title)
                .putString(KEY_ARTIST, artist)
                .putString(KEY_ART_URL, artUrl)
                .putBoolean(KEY_PLAYING, isPlaying)
                .putInt(KEY_ACCENT, accentColor)
                .apply()

            refreshAll(context)
        }

        fun refreshAll(context: Context) {
            val appCtx = context.applicationContext
            val manager = AppWidgetManager.getInstance(appCtx)
            val ids = manager.getAppWidgetIds(
                ComponentName(appCtx, OctaveWidgetProvider::class.java)
            )
            if (ids.isEmpty()) return

            val prefs = appCtx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val title = prefs.getString(KEY_TITLE, "") ?: ""
            val artist = prefs.getString(KEY_ARTIST, "") ?: ""
            val artUrl = prefs.getString(KEY_ART_URL, "") ?: ""
            val isPlaying = prefs.getBoolean(KEY_PLAYING, false)
            val accentColor = prefs.getInt(KEY_ACCENT, 0xFF4285F4.toInt())

            val views = buildRemoteViews(
                appCtx,
                title = title,
                artist = artist,
                isPlaying = isPlaying,
                accentColor = accentColor,
                artBitmap = loadCachedArtIfMatch(appCtx, prefs, artUrl)
            )
            for (id in ids) {
                manager.updateAppWidget(id, views)
            }

            if (artUrl.isNotEmpty() && prefs.getString(KEY_CACHED_ART_URL, "") != artUrl) {
                artExecutor.execute {
                    val bmp = fetchAndCacheRoundedArt(appCtx, prefs, artUrl)
                    if (bmp != null) {
                        val updated = buildRemoteViews(
                            appCtx,
                            title = title,
                            artist = artist,
                            isPlaying = isPlaying,
                            accentColor = accentColor,
                            artBitmap = bmp
                        )
                        val latestIds = manager.getAppWidgetIds(
                            ComponentName(appCtx, OctaveWidgetProvider::class.java)
                        )
                        for (id in latestIds) {
                            manager.updateAppWidget(id, updated)
                        }
                    }
                }
            }
        }

        private fun buildRemoteViews(
            context: Context,
            title: String,
            artist: String,
            isPlaying: Boolean,
            accentColor: Int,
            artBitmap: Bitmap?
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.octave_widget)
            val hasTrack = title.isNotEmpty()

            views.setTextViewText(
                R.id.widget_badge,
                if (hasTrack) (if (isPlaying) "OCTAVE • PLAYING" else "OCTAVE • PAUSED") else "OCTAVE"
            )
            views.setTextViewText(
                R.id.widget_title,
                if (hasTrack) title else "Not playing"
            )
            views.setTextViewText(
                R.id.widget_artist,
                if (hasTrack) (if (artist.isNotEmpty()) artist else "Octave") else "Tap to open Octave"
            )
            views.setImageViewResource(
                R.id.widget_btn_play,
                if (isPlaying) R.drawable.ic_widget_pause else R.drawable.ic_widget_play
            )

            if (artBitmap != null) {
                views.setImageViewBitmap(R.id.widget_art, artBitmap)
            } else {
                views.setImageViewResource(R.id.widget_art, R.mipmap.ic_launcher)
            }

            val ambient = renderAmbientBackdrop(accentColor, hasTrack)
            views.setImageViewBitmap(R.id.widget_ambient_bg, ambient)

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0

            val openPending = PendingIntent.getActivity(context, 100, launchIntent, pendingFlags)
            views.setOnClickPendingIntent(R.id.widget_root, openPending)

            views.setOnClickPendingIntent(
                R.id.widget_btn_prev,
                actionPendingIntent(context, ACTION_PREV, 101, pendingFlags)
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_play,
                actionPendingIntent(context, ACTION_PLAY_PAUSE, 102, pendingFlags)
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_next,
                actionPendingIntent(context, ACTION_NEXT, 103, pendingFlags)
            )
            return views
        }

        private fun actionPendingIntent(
            context: Context,
            action: String,
            requestCode: Int,
            flags: Int
        ): PendingIntent {
            val intent = Intent(context, OctaveWidgetProvider::class.java).apply {
                this.action = action
            }
            return PendingIntent.getBroadcast(context, requestCode, intent, flags)
        }

        private fun renderAmbientBackdrop(accentColor: Int, hasTrack: Boolean): Bitmap {
            val w = 320
            val h = 140
            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            val radius = 34f

            val baseDark = Color.parseColor("#16161D")
            val tintTopLeft = if (hasTrack) blendColor(accentColor, baseDark, 0.34f) else Color.parseColor("#21212B")
            val tintBottomRight = if (hasTrack) blendColor(accentColor, Color.parseColor("#101016"), 0.14f) else Color.parseColor("#13131A")

            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = LinearGradient(
                    0f,
                    0f,
                    w.toFloat(),
                    h.toFloat(),
                    tintTopLeft,
                    tintBottomRight,
                    Shader.TileMode.CLAMP
                )
            }
            canvas.drawRoundRect(RectF(0f, 0f, w.toFloat(), h.toFloat()), radius, radius, paint)

            val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = 2f
                color = Color.argb(42, 255, 255, 255)
            }
            canvas.drawRoundRect(RectF(1f, 1f, w - 1f, h - 1f), radius, radius, strokePaint)
            return bmp
        }

        private fun blendColor(fg: Int, bg: Int, ratio: Float): Int {
            val inv = 1f - ratio
            val r = (Color.red(fg) * ratio + Color.red(bg) * inv).toInt().coerceIn(0, 255)
            val g = (Color.green(fg) * ratio + Color.green(bg) * inv).toInt().coerceIn(0, 255)
            val b = (Color.blue(fg) * ratio + Color.blue(bg) * inv).toInt().coerceIn(0, 255)
            return Color.rgb(r, g, b)
        }

        private fun loadCachedArtIfMatch(
            context: Context,
            prefs: android.content.SharedPreferences,
            artUrl: String
        ): Bitmap? {
            if (artUrl.isEmpty()) return null
            if (prefs.getString(KEY_CACHED_ART_URL, "") != artUrl) return null
            val file = File(context.cacheDir, "octave_widget_art.png")
            if (!file.exists()) return null
            return try {
                BitmapFactory.decodeFile(file.absolutePath)
            } catch (_: Throwable) {
                null
            }
        }

        private fun fetchAndCacheRoundedArt(
            context: Context,
            prefs: android.content.SharedPreferences,
            artUrl: String
        ): Bitmap? {
            return try {
                val conn = (URL(artUrl).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 5000
                    readTimeout = 5000
                    setRequestProperty("User-Agent", "OctaveMusic/0.4.0")
                }
                val raw = conn.inputStream.use { BitmapFactory.decodeStream(it) }
                conn.disconnect()
                if (raw == null) return null
                val rounded = makeRoundedSquareBitmap(raw, 220, 38f)
                if (raw != rounded) raw.recycle()
                val file = File(context.cacheDir, "octave_widget_art.png")
                file.outputStream().use { out ->
                    rounded.compress(Bitmap.CompressFormat.PNG, 95, out)
                }
                prefs.edit().putString(KEY_CACHED_ART_URL, artUrl).apply()
                rounded
            } catch (_: Throwable) {
                null
            }
        }

        private fun makeRoundedSquareBitmap(src: Bitmap, sizePx: Int, radiusPx: Float): Bitmap {
            val out = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(out)
            val shader = BitmapShader(src, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
            val scale = maxOf(
                sizePx.toFloat() / src.width.coerceAtLeast(1),
                sizePx.toFloat() / src.height.coerceAtLeast(1)
            )
            val dx = (sizePx - src.width * scale) / 2f
            val dy = (sizePx - src.height * scale) / 2f
            val matrix = Matrix().apply {
                setScale(scale, scale)
                postTranslate(dx, dy)
            }
            shader.setLocalMatrix(matrix)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                this.shader = shader
            }
            canvas.drawRoundRect(
                RectF(0f, 0f, sizePx.toFloat(), sizePx.toFloat()),
                radiusPx,
                radiusPx,
                paint
            )
            return out
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        refreshAll(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val cmd = when (intent.action) {
            ACTION_PREV -> "previous"
            ACTION_PLAY_PAUSE -> "toggle"
            ACTION_NEXT -> "next"
            else -> null
        } ?: return

        val handler = commandHandler
        if (handler != null) {
            handler.invoke(cmd)
            return
        }

        val keyCode = when (cmd) {
            "previous" -> KeyEvent.KEYCODE_MEDIA_PREVIOUS
            "next" -> KeyEvent.KEYCODE_MEDIA_NEXT
            else -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
        }
        try {
            val mediaIntent = Intent(Intent.ACTION_MEDIA_BUTTON).apply {
                component = ComponentName(
                    context,
                    "com.ryanheise.audioservice.MediaButtonReceiver"
                )
                putExtra(
                    Intent.EXTRA_KEY_EVENT,
                    KeyEvent(KeyEvent.ACTION_DOWN, keyCode)
                )
            }
            context.sendBroadcast(mediaIntent)
        } catch (_: Throwable) {
            val launch = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            context.startActivity(launch)
        }
    }
}
