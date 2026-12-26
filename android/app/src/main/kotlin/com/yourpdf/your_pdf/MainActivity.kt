package com.yourpdf.your_pdf

import android.net.Uri
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.util.Log
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.pdmodel.PDPageContentStream
import com.tom_roush.pdfbox.pdmodel.common.PDRectangle
import com.tom_roush.pdfbox.pdmodel.graphics.image.JPEGFactory
import com.tom_roush.pdfbox.pdmodel.graphics.image.PDImageXObject
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PDFBoxResourceLoader.init(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.yourpdf/ocr")
            .setMethodCallHandler { call, result ->
                if (call.method != "recognizeText") {
                    result.notImplemented()
                } else {
                    worker.execute {
                        try {
                            val path = call.argument<String>("path")
                                ?: throw IllegalArgumentException("Image path is missing.")
                            val input = InputImage.fromFilePath(applicationContext, Uri.fromFile(File(path)))
                            val latin = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                            val devanagari = TextRecognition.getClient(DevanagariTextRecognizerOptions.Builder().build())
                            try {
                                val latinText = Tasks.await(latin.process(input)).text
                                val devanagariText = Tasks.await(devanagari.process(input)).text
                                val combined = (latinText.lines() + devanagariText.lines())
                                    .map { it.trim() }
                                    .filter { it.isNotEmpty() }
                                    .distinct()
                                    .joinToString("\\n")
                                runOnUiThread { result.success(combined) }
                            } finally {
                                latin.close()
                                devanagari.close()
                            }
                        } catch (e: Exception) {
                            runOnUiThread {
                                result.error("OCR_ERROR", e.message ?: "Could not recognize this image.", null)
                            }
                        }
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.yourpdf/engine")
            .setMethodCallHandler { call, result ->
                worker.execute {
                    try {
                        val value = execute(call)
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("PDF_ERROR", e.message ?: "Unable to process this PDF.", null) }
                    } catch (e: OutOfMemoryError) {
                        runOnUiThread { result.error("PDF_MEMORY", "This PDF is too large for the available memory.", null) }
                    }
                }
            }
    }

    private fun <T> withRenderer(path: String, block: (PdfRenderer) -> T): T {
        val descriptor = ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY)
        val renderer = try { PdfRenderer(descriptor) } catch (error: Throwable) {
            descriptor.close()
            throw error
        }
        return renderer.use(block)
    }

    private fun execute(call: MethodCall): Any? {
        return when (call.method) {
            "pageCount" -> withRenderer(call.argument<String>("path")!!) { it.pageCount }
            "render" -> withRenderer(call.argument<String>("path")!!) { renderer ->
                renderer.openPage(call.argument<Int>("index")!!).use { page ->
                    val bitmap = render(page, call.argument<Int>("width")!!.coerceIn(64, 2400))
                    try { ByteArrayOutputStream().use { buffer ->
                        bitmap.compress(Bitmap.CompressFormat.PNG, 100, buffer)
                        buffer.toByteArray()
                    } } finally { bitmap.recycle() }
                }
            }
            "assemble" -> {
                val pages = call.argument<List<Map<String, Any>>>("pages")!!
                assemble(pages, call.argument<String>("output")!!)
            }
            "imagesToPdf" -> {
                images(call.argument<List<String>>("images")!!, call.argument<String>("output")!!)
                null
            }
            "rasterize" -> {
                rasterize(call.argument<String>("path")!!, call.argument<String>("output")!!,
                    call.argument<Int>("width")!!.coerceIn(64, 2400), call.argument<Int>("quality")!!.coerceIn(1, 100),
                    call.argument<Boolean>("a4") ?: false)
                null
            }
            else -> throw IllegalArgumentException("Operation is not supported.")
        }
    }

    private fun render(page: PdfRenderer.Page, maxSize: Int): Bitmap {
        val scale = maxSize.toFloat() / max(page.width, page.height)
        val bitmap = Bitmap.createBitmap(max(1, (page.width * scale).roundToInt()),
            max(1, (page.height * scale).roundToInt()), Bitmap.Config.ARGB_8888)
        bitmap.eraseColor(Color.WHITE)
        page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
        return bitmap
    }

    private fun assemble(pages: List<Map<String, Any>>, output: String): Map<String, Int> {
        require(pages.isNotEmpty()) { "No pages selected." }
        val sources = mutableMapOf<String, PDDocument>()
        var exportedMarks = 0
        var exportedVectors = 0
        try {
            PDDocument().use { target ->
                for (spec in pages) {
                    val path = spec["path"] as String
                    val source = sources.getOrPut(path) { PDDocument.load(File(path)) }
                    val index = (spec["index"] as Number).toInt()
                    require(index in 0 until source.numberOfPages) { "Page is out of range." }
                    val original = source.getPage(index)
                    val imported = target.importPage(original)
                    imported.resources = original.resources
                    imported.mediaBox = original.mediaBox
                    imported.cropBox = original.cropBox
                    imported.rotation = (original.rotation + (spec["turns"] as Number).toInt() * 90) % 360
                    val marks = spec["marks"] as? List<*> ?: emptyList<Any>()
                    if (marks.isNotEmpty()) {
                        appendMarks(target, imported, marks)
                        exportedMarks += marks.size
                        exportedVectors += appendVectorMarks(target, imported, marks)
                    }
                }
                target.save(output)
            }
            return mapOf("marks" to exportedMarks, "vectors" to exportedVectors)
        } finally {
            for (source in sources.values) source.close()
        }
    }

    private fun appendMarks(document: PDDocument, page: PDPage, marks: List<*>) {
        if (marks.none { (it as? Map<*, *>)?.get("kind") == "text" }) return
        Log.i("YourPDF", "appendMarks count=${marks.size}")
        val box = page.mediaBox
        val scale = min(3f, 4096f / max(box.width, box.height))
        val width = max(1, (box.width * scale).roundToInt())
        val height = max(1, (box.height * scale).roundToInt())
        val overlay = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        try {
            overlay.eraseColor(Color.TRANSPARENT)
            val canvas = Canvas(overlay)
            for (rawMark in marks) {
                val mark = rawMark as? Map<*, *> ?: continue
                val kind = mark["kind"] as? String
                val pointCount = (mark["points"] as? List<*>)?.size ?: 0
                Log.i("YourPDF", "mark kind=$kind points=$pointCount")
                val color = (mark["color"] as? Number)?.toInt() ?: 0xff241b4b.toInt()
                val points = (mark["points"] as? List<*>)
                    ?.mapNotNull { rawPoint ->
                        val point = rawPoint as? Map<*, *> ?: return@mapNotNull null
                        val x = (point["x"] as? Number)?.toFloat() ?: return@mapNotNull null
                        val y = (point["y"] as? Number)?.toFloat() ?: return@mapNotNull null
                        Pair(x.coerceIn(0f, 1f) * width, y.coerceIn(0f, 1f) * height)
                    } ?: emptyList()
                when (mark["kind"] as? String) {
                    "text" -> {
                        val value = mark["text"] as? String ?: continue
                        val origin = points.firstOrNull() ?: continue
                        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                            this.color = color
                            textSize = 16f * scale
                            typeface = android.graphics.Typeface.create(
                                android.graphics.Typeface.DEFAULT,
                                android.graphics.Typeface.BOLD
                            )
                        }
                        canvas.drawText(value, origin.first, origin.second + paint.textSize, paint)
                    }
                    "ink", "signature" -> Unit
                }
            }
            Log.i("YourPDF", "mark layer center=${Integer.toHexString(overlay.getPixel(width / 2, height / 2))} size=${width}x${height}")
            val bytes = ByteArrayOutputStream().use { buffer ->
                check(overlay.compress(Bitmap.CompressFormat.PNG, 100, buffer)) {
                    "Unable to encode PDF marks."
                }
                buffer.toByteArray()
            }
            val image = PDImageXObject.createFromByteArray(document, bytes, "page-marks")
            PDPageContentStream(
                document,
                page,
                PDPageContentStream.AppendMode.APPEND,
                true,
                true
            ).use { stream ->
                stream.drawImage(image, 0f, 0f, box.width, box.height)
            }
            appendVectorMarks(document, page, marks)
        } finally {
            overlay.recycle()
        }
    }

    private fun appendVectorMarks(document: PDDocument, page: PDPage, marks: List<*>): Int {
        val box = page.mediaBox
        var strokes = 0
        PDPageContentStream(
            document,
            page,
            PDPageContentStream.AppendMode.APPEND,
            true,
            true
        ).use { stream ->
            for (rawMark in marks) {
                val mark = rawMark as? Map<*, *> ?: continue
                val kind = mark["kind"] as? String
                if (kind != "ink" && kind != "signature") continue
                val color = (mark["color"] as? Number)?.toInt() ?: 0xff241b4b.toInt()
                val points = (mark["points"] as? List<*>)?.mapNotNull { rawPoint ->
                    val point = rawPoint as? Map<*, *> ?: return@mapNotNull null
                    val x = (point["x"] as? Number)?.toFloat() ?: return@mapNotNull null
                    val y = (point["y"] as? Number)?.toFloat() ?: return@mapNotNull null
                    Pair(x.coerceIn(0f, 1f), y.coerceIn(0f, 1f))
                } ?: emptyList()
                if (points.size < 2) continue
                stream.setStrokingColor(Color.red(color), Color.green(color), Color.blue(color))
                stream.setLineWidth(6f)
                stream.moveTo(points.first().first * box.width, (1f - points.first().second) * box.height)
                for (point in points.drop(1)) {
                    stream.lineTo(point.first * box.width, (1f - point.second) * box.height)
                }
                stream.stroke()
                strokes++
            }
        }
        return strokes
    }

    private fun drawImage(document: PDDocument, image: PDImageXObject, width: Float, height: Float) {
        val page = PDPage(PDRectangle(width, height))
        document.addPage(page)
        val scale = min(width / image.width, height / image.height)
        val w = image.width * scale
        val h = image.height * scale
        PDPageContentStream(document, page).use { stream ->
            stream.drawImage(image, (width - w) / 2, (height - h) / 2, w, h)
        }
    }

    private fun images(paths: List<String>, output: String) {
        require(paths.isNotEmpty()) { "No images selected." }
        PDDocument().use { document ->
            for (path in paths) {
                val image = PDImageXObject.createFromFileByContent(File(path), document)
                val a4 = PDRectangle.A4
                drawImage(document, image, a4.width, a4.height)
            }
            document.save(output)
        }
    }

    private fun rasterize(input: String, output: String, width: Int, quality: Int, a4: Boolean) {
        PDDocument().use { target ->
            withRenderer(input) { renderer ->
                for (index in 0 until renderer.pageCount) {
                    renderer.openPage(index).use { original ->
                        val bitmap = render(original, width)
                        val jpeg = try { ByteArrayOutputStream().use { bytes ->
                            bitmap.compress(Bitmap.CompressFormat.JPEG, quality, bytes)
                            bytes.toByteArray()
                        } } finally { bitmap.recycle() }
                        val image = ByteArrayInputStream(jpeg).use { JPEGFactory.createFromStream(target, it) }
                        val pageWidth = if (a4) PDRectangle.A4.width else original.width.toFloat()
                        val pageHeight = if (a4) PDRectangle.A4.height else original.height.toFloat()
                        drawImage(target, image, pageWidth, pageHeight)
                    }
                }
            }
            target.save(output)
        }
    }
}
