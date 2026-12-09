package video.play.`in`

import android.Manifest
import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.app.RemoteAction
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.graphics.drawable.Icon
import android.media.AudioManager
import android.media.MediaScannerConnection
import android.os.Build
import android.util.Rational
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.view.WindowManager
import android.provider.MediaStore
import android.provider.ContactsContract
import android.database.Cursor

class MainActivity : FlutterFragmentActivity() {
    private val CHANNEL = "video.play.in.link_saver/media_scanner"
    private val PIP_CHANNEL = "video.play.in.link_saver/pip"
    private val MEDIA_NOTIF_CHANNEL = "video.play.in.link_saver/media_notification"
    private var methodChannel: MethodChannel? = null
    private var pipChannel: MethodChannel? = null
    private var mediaNotifChannel: MethodChannel? = null
    private var isPipEnabled: Boolean = false
    private var isVideoPlaying: Boolean = false
    private var isCallPip: Boolean = false
    private var currentAspectRatio: Rational = Rational(16, 9)

    private var mediaSession: android.media.session.MediaSession? = null
    private val MEDIA_NOTIFICATION_ID = 999
    private val MEDIA_CHANNEL_ID = "media_playback_controls_channel_v3"
    private val ACTION_MEDIA_REWIND = "video.play.in.link_saver.MEDIA_REWIND"
    private val ACTION_MEDIA_PLAY_PAUSE = "video.play.in.link_saver.MEDIA_PLAY_PAUSE"
    private val ACTION_MEDIA_FORWARD = "video.play.in.link_saver.MEDIA_FORWARD"
    private val ACTION_MEDIA_STOP = "video.play.in.link_saver.MEDIA_STOP"

    private var mediaRecorder: android.media.MediaRecorder? = null
    private var currentRecordingPath: String? = null
    private var recordingStartTime: Long = 0

    private val ACTION_PIP_CONTROL = "video.play.in.link_saver.PIP_CONTROL"
    private val EXTRA_CONTROL_TYPE = "control_type"
    private val CONTROL_TYPE_PLAY_PAUSE = 1

    private var soundEffectPool: android.media.SoundPool? = null
    private val soundCache = mutableMapOf<String, Int>()

    private fun initSoundEffectPool() {
        if (soundEffectPool == null) {
            soundEffectPool = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                val attrs = android.media.AudioAttributes.Builder()
                    .setUsage(android.media.AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                android.media.SoundPool.Builder()
                    .setMaxStreams(8)
                    .setAudioAttributes(attrs)
                    .build()
            } else {
                @Suppress("DEPRECATION")
                android.media.SoundPool(8, AudioManager.STREAM_SYSTEM, 0)
            }
        }
    }

    private fun playSoundEffect(assetKey: String, volume: Float) {
        try {
            initSoundEffectPool()
            val pool = soundEffectPool ?: return
            val cachedSoundId = soundCache[assetKey]
            if (cachedSoundId != null && cachedSoundId > 0) {
                pool.play(cachedSoundId, volume, volume, 1, 0, 1.0f)
                return
            }
            val flutterLoader = io.flutter.FlutterInjector.instance().flutterLoader()
            val assetLookup = flutterLoader.getLookupKeyForAsset(assetKey)
            val soundId: Int = try {
                val afd = assets.openFd(assetLookup)
                val id = pool.load(afd, 1)
                try { afd.close() } catch (_: Exception) {}
                id
            } catch (_: Exception) {
                val tempFile = java.io.File(cacheDir, "snd_${assetKey.hashCode()}.tmp")
                if (!tempFile.exists()) {
                    assets.open(assetLookup).use { input ->
                        tempFile.outputStream().use { output ->
                            input.copyTo(output)
                        }
                    }
                }
                pool.load(tempFile.absolutePath, 1)
            }
            if (soundId > 0) {
                soundCache[assetKey] = soundId
                pool.setOnLoadCompleteListener { sp, sampleId, status ->
                    if (status == 0 && sampleId == soundId) {
                        sp.play(sampleId, volume, volume, 1, 0, 1.0f)
                    }
                }
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "playSoundEffect error: ${e.message}")
        }
    }

    private val pipReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent == null || intent.action != ACTION_PIP_CONTROL) return
            val controlType = intent.getIntExtra(EXTRA_CONTROL_TYPE, 0)
            if (controlType == CONTROL_TYPE_PLAY_PAUSE) {
                pipChannel?.invokeMethod("onPipAction", "play_pause")
                methodChannel?.invokeMethod("onPipAction", "play_pause")
            }
        }
    }

    private val mediaNotifReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val action = intent?.action ?: return
            when (action) {
                ACTION_MEDIA_REWIND -> mediaNotifChannel?.invokeMethod("onMediaAction", "rewind_10")
                ACTION_MEDIA_PLAY_PAUSE -> mediaNotifChannel?.invokeMethod("onMediaAction", "play_pause")
                ACTION_MEDIA_FORWARD -> mediaNotifChannel?.invokeMethod("onMediaAction", "forward_10")
                ACTION_MEDIA_STOP -> {
                    dismissNativeMediaNotification()
                    mediaNotifChannel?.invokeMethod("onMediaAction", "stop")
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes.layoutInDisplayCutoutMode =
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {

        super.configureFlutterEngine(flutterEngine)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        pipChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PIP_CHANNEL)
        mediaNotifChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MEDIA_NOTIF_CHANNEL)

        mediaNotifChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "showMediaNotification" -> {
                    val title = call.argument<String>("title") ?: "CNEVOZ Player"
                    val subtitle = call.argument<String>("subtitle") ?: "Playing in background"
                    val isPlaying = call.argument<Boolean>("isPlaying") ?: false
                    val positionMs = (call.argument<Number>("positionMs") ?: 0L).toLong()
                    val durationMs = (call.argument<Number>("durationMs") ?: 0L).toLong()
                    val thumbBytes = call.argument<ByteArray>("thumbnailBytes")
                    showNativeMediaNotification(
                        title = title,
                        subtitle = subtitle,
                        isPlaying = isPlaying,
                        positionMs = positionMs,
                        durationMs = durationMs,
                        thumbBytes = thumbBytes
                    )
                    result.success(true)
                }
                "dismissMediaNotification" -> {
                    dismissNativeMediaNotification()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        val iconChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "video.play.in.link_saver/app_icon")
        iconChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setAppIcon" -> {
                    val iconName = call.argument<String>("iconName")
                    val success = setDynamicAppIcon(iconName)
                    result.success(success)
                }
                "getCurrentIcon" -> {
                    result.success(getCurrentDynamicAppIcon())
                }
                else -> result.notImplemented()
            }
        }

        try {
            val filter = IntentFilter(ACTION_PIP_CONTROL)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(pipReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(pipReceiver, filter)
            }
        } catch (_: Exception) {}

        try {
            val mediaFilter = IntentFilter().apply {
                addAction(ACTION_MEDIA_REWIND)
                addAction(ACTION_MEDIA_PLAY_PAUSE)
                addAction(ACTION_MEDIA_FORWARD)
                addAction(ACTION_MEDIA_STOP)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(mediaNotifReceiver, mediaFilter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(mediaNotifReceiver, mediaFilter)
            }
        } catch (_: Exception) {}

        val handlePipCall: (io.flutter.plugin.common.MethodCall, MethodChannel.Result) -> Boolean = { call, result ->
            when (call.method) {
                "setPipEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val isPlaying = call.argument<Boolean>("isPlaying") ?: enabled
                    val aspect = call.argument<Double>("aspectRatio")
                    val isCall = call.argument<Boolean>("isCall") ?: false

                    if (aspect != null && aspect > 0.42 && aspect < 2.39) {
                        val num = (aspect * 1000).toInt()
                        val den = 1000
                        currentAspectRatio = Rational(num, den)
                    } else {
                        currentAspectRatio = Rational(16, 9)
                    }

                    isPipEnabled = enabled
                    isVideoPlaying = isPlaying
                    isCallPip = isCall
                    updatePipParams()
                    result.success(true)
                    true
                }
                "enterPip", "enterPipMode" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        try {
                            val builder = PictureInPictureParams.Builder()
                                .setAspectRatio(currentAspectRatio)
                            val entered = enterPictureInPictureMode(builder.build())
                            result.success(entered)
                        } catch (e: Exception) {
                            result.error("PIP_ERROR", e.message, null)
                        }
                    } else {
                        result.success(false)
                    }
                    true
                }
                "isPipSupported" -> {
                    val supported = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
                    result.success(supported)
                    true
                }
                "isInPip" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        result.success(isInPictureInPictureMode)
                    } else {
                        result.success(false)
                    }
                    true
                }
                else -> false
            }
        }

        pipChannel?.setMethodCallHandler { call, result ->
            if (!handlePipCall(call, result)) {
                result.notImplemented()
            }
        }

        methodChannel?.setMethodCallHandler { call, result ->
            if (handlePipCall(call, result)) {
                return@setMethodCallHandler
            }
            when (call.method) {
                "getAppVersion" -> {
                    try {
                        val pInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
                        } else {
                            @Suppress("DEPRECATION")
                            packageManager.getPackageInfo(packageName, 0)
                        }
                        result.success(pInfo.versionName ?: "")
                    } catch (_: Exception) {
                        result.success("")
                    }
                }
                "playSoundEffect" -> {
                    val asset = call.argument<String>("asset") ?: ""
                    val volume = (call.argument<Double>("volume") ?: 0.65).toFloat()
                    if (asset.isNotEmpty()) {
                        playSoundEffect(asset, volume)
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                "scanFile" -> {
                    val path = call.argument<String>("path")
                    val mimeType = call.argument<String>("mimeType")
                    if (path != null) {
                        MediaScannerConnection.scanFile(
                            applicationContext,
                            arrayOf(path),
                            if (mimeType != null) arrayOf(mimeType) else null
                        ) { _, _ -> }
                        result.success(true)
                    } else {
                        result.error("INVALID_PATH", "Path was null", null)
                    }
                }
                "requestStoragePermission" -> {
                    try {
                        val permissionsToRequest = mutableListOf<String>()
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_IMAGES) != PackageManager.PERMISSION_GRANTED) {
                                permissionsToRequest.add(Manifest.permission.READ_MEDIA_IMAGES)
                            }
                            if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_VIDEO) != PackageManager.PERMISSION_GRANTED) {
                                permissionsToRequest.add(Manifest.permission.READ_MEDIA_VIDEO)
                            }
                            if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                                permissionsToRequest.add(Manifest.permission.READ_MEDIA_AUDIO)
                            }
                            if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                permissionsToRequest.add(Manifest.permission.POST_NOTIFICATIONS)
                            }
                        } else {
                            if (ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                                permissionsToRequest.add(Manifest.permission.WRITE_EXTERNAL_STORAGE)
                                permissionsToRequest.add(Manifest.permission.READ_EXTERNAL_STORAGE)
                            }
                        }
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED) {
                            permissionsToRequest.add(Manifest.permission.READ_CONTACTS)
                        }

                        if (permissionsToRequest.isNotEmpty()) {
                            ActivityCompat.requestPermissions(this, permissionsToRequest.toTypedArray(), 101)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("PERMISSION_ERROR", e.message, null)
                    }
                }
                "getDeviceMedia" -> {
                    val limit = call.argument<Int>("limit") ?: 120
                    java.util.concurrent.Executors.newSingleThreadExecutor().execute {
                        try {
                            val mediaList = fetchDeviceMedia(limit)
                            runOnUiThread { result.success(mediaList) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("MEDIA_FETCH_ERROR", e.message, null) }
                        }
                    }
                }
                "getVideoThumbnail" -> {
                    val path = call.argument<String>("path")
                    if (path != null) {
                        java.util.concurrent.Executors.newSingleThreadExecutor().execute {
                            try {
                                val file = java.io.File(path)
                                if (file.exists()) {
                                    val bitmap: android.graphics.Bitmap? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                                        android.media.ThumbnailUtils.createVideoThumbnail(file, android.util.Size(320, 320), null)
                                    } else {
                                        @Suppress("DEPRECATION")
                                        android.media.ThumbnailUtils.createVideoThumbnail(path, MediaStore.Images.Thumbnails.MINI_KIND)
                                    }
                                    if (bitmap != null) {
                                        val stream = java.io.ByteArrayOutputStream()
                                        bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 75, stream)
                                        val bytes = stream.toByteArray()
                                        runOnUiThread { result.success(bytes) }
                                        return@execute
                                    }
                                }
                                runOnUiThread { result.success(null) }
                            } catch (e: Exception) {
                                runOnUiThread { result.success(null) }
                            }
                        }
                    } else {
                        result.success(null)
                    }
                }
                "getDeviceFiles" -> {
                    val limit = call.argument<Int>("limit") ?: 100
                    java.util.concurrent.Executors.newSingleThreadExecutor().execute {
                        try {
                            val fileList = fetchDeviceFiles(limit)
                            runOnUiThread { result.success(fileList) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("FILES_FETCH_ERROR", e.message, null) }
                        }
                    }
                }
                "getDeviceContacts" -> {
                    java.util.concurrent.Executors.newSingleThreadExecutor().execute {
                        try {
                            val contactList = fetchDeviceContacts()
                            runOnUiThread { result.success(contactList) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("CONTACTS_FETCH_ERROR", e.message, null) }
                        }
                    }
                }
                "getDeviceAudio" -> {
                    val limit = call.argument<Int>("limit") ?: 100
                    java.util.concurrent.Executors.newSingleThreadExecutor().execute {
                        try {
                            val audioList = fetchDeviceAudio(limit)
                            runOnUiThread { result.success(audioList) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("AUDIO_FETCH_ERROR", e.message, null) }
                        }
                    }
                }
                "setSecureScreen" -> {
                    val isSecure = call.argument<Boolean>("enabled") ?: false
                    try {
                        if (isSecure) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SECURE_ERROR", e.message, null)
                    }
                }
                "resetBrightness" -> {
                    try {
                        val lp = window.attributes
                        lp.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                        window.attributes = lp
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("BRIGHTNESS_ERROR", e.message, null)
                    }
                }
                "setBrightness" -> {
                    val brightness = call.argument<Double>("brightness")?.toFloat()
                    try {
                        val lp = window.attributes
                        if (brightness == null || brightness < 0f) {
                            lp.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                        } else {
                            lp.screenBrightness = brightness.coerceIn(0.01f, 1.0f)
                        }
                        window.attributes = lp
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("BRIGHTNESS_ERROR", e.message, null)
                    }
                }

                "getBrightness" -> {
                    try {
                        val lp = window.attributes
                        val cur = if (lp.screenBrightness < 0f) 0.5f else lp.screenBrightness
                        result.success(cur.toDouble())
                    } catch (e: Exception) {
                        result.success(0.5)
                    }
                }
                "setVolume" -> {
                    val volume = call.argument<Double>("volume") ?: 0.5
                    try {
                        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                        if (audioManager != null) {
                            val maxVol = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                            val targetIndex = (volume * maxVol).toInt().coerceIn(0, maxVol)
                            audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, targetIndex, 0)
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    } catch (e: Exception) {
                        result.error("VOLUME_ERROR", e.message, null)
                    }
                }
                "getVolume" -> {
                    try {
                        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                        if (audioManager != null) {
                            val maxVol = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                            val curVol = audioManager.getStreamVolume(AudioManager.STREAM_MUSIC)
                            val ratio = if (maxVol > 0) curVol.toDouble() / maxVol.toDouble() else 0.5
                            result.success(ratio)
                        } else {
                            result.success(0.5)
                        }
                    } catch (e: Exception) {
                        result.success(0.5)
                    }
                }
                "setMediaAudioMode" -> {
                    try {
                        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                        if (audioManager != null) {
                            audioManager.mode = AudioManager.MODE_NORMAL
                            audioManager.isSpeakerphoneOn = true
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                try {
                                    audioManager.clearCommunicationDevice()
                                } catch (_: Exception) {}
                            }
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    } catch (e: Exception) {
                        result.error("AUDIO_MODE_ERROR", e.message, null)
                    }
                }
                "setScreenOrientation" -> {
                    val mode = call.argument<String>("mode") ?: "sensor"
                    try {
                        when (mode) {
                            "sensor", "auto", "full_sensor" -> {
                                requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_FULL_SENSOR
                            }
                            "sensor_landscape" -> {
                                requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                            }
                            "landscape_left" -> {
                                requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE
                            }
                            "landscape_right" -> {
                                requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_REVERSE_LANDSCAPE
                            }
                            "portrait" -> {
                                requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
                            }
                            "unspecified" -> {
                                requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
                            }
                            else -> {
                                requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_FULL_SENSOR
                            }
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ORIENTATION_ERROR", e.message, null)
                    }
                }
                "startAudioRecording" -> {
                    try {
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.RECORD_AUDIO), 102)
                            result.error("PERMISSION_DENIED", "Microphone permission required", null)
                            return@setMethodCallHandler
                        }

                        val outputDir = cacheDir
                        val audioFile = java.io.File(outputDir, "voice_${System.currentTimeMillis()}.m4a")
                        currentRecordingPath = audioFile.absolutePath

                        val recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            android.media.MediaRecorder(this)
                        } else {
                            @Suppress("DEPRECATION")
                            android.media.MediaRecorder()
                        }

                        recorder.setAudioSource(android.media.MediaRecorder.AudioSource.MIC)
                        recorder.setOutputFormat(android.media.MediaRecorder.OutputFormat.MPEG_4)
                        recorder.setAudioEncoder(android.media.MediaRecorder.AudioEncoder.AAC)
                        recorder.setAudioEncodingBitRate(128000)
                        recorder.setAudioSamplingRate(44100)
                        recorder.setOutputFile(currentRecordingPath)
                        recorder.prepare()
                        recorder.start()

                        mediaRecorder = recorder
                        recordingStartTime = System.currentTimeMillis()
                        result.success(currentRecordingPath)
                    } catch (e: Exception) {
                        currentRecordingPath = null
                        mediaRecorder = null
                        result.error("RECORDING_START_FAILED", e.message, null)
                    }
                }
                "stopAudioRecording" -> {
                    try {
                        val recorder = mediaRecorder
                        val path = currentRecordingPath
                        val durationMs = if (recordingStartTime > 0) System.currentTimeMillis() - recordingStartTime else 0

                        if (recorder != null && path != null) {
                            try {
                                recorder.stop()
                            } catch (_: Exception) {}
                            recorder.release()
                            mediaRecorder = null
                            currentRecordingPath = null
                            recordingStartTime = 0

                            val resultMap = HashMap<String, Any>()
                            resultMap["path"] = path
                            resultMap["durationMs"] = durationMs
                            result.success(resultMap)
                        } else {
                            result.error("NO_RECORDING", "No active recording found", null)
                        }
                    } catch (e: Exception) {
                        result.error("RECORDING_STOP_FAILED", e.message, null)
                    }
                }
                "cancelAudioRecording" -> {
                    try {
                        val recorder = mediaRecorder
                        val path = currentRecordingPath
                        if (recorder != null) {
                            try {
                                recorder.stop()
                            } catch (_: Exception) {}
                            recorder.release()
                        }
                        if (path != null) {
                            val f = java.io.File(path)
                            if (f.exists()) f.delete()
                        }
                        mediaRecorder = null
                        currentRecordingPath = null
                        recordingStartTime = 0
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "hasAudioRecordPermission" -> {
                    val granted = ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
                    result.success(granted)
                }
                "requestAudioRecordPermission" -> {
                    if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.RECORD_AUDIO), 102)
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun updatePipParams() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                val builder = PictureInPictureParams.Builder()
                    .setAspectRatio(currentAspectRatio)

                if (!isCallPip) {
                    // Add Remote Action for Play / Pause in PiP window (like YouTube)
                    val actions = ArrayList<RemoteAction>()
                    val actionIntent = Intent(ACTION_PIP_CONTROL).putExtra(EXTRA_CONTROL_TYPE, CONTROL_TYPE_PLAY_PAUSE)
                    val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    } else {
                        PendingIntent.FLAG_UPDATE_CURRENT
                    }
                    val pendingIntent = PendingIntent.getBroadcast(this, 100, actionIntent, flags)

                    val iconRes = if (isVideoPlaying) {
                        android.R.drawable.ic_media_pause
                    } else {
                        android.R.drawable.ic_media_play
                    }
                    val title = if (isVideoPlaying) "Pause" else "Play"
                    val action = RemoteAction(Icon.createWithResource(this, iconRes), title, title, pendingIntent)
                    actions.add(action)
                    builder.setActions(actions)
                } else {
                    builder.setActions(emptyList())
                }

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    builder.setAutoEnterEnabled(isPipEnabled && isVideoPlaying)
                }

                setPictureInPictureParams(builder.build())
            } catch (_: Exception) {
            }
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && isPipEnabled && isVideoPlaying) {
            try {
                val builder = PictureInPictureParams.Builder()
                    .setAspectRatio(currentAspectRatio)
                enterPictureInPictureMode(builder.build())
            } catch (_: Exception) {
            }
        }
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        methodChannel?.invokeMethod("onPipModeChanged", isInPictureInPictureMode)
        pipChannel?.invokeMethod("onPipModeChanged", isInPictureInPictureMode)
    }

    private fun ensureMediaSession(): android.media.session.MediaSession {
        val existing = mediaSession
        if (existing != null) return existing
        val session = android.media.session.MediaSession(this, "CnevozMediaSession")
        session.setCallback(object : android.media.session.MediaSession.Callback() {
            override fun onPlay() {
                mediaNotifChannel?.invokeMethod("onMediaAction", "play_pause")
            }

            override fun onPause() {
                mediaNotifChannel?.invokeMethod("onMediaAction", "play_pause")
            }

            override fun onRewind() {
                mediaNotifChannel?.invokeMethod("onMediaAction", "rewind_10")
            }

            override fun onFastForward() {
                mediaNotifChannel?.invokeMethod("onMediaAction", "forward_10")
            }

            override fun onSeekTo(pos: Long) {
                mediaNotifChannel?.invokeMethod("onMediaSeek", pos)
            }

            override fun onStop() {
                dismissNativeMediaNotification()
                mediaNotifChannel?.invokeMethod("onMediaAction", "stop")
            }
        })
        mediaSession = session
        return session
    }

    private fun mediaActionPendingIntent(action: String, requestCode: Int): PendingIntent {
        val intent = Intent(action).setPackage(packageName)
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getBroadcast(this, requestCode, intent, flags)
    }

    private fun showNativeMediaNotification(
        title: String,
        subtitle: String,
        isPlaying: Boolean,
        positionMs: Long,
        durationMs: Long,
        thumbBytes: ByteArray?
    ) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                if (nm.getNotificationChannel(MEDIA_CHANNEL_ID) == null) {
                    val channel = android.app.NotificationChannel(
                        MEDIA_CHANNEL_ID,
                        "Media Playback Controls",
                        android.app.NotificationManager.IMPORTANCE_LOW
                    ).apply {
                        description = "YouTube-style controls for background playback"
                        setShowBadge(false)
                        setSound(null, null)
                        enableVibration(false)
                    }
                    nm.createNotificationChannel(channel)
                }
            }

            val session = ensureMediaSession()
            session.isActive = true

            var thumbBitmap: android.graphics.Bitmap? = null
            if (thumbBytes != null && thumbBytes.isNotEmpty()) {
                try {
                    thumbBitmap = android.graphics.BitmapFactory.decodeByteArray(thumbBytes, 0, thumbBytes.size)
                } catch (_: Exception) {}
            }

            val metaBuilder = android.media.MediaMetadata.Builder()
                .putString(android.media.MediaMetadata.METADATA_KEY_TITLE, title)
                .putString(android.media.MediaMetadata.METADATA_KEY_ARTIST, subtitle)
            if (durationMs > 0L) {
                metaBuilder.putLong(android.media.MediaMetadata.METADATA_KEY_DURATION, durationMs)
            }
            if (thumbBitmap != null) {
                metaBuilder.putBitmap(android.media.MediaMetadata.METADATA_KEY_ALBUM_ART, thumbBitmap)
            }
            session.setMetadata(metaBuilder.build())

            val stateCode = if (isPlaying) {
                android.media.session.PlaybackState.STATE_PLAYING
            } else {
                android.media.session.PlaybackState.STATE_PAUSED
            }
            val actionsMask =
                android.media.session.PlaybackState.ACTION_PLAY or
                    android.media.session.PlaybackState.ACTION_PAUSE or
                    android.media.session.PlaybackState.ACTION_PLAY_PAUSE or
                    android.media.session.PlaybackState.ACTION_REWIND or
                    android.media.session.PlaybackState.ACTION_FAST_FORWARD or
                    android.media.session.PlaybackState.ACTION_SEEK_TO or
                    android.media.session.PlaybackState.ACTION_STOP
            val stateBuilder = android.media.session.PlaybackState.Builder()
                .setActions(actionsMask)
                .setState(stateCode, positionMs.coerceAtLeast(0L), if (isPlaying) 1.0f else 0.0f)
            session.setPlaybackState(stateBuilder.build())

            val openIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val openFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val openPendingIntent = PendingIntent.getActivity(this, 900, openIntent, openFlags)

            val rewindPi = mediaActionPendingIntent(ACTION_MEDIA_REWIND, 901)
            val playPausePi = mediaActionPendingIntent(ACTION_MEDIA_PLAY_PAUSE, 902)
            val forwardPi = mediaActionPendingIntent(ACTION_MEDIA_FORWARD, 903)
            val stopPi = mediaActionPendingIntent(ACTION_MEDIA_STOP, 904)

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                android.app.Notification.Builder(this, MEDIA_CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                android.app.Notification.Builder(this)
            }

            val playPauseIcon = if (isPlaying) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play
            val playPauseLabel = if (isPlaying) "Pause" else "Play"

            @Suppress("DEPRECATION")
            builder
                .setSmallIcon(R.mipmap.launcher_icon)
                .setContentTitle(title)
                .setContentText(subtitle)
                .setSubText("CNEVOZ")
                .setContentIntent(openPendingIntent)
                .setDeleteIntent(stopPi)
                .setOngoing(false)
                .setAutoCancel(false)
                .setOnlyAlertOnce(true)
                .setShowWhen(false)
                .setVisibility(android.app.Notification.VISIBILITY_PUBLIC)
                .setCategory(android.app.Notification.CATEGORY_TRANSPORT)
                .addAction(
                    android.app.Notification.Action.Builder(
                        android.graphics.drawable.Icon.createWithResource(this, android.R.drawable.ic_media_rew),
                        "Rewind 10s",
                        rewindPi
                    ).build()
                )
                .addAction(
                    android.app.Notification.Action.Builder(
                        android.graphics.drawable.Icon.createWithResource(this, playPauseIcon),
                        playPauseLabel,
                        playPausePi
                    ).build()
                )
                .addAction(
                    android.app.Notification.Action.Builder(
                        android.graphics.drawable.Icon.createWithResource(this, android.R.drawable.ic_media_ff),
                        "Forward 10s",
                        forwardPi
                    ).build()
                )
                .addAction(
                    android.app.Notification.Action.Builder(
                        android.graphics.drawable.Icon.createWithResource(this, android.R.drawable.ic_menu_close_clear_cancel),
                        "Close",
                        stopPi
                    ).build()
                )
                .setStyle(
                    android.app.Notification.MediaStyle()
                        .setMediaSession(session.sessionToken)
                        .setShowActionsInCompactView(0, 1, 2)
                )

            if (thumbBitmap != null) {
                builder.setLargeIcon(thumbBitmap)
            }

            nm.notify(MEDIA_NOTIFICATION_ID, builder.build())
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "showNativeMediaNotification error: ${e.message}")
        }
    }

    private fun dismissNativeMediaNotification() {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
            nm.cancel(MEDIA_NOTIFICATION_ID)
        } catch (_: Exception) {}
        try {
            mediaSession?.isActive = false
        } catch (_: Exception) {}
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(pipReceiver)
        } catch (_: Exception) {}
        try {
            unregisterReceiver(mediaNotifReceiver)
        } catch (_: Exception) {}
        try {
            dismissNativeMediaNotification()
            mediaSession?.release()
            mediaSession = null
        } catch (_: Exception) {}
        try {
            soundEffectPool?.release()
            soundEffectPool = null
            soundCache.clear()
        } catch (_: Exception) {}
        super.onDestroy()
    }

    private fun fetchDeviceMedia(limit: Int): List<Map<String, Any>> {
        val result = mutableListOf<Map<String, Any>>()
        try {
            val imageProjection = arrayOf(
                MediaStore.Images.Media._ID,
                MediaStore.Images.Media.DATA,
                MediaStore.Images.Media.DISPLAY_NAME,
                MediaStore.Images.Media.DATE_MODIFIED,
                MediaStore.Images.Media.SIZE
            )
            val imageCursor: Cursor? = contentResolver.query(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                imageProjection,
                null,
                null,
                "${MediaStore.Images.Media.DATE_MODIFIED} DESC"
            )
            imageCursor?.use { cursor ->
                val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DATA)
                val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DISPLAY_NAME)
                val dateCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_MODIFIED)
                val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.SIZE)
                var count = 0
                while (cursor.moveToNext() && count < limit) {
                    val path = cursor.getString(dataCol) ?: continue
                    val name = cursor.getString(nameCol) ?: "Image"
                    val date = cursor.getLong(dateCol)
                    val size = cursor.getLong(sizeCol)
                    if (java.io.File(path).exists()) {
                        result.add(
                            mapOf(
                                "path" to path,
                                "name" to name,
                                "isVideo" to false,
                                "duration" to "",
                                "size" to size,
                                "dateModified" to date
                            )
                        )
                        count++
                    }
                }
            }

            val videoProjection = arrayOf(
                MediaStore.Video.Media._ID,
                MediaStore.Video.Media.DATA,
                MediaStore.Video.Media.DISPLAY_NAME,
                MediaStore.Video.Media.DATE_MODIFIED,
                MediaStore.Video.Media.SIZE,
                MediaStore.Video.Media.DURATION
            )
            val videoCursor: Cursor? = contentResolver.query(
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                videoProjection,
                null,
                null,
                "${MediaStore.Video.Media.DATE_MODIFIED} DESC"
            )
            videoCursor?.use { cursor ->
                val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATA)
                val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DISPLAY_NAME)
                val dateCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATE_MODIFIED)
                val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.SIZE)
                val durCol = cursor.getColumnIndex(MediaStore.Video.Media.DURATION)
                var count = 0
                while (cursor.moveToNext() && count < limit) {
                    val path = cursor.getString(dataCol) ?: continue
                    val name = cursor.getString(nameCol) ?: "Video"
                    val date = cursor.getLong(dateCol)
                    val size = cursor.getLong(sizeCol)
                    val durationMs = if (durCol != -1) cursor.getLong(durCol) else 0L
                    val totalSecs = durationMs / 1000
                    val mins = totalSecs / 60
                    val secs = totalSecs % 60
                    val durStr = String.format("%d:%02d", mins, secs)
                    if (java.io.File(path).exists()) {
                        result.add(
                            mapOf(
                                "path" to path,
                                "name" to name,
                                "isVideo" to true,
                                "duration" to durStr,
                                "size" to size,
                                "dateModified" to date
                            )
                        )
                        count++
                    }
                }
            }
            result.sortByDescending { (it["dateModified"] as? Long) ?: 0L }
        } catch (_: Exception) {}
        return result
    }

    private fun fetchDeviceFiles(limit: Int): List<Map<String, Any>> {
        val result = mutableListOf<Map<String, Any>>()
        try {
            val fileProjection = arrayOf(
                MediaStore.Files.FileColumns._ID,
                MediaStore.Files.FileColumns.DATA,
                MediaStore.Files.FileColumns.DISPLAY_NAME,
                MediaStore.Files.FileColumns.DATE_MODIFIED,
                MediaStore.Files.FileColumns.SIZE
            )
            val fileCursor: Cursor? = contentResolver.query(
                MediaStore.Files.getContentUri("external"),
                fileProjection,
                null,
                null,
                "${MediaStore.Files.FileColumns.DATE_MODIFIED} DESC"
            )
            fileCursor?.use { cursor ->
                val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Files.FileColumns.DATA)
                val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Files.FileColumns.DISPLAY_NAME)
                val dateCol = cursor.getColumnIndexOrThrow(MediaStore.Files.FileColumns.DATE_MODIFIED)
                val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Files.FileColumns.SIZE)
                var count = 0
                while (cursor.moveToNext() && count < limit) {
                    val path = cursor.getString(dataCol) ?: continue
                    val name = cursor.getString(nameCol) ?: "File"
                    val date = cursor.getLong(dateCol)
                    val size = cursor.getLong(sizeCol)
                    val ext = if (name.contains(".")) name.substringAfterLast(".").uppercase() else "FILE"
                    if (java.io.File(path).exists()) {
                        result.add(
                            mapOf(
                                "path" to path,
                                "name" to name,
                                "extension" to ext,
                                "size" to size,
                                "dateModified" to date
                            )
                        )
                        count++
                    }
                }
            }
        } catch (_: Exception) {}
        return result
    }

    private fun fetchDeviceContacts(): List<Map<String, String>> {
        val result = mutableListOf<Map<String, String>>()
        val seenPhones = HashSet<String>()
        try {
            val contactCursor: Cursor? = contentResolver.query(
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                arrayOf(
                    ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                    ContactsContract.CommonDataKinds.Phone.NUMBER
                ),
                null,
                null,
                "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} ASC"
            )
            contactCursor?.use { cursor ->
                val nameCol = cursor.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
                val numCol = cursor.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.NUMBER)
                while (cursor.moveToNext()) {
                    val name = cursor.getString(nameCol) ?: ""
                    val phone = cursor.getString(numCol) ?: ""
                    val cleanPhone = phone.replace("\\s".toRegex(), "")
                    if (name.isNotBlank() && cleanPhone.isNotBlank() && !seenPhones.contains(cleanPhone)) {
                        seenPhones.add(cleanPhone)
                        result.add(mapOf("name" to name, "phone" to phone))
                    }
                }
            }
        } catch (_: Exception) {}
        return result
    }

    private fun fetchDeviceAudio(limit: Int): List<Map<String, Any>> {
        val result = mutableListOf<Map<String, Any>>()
        try {
            val audioProjection = arrayOf(
                MediaStore.Audio.Media._ID,
                MediaStore.Audio.Media.DATA,
                MediaStore.Audio.Media.DISPLAY_NAME,
                MediaStore.Audio.Media.DATE_MODIFIED,
                MediaStore.Audio.Media.SIZE,
                MediaStore.Audio.Media.DURATION
            )
            val audioCursor: Cursor? = contentResolver.query(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                audioProjection,
                null,
                null,
                "${MediaStore.Audio.Media.DATE_MODIFIED} DESC"
            )
            audioCursor?.use { cursor ->
                val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)
                val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
                val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
                val durCol = cursor.getColumnIndex(MediaStore.Audio.Media.DURATION)
                var count = 0
                while (cursor.moveToNext() && count < limit) {
                    val path = cursor.getString(dataCol) ?: continue
                    val name = cursor.getString(nameCol) ?: "Audio"
                    val size = cursor.getLong(sizeCol)
                    val durationMs = if (durCol != -1) cursor.getLong(durCol) else 0L
                    val totalSecs = durationMs / 1000
                    val mins = totalSecs / 60
                    val secs = totalSecs % 60
                    val durStr = String.format("%d:%02d", mins, secs)
                    if (java.io.File(path).exists()) {
                        result.add(
                            mapOf(
                                "path" to path,
                                "title" to name,
                                "duration" to durStr,
                                "size" to size
                            )
                        )
                        count++
                    }
                }
            }
        } catch (_: Exception) {}
        return result
    }

    private val iconAliases = mapOf(
        "default" to "video.play.in.MainActivity",
        "bronze"  to "video.play.in.MainActivityBronze",
        "sky"     to "video.play.in.MainActivitySky",
        "green"   to "video.play.in.MainActivityGreen",
        "violet"  to "video.play.in.MainActivityViolet",
        "gold"    to "video.play.in.MainActivityGold"
    )

    private fun setDynamicAppIcon(targetKey: String?): Boolean {
        val targetAlias = iconAliases[targetKey] ?: iconAliases["default"] ?: return false
        val pm = applicationContext.packageManager

        // 1. Enable target component first so there is always at least one active launcher icon
        val targetComponent = android.content.ComponentName(packageName, targetAlias)
        try {
            pm.setComponentEnabledSetting(
                targetComponent,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP
            )
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "Failed enabling $targetAlias", e)
            return false
        }

        // 2. Disable all other components
        for ((_, alias) in iconAliases) {
            if (alias != targetAlias) {
                val component = android.content.ComponentName(packageName, alias)
                try {
                    pm.setComponentEnabledSetting(
                        component,
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP
                    )
                } catch (e: Exception) {
                    android.util.Log.e("MainActivity", "Failed disabling $alias", e)
                }
            }
        }
        return true
    }

    private fun getCurrentDynamicAppIcon(): String {
        val pm = applicationContext.packageManager
        for ((key, alias) in iconAliases) {
            val component = android.content.ComponentName(packageName, alias)
            try {
                val state = pm.getComponentEnabledSetting(component)
                if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
                    return key
                }
            } catch (_: Exception) {}
        }
        return "default"
    }
}
