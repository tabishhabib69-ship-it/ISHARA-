package com.example.signora

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.content.Intent
import android.graphics.Matrix
import android.media.ExifInterface
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.core.Delegate
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.handlandmarker.*
import com.google.mediapipe.tasks.components.containers.NormalizedLandmark
import com.google.mediapipe.framework.image.BitmapImageBuilder
import org.json.JSONArray
import org.json.JSONObject
import org.tensorflow.lite.Interpreter
import java.io.BufferedReader
import java.io.FileInputStream
import java.io.InputStreamReader
import java.nio.MappedByteBuffer
import java.nio.channels.FileChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    private val CHANNEL = "com.example.signora/hand_landmark"
    // Text shared INTO the app (e.g. WhatsApp -> Share -> Signora).
    private val SHARE_CHANNEL = "com.example.signora/share"
    private val LOW_LIGHT_LUMA = 60
    private var shareChannel: MethodChannel? = null
    private var pendingSharedText: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    // CRITICAL: MediaPipe graphs are thread-affine. ALL HandLandmarker work
    // (creation + every detect call) MUST run on this one dedicated thread,
    // otherwise the native graph throws MediaPipeException on cross-thread access.
    private val mpExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    @Volatile private var handLandmarker: HandLandmarker? = null
    // Mean luma (0..255) of the latest live frame, sampled from the Y plane.
    // Kept so Dart can ask for it when no hand is found (that call returns null).
    @Volatile private var lastBrightness: Int = -1
    @Volatile private var handLandmarkerInitError: String? = null
    private var aslInterpreter: Interpreter? = null
    private var pslInterpreter: Interpreter? = null
    private var numInterpreter: Interpreter? = null
    private var gestInterpreter: Interpreter? = null
    private var gestLabels: List<String> = emptyList()
    private var aslLabels: List<String> = emptyList()
    private var pslLabels: List<Pair<String, String?>> = emptyList()
    private var numLabels: List<String> = emptyList()
    // Word (dynamic sign) models: input [1, frames, features], see ml/words_train.py
    private val wordInterpreters = HashMap<String, Interpreter>()
    private val wordLabels = HashMap<String, List<String>>()
    private var lastConvertStartNs = 0L
    private var lastFrameTsMs = 0L

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingSharedText = sharedTextFrom(intent)
    }

    // singleTop: a share while the app is already open arrives here.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val text = sharedTextFrom(intent)
        android.util.Log.d("SignoraShare", "onNewIntent action=${intent.action} type=${intent.type} text=$text channel=${shareChannel != null}")
        if (text == null) return
        val ch = shareChannel
        if (ch != null) ch.invokeMethod("onText", text) else pendingSharedText = text
    }

    private fun sharedTextFrom(i: Intent?): String? {
        if (i == null) return null
        // "Select text" menu of other apps.
        if (i.action == Intent.ACTION_PROCESS_TEXT) {
            return i.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)?.toString()?.takeIf { it.isNotBlank() }
        }
        if (i.action != Intent.ACTION_SEND) return null
        if (i.type?.startsWith("text/") != true) return null
        return i.getStringExtra(Intent.EXTRA_TEXT)?.takeIf { it.isNotBlank() }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL).also { ch ->
            ch.setMethodCallHandler { call, result ->
                if (call.method == "getInitialText") {
                    result.success(pendingSharedText)
                    pendingSharedText = null // hand it over only once
                } else if (call.method == "shareToApp") {
                    val pkg = call.argument<String>("package")
                    val text = call.argument<String>("text") ?: ""
                    try {
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, text)
                            if (pkg != null) setPackage(pkg)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        // No package given: let the user pick any app.
                        startActivity(
                            if (pkg == null) Intent.createChooser(send, null)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            else send
                        )
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false) // app not installed
                    }
                } else result.notImplemented()
            }
        }

        // Pre-load everything at startup ON THE MEDIAPIPE THREAD
        mpExecutor.execute { initAll() }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "detectLandmarks" -> {
                        val imagePath = call.argument<String>("imagePath")
                        if (imagePath == null) {
                            result.error("INVALID_ARG", "imagePath is null", null)
                            return@setMethodCallHandler
                        }
                        // Run on the SAME dedicated thread that created the graph
                        mpExecutor.execute {
                            try {
                                val landmarks = detectLandmarks(imagePath)
                                mainHandler.post { result.success(landmarks) }
                            } catch (e: Throwable) {
                                android.util.Log.e("Signora", "detectLandmarks failed", e)
                                val full = "${e.javaClass.simpleName}: ${e.message ?: "no message"}"
                                mainHandler.post { result.error("DETECTION_ERROR", full, null) }
                            }
                        }
                    }
                    "detectLandmarksYuv" -> {
                        val w = call.argument<Int>("width")
                        val h = call.argument<Int>("height")
                        val y = call.argument<ByteArray>("y")
                        val u = call.argument<ByteArray>("u")
                        val v = call.argument<ByteArray>("v")
                        if (w == null || h == null || y == null || u == null || v == null) {
                            result.error("INVALID_ARG", "missing frame data", null)
                            return@setMethodCallHandler
                        }
                        val rot = call.argument<Int>("rotation") ?: 90
                        val yRow = call.argument<Int>("yRowStride") ?: w
                        val uvRow = call.argument<Int>("uvRowStride") ?: (w / 2)
                        val uvPix = call.argument<Int>("uvPixelStride") ?: 1
                        mpExecutor.execute {
                            try {
                                val landmarks = detectLandmarksFromYuv(w, h, rot, y, u, v, yRow, uvRow, uvPix)
                                mainHandler.post { result.success(landmarks) }
                            } catch (e: Throwable) {
                                android.util.Log.e("Signora", "detectLandmarksYuv failed", e)
                                val full = "${e.javaClass.simpleName}: ${e.message ?: "no message"}"
                                mainHandler.post { result.error("DETECTION_ERROR", full, null) }
                            }
                        }
                    }
                    "frameQuality" -> {
                        // Tiny call (no image data): brightness of the latest frame.
                        result.success(JSONObject().put("brightness", lastBrightness).toString())
                    }
                    "runInference" -> {
                        val lang = call.argument<String>("lang") ?: "asl"
                        val featuresList = call.argument<List<Double>>("features")
                        if (featuresList == null || featuresList.size != 99) {
                            result.error("INVALID_ARG", "features must be 99 doubles", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val inference = runInference(lang, featuresList)
                                mainHandler.post { result.success(inference) }
                            } catch (e: Throwable) {
                                mainHandler.post { result.error("INFERENCE_ERROR", e.message ?: "Inference crash", null) }
                            }
                        }.start()
                    }
                    "runWordInference" -> {
                        val lang = call.argument<String>("lang") ?: "aslw"
                        val frames = call.argument<Int>("frames") ?: 24
                        val feats = call.argument<List<Double>>("features")
                        if (feats == null || feats.isEmpty() || feats.size % frames != 0) {
                            result.error("INVALID_ARG", "features must be frames x dim doubles", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val out = runWordInference(lang, frames, feats)
                                mainHandler.post { result.success(out) }
                            } catch (e: Throwable) {
                                android.util.Log.e("Signora", "runWordInference failed", e)
                                mainHandler.post { result.error("INFERENCE_ERROR", e.message ?: "Inference crash", null) }
                            }
                        }.start()
                    }
                    "modelAvailable" -> {
                        val lang = call.argument<String>("lang") ?: "asl"
                        // Queued behind initAll() on the same thread, so it
                        // answers only after the models have been loaded.
                        mpExecutor.execute {
                            val loaded = when (lang) {
                                "psl" -> pslInterpreter != null
                                "num" -> numInterpreter != null
                                "gest" -> gestInterpreter != null
                                "aslw", "pslw" -> wordInterpreters.containsKey(lang)
                                else -> aslInterpreter != null
                            }
                            mainHandler.post { result.success(loaded) }
                        }
                    }
                    "dispose" -> {
                        // Close the graph on the mp thread; keep it alive for app session
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun initAll() {
        // 1. Load TFLite models — each one independently, so a missing model
        //    (e.g. PSL not trained yet) doesn't stop the others from working.
        val options = Interpreter.Options().apply { setNumThreads(2) }
        aslInterpreter = loadInterpreterOrNull("signora_asl.tflite", options)
        pslInterpreter = loadInterpreterOrNull("signora_psl.tflite", options)
        numInterpreter = loadInterpreterOrNull("signora_num.tflite", options)
        aslLabels = loadAslLabels("signora_asl_labels.txt")
        pslLabels = loadPslLabels("signora_psl_labels.txt")
        numLabels = loadPlainLabels("signora_num_labels.txt")
        gestInterpreter = loadInterpreterOrNull("signora_gest.tflite", options)
        gestLabels = loadPlainLabels("signora_gest_labels.txt")
        for (name in listOf("aslw", "pslw")) {
            val interp = loadInterpreterOrNull("signora_$name.tflite", options) ?: continue
            wordInterpreters[name] = interp
            wordLabels[name] = loadPlainLabels("signora_${name}_labels.txt")
        }
        android.util.Log.d(
            "Signora",
            "TFLite init — ASL:${aslInterpreter != null} PSL:${pslInterpreter != null} " +
            "NUM:${numInterpreter != null} WORDS:${wordInterpreters.keys}"
        )
        // 2. Pre-load HandLandmarker so first detection call doesn't pay the 7.5MB load cost
        try {
            ensureHandLandmarkerInitialized()
        } catch (e: Throwable) {
            handLandmarkerInitError = "${e.javaClass.simpleName}: ${e.message ?: "no message"}"
            android.util.Log.e("Signora", "HandLandmarker pre-init error", e)
        }
    }

    private fun loadInterpreterOrNull(modelName: String, options: Interpreter.Options): Interpreter? {
        return try {
            Interpreter(loadModelFile(modelName), options)
        } catch (e: Throwable) {
            android.util.Log.w("Signora", "Model $modelName not loaded: ${e.message}")
            null
        }
    }

    private fun loadModelFile(modelName: String): MappedByteBuffer {
        val fd = assets.openFd(modelName)
        val stream = FileInputStream(fd.fileDescriptor)
        return stream.channel.map(FileChannel.MapMode.READ_ONLY, fd.startOffset, fd.declaredLength)
    }

    private fun loadAslLabels(fileName: String): List<String> {
        return try {
            BufferedReader(InputStreamReader(assets.open(fileName)))
                .readLines().map { it.trim() }.filter { it.isNotEmpty() && !it.startsWith("#") }
        } catch (e: Throwable) {
            ('A'..'Z').map { it.toString() } + listOf("del", "nothing", "space")
        }
    }

    // Generic one-label-per-line loader (used for numbers 0–9).
    private fun loadPlainLabels(fileName: String): List<String> {
        return try {
            BufferedReader(InputStreamReader(assets.open(fileName)))
                .readLines().map { it.trim() }.filter { it.isNotEmpty() && !it.startsWith("#") }
        } catch (e: Throwable) {
            (0..9).map { it.toString() }
        }
    }

    private fun loadPslLabels(fileName: String): List<Pair<String, String?>> {
        return try {
            BufferedReader(InputStreamReader(assets.open(fileName)))
                .readLines()
                .map { it.trim() }.filter { it.isNotEmpty() && !it.startsWith("#") }
                .map { line ->
                    val parts = line.split("|")
                    Pair(parts[0].trim(), if (parts.size > 1) parts[1].trim() else null)
                }
        } catch (e: Throwable) { emptyList() }
    }

    private fun runInference(lang: String, features: List<Double>): String {
        val interp: Interpreter = (when (lang) {
            "psl" -> pslInterpreter
            "num" -> numInterpreter
            "gest" -> gestInterpreter
            else -> aslInterpreter
        }) ?: return JSONObject().put("label", "uncertain").put("confidence", 0.0).put("urduChar", JSONObject.NULL).toString()

        val input = Array(1) { FloatArray(99) { i -> features[i].toFloat() } }
        // Ask the model for its class count (a hard-coded guess that didn't
        // match the PSL model's 37 classes made every PSL inference throw).
        val numClasses = interp.getOutputTensor(0).shape().last()
        val output = Array(1) { FloatArray(numClasses) }

        synchronized(interp) { interp.run(input, output) }

        val probs = output[0]
        var topIdx = 0; var topConf = probs[0]
        for (i in 1 until probs.size) { if (probs[i] > topConf) { topConf = probs[i]; topIdx = i } }

        // DEBUG: top-3 per frame so logcat shows what the model believes live.
        val labelsForLang: List<String> = when (lang) {
            "psl" -> pslLabels.map { it.first }
            "num" -> numLabels
            "gest" -> gestLabels
            else -> aslLabels
        }
        val top3 = probs.indices.sortedByDescending { probs[it] }.take(3)
            .joinToString(" | ") { i ->
                val name = if (i < labelsForLang.size) labelsForLang[i] else "?$i"
                "%s %.2f".format(name, probs[i])
            }
        android.util.Log.d("SignoraDbg", "[$lang] top3: $top3")

        // Reject when the top two classes are close: the model is torn between
        // two similar signs (typical while the hand moves between letters).
        var secondConf = 0f
        for (i in probs.indices) { if (i != topIdx && probs[i] > secondConf) secondConf = probs[i] }
        val minMargin = if (lang == "psl") 0.35f else 0.25f

        if (topConf < 0.70f || (topConf - secondConf) < minMargin) {
            return JSONObject().put("label", "uncertain").put("confidence", topConf.toDouble()).put("urduChar", JSONObject.NULL).toString()
        }

        val json = JSONObject()
        if (lang == "psl" && topIdx < pslLabels.size) {
            val (name, urdu) = pslLabels[topIdx]
            json.put("label", name).put("confidence", topConf.toDouble()).put("urduChar", urdu ?: JSONObject.NULL)
        } else if (lang == "num" && topIdx < numLabels.size) {
            json.put("label", numLabels[topIdx]).put("confidence", topConf.toDouble()).put("urduChar", JSONObject.NULL)
        } else if (lang == "gest") {
            // "other" = a hand that is not one of the gestures: show nothing.
            val g = if (topIdx < gestLabels.size) gestLabels[topIdx] else "other"
            json.put("label", if (g == "other") "uncertain" else g)
                .put("confidence", topConf.toDouble()).put("urduChar", JSONObject.NULL)
        } else if (lang != "psl" && lang != "num" && topIdx < aslLabels.size) {
            json.put("label", aslLabels[topIdx]).put("confidence", topConf.toDouble()).put("urduChar", JSONObject.NULL)
        } else {
            json.put("label", "uncertain").put("confidence", topConf.toDouble()).put("urduChar", JSONObject.NULL)
        }
        return json.toString()
    }

    /** Classify one word clip. Returns {"top":[[label, prob], ...]} best first. */
    private fun runWordInference(lang: String, frames: Int, features: List<Double>): String {
        val interp = wordInterpreters[lang] ?: return JSONObject().put("top", JSONArray()).toString()
        val labels = wordLabels[lang] ?: emptyList()
        val dim = features.size / frames
        val input = Array(1) { t -> Array(frames) { f -> FloatArray(dim) { d -> features[f * dim + d].toFloat() } } }
        val nOut = interp.getOutputTensor(0).shape().last()
        val output = Array(1) { FloatArray(nOut) }
        synchronized(interp) { interp.run(input, output) }
        val probs = output[0]
        val top = JSONArray()
        for (i in probs.indices.sortedByDescending { probs[it] }.take(10)) {
            top.put(JSONArray().put(labels.getOrElse(i) { "?$i" }).put(probs[i].toDouble()))
        }
        android.util.Log.d("SignoraDbg", "[$lang] word top3: $top")
        return JSONObject().put("top", top).toString()
    }

    // Always called on mpExecutor (single thread) — no locking needed.
    private fun ensureHandLandmarkerInitialized() {
        if (handLandmarker != null) return
        fun build(delegate: Delegate): HandLandmarker {
            val baseOpts = BaseOptions.builder()
                .setModelAssetPath("hand_landmarker.task")
                .setDelegate(delegate)
                .build()
            val options = HandLandmarker.HandLandmarkerOptions.builder()
                .setBaseOptions(baseOpts)
                .setNumHands(2)
                .setMinHandDetectionConfidence(0.3f)
                .setMinHandPresenceConfidence(0.3f)
                .setMinTrackingConfidence(0.3f)
                // VIDEO mode tracks hands from the previous frame instead of running
                // the palm detector on every frame — much faster on a live stream.
                .setRunningMode(RunningMode.VIDEO)
                .build()
            return HandLandmarker.createFromOptions(applicationContext, options)
        }
        // GPU is several times faster where it works; fall back to CPU otherwise.
        handLandmarker = try {
            build(Delegate.GPU).also { android.util.Log.d("Signora", "HandLandmarker on GPU") }
        } catch (e: Throwable) {
            android.util.Log.w("Signora", "GPU delegate unavailable, using CPU: ${e.message}")
            build(Delegate.CPU)
        }
        handLandmarkerInitError = null
        android.util.Log.d("Signora", "HandLandmarker initialized OK")
    }

    private fun detectLandmarks(imagePath: String): String? {
        ensureHandLandmarkerInitialized()

        // Decode and scale bitmap — keep longest side ≤ 1024px. Higher than the
        // old 640 cap so a hand further from the camera still has enough pixels
        // for MediaPipe's palm detector to find it (fixes distance detection),
        // while staying small enough to avoid OOM / stay fast.
        val bitmap = BitmapFactory.decodeFile(imagePath) ?: return null

        // Read EXIF rotation — never hardcode degrees (varies by device/camera)
        var exifRaw = -1
        val rotation = try {
            val exif = ExifInterface(imagePath)
            exifRaw = exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
            when (exifRaw) {
                ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                else -> 0f
            }
        } catch (e: Throwable) { 90f }

        lastBrightness = -1
        android.util.Log.d("SignoraDbg", "photo exifRaw=$exifRaw")
        return detectFromBitmap(bitmap, rotation)
    }

    /**
     * Live camera frame (YUV_420_888 planes from Flutter's image stream) →
     * landmarks. Far faster than takePicture(), which costs seconds per shot.
     */
    private fun detectLandmarksFromYuv(
        width: Int, height: Int, rotation: Int,
        y: ByteArray, u: ByteArray, v: ByteArray,
        yRowStride: Int, uvRowStride: Int, uvPixelStride: Int,
    ): String? {
        ensureHandLandmarkerInitialized()
        lastConvertStartNs = System.nanoTime()
        lastBrightness = sampleBrightness(y, width, height, yRowStride)
        // YUV_420_888 → ARGB directly, subsampled so the long side is ~640 px.
        // (The old NV21 → JPEG → decode round trip cost most of the frame time;
        // word signs need a steady stream of frames.)
        val step = maxOf(1, maxOf(width, height) / 640)
        val ow = width / step
        val oh = height / step
        val argb = IntArray(ow * oh)
        var o = 0
        for (oy in 0 until oh) {
            val sy = oy * step
            val yRowBase = sy * yRowStride
            val uvRowBase = (sy shr 1) * uvRowStride
            for (ox in 0 until ow) {
                val sx = ox * step
                val yy = (y[yRowBase + sx].toInt() and 0xFF) - 16
                val uvi = uvRowBase + (sx shr 1) * uvPixelStride
                val uu = (u[uvi].toInt() and 0xFF) - 128
                val vv = (v[uvi].toInt() and 0xFF) - 128
                val c = 1192 * maxOf(yy, 0)
                val r = ((c + 1634 * vv) shr 10).coerceIn(0, 255)
                val g = ((c - 833 * vv - 400 * uu) shr 10).coerceIn(0, 255)
                val b = ((c + 2066 * uu) shr 10).coerceIn(0, 255)
                argb[o++] = (0xFF shl 24) or (r shl 16) or (g shl 8) or b
            }
        }
        val bitmap = Bitmap.createBitmap(argb, ow, oh, Bitmap.Config.ARGB_8888)
        return detectFromBitmap(bitmap, rotation.toFloat())
    }

    /**
     * Real lighting check: mean luma of the Y plane on a sparse ~24x24 grid
     * (~600 reads — negligible next to the YUV->ARGB pass). 0 = black, 255 = white.
     */
    private fun sampleBrightness(y: ByteArray, width: Int, height: Int, rowStride: Int): Int {
        val stepX = maxOf(1, width / 24)
        val stepY = maxOf(1, height / 24)
        var sum = 0L
        var n = 0
        var yy = 0
        while (yy < height) {
            val base = yy * rowStride
            var xx = 0
            while (xx < width) {
                val i = base + xx
                if (i < y.size) { sum += (y[i].toInt() and 0xFF); n++ }
                xx += stepX
            }
            yy += stepY
        }
        return if (n == 0) -1 else (sum / n).toInt()
    }

    /**
     * Camera-condition checks from MediaPipe's 21 landmarks of the first hand
     * (raw normalised image coords). Issues: "outside" (palm/wrist leaves the
     * frame), "fingers" (a fingertip is cut off or has low visibility),
     * "far" (hand spans too little of the frame), "dark" (low frame brightness).
     */
    private fun buildGuidance(
        hand: List<com.google.mediapipe.tasks.components.containers.NormalizedLandmark>,
        imgW: Double, imgH: Double,
    ): JSONObject {
        val margin = 0.01f
        fun out(i: Int): Boolean {
            val l = hand[i]
            return l.x() < margin || l.x() > 1f - margin || l.y() < margin || l.y() > 1f - margin
        }
        val palmOut = intArrayOf(0, 5, 9, 13, 17).any { out(it) }
        val tipsOut = intArrayOf(4, 8, 12, 16, 20).any { out(it) }
        // Present only when the model reports it; treated as visible otherwise.
        val lowVis = hand.count { it.visibility().orElse(1f) < 0.5f }
        var minX = 1f; var maxX = 0f; var minY = 1f; var maxY = 0f
        for (l in hand) {
            minX = minOf(minX, l.x()); maxX = maxOf(maxX, l.x())
            minY = minOf(minY, l.y()); maxY = maxOf(maxY, l.y())
        }
        // Hand span relative to the shorter frame side: scale-free distance proxy.
        val span = maxOf((maxX - minX) * imgW, (maxY - minY) * imgH) / minOf(imgW, imgH)
        val issues = JSONArray()
        if (palmOut) issues.put("outside")
        else if (tipsOut || lowVis >= 3) issues.put("fingers")
        if (span < 0.22) issues.put("far")
        val b = lastBrightness
        if (b in 0 until LOW_LIGHT_LUMA) issues.put("dark")
        return JSONObject().put("issues", issues).put("span", span).put("brightness", b)
    }

    /** Shared tail: scale, rotate upright, run MediaPipe, return landmark JSON. */
    private fun detectFromBitmap(source: Bitmap, rotation: Float): String? {
        // Keep longest side ≤ 1024px so a hand further from the camera still has
        // enough pixels for MediaPipe's palm detector, while staying fast.
        var bitmap = source
        val maxDim = 1024
        if (bitmap.width > maxDim || bitmap.height > maxDim) {
            val scale = maxDim.toFloat() / maxOf(bitmap.width, bitmap.height)
            val scaled = Bitmap.createScaledBitmap(bitmap, (bitmap.width * scale).toInt(), (bitmap.height * scale).toInt(), true)
            bitmap.recycle()
            bitmap = scaled
        }

        val afterRotation = if (rotation != 0f) {
            val matrix = Matrix().apply { postRotate(rotation) }
            val r = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
            bitmap.recycle()
            r
        } else bitmap

        // MediaPipe requires ARGB_8888 — convert if camera returns RGB_565 or other format
        val rotated = if (afterRotation.config != Bitmap.Config.ARGB_8888) {
            val converted = afterRotation.copy(Bitmap.Config.ARGB_8888, false)
            afterRotation.recycle()
            converted
        } else afterRotation

        // Ensure minimum size — MediaPipe rejects tiny bitmaps
        val finalBitmap = if (rotated.width < 64 || rotated.height < 64) {
            val scaled = Bitmap.createScaledBitmap(rotated, maxOf(rotated.width, 64), maxOf(rotated.height, 64), true)
            rotated.recycle()
            scaled
        } else rotated

        // Capture the exact dimensions MediaPipe will normalise against BEFORE
        // the bitmap is recycled — needed for the aspect-ratio correction below.
        val imgW = finalBitmap.width.toDouble()
        val imgH = finalBitmap.height.toDouble()

        // DEBUG: capture geometry — if exifRaw is NORMAL(1)/missing(-1/0) but the
        // frame is landscape, the hand is sideways vs training and EVERY letter
        // will misread. This one line in logcat confirms or rules that out.
        android.util.Log.d(
            "SignoraDbg",
            "frame: rot=${rotation.toInt()} final=${finalBitmap.width}x${finalBitmap.height} " +
            (if (finalBitmap.width > finalBitmap.height) "LANDSCAPE(!)" else "portrait")
        )

        val mpImage = BitmapImageBuilder(finalBitmap).build()
        // Runs on mpExecutor — same thread that created the graph
        val t0 = System.nanoTime()
        // VIDEO mode needs strictly increasing timestamps.
        lastFrameTsMs = maxOf(lastFrameTsMs + 1, android.os.SystemClock.uptimeMillis())
        val detection = handLandmarker!!.detectForVideo(mpImage, lastFrameTsMs)
        val t1 = System.nanoTime()
        finalBitmap.recycle()
        android.util.Log.d(
            "SignoraDbg",
            "timing: prep=${(t0 - lastConvertStartNs) / 1_000_000}ms detect=${(t1 - t0) / 1_000_000}ms " +
            "hands=${detection.landmarks().size}"
        )

        if (detection.landmarks().isEmpty()) return null

        // ── ASPECT-RATIO CORRECTION (critical for accuracy) ────────────────────
        // The model was trained on SQUARE images (Kaggle ASL 200x200), where
        // MediaPipe normalises x and y by the same dimension. The phone captures
        // NON-square frames, so x is divided by width and y by height —
        // different denominators — which STRETCHES the hand geometry along one
        // axis and wrecks every angle/distance feature (a clean "D" reads as "X").
        // We remap the normalised coords into a common square space (divide both
        // axes by the longer side) so the geometry matches training exactly.
        // z follows x's scale per MediaPipe's convention.
        val longSide = maxOf(imgW, imgH)
        val sx = imgW / longSide   // x & z scale factor
        val sy = imgH / longSide   // y scale factor

        val jsonArray = JSONArray()
        for (lm in detection.landmarks()[0]) {
            val pt = JSONObject()
            pt.put("x", lm.x().toDouble() * sx)
            pt.put("y", lm.y().toDouble() * sy)
            pt.put("z", lm.z().toDouble() * sx)
            jsonArray.put(pt)
        }
        // Word models: every detected hand, raw normalised image x/y (no aspect
        // correction — the word datasets store plain MediaPipe image coords),
        // plus MediaPipe's handedness label so the app can keep hand slots stable.
        val hands = JSONArray()
        for ((i, hand) in detection.landmarks().withIndex()) {
            val pts = JSONArray()
            for (lm in hand) pts.put(JSONArray().put(lm.x().toDouble()).put(lm.y().toDouble()))
            val side = detection.handedness().getOrNull(i)?.firstOrNull()?.categoryName() ?: "Right"
            hands.put(JSONObject().put("side", side).put("points", pts))
        }
        return JSONObject().put("landmarks", jsonArray).put("hands", hands)
            .put("w", imgW).put("h", imgH)
            .put("guidance", buildGuidance(detection.landmarks()[0], imgW, imgH))
            .toString()
    }

    override fun onDestroy() {
        // Close MediaPipe graph on the SAME thread that created it, then shut down.
        mpExecutor.execute {
            try { handLandmarker?.close() } catch (_: Throwable) {}
            handLandmarker = null
        }
        mpExecutor.shutdown()
        aslInterpreter?.close()
        pslInterpreter?.close()
        numInterpreter?.close()
        gestInterpreter?.close()
        wordInterpreters.values.forEach { it.close() }
        super.onDestroy()
    }
}
