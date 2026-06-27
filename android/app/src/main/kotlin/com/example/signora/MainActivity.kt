package com.example.signora

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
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
    private val mainHandler = Handler(Looper.getMainLooper())

    // CRITICAL: MediaPipe graphs are thread-affine. ALL HandLandmarker work
    // (creation + every detect call) MUST run on this one dedicated thread,
    // otherwise the native graph throws MediaPipeException on cross-thread access.
    private val mpExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    @Volatile private var handLandmarker: HandLandmarker? = null
    @Volatile private var handLandmarkerInitError: String? = null
    private var aslInterpreter: Interpreter? = null
    private var pslInterpreter: Interpreter? = null
    private var numInterpreter: Interpreter? = null
    private var aslLabels: List<String> = emptyList()
    private var pslLabels: List<Pair<String, String?>> = emptyList()
    private var numLabels: List<String> = emptyList()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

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
                    "dispose" -> {
                        // Close the graph on the mp thread; keep it alive for app session
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun initAll() {
        // 1. Load TFLite models
        try {
            val options = Interpreter.Options().apply { setNumThreads(2) }
            aslInterpreter = Interpreter(loadModelFile("signora_asl.tflite"), options)
            pslInterpreter = Interpreter(loadModelFile("signora_psl.tflite"), options)
            numInterpreter = Interpreter(loadModelFile("signora_num.tflite"), options)
            aslLabels = loadAslLabels("signora_asl_labels.txt")
            pslLabels = loadPslLabels("signora_psl_labels.txt")
            numLabels = loadPlainLabels("signora_num_labels.txt")
            android.util.Log.d("Signora", "TFLite init OK — ASL:${aslLabels.size} PSL:${pslLabels.size} NUM:${numLabels.size}")
        } catch (e: Throwable) {
            android.util.Log.e("Signora", "TFLite init error: ${e.message}")
        }
        // 2. Pre-load HandLandmarker so first detection call doesn't pay the 7.5MB load cost
        try {
            ensureHandLandmarkerInitialized()
        } catch (e: Throwable) {
            handLandmarkerInitError = "${e.javaClass.simpleName}: ${e.message ?: "no message"}"
            android.util.Log.e("Signora", "HandLandmarker pre-init error", e)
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
            else -> aslInterpreter
        }) ?: return JSONObject().put("label", "uncertain").put("confidence", 0.0).put("urduChar", JSONObject.NULL).toString()

        val input = Array(1) { FloatArray(99) { i -> features[i].toFloat() } }
        val numClasses = when (lang) {
            "psl" -> maxOf(pslLabels.size, 40)
            "num" -> maxOf(numLabels.size, 10)
            else -> maxOf(aslLabels.size, 29)
        }
        val output = Array(1) { FloatArray(numClasses) }

        synchronized(interp) { interp.run(input, output) }

        val probs = output[0]
        var topIdx = 0; var topConf = probs[0]
        for (i in 1 until probs.size) { if (probs[i] > topConf) { topConf = probs[i]; topIdx = i } }

        // DEBUG: top-3 per frame so logcat shows what the model believes live.
        val labelsForLang: List<String> = when (lang) {
            "psl" -> pslLabels.map { it.first }
            "num" -> numLabels
            else -> aslLabels
        }
        val top3 = probs.indices.sortedByDescending { probs[it] }.take(3)
            .joinToString(" | ") { i ->
                val name = if (i < labelsForLang.size) labelsForLang[i] else "?$i"
                "%s %.2f".format(name, probs[i])
            }
        android.util.Log.d("SignoraDbg", "[$lang] top3: $top3")

        if (topConf < 0.70f) {
            return JSONObject().put("label", "uncertain").put("confidence", topConf.toDouble()).put("urduChar", JSONObject.NULL).toString()
        }

        val json = JSONObject()
        if (lang == "psl" && topIdx < pslLabels.size) {
            val (name, urdu) = pslLabels[topIdx]
            json.put("label", name).put("confidence", topConf.toDouble()).put("urduChar", urdu ?: JSONObject.NULL)
        } else if (lang == "num" && topIdx < numLabels.size) {
            json.put("label", numLabels[topIdx]).put("confidence", topConf.toDouble()).put("urduChar", JSONObject.NULL)
        } else if (lang != "psl" && lang != "num" && topIdx < aslLabels.size) {
            json.put("label", aslLabels[topIdx]).put("confidence", topConf.toDouble()).put("urduChar", JSONObject.NULL)
        } else {
            json.put("label", "uncertain").put("confidence", topConf.toDouble()).put("urduChar", JSONObject.NULL)
        }
        return json.toString()
    }

    // Always called on mpExecutor (single thread) — no locking needed.
    private fun ensureHandLandmarkerInitialized() {
        if (handLandmarker != null) return
        val baseOpts = BaseOptions.builder()
            .setModelAssetPath("hand_landmarker.task")
            .setDelegate(Delegate.CPU)
            .build()
        val options = HandLandmarker.HandLandmarkerOptions.builder()
            .setBaseOptions(baseOpts)
            .setNumHands(1)
            .setMinHandDetectionConfidence(0.3f)
            .setMinHandPresenceConfidence(0.3f)
            .setMinTrackingConfidence(0.3f)
            .setRunningMode(RunningMode.IMAGE)
            .build()
        handLandmarker = HandLandmarker.createFromOptions(applicationContext, options)
        handLandmarkerInitError = null
        android.util.Log.d("Signora", "HandLandmarker initialized OK")
    }

    private fun detectLandmarks(imagePath: String): String? {
        ensureHandLandmarkerInitialized()

        // Decode and scale bitmap — keep longest side ≤ 1024px. Higher than the
        // old 640 cap so a hand further from the camera still has enough pixels
        // for MediaPipe's palm detector to find it (fixes distance detection),
        // while staying small enough to avoid OOM / stay fast.
        var bitmap = BitmapFactory.decodeFile(imagePath) ?: return null
        val maxDim = 1024
        if (bitmap.width > maxDim || bitmap.height > maxDim) {
            val scale = maxDim.toFloat() / maxOf(bitmap.width, bitmap.height)
            val scaled = Bitmap.createScaledBitmap(bitmap, (bitmap.width * scale).toInt(), (bitmap.height * scale).toInt(), true)
            bitmap.recycle()
            bitmap = scaled
        }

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
            "frame: exifRaw=$exifRaw rot=${rotation.toInt()} final=${finalBitmap.width}x${finalBitmap.height} " +
            (if (finalBitmap.width > finalBitmap.height) "LANDSCAPE(!)" else "portrait")
        )

        val mpImage = BitmapImageBuilder(finalBitmap).build()
        // Runs on mpExecutor — same thread that created the graph
        val detection = handLandmarker!!.detect(mpImage)
        finalBitmap.recycle()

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
        return JSONObject().put("landmarks", jsonArray).toString()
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
        super.onDestroy()
    }
}
