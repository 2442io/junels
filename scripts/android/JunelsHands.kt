package __PACKAGE__

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.annotation.SuppressLint
import android.app.AppOpsManager
import android.app.KeyguardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Display
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.math.abs

// Belvin am ganzen Gerät: Bedienungshilfe, die in freigegebenen Apps liest, tippt und wischt, und Belvin als Symbol
// über allen Apps zeigt. Spricht dieselbe Befehlssprache wie der „Belvin Helfer“ am Mac (JunelsHelper.swift).
// Welche App erlaubt ist, prüft die App davor; hier gilt zusätzlich: nie Bank/Bezahlen/Shop, nie Einstellungen und
// Berechtigungen, nie Passwortfelder, nichts bei gesperrtem Bildschirm. „Stopp“ sperrt jede Aktion für 15 Sekunden.
class JunelsHands : AccessibilityService() {
    companion object {
        /** Der laufende Dienst – null, solange die Bedienungshilfe aus ist */
        @Volatile var me: JunelsHands? = null

        /** Meldungen an die App (Auftrag, Stopp, Mikrofon …); null, wenn sie nicht läuft */
        @Volatile var emit: ((Map<String, Any?>) -> Unit)? = null

        /** Auftrag, der kam, bevor die App lief – sie holt ihn beim Start ab */
        @Volatile private var waiting: Map<String, Any?>? = null

        private val work = Executors.newSingleThreadExecutor()
        private val main = Handler(Looper.getMainLooper())
        private const val PREFS = "junels_hands"

        // dieselbe Liste wie sensitiveApp in app_control.dart
        private val money = Regex(
            "bank|banking|sparkasse|raiffeisen|erste|bawag|volksbank|n26|revolut|wise|paypal|klarna|wallet|pay\\b|\\.pay|twint|crypto|coinbase|binance|trade|broker|" +
                "amazon|ebay|vending|shop|store|zalando|temu|shein|aliexpress|wish|willhaben|lieferando|mjam|wolt|foodora|uber|bolt|booking|airbnb|ticket",
            RegexOption.IGNORE_CASE)

        // Berechtigungen vergibst nur du
        private val system = Regex("^(com\\.android\\.settings|com\\.samsung\\.android\\.settings|.*permissioncontroller.*|.*packageinstaller.*)$")

        private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        fun fail(text: String) = Exception(text)

        /** Befehl ausführen; [done] kommt genau einmal, am Hauptfaden. */
        fun run(ctx: Context, req: Map<String, Any?>, done: (Map<String, Any?>) -> Unit) {
            val cmd = req["cmd"] as? String ?: ""
            fun reply(m: Map<String, Any?>) { main.post { done(m) } }
            when (cmd) {
                "ping" -> return reply(mapOf("ok" to true))
                "status" -> return reply(mapOf("ok" to true, "accessibility" to (me != null), "screen" to (Build.VERSION.SDK_INT >= 30), "restricted" to restricted(ctx),
                    "float" to prefs(ctx).getBoolean("float", false)))
                "request" -> {
                    openSettings(ctx)
                    hint(ctx, req)
                    return reply(mapOf("ok" to true, "accessibility" to (me != null), "screen" to true))
                }
                "appinfo" -> {
                    ctx.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${ctx.packageName}")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    hint(ctx, req)
                    return reply(mapOf("ok" to true))
                }
                "waiting" -> {
                    val w = waiting
                    waiting = null
                    return reply(mapOf("ok" to true, "event" to w))
                }
                "look" -> {
                    prefs(ctx).edit().putString("look", req["path"] as? String).putString("lang", req["lang"] as? String ?: "de").apply()
                    me?.let { s -> main.post { s.loadLook() } }
                    return reply(mapOf("ok" to true))
                }
                "float" -> {
                    prefs(ctx).edit().putBoolean("float", req["on"] == true).apply()
                    me?.let { s -> main.post { s.arrange() } }
                    return reply(mapOf("ok" to true))
                }
            }
            val s = me ?: return reply(mapOf("ok" to false, "error" to "Belvin ist in der Bedienungshilfe noch nicht eingeschaltet (Agent → Gerät steuern)."))
            if (cmd == "ask") return main.post { s.ask(req, done) }.let {}
            if (cmd == "quit") {
                main.post { s.idle() }
                return reply(mapOf("ok" to true))
            }
            work.execute {
                val r = try { s.handle(cmd, req) } catch (e: Throwable) { mapOf("ok" to false, "error" to (e.message ?: e.toString())) }
                reply(r)
            }
        }

        private fun restricted(ctx: Context): Boolean {
            if (Build.VERSION.SDK_INT < 33 || me != null) return false
            return try {
                val m = (ctx.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager)
                    .unsafeCheckOpNoThrow("android:access_restricted_settings", android.os.Process.myUid(), ctx.packageName)
                m == AppOpsManager.MODE_ERRORED || m == AppOpsManager.MODE_IGNORED
            } catch (_: Throwable) { false }
        }

        /** Der nächste Handgriff als Einblendung über den Android-Einstellungen, zweimal, damit Zeit zum Lesen bleibt. */
        private fun hint(ctx: Context, req: Map<String, Any?>) {
            val text = (req["hint"] as? String)?.takeIf { it.isNotBlank() } ?: return
            val app = ctx.applicationContext
            for (wait in listOf(700L, 4600L)) main.postDelayed({ try { Toast.makeText(app, text, Toast.LENGTH_LONG).show() } catch (_: Throwable) { } }, wait)
        }

        private fun openSettings(ctx: Context) {
            // „fragment_args_key“ hebt Belvin in der Liste hervor, wo Android das unterstützt
            val key = ComponentName(ctx, JunelsHands::class.java).flattenToString()
            ctx.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .putExtra(":settings:fragment_args_key", key)
                .putExtra(":settings:show_fragment_args", Bundle().apply { putString(":settings:fragment_args_key", key) }))
        }
    }

    private class Element(val node: AccessibilityNodeInfo, val role: String, val label: String, val box: Rect, val secret: Boolean)

    private var elements: Map<Int, Element> = emptyMap()
    private var elementsPkg = ""
    @Volatile private var abortedUntil = 0L
    @Volatile private var changes = 0
    private var frontBefore: String? = null
    private var lastCommand = 0L

    override fun onServiceConnected() {
        me = this
        loadLook()
        arrange()
    }

    override fun onUnbind(intent: Intent?): Boolean {
        me = null
        clearViews()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        if (me === this) me = null
        clearViews()
        super.onDestroy()
    }

    override fun onInterrupt() {}

    private val rearrange = Runnable { arrange() }
    override fun onAccessibilityEvent(e: AccessibilityEvent?) {
        if (e == null) return
        if (e.packageName == packageName) {
            if (e.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED && e.eventType != AccessibilityEvent.TYPE_WINDOWS_CHANGED) return
        } else {
            changes++
        }
        if (e.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED || e.eventType == AccessibilityEvent.TYPE_WINDOWS_CHANGED) {
            main.removeCallbacks(rearrange)
            main.postDelayed(rearrange, 120)
        }
    }

    // ------------------------------------------------------------------ Welche App ist vorne?

    private fun appWindows(): List<AccessibilityWindowInfo> = try {
        windows.filter { it.type == AccessibilityWindowInfo.TYPE_APPLICATION }.sortedByDescending { it.layer }
    } catch (_: Throwable) { emptyList() }

    /** Paket des vordersten App-Fensters (auch Belvin selbst) */
    private fun frontPkg(): String = appWindows().firstNotNullOfOrNull { it.root?.packageName?.toString() } ?: ""

    private fun rootOf(pkg: String): AccessibilityNodeInfo? = appWindows().firstNotNullOfOrNull { w -> w.root?.takeIf { it.packageName?.toString() == pkg } }

    private fun nameOf(pkg: String): String = try {
        packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
    } catch (_: Throwable) { pkg }

    private fun locked(): Boolean = (getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked

    private fun off(pkg: String): Boolean = system.matches(pkg) || money.containsMatchIn("${nameOf(pkg)} $pkg")

    private fun check(pkg: String) {
        if (pkg.isEmpty()) throw fail("Keine App genannt")
        if (system.matches(pkg)) throw fail("Einstellungen und Berechtigungen bedient Belvin nicht, das machst du selbst.")
        if (off(pkg)) throw fail("„${nameOf(pkg)}“ bedient Belvin nicht: Bank-, Bezahl- und Shopping-Apps sind ausgenommen.")
    }

    // ------------------------------------------------------------------ Bildschirm lesen

    private fun ownText(n: AccessibilityNodeInfo): String {
        val t = n.text?.toString()?.trim().orEmpty()
        if (n.isEditable) {
            val hint = if (Build.VERSION.SDK_INT >= 26) n.hintText?.toString()?.trim().orEmpty() else ""
            return hint.ifEmpty { n.contentDescription?.toString()?.trim().orEmpty() }
        }
        return t.ifEmpty { n.contentDescription?.toString()?.trim().orEmpty() }
    }

    private fun usable(n: AccessibilityNodeInfo) = n.isClickable || n.isEditable || n.isCheckable

    /** Beschriftung: eigener Text, sonst die Texte darin (Listenzeilen sind oft nur Behälter). */
    private fun labelOf(n: AccessibilityNodeInfo): String {
        val own = ownText(n)
        if (own.isNotEmpty() || n.isEditable) return own.replace('\n', ' ').take(100)
        val parts = ArrayList<String>()
        fun inside(x: AccessibilityNodeInfo, depth: Int) {
            if (depth > 6 || parts.size >= 5) return
            for (i in 0 until x.childCount) {
                val c = x.getChild(i) ?: continue
                if (!c.isVisibleToUser || usable(c)) continue
                val t = ownText(c)
                if (t.isNotEmpty() && !parts.contains(t)) parts.add(t)
                inside(c, depth + 1)
            }
        }
        inside(n, 0)
        return parts.joinToString(", ").replace('\n', ' ').take(100)
    }

    private fun roleOf(n: AccessibilityNodeInfo): String {
        val c = n.className?.toString()?.substringAfterLast('.').orEmpty()
        return when {
            n.isPassword -> "Passwortfeld (gesperrt)"
            n.isEditable -> "Textfeld"
            c.contains("Switch") -> "Schalter"
            n.isCheckable -> if (c.contains("Radio")) "Option" else "Häkchen"
            c.contains("SeekBar") -> "Regler"
            c.contains("Spinner") -> "Auswahl"
            c.contains("Tab") -> "Reiter"
            c.contains("Button") -> "Knopf"
            c.contains("Image") -> "Bildknopf"
            else -> "Eintrag"
        }
    }

    private class Screen(val title: String, val text: String, val elements: Map<Int, Element>)

    private fun read(pkg: String, max: Int = 120): Screen {
        val root = rootOf(pkg) ?: return Screen("", "", emptyMap())
        val title = appWindows().firstOrNull { it.root?.packageName?.toString() == pkg }?.title?.toString().orEmpty().ifEmpty { nameOf(pkg) }
        val found = LinkedHashMap<Int, Element>()
        val lines = ArrayList<String>()
        val texts = HashSet<String>()
        var visited = 0
        var n = 0
        fun walk(x: AccessibilityNodeInfo, depth: Int, inside: Boolean) {
            if (visited++ > 3000 || depth > 60 || n >= max) return
            if (!x.isVisibleToUser) return
            val box = Rect().also { x.getBoundsInScreen(it) }
            var within = inside
            if (box.width() > 1 && box.height() > 1) {
                if (usable(x)) {
                    val label = labelOf(x)
                    val role = roleOf(x)
                    val value = if (x.isEditable && !x.isPassword && !hintShown(x)) x.text?.toString().orEmpty().replace('\n', ' ') else ""
                    if (label.isNotEmpty() || value.isNotEmpty() || x.isEditable || role != "Eintrag") {
                        n++
                        found[n] = Element(x, role, label, box, x.isPassword)
                        var d = "[$n] $role"
                        if (label.isNotEmpty()) d += " „${label.take(90)}“"
                        if (value.isNotEmpty()) d += " = „${value.take(120)}“"
                        if (x.isCheckable) d += if (x.isChecked) " (an)" else " (aus)"
                        if (x.isSelected) d += " (gewählt)"
                        if (!x.isEnabled) d += " (inaktiv)"
                        lines.add(d)
                        within = true
                    }
                } else if (!inside) {
                    val t = ownText(x).replace('\n', ' ').take(300)
                    if (t.isNotEmpty() && texts.add(t)) lines.add("  · $t")
                }
            }
            for (i in 0 until x.childCount) x.getChild(i)?.let { walk(it, depth + 1, within) }
        }
        walk(root, 0, false)
        if (n >= max) lines.add("… (weitere Elemente gekürzt – scrollen oder genauer lesen)")
        return Screen(title, lines.joinToString("\n"), found)
    }

    private fun hintShown(n: AccessibilityNodeInfo) = Build.VERSION.SDK_INT >= 26 && n.isShowingHintText

    private fun signature(pkg: String): List<String> {
        val out = arrayListOf(frontPkg())
        val root = rootOf(pkg) ?: return out
        var visited = 0
        fun walk(x: AccessibilityNodeInfo, depth: Int) {
            if (visited++ > 900 || depth > 60 || !x.isVisibleToUser) return
            val b = Rect().also { x.getBoundsInScreen(it) }
            if (usable(x) || !x.text.isNullOrEmpty()) out.add("${x.className}|${x.text}|${x.contentDescription}|${x.isChecked}|${x.isSelected}|${x.isEnabled}|${b.left},${b.top}")
            for (i in 0 until x.childCount) x.getChild(i)?.let { walk(it, depth + 1) }
        }
        walk(root, 0)
        return out
    }

    /** „ja“: der Bildschirm hat sich geändert · „nein“: nichts gerührt · „unklar“: die App meldet etwas, zu sehen ist nichts */
    private fun outcome(pkg: String, before: List<String>, count: Int): String {
        for (ms in longArrayOf(200, 250, 400, 700)) {
            Thread.sleep(ms)
            if (signature(pkg) != before) {
                Thread.sleep(250) // Übergang zu Ende laufen lassen
                return "ja"
            }
        }
        return if (changes == count) "nein" else "unklar"
    }

    /** Das Element, wie es JETZT ist; neu aufgebaute Ansichten über Art und Beschriftung – nur wenn eindeutig. */
    private fun locate(e: Element): AccessibilityNodeInfo {
        val changed = "Das Ziel hat sich seit dem Lesen geändert – nichts geklickt. Lies das Fenster neu und entscheide dann."
        if (frontPkg() != elementsPkg) throw fail("Es ist jetzt eine andere App offen als beim Lesen – nichts geklickt. Lies neu und entscheide dann.")
        if (e.node.refresh() && e.node.isVisibleToUser && labelOf(e.node) == e.label && roleOf(e.node) == e.role) {
            val b = Rect().also { e.node.getBoundsInScreen(it) }
            if (e.label.isEmpty() && (abs(b.centerX() - e.box.centerX()) > 12 || abs(b.centerY() - e.box.centerY()) > 12)) throw fail(changed)
            return e.node
        }
        if (e.label.isEmpty()) throw fail(changed)
        val hits = read(elementsPkg, 400).elements.values.filter { it.role == e.role && it.label == e.label }
        if (hits.size != 1) throw fail(changed)
        return hits[0].node
    }

    // ------------------------------------------------------------------ Eingaben

    private fun gesture(path: Path, ms: Long): Boolean {
        val latch = CountDownLatch(1)
        var ok = false
        // Belvins eigene Leiste darf den Tipp nicht abfangen
        onMain { bar?.let { touchable(it, false) } }
        val g = GestureDescription.Builder().addStroke(GestureDescription.StrokeDescription(path, 0, ms)).build()
        dispatchGesture(g, object : GestureResultCallback() {
            override fun onCompleted(d: GestureDescription?) { ok = true; latch.countDown() }
            override fun onCancelled(d: GestureDescription?) { latch.countDown() }
        }, null)
        latch.await(ms + 2000, TimeUnit.MILLISECONDS)
        onMain { bar?.let { touchable(it, true) } }
        return ok
    }

    private fun tap(x: Float, y: Float) = gesture(Path().apply { moveTo(x, y) }, 60)

    private fun click(e: Element, twice: Boolean): Map<String, Any?> {
        val n = locate(e)
        if (!n.isEnabled) throw fail("„${e.label}“ ist gerade inaktiv und lässt sich nicht antippen.")
        val b = Rect().also { n.getBoundsInScreen(it) }
        ring(b)
        val was = signature(elementsPkg)
        val count = changes
        var how = "direkt"
        if (twice || !n.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
            how = "tippen"
            if (!tap(b.exactCenterX(), b.exactCenterY())) throw fail("Der Tipp auf „${e.label}“ ging nicht durch.")
            if (twice) tap(b.exactCenterX(), b.exactCenterY())
        }
        return mapOf("ok" to true, "label" to e.label, "role" to e.role, "how" to how, "effect" to outcome(elementsPkg, was, count))
    }

    private fun type(e: Element, text: String): Map<String, Any?> {
        val n = locate(e)
        if (e.secret || n.isPassword) throw fail("Passwortfelder füllt Belvin nie aus – das machst du selbst.")
        if (!n.isEditable) throw fail("„${e.label}“ ist kein Textfeld.")
        ring(Rect().also { n.getBoundsInScreen(it) })
        n.performAction(AccessibilityNodeInfo.ACTION_FOCUS)
        val a = Bundle().apply { putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text) }
        if (!n.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, a)) {
            n.performAction(AccessibilityNodeInfo.ACTION_CLICK)
            Thread.sleep(400)
            n.refresh()
            if (!n.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, a)) throw fail("In dieses Feld lässt sich nichts eintragen.")
        }
        Thread.sleep(300)
        n.refresh()
        val now = if (hintShown(n)) "" else n.text?.toString().orEmpty()
        fun flat(s: String) = s.split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")
        if (flat(now).contains(flat(text))) return mapOf("ok" to true, "label" to e.label, "effect" to "ja")
        return if (now.isEmpty()) mapOf("ok" to true, "label" to e.label, "effect" to "unklar") else mapOf("ok" to true, "label" to e.label, "effect" to "anders", "value" to now.take(200))
    }

    private fun key(pkg: String, raw: String): Map<String, Any?> {
        val k = raw.lowercase().replace(" ", "")
        val was = signature(pkg)
        val count = changes
        val ok = when (k) {
            "return", "enter", "eingabe", "suchen", "senden", "los" -> {
                val f = rootOf(pkg)?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT) ?: throw fail("Kein Feld ist aktiv – erst in ein Feld tippen.")
                if (Build.VERSION.SDK_INT < 30) throw fail("Eingabe drücken geht erst ab Android 11. Tippe den passenden Knopf an.")
                f.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.id)
            }
            "esc", "escape", "zurück", "zurueck", "back" -> performGlobalAction(GLOBAL_ACTION_BACK)
            "home", "start" -> performGlobalAction(GLOBAL_ACTION_HOME)
            else -> throw fail("Diese Taste gibt es hier nicht. Möglich: return, zurück, home.")
        }
        if (!ok) throw fail("Die Taste hat die App nicht angenommen.")
        return mapOf("ok" to true, "effect" to outcome(pkg, was, count))
    }

    private fun scroll(e: Element?, down: Boolean): Map<String, Any?> {
        val pkg = elementsPkg
        var n: AccessibilityNodeInfo? = e?.let { runCatching { locate(it) }.getOrNull() }
        while (n != null && !n.isScrollable) n = n.parent
        if (n == null) {
            // größter scrollbarer Bereich
            var best = 0
            fun walk(x: AccessibilityNodeInfo, d: Int) {
                if (d > 60 || !x.isVisibleToUser) return
                if (x.isScrollable) {
                    val b = Rect().also { x.getBoundsInScreen(it) }
                    if (b.width() * b.height() > best) { best = b.width() * b.height(); n = x }
                }
                for (i in 0 until x.childCount) x.getChild(i)?.let { walk(it, d + 1) }
            }
            rootOf(pkg)?.let { walk(it, 0) }
        }
        val was = signature(pkg)
        val count = changes
        val act = if (down) AccessibilityNodeInfo.ACTION_SCROLL_FORWARD else AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD
        if (n?.performAction(act) != true) {
            val m = resources.displayMetrics
            val x = m.widthPixels / 2f
            val (a, b) = if (down) Pair(m.heightPixels * .68f, m.heightPixels * .32f) else Pair(m.heightPixels * .32f, m.heightPixels * .68f)
            gesture(Path().apply { moveTo(x, a); lineTo(x, b) }, 350)
        }
        val r = outcome(pkg, was, count)
        return mapOf("ok" to true, "effect" to if (r == "unklar") "nein" else r)
    }

    private fun open(pkg: String): Map<String, Any?> {
        val i = packageManager.getLaunchIntentForPackage(pkg) ?: throw fail("App „$pkg“ nicht gefunden")
        startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        for (x in 0 until 40) {
            Thread.sleep(200)
            if (frontPkg() == pkg && (rootOf(pkg)?.childCount ?: 0) > 0) {
                Thread.sleep(700)
                return mapOf("ok" to true)
            }
        }
        throw fail("„${nameOf(pkg)}“ kam nicht nach vorne.")
    }

    // ------------------------------------------------------------------ Bildschirmfoto

    private var lastShot = 0L

    private fun shot(): Bitmap {
        if (Build.VERSION.SDK_INT < 30) throw fail("Bildschirmfoto geht erst ab Android 11.")
        // Android erlaubt nur etwa eines pro Sekunde
        val wait = 1100 - (System.currentTimeMillis() - lastShot)
        if (wait > 0) Thread.sleep(wait)
        onMain { for (v in listOf(bubble, bar, mark)) v?.alpha = 0f }
        Thread.sleep(120)
        val latch = CountDownLatch(1)
        var bmp: Bitmap? = null
        var code = 0
        takeScreenshot(Display.DEFAULT_DISPLAY, mainExecutor, object : TakeScreenshotCallback {
            override fun onSuccess(r: ScreenshotResult) {
                bmp = Bitmap.wrapHardwareBuffer(r.hardwareBuffer, r.colorSpace)?.copy(Bitmap.Config.ARGB_8888, false)
                r.hardwareBuffer.close()
                latch.countDown()
            }
            override fun onFailure(c: Int) { code = c; latch.countDown() }
        })
        latch.await(5, TimeUnit.SECONDS)
        lastShot = System.currentTimeMillis()
        onMain { for (v in listOf(bubble, bar, mark)) v?.alpha = 1f }
        return bmp ?: throw fail(if (code == 6) "Diese App erlaubt keine Bildschirmfotos." else "Bildschirmfoto ging nicht (Fehler $code).")
    }

    private fun save(b: Bitmap, path: String, side: Int) {
        val f = minOf(1f, side.toFloat() / maxOf(b.width, b.height))
        val out = if (f < 1f) Bitmap.createScaledBitmap(b, (b.width * f).toInt(), (b.height * f).toInt(), true) else b
        FileOutputStream(File(path)).use { out.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    private class Mark(val pkg: String, val x: Double, val y: Double, val look: IntArray)
    private var marked: Mark? = null

    private fun lookAt(b: Bitmap, x: Double, y: Double): IntArray {
        val w = dp(100).coerceAtMost(b.width); val h = dp(45).coerceAtMost(b.height)
        val l = (b.width * x / 1000 - w / 2).toInt().coerceIn(0, b.width - w)
        val t = (b.height * y / 1000 - h / 2).toInt().coerceIn(0, b.height - h)
        val s = Bitmap.createScaledBitmap(Bitmap.createBitmap(b, l, t, w, h), 100, 45, true)
        return IntArray(4500).also { s.getPixels(it, 0, 100, 0, 0, 100, 45) }
    }

    private fun differs(a: IntArray, b: IntArray): Double {
        var n = 0
        for (i in a.indices) if (abs(Color.red(a[i]) - Color.red(b[i])) > 24 || abs(Color.green(a[i]) - Color.green(b[i])) > 24 || abs(Color.blue(a[i]) - Color.blue(b[i])) > 24) n++
        return n.toDouble() / a.size
    }

    // ------------------------------------------------------------------ Befehle

    private fun num(v: Any?): Double = (v as? Number)?.toDouble() ?: 0.0

    private fun handle(cmd: String, req: Map<String, Any?>): Map<String, Any?> {
        if (cmd == "front") {
            val p = frontPkg()
            return mapOf("ok" to true, "id" to p, "name" to nameOf(p), "own" to (p == packageName))
        }
        if (cmd == "fresh") { // neuer Auftrag: ein altes „Stopp“ gilt nicht mehr
            abortedUntil = 0
            return mapOf("ok" to true)
        }
        if (cmd == "result") {
            val t = req["text"] as? String ?: ""
            main.post { showResult(t) }
            return mapOf("ok" to true)
        }
        if (cmd == "listening") {
            main.post { showListening(req["text"] as? String ?: "") }
            return mapOf("ok" to true)
        }
        if (cmd == "heard") { // Diktat fertig: Text ins Feld, du schickst ihn ab
            main.post { showMenu(req["text"] as? String ?: "") }
            return mapOf("ok" to true)
        }
        if (locked()) throw fail("Der Bildschirm ist gesperrt – Belvin wartet.")
        if (System.currentTimeMillis() < abortedUntil) throw fail("Vom Nutzer gestoppt – Belvin hört auf.")
        if (System.currentTimeMillis() - lastCommand > 90_000) frontBefore = null
        lastCommand = System.currentTimeMillis()
        if (cmd == "done") {
            main.post { idle() }
            return mapOf("ok" to true)
        }
        if (cmd == "banner") {
            main.post { showStep(req["text"] as? String ?: "", (req["n"] as? Number)?.toInt() ?: 0) }
            return mapOf("ok" to true)
        }
        val pkg = req["app"] as? String ?: ""
        when (cmd) {
            "apps" -> {
                val f = frontPkg()
                return mapOf("ok" to true, "apps" to listOf(mapOf("name" to nameOf(f), "id" to f, "front" to true)))
            }
            "open" -> {
                check(pkg)
                return open(pkg)
            }
            "read" -> {
                check(pkg)
                if (frontPkg() != pkg) {
                    if (req["activate"] == false) {
                        val f = frontPkg()
                        elements = emptyMap()
                        return mapOf("ok" to true, "title" to nameOf(f), "text" to "Jetzt ist „${nameOf(f)}“ vorne, nicht „${nameOf(pkg)}“.", "count" to 0)
                    }
                    open(pkg)
                }
                var s = read(pkg)
                if (s.elements.isEmpty()) { // lädt noch
                    Thread.sleep(900)
                    s = read(pkg)
                }
                elements = s.elements
                elementsPkg = pkg
                return mapOf("ok" to true, "title" to s.title, "text" to s.text, "count" to s.elements.size)
            }
            "click", "doubleclick", "type", "scroll" -> {
                check(elementsPkg)
                val n = num(req["nr"]).toInt()
                val e = elements[n]
                if (cmd == "scroll") return scroll(e, (req["dir"] as? String ?: "runter") != "hoch")
                if (e == null) throw fail("Element [$n] gibt es nicht – erst „lesen“")
                return if (cmd == "type") type(e, req["text"] as? String ?: "") else click(e, cmd == "doubleclick")
            }
            "key" -> {
                check(pkg)
                if (frontPkg() != pkg) throw fail("Es ist jetzt eine andere App offen. Lies neu.")
                return key(pkg, req["keys"] as? String ?: "")
            }
            "screenshot", "crop", "mark", "clickat" -> {
                check(pkg)
                if (frontPkg() != pkg) open(pkg)
                val x = num(req["x"]); val y = num(req["y"])
                if (cmd != "screenshot" && (x !in 0.0..1000.0 || y !in 0.0..1000.0)) throw fail("Stelle liegt außerhalb des Bildschirms")
                val path = req["path"] as? String ?: ""
                val b = shot()
                when (cmd) {
                    "screenshot" -> {
                        save(b, path, 1400)
                        return mapOf("ok" to true, "width" to b.width, "height" to b.height)
                    }
                    "crop" -> {
                        val w = dp(260).coerceAtMost(b.width); val h = dp(180).coerceAtMost(b.height)
                        val l = (b.width * x / 1000 - w / 2).toInt().coerceIn(0, b.width - w)
                        val t = (b.height * y / 1000 - h / 2).toInt().coerceIn(0, b.height - h)
                        save(Bitmap.createBitmap(b, l, t, w, h), path, 1000)
                        return mapOf("ok" to true, "left" to l * 1000.0 / b.width, "top" to t * 1000.0 / b.height, "width" to w * 1000.0 / b.width, "height" to h * 1000.0 / b.height)
                    }
                    "mark" -> {
                        marked = Mark(pkg, x, y, lookAt(b, x, y))
                        val cx = (b.width * x / 1000).toInt(); val cy = (b.height * y / 1000).toInt()
                        ring(Rect(cx - dp(22), cy - dp(22), cx + dp(22), cy + dp(22)), 60_000)
                        return mapOf("ok" to true)
                    }
                    else -> {
                        val m = marked
                        marked = null
                        onMain { hideRing() }
                        if (m == null || m.pkg != pkg || m.x != x || m.y != y) throw fail("Diese Stelle wurde nicht geprüft")
                        if (differs(m.look, lookAt(b, x, y)) > 0.06) throw fail("Die Stelle sieht jetzt anders aus als vorhin – nichts geklickt.")
                        val was = signature(pkg)
                        val count = changes
                        tap((b.width * x / 1000).toFloat(), (b.height * y / 1000).toFloat())
                        return mapOf("ok" to true, "effect" to outcome(pkg, was, count))
                    }
                }
            }
        }
        throw fail("Unbekannter Befehl $cmd")
    }

    // ------------------------------------------------------------------ Belvin über allen Apps

    private val wm by lazy { getSystemService(Context.WINDOW_SERVICE) as WindowManager }
    private var bubble: View? = null
    private var bar: View? = null // Fenster unten: Menü, Schritt, Frage, Antwort
    private var mark: View? = null
    private var barMode = ""
    private var look: Bitmap? = null
    private var pendingAsk: ((Map<String, Any?>) -> Unit)? = null
    private var english = false

    /** Was beim Öffnen des Menüs am Bildschirm stand */
    @Volatile private var seen: Map<String, Any?> = emptyMap()

    private fun t(de: String, en: String) = if (english) en else de
    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    private val ground = 0xFF565D6C.toInt()
    private val card = 0xFF606777.toInt()
    private val well = 0xFF434956.toInt()
    private val yellow = 0xFFF0D08A.toInt()
    private val mint = 0xFFB4D9C9.toInt()
    private val ink = 0xFF2B2416.toInt()

    private fun round(color: Int, r: Int) = GradientDrawable().apply { setColor(color); cornerRadius = dp(r).toFloat() }

    private fun onMain(f: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) return f()
        val latch = CountDownLatch(1)
        main.post { try { f() } finally { latch.countDown() } }
        latch.await(2, TimeUnit.SECONDS)
    }

    private fun loadLook() {
        val p = prefs(this)
        english = p.getString("lang", "de") == "en"
        look = p.getString("look", null)?.let { try { BitmapFactory.decodeFile(it) } catch (_: Throwable) { null } } ?: look
        bubble?.let { drop(it); bubble = null }
        arrange()
    }

    private fun figure(size: Int): ImageView = ImageView(this).apply {
        val l = look
        if (l != null) setImageBitmap(l) else setImageDrawable(packageManager.getApplicationIcon(packageName))
        layoutParams = LinearLayout.LayoutParams(dp(size), dp(size))
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    private fun params(w: Int, h: Int, focus: Boolean) = WindowManager.LayoutParams(w, h, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
        (if (focus) 0 else WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE) or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
            WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS.takeIf { !focus }.let { it ?: 0 },
        PixelFormat.TRANSLUCENT)

    private fun drop(v: View) { try { wm.removeView(v) } catch (_: Throwable) {} }

    private fun touchable(v: View, on: Boolean) {
        val p = v.layoutParams as? WindowManager.LayoutParams ?: return
        p.flags = if (on) p.flags and WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE.inv() else p.flags or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
        try { wm.updateViewLayout(v, p) } catch (_: Throwable) {}
    }

    private fun clearViews() {
        for (v in listOf(bubble, bar, mark)) v?.let { drop(it) }
        bubble = null; bar = null; mark = null
        barMode = ""
    }

    /** Symbol und Leiste zeigen oder verstecken: in Belvin selbst und bei gesperrtem Bildschirm sind sie weg. */
    private fun arrange() {
        val away = frontPkg() == packageName || locked()
        val on = prefs(this).getBoolean("float", false)
        if (on && bubble == null) makeBubble()
        if (!on) { bubble?.let { drop(it) }; bubble = null }
        bubble?.visibility = if (away || bar != null) View.GONE else View.VISIBLE
        bar?.visibility = if (away) View.GONE else View.VISIBLE
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun makeBubble() {
        val size = dp(76)
        val v = FrameLayout(this).apply {
            addView(View(this@JunelsHands).apply {
                background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(card) }
                elevation = dp(4).toFloat()
            }, FrameLayout.LayoutParams(dp(60), dp(60), Gravity.CENTER))
            contentDescription = t("Belvin fragen", "Ask Belvin")
            isClickable = true
            addView(figure(46).apply { elevation = dp(5).toFloat() }, FrameLayout.LayoutParams(dp(46), dp(46), Gravity.CENTER))
        }
        val m = resources.displayMetrics
        val p = params(size, size, false).apply {
            gravity = Gravity.TOP or Gravity.START
            x = if (prefs(this@JunelsHands).getBoolean("left", false)) 0 else m.widthPixels - size
            y = (m.heightPixels * prefs(this@JunelsHands).getFloat("top", .6f)).toInt()
        }
        var away: View? = null
        var sx = 0f; var sy = 0f; var px = 0; var py = 0; var moved = false
        fun target() = Pair(resources.displayMetrics.widthPixels / 2, resources.displayMetrics.heightPixels - dp(90))
        fun overTarget() = target().let { (tx, ty) -> abs(p.x + size / 2 - tx) < dp(90) && abs(p.y + size / 2 - ty) < dp(70) }
        v.setOnTouchListener { _, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> { sx = e.rawX; sy = e.rawY; px = p.x; py = p.y; moved = false }
                MotionEvent.ACTION_MOVE -> {
                    if (!moved && abs(e.rawX - sx) < dp(8) && abs(e.rawY - sy) < dp(8)) return@setOnTouchListener true
                    if (!moved) {
                        moved = true
                        // unten ablegen = ausblenden
                        away = label(t("Hier ablegen zum Ausblenden", "Drop here to hide"), 15, Color.WHITE).apply {
                            background = round(well, 24); setPadding(dp(22), dp(14), dp(22), dp(14))
                        }.also {
                            wm.addView(it, params(-2, -2, false).apply { gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL; y = dp(66) })
                        }
                    }
                    p.x = px + (e.rawX - sx).toInt(); p.y = py + (e.rawY - sy).toInt()
                    wm.updateViewLayout(v, p)
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    away?.let { drop(it) }
                    away = null
                    if (!moved) { if (e.actionMasked == MotionEvent.ACTION_UP) { v.performClick(); openMenu() }; return@setOnTouchListener true }
                    val w = resources.displayMetrics
                    if (overTarget()) {
                        prefs(this).edit().putBoolean("float", false).apply()
                        emit?.invoke(mapOf("type" to "hidden"))
                        arrange()
                        return@setOnTouchListener true
                    }
                    val left = p.x + size / 2 < w.widthPixels / 2
                    p.x = if (left) 0 else w.widthPixels - size
                    p.y = p.y.coerceIn(dp(40), w.heightPixels - size - dp(40))
                    prefs(this).edit().putBoolean("left", left).putFloat("top", p.y.toFloat() / w.heightPixels).apply()
                    wm.updateViewLayout(v, p)
                }
            }
            true
        }
        try { wm.addView(v, p); bubble = v } catch (_: Throwable) {}
    }

    override fun onConfigurationChanged(c: android.content.res.Configuration) {
        super.onConfigurationChanged(c)
        bubble?.let { drop(it); bubble = null }
        main.postDelayed(rearrange, 200)
    }

    /** Kurzer Rahmen dort, wo Belvin gerade tippt */
    private fun ring(b: Rect, ms: Long = 1400) = onMain {
        hideRing()
        val v = View(this).apply { background = GradientDrawable().apply { setStroke(dp(3), yellow); cornerRadius = dp(14).toFloat() } }
        val p = params(b.width() + dp(8), b.height() + dp(8), false).apply {
            gravity = Gravity.TOP or Gravity.START; x = b.left - dp(4); y = b.top - dp(4)
            flags = flags or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
        }
        try { wm.addView(v, p); mark = v } catch (_: Throwable) {}
        main.postDelayed({ if (mark === v) hideRing() }, ms)
    }

    private fun hideRing() { mark?.let { drop(it) }; mark = null }

    // ---- Bausteine

    /** Pfeil nach oben: senden */
    private class Arrow : android.graphics.drawable.Drawable() {
        private val p = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
            style = android.graphics.Paint.Style.STROKE; strokeCap = android.graphics.Paint.Cap.ROUND; strokeJoin = android.graphics.Paint.Join.ROUND
        }
        override fun draw(c: android.graphics.Canvas) {
            val w = bounds.width().toFloat()
            c.save()
            c.translate(bounds.left.toFloat(), bounds.top.toFloat())
            p.strokeWidth = w * .1f
            c.drawPath(Path().apply { moveTo(w * .5f, w * .86f); lineTo(w * .5f, w * .14f); moveTo(w * .2f, w * .44f); lineTo(w * .5f, w * .14f); lineTo(w * .8f, w * .44f) }, p)
            c.restore()
        }
        override fun setAlpha(a: Int) { p.alpha = a }
        override fun setColorFilter(f: android.graphics.ColorFilter?) { p.colorFilter = f }
        @Deprecated("Deprecated in Java") override fun getOpacity() = PixelFormat.TRANSLUCENT
    }

    private fun label(s: String, size: Int, color: Int, bold: Boolean = false) = TextView(this).apply {
        text = s; textSize = size.toFloat(); setTextColor(color); setLineSpacing(0f, 1.15f)
        if (bold) typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
    }

    private fun button(s: String, bg: Int, fg: Int, go: () -> Unit) = label(s, 15, fg, true).apply {
        gravity = Gravity.CENTER
        background = round(bg, 24)
        setPadding(dp(22), 0, dp(22), 0)
        layoutParams = LinearLayout.LayoutParams(-2, dp(48)).apply { marginEnd = dp(8) }
        isClickable = true
        contentDescription = s
        accessibilityDelegate = object : View.AccessibilityDelegate() {
            override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
                super.onInitializeAccessibilityNodeInfo(host, info)
                info.className = "android.widget.Button"
            }
        }
        if (Build.VERSION.SDK_INT >= 26) defaultFocusHighlightEnabled = false
        setOnClickListener { go() }
    }

    private fun row(vararg v: View) = LinearLayout(this).apply {
        orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL
        for (x in v) addView(x)
    }

    private fun gap(h: Int) = View(this).apply { layoutParams = LinearLayout.LayoutParams(1, dp(h)) }

    /** Fenster am unteren Rand austauschen */
    private fun showBar(mode: String, content: View, color: Int, focus: Boolean = false) {
        bar?.let { drop(it) }
        val box = object : FrameLayout(this) {
            override fun dispatchKeyEvent(e: KeyEvent): Boolean {
                if (e.keyCode == KeyEvent.KEYCODE_BACK && e.action == KeyEvent.ACTION_UP && barMode != "step") { closeBar(); return true }
                return super.dispatchKeyEvent(e)
            }
            override fun dispatchTouchEvent(e: MotionEvent): Boolean {
                if (e.actionMasked == MotionEvent.ACTION_OUTSIDE && (barMode == "menu" || barMode == "result")) { closeBar(); return true }
                return super.dispatchTouchEvent(e)
            }
        }
        box.background = round(color, 30)
        box.elevation = dp(10).toFloat()
        box.clipToPadding = false
        box.addView(content)
        val w = resources.displayMetrics.widthPixels
        val p = params(minOf(w - dp(16), dp(520)), -2, focus).apply {
            gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            y = dp(if (focus) 26 else 34)
            @Suppress("DEPRECATION")
            softInputMode = WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE
        }
        barMode = mode
        try { wm.addView(box, p); bar = box } catch (_: Throwable) { bar = null }
        arrange()
    }

    private fun closeBar() {
        bar?.let { drop(it) }
        bar = null
        barMode = ""
        pendingAsk?.let { it(mapOf("ok" to true, "answer" to "no")) }
        pendingAsk = null
        arrange()
    }

    private fun idle() {
        hideRing()
        if (barMode == "step") closeBar()
    }

    // ---- 1 Antippen: was soll ich hier tun?

    private fun openMenu() {
        val p = frontPkg()
        val shut = p.isEmpty() || off(p)
        seen = mapOf("app" to if (shut) "" else nameOf(p), "id" to if (shut) "" else p, "screen" to "")
        if (!shut) work.execute {
            val s = try { read(p, 160) } catch (_: Throwable) { null }
            if (s != null) seen = mapOf("app" to nameOf(p), "id" to p, "screen" to "${s.title}\n${s.text}".take(9000))
        }
        showMenu("", shut)
    }

    private fun showMenu(text: String, shut: Boolean = (seen["id"] as? String).isNullOrEmpty()) {
        lateinit var input: EditText
        val send = ImageView(this)
        fun submit(s: String) {
            if (s.isBlank()) return
            closeBar()
            showStep(t("Belvin denkt nach …", "Belvin is thinking …"), 0)
            work.execute { // wartet auf das Lesen des Bildschirms
                tell(mapOf("type" to "prompt", "text" to s.trim()) + seen)
            }
        }
        val col = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(14), dp(16), dp(14), dp(14)) }
        val title = label(t("Was soll ich hier tun?", "What should I do here?"), 17, Color.WHITE, true).apply {
            setPadding(dp(12), 0, 0, 0); layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
        }
        val shutX = label("✕", 18, Color.WHITE).apply {
            gravity = Gravity.CENTER; layoutParams = LinearLayout.LayoutParams(dp(48), dp(48)); contentDescription = t("Schließen", "Close"); isClickable = true
            setOnClickListener { closeBar() }
        }
        col.addView(row(figure(40), title, shutX))
        if (shut) {
            col.addView(label(t("Diese App lese ich nicht mit: Bank, Bezahlen, Shops und Einstellungen sind gesperrt.", "I don't read this app: banking, payment, shops and settings are off limits."), 14, Color.WHITE).apply { setPadding(dp(4), dp(2), dp(4), dp(8)) })
        } else if (text.isEmpty()) {
            for ((a, b) in listOf(
                t("Das hier zusammenfassen", "Summarise this") to t("Fass zusammen, was gerade auf dem Bildschirm steht.", "Summarise what is on the screen right now."),
                t("Termin oder Erinnerung daraus machen", "Turn this into an event or reminder") to t("Mach aus dem, was auf dem Bildschirm steht, einen Termin oder eine Erinnerung.", "Turn what is on the screen into an event or reminder."),
                t("In einer App erledigen", "Do it in an app") to "")) {
                col.addView(label(a, 15, Color.WHITE).apply {
                    gravity = Gravity.CENTER_VERTICAL
                    background = round(card, 22)
                    setPadding(dp(18), 0, dp(18), 0)
                    layoutParams = LinearLayout.LayoutParams(-1, dp(52)).apply { bottomMargin = dp(8) }
                    isClickable = true
                    setOnClickListener {
                        if (b.isNotEmpty()) submit(b) else {
                            input.hint = t("Zum Beispiel: Spiel Jazz in Spotify", "For example: Play jazz in Spotify")
                            input.requestFocus()
                            (getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager).showSoftInput(input, 0)
                        }
                    }
                })
            }
        }
        fun face(typed: Boolean) {
            if (typed) send.setImageDrawable(Arrow()) else send.setImageResource(android.R.drawable.ic_btn_speak_now)
            send.setColorFilter(0xFF16261F.toInt())
            send.contentDescription = if (typed) t("Senden", "Send") else t("Sprechen", "Speak")
        }
        input = EditText(this).apply {
            setText(text)
            hint = t("Schreib oder sprich …", "Type or speak …")
            setHintTextColor(0xFFDDE1E8.toInt()); setTextColor(Color.WHITE); textSize = 16f
            background = null
            maxLines = 4
            imeOptions = EditorInfo.IME_ACTION_SEND
            setRawInputType(android.text.InputType.TYPE_CLASS_TEXT or android.text.InputType.TYPE_TEXT_FLAG_CAP_SENTENCES)
            layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
            setOnKeyListener { _, code, e -> if (code == KeyEvent.KEYCODE_ENTER && !e.isShiftPressed) { if (e.action == KeyEvent.ACTION_UP) submit(this.text.toString()); true } else false }
            setOnEditorActionListener { _, id, _ -> if (id == EditorInfo.IME_ACTION_SEND) { submit(this.text.toString()); true } else false }
            addTextChangedListener(object : android.text.TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
                override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) { face(!s.isNullOrBlank()) }
                override fun afterTextChanged(s: android.text.Editable?) {}
            })
        }
        send.apply {
            background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(mint) }
            scaleType = ImageView.ScaleType.CENTER_INSIDE
            setPadding(dp(11), dp(11), dp(11), dp(11))
            layoutParams = LinearLayout.LayoutParams(dp(48), dp(48))
            isClickable = true
            setOnClickListener {
                if (input.text.isNotBlank()) submit(input.text.toString())
                else { showListening(t("Einen Moment …", "One moment …")); tell(mapOf("type" to "mic")) }
            }
        }
        face(text.isNotBlank())
        col.addView(row(input, send).apply { background = round(well, 32); setPadding(dp(18), dp(8), dp(8), dp(8)); layoutParams = LinearLayout.LayoutParams(-1, -2) })
        showBar("menu", col, ground, focus = true)
        if (text.isNotEmpty()) input.setSelection(text.length)
    }

    /** An die App melden; läuft sie nicht, wird sie geöffnet und holt sich den Auftrag ab. */
    private fun tell(m: Map<String, Any?>) {
        main.post {
            val e = emit
            if (e != null) e(m) else {
                waiting = m
                closeBar()
                packageManager.getLaunchIntentForPackage(packageName)?.let { startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
            }
        }
    }

    // ---- 2 Zuhören

    private fun showListening(text: String) {
        val col = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(16), dp(16), dp(16), dp(16)) }
        col.addView(row(figure(44), label(text.ifEmpty { t("Ich höre zu …", "I'm listening …") }, 17, Color.WHITE, true).apply { setPadding(dp(12), 0, 0, 0) }))
        col.addView(gap(14))
        col.addView(row(
            button(t("Fertig", "Done"), mint, 0xFF16261F.toInt()) { emit?.invoke(mapOf("type" to "micdone")) },
            button(t("Abbrechen", "Cancel"), card, Color.WHITE) { emit?.invoke(mapOf("type" to "miccancel")); closeBar() }))
        showBar("listen", col, ground)
    }

    // ---- 3 Arbeitet sichtbar, mit Stopp

    private var stepText: TextView? = null
    private var stepNo: TextView? = null

    private fun showStep(text: String, n: Int) {
        if (text.isEmpty()) return idle()
        val no = if (n > 0) t("Schritt $n", "Step $n") else "Belvin"
        if (barMode == "step" && bar != null) {
            stepText?.text = text
            stepNo?.text = no
            return
        }
        if (barMode == "ask") return
        val a = label(no, 14, ink)
        val b = label(text, 16, ink, true).apply { maxLines = 2; ellipsize = android.text.TextUtils.TruncateAt.END }
        stepNo = a; stepText = b
        val texts = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; setPadding(dp(12), 0, dp(10), 0); layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
            addView(a); addView(b)
        }
        val fig = FrameLayout(this).apply {
            background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(0xFF2B303B.toInt()) }
            layoutParams = LinearLayout.LayoutParams(dp(46), dp(46))
            addView(figure(34), FrameLayout.LayoutParams(dp(34), dp(34), Gravity.CENTER))
        }
        val stop = button(t("Stopp", "Stop"), ink, Color.WHITE) {
            abortedUntil = System.currentTimeMillis() + 15_000
            emit?.invoke(mapOf("type" to "stop"))
            hideRing()
            closeBar()
        }.apply { layoutParams = LinearLayout.LayoutParams(-2, dp(48)) }
        showBar("step", row(fig, texts, stop).apply { setPadding(dp(14), dp(14), dp(12), dp(14)) }, yellow)
    }

    // ---- 4 Vor dem Senden fragt Belvin

    private fun ask(req: Map<String, Any?>, done: (Map<String, Any?>) -> Unit) {
        pendingAsk?.let { it(mapOf("ok" to true, "answer" to "no")) }
        pendingAsk = null
        if (locked() || System.currentTimeMillis() < abortedUntil) return done(mapOf("ok" to true, "answer" to "no"))
        fun answer(a: String, text: String = "") {
            val d = pendingAsk
            pendingAsk = null
            closeBar()
            if (a != "no") showStep(t("Belvin macht weiter …", "Belvin continues …"), 0)
            d?.invoke(mapOf("ok" to true, "answer" to a, "text" to text))
        }
        val col = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(16), dp(18), dp(16), dp(16)) }
        col.addView(row(figure(40), label(req["text"] as? String ?: "", 16, Color.WHITE, true).apply {
            setPadding(dp(12), 0, 0, 0); layoutParams = LinearLayout.LayoutParams(0, -2, 1f)
        }))
        col.addView(gap(14))
        val yes = req["yes"] as? String ?: t("Ja, ausführen", "Yes, do it")
        val b = arrayListOf(button(yes, yellow, ink) { answer("yes") })
        if (req["change"] == true) b.add(button(t("Ändern", "Change"), 0xFF707788.toInt(), Color.WHITE) { change { answer("change", it) } })
        b.add(button(t("Nein", "No"), ground, Color.WHITE) { answer("no") })
        col.addView(row(*b.toTypedArray()))
        showBar("ask", col, ground)
        pendingAsk = done
    }

    /** „Ändern“: sag dazu, was anders sein soll */
    private fun change(go: (String) -> Unit) {
        val keep = pendingAsk
        val input = EditText(this).apply {
            hint = t("Was soll anders sein?", "What should be different?")
            setHintTextColor(0xFFDDE1E8.toInt()); setTextColor(Color.WHITE); textSize = 16f
            background = round(well, 24); setPadding(dp(18), dp(12), dp(18), dp(12)); maxLines = 4
        }
        val col = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(16), dp(16), dp(16), dp(16)) }
        col.addView(input)
        col.addView(gap(12))
        col.addView(row(button(t("Weiter", "Continue"), yellow, ink) { go(input.text.toString().trim()) }, button(t("Abbrechen", "Cancel"), ground, Color.WHITE) { closeBar() }))
        pendingAsk = null
        showBar("ask", col, ground, focus = true)
        pendingAsk = keep
        input.requestFocus()
    }

    // ---- 5 Antwort

    private fun showResult(text: String) {
        hideRing()
        if (barMode == "ask" || barMode == "menu" || barMode == "listen") return // du bist gerade dran
        if (text.isBlank()) return idle()
        val col = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(16), dp(16), dp(16), dp(14)) }
        val body = label(text, 16, Color.WHITE).apply { setTextIsSelectable(false) }
        val scroll = object : ScrollView(this) {
            override fun onMeasure(w: Int, h: Int) = super.onMeasure(w, View.MeasureSpec.makeMeasureSpec((resources.displayMetrics.heightPixels * .42).toInt(), View.MeasureSpec.AT_MOST))
        }.apply { if (Build.VERSION.SDK_INT >= 26) defaultFocusHighlightEnabled = false; addView(body); layoutParams = LinearLayout.LayoutParams(0, -2, 1f).apply { marginStart = dp(12) } }
        col.addView(LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; addView(figure(40)); addView(scroll) })
        col.addView(gap(14))
        col.addView(row(
            button(t("Danke", "Thanks"), yellow, ink) { closeBar() },
            button(t("In Belvin öffnen", "Open in Belvin"), 0xFF707788.toInt(), Color.WHITE) {
                closeBar()
                packageManager.getLaunchIntentForPackage(packageName)?.let { startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
            }))
        showBar("result", col, ground)
    }
}
