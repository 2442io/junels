package __PACKAGE__

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.TextView
import androidx.camera.core.CameraSelector
import androidx.camera.core.ExperimentalGetImage
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.common.InputImage
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Code-Scanner in Belvin selbst: Kamerabild (CameraX) + Erkennung auf dem Gerät (ML Kit, in der App enthalten).
 * Keine Abhängigkeit von nachzuladenden Modulen der Play-Dienste. Ergebnis: value/format oder error.
 */
class JunelsScanActivity : Activity(), LifecycleOwner {
    private val registry = LifecycleRegistry(this)
    override val lifecycle: Lifecycle get() = registry

    private lateinit var preview: PreviewView
    private lateinit var exec: ExecutorService
    private val scanner by lazy { BarcodeScanning.getClient() }
    @Volatile private var done = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        registry.currentState = Lifecycle.State.CREATED
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        exec = Executors.newSingleThreadExecutor()
        val dp = resources.displayMetrics.density
        val root = FrameLayout(this).apply { setBackgroundColor(Color.BLACK) }
        preview = PreviewView(this).apply { scaleType = PreviewView.ScaleType.FILL_CENTER }
        root.addView(preview, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        // Zielrahmen in der Mitte (Gelb wie die Figur bei Interaktion)
        val frame = android.view.View(this).apply {
            background = GradientDrawable().apply {
                setStroke((3 * dp).toInt(), Color.parseColor("#F2D27A"))
                cornerRadius = 18 * dp
            }
        }
        root.addView(frame, FrameLayout.LayoutParams((280 * dp).toInt(), (180 * dp).toInt(), Gravity.CENTER))
        val hint = TextView(this).apply {
            text = "Barcode oder QR-Code in den Rahmen halten"
            setTextColor(Color.WHITE)
            textSize = 16f
            setPadding((16 * dp).toInt(), (10 * dp).toInt(), (16 * dp).toInt(), (10 * dp).toInt())
            background = GradientDrawable().apply { setColor(0x99000000.toInt()); cornerRadius = 20 * dp }
        }
        root.addView(hint, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.TOP or Gravity.CENTER_HORIZONTAL).apply {
            topMargin = (72 * dp).toInt()
        })
        val close = Button(this).apply {
            text = "Abbrechen"
            setOnClickListener { finishWith(null, null) }
        }
        root.addView(close, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply {
            bottomMargin = (56 * dp).toInt()
        })
        setContentView(root)
        startCamera()
    }

    override fun onStart() { super.onStart(); registry.currentState = Lifecycle.State.STARTED }
    override fun onResume() { super.onResume(); registry.currentState = Lifecycle.State.RESUMED }
    override fun onPause() { registry.currentState = Lifecycle.State.STARTED; super.onPause() }
    override fun onStop() { registry.currentState = Lifecycle.State.CREATED; super.onStop() }
    override fun onDestroy() {
        registry.currentState = Lifecycle.State.DESTROYED
        try { exec.shutdown() } catch (_: Throwable) {}
        try { scanner.close() } catch (_: Throwable) {}
        super.onDestroy()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() { finishWith(null, null) }

    private fun startCamera() {
        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            try {
                val provider = future.get()
                val pv = Preview.Builder().build().also { it.setSurfaceProvider(preview.surfaceProvider) }
                val analysis = ImageAnalysis.Builder()
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                    .build()
                analysis.setAnalyzer(exec) { proxy -> analyze(proxy) }
                provider.unbindAll()
                provider.bindToLifecycle(this, CameraSelector.DEFAULT_BACK_CAMERA, pv, analysis)
            } catch (e: Throwable) {
                finishWith(null, "Kamera ließ sich nicht starten: ${e.message ?: e}")
            }
        }, ContextCompat.getMainExecutor(this))
    }

    @androidx.annotation.OptIn(ExperimentalGetImage::class)
    private fun analyze(proxy: ImageProxy) {
        val img = proxy.image
        if (img == null || done) { proxy.close(); return }
        val input = try { InputImage.fromMediaImage(img, proxy.imageInfo.rotationDegrees) } catch (e: Throwable) {
            proxy.close()
            finishWith(null, "Bild nicht lesbar: ${e.message ?: e}")
            return
        }
        scanner.process(input)
            .addOnFailureListener { e -> if (!done) { done = true; finishWith(null, "Erkennung fehlgeschlagen: ${e.message ?: e}") } }
            .addOnSuccessListener { list ->
                val b = list.firstOrNull { !(it.rawValue ?: it.displayValue).isNullOrEmpty() }
                if (b != null && !done) {
                    done = true
                    try { window.decorView.performHapticFeedback(android.view.HapticFeedbackConstants.CONFIRM) } catch (_: Throwable) {}
                    finishWith(b, null)
                }
            }
            .addOnCompleteListener { proxy.close() }
    }

    private fun finishWith(b: Barcode?, error: String?) {
        runOnUiThread {
            if (isFinishing) return@runOnUiThread
            val i = Intent()
            if (b != null) {
                i.putExtra("value", b.rawValue ?: b.displayValue ?: "")
                i.putExtra("format", JunelsDevice.barcodeFormat(b.format))
            }
            if (error != null) i.putExtra("error", error)
            setResult(if (b != null) RESULT_OK else RESULT_CANCELED, i)
            finish()
        }
    }
}
