package __PACKAGE__

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.CalendarContract
import android.provider.ContactsContract
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.common.InputImage
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

// Kanal "junels/device": E-Mail, WhatsApp, Telefon, Kalender, Kontakte, Kamera,
// Ordner überwachen, Schnellstart-Knöpfe. Senden/Anrufen/Speichern bestätigt immer
// der Nutzer in der jeweiligen App – Belvin bereitet nur vor.
object JunelsDevice {
    private var netCallback: android.net.ConnectivityManager.NetworkCallback? = null

    /** Ist das Gerät online (Internet bestätigt oder zumindest verbunden)? */
    fun isOnline(ctx: Context): Boolean {
        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
        val caps = cm.getNetworkCapabilities(cm.activeNetwork ?: return false) ?: return false
        return caps.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            (Build.VERSION.SDK_INT < 23 || caps.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_VALIDATED))
    }

    fun watchNetwork(ctx: Context, onChange: (Boolean) -> Unit) {
        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
        netCallback?.let { try { cm.unregisterNetworkCallback(it) } catch (_: Throwable) {} }
        val cb = object : android.net.ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: android.net.Network) = onChange(isOnline(ctx))
            override fun onLost(network: android.net.Network) = onChange(isOnline(ctx))
            override fun onCapabilitiesChanged(network: android.net.Network, caps: android.net.NetworkCapabilities) = onChange(isOnline(ctx))
        }
        try {
            cm.registerDefaultNetworkCallback(cb)
            netCallback = cb
        } catch (_: Throwable) {}
    }

    const val REQ_PERMISSION = 7301
    const val REQ_PHOTO = 7302
    const val REQ_SCAN = 7310
    const val REQ_SCAN_PHOTO = 7311
    const val REQ_FOLDER = 7303
    const val REQ_AUTH = 7304

    var pending: MethodChannel.Result? = null
    var pendingPermission: Pair<String, () -> Unit>? = null
    var photoPath: String? = null

    private val main = Handler(Looper.getMainLooper())

    private fun start(ctx: Context, intent: Intent) {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        ctx.startActivity(intent)
    }

    private fun granted(ctx: Context, perm: String) =
        androidx.core.content.ContextCompat.checkSelfPermission(ctx, perm) == PackageManager.PERMISSION_GRANTED

    /** Berechtigung anfragen (nur mit sichtbarer App) und danach [then] ausführen. */
    /** Code im Foto suchen; stürzte das schon einmal ab, geht nur noch das Foto zurück (Belvin liest es dann mit dem Modell). */
    private fun decodePhoto(ctx: Context, path: String, r: MethodChannel.Result?) {
        val prefs = ctx.getSharedPreferences("junels_scan", Context.MODE_PRIVATE)
        val flag = File(ctx.filesDir, "decode_running")
        if (flag.exists()) { flag.delete(); prefs.edit().putBoolean("nodecode", true).apply() }
        if (prefs.getBoolean("nodecode", false)) { r?.success(mapOf("photo" to path)); return }
        try {
            flag.writeText("1")
            val img = InputImage.fromFilePath(ctx, Uri.fromFile(File(path)))
            BarcodeScanning.getClient().process(img)
                .addOnSuccessListener { list ->
                    flag.delete()
                    val b = list.firstOrNull { !(it.rawValue ?: it.displayValue).isNullOrEmpty() }
                    if (b == null) r?.success(mapOf("photo" to path))
                    else r?.success(mapOf("value" to (b.rawValue ?: b.displayValue ?: ""), "format" to barcodeFormat(b.format), "photo" to path))
                }
                .addOnFailureListener { flag.delete(); r?.success(mapOf("photo" to path)) }
        } catch (e: Throwable) {
            flag.delete()
            r?.success(mapOf("photo" to path))
        }
    }

    private var crashInstalled = false

    /** Schreibt Java/Kotlin-Abstürze mit, damit Belvin beim nächsten Start sagen kann, was passiert ist. */
    fun installCrashLog(ctx: Context) {
        if (crashInstalled) return
        crashInstalled = true
        val prev = Thread.getDefaultUncaughtExceptionHandler()
        val f = File(ctx.filesDir, "last_crash.txt")
        Thread.setDefaultUncaughtExceptionHandler { t, e ->
            try {
                val running = listOf("scan_running", "decode_running").filter { File(ctx.filesDir, it).exists() }
                f.writeText("${java.util.Date()} · Thread ${t.name}${if (running.isEmpty()) "" else " · während: " + running.joinToString()}\n" +
                    android.util.Log.getStackTraceString(e).take(6000))
            } catch (_: Throwable) {}
            prev?.uncaughtException(t, e)
        }
    }

    private fun takeCrash(ctx: Context): String? {
        val parts = mutableListOf<String>()
        val f = File(ctx.filesDir, "last_crash.txt")
        if (f.exists()) {
            try { parts.add(f.readText()) } catch (_: Throwable) {}
            f.delete()
        }
        // Grund vom System (auch Abstürze im nativen Code und „zu wenig Speicher“), Android 11+
        if (Build.VERSION.SDK_INT >= 30) {
            try {
                val am = ctx.getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
                val prefs = ctx.getSharedPreferences("junels_scan", Context.MODE_PRIVATE)
                val seen = prefs.getLong("exitSeen", 0)
                val info = am.getHistoricalProcessExitReasons(ctx.packageName, 0, 5).firstOrNull()
                if (info != null && info.timestamp > seen) {
                    prefs.edit().putLong("exitSeen", info.timestamp).apply()
                    val bad = info.reason in listOf(
                        android.app.ApplicationExitInfo.REASON_CRASH, android.app.ApplicationExitInfo.REASON_CRASH_NATIVE,
                        android.app.ApplicationExitInfo.REASON_ANR, android.app.ApplicationExitInfo.REASON_LOW_MEMORY,
                        android.app.ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE, android.app.ApplicationExitInfo.REASON_INITIALIZATION_FAILURE)
                    if (bad && seen > 0) {
                        val why = when (info.reason) {
                            android.app.ApplicationExitInfo.REASON_CRASH -> "Absturz (Java/Kotlin)"
                            android.app.ApplicationExitInfo.REASON_CRASH_NATIVE -> "Absturz im nativen Code"
                            android.app.ApplicationExitInfo.REASON_ANR -> "App reagierte nicht"
                            android.app.ApplicationExitInfo.REASON_LOW_MEMORY -> "zu wenig Arbeitsspeicher"
                            android.app.ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "zu viel Speicher/Rechenzeit"
                            else -> "Start fehlgeschlagen"
                        }
                        val imp = info.importance
                        val where = when {
                            imp <= android.app.ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND -> "im Vordergrund"
                            imp <= android.app.ActivityManager.RunningAppProcessInfo.IMPORTANCE_PERCEPTIBLE -> "sichtbar/Dienst"
                            else -> "im Hintergrund"
                        }
                        val line = "System: $why · $where · ${java.util.Date(info.timestamp)} · PSS ${info.pss / 1024} MB · ${info.description ?: ""}"
                        // Speicher knapp, während Belvin im Hintergrund lag: das ist kein Absturz, sondern Android räumt auf
                        // (passiert jeder App). Nur ins Protokoll, keine Absturz-Meldung.
                        val quiet = info.reason == android.app.ApplicationExitInfo.REASON_LOW_MEMORY &&
                            imp > android.app.ActivityManager.RunningAppProcessInfo.IMPORTANCE_PERCEPTIBLE
                        parts.add(if (quiet) "[leise] $line" else line)
                    }
                } else if (info != null && seen == 0L) {
                    prefs.edit().putLong("exitSeen", info.timestamp).apply()
                }
            } catch (_: Throwable) {}
        }
        return if (parts.isEmpty()) null else parts.joinToString("\n\n")
    }

    fun barcodeFormat(f: Int): String = when (f) {
        Barcode.FORMAT_EAN_13 -> "EAN_13"
        Barcode.FORMAT_EAN_8 -> "EAN_8"
        Barcode.FORMAT_UPC_A -> "UPC_A"
        Barcode.FORMAT_UPC_E -> "UPC_E"
        Barcode.FORMAT_QR_CODE -> "QR"
        Barcode.FORMAT_CODE_128 -> "CODE_128"
        Barcode.FORMAT_CODE_39 -> "CODE_39"
        Barcode.FORMAT_CODE_93 -> "CODE_93"
        Barcode.FORMAT_CODABAR -> "CODABAR"
        Barcode.FORMAT_ITF -> "ITF"
        Barcode.FORMAT_DATA_MATRIX -> "DATA_MATRIX"
        Barcode.FORMAT_PDF417 -> "PDF417"
        Barcode.FORMAT_AZTEC -> "AZTEC"
        else -> "UNBEKANNT"
    }

    private fun withPermission(ctx: Context, activity: Activity?, perm: String, result: MethodChannel.Result, then: () -> Unit) {
        if (granted(ctx, perm)) return then()
        if (activity == null) {
            result.error("permission", "Berechtigung fehlt – bitte einmal in der App erlauben", null)
            return
        }
        pendingPermission = Pair(perm) {
            if (granted(ctx, perm)) then() else result.error("permission", "Berechtigung wurde nicht erteilt", null)
        }
        androidx.core.app.ActivityCompat.requestPermissions(activity, arrayOf(perm), REQ_PERMISSION)
    }

    fun onPermissionResult() {
        val p = pendingPermission ?: return
        pendingPermission = null
        p.second()
    }

    fun onActivityResult(ctx: Context, requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        val r = pending
        when (requestCode) {
            REQ_PHOTO -> {
                pending = null
                val p = photoPath
                photoPath = null
                if (resultCode == Activity.RESULT_OK && p != null && File(p).length() > 0) r?.success(p) else r?.success(null)
                return true
            }
            REQ_SCAN_PHOTO -> {
                pending = null
                val p = photoPath
                photoPath = null
                if (resultCode != Activity.RESULT_OK || p == null || File(p).length() == 0L) { r?.success(null); return true }
                decodePhoto(ctx, p, r)
                return true
            }
            REQ_SCAN -> {
                File(ctx.filesDir, "scan_running").delete()
                pending = null
                val v = data?.getStringExtra("value")
                val err = data?.getStringExtra("error")
                when {
                    resultCode == Activity.RESULT_OK && !v.isNullOrEmpty() -> r?.success(mapOf("value" to v, "format" to (data.getStringExtra("format") ?: "")))
                    err != null -> r?.error("scan", err, null)
                    else -> r?.success(null)
                }
                return true
            }
            REQ_AUTH -> {
                pending = null
                r?.success(if (resultCode == Activity.RESULT_OK) "ok" else "cancel")
                return true
            }
            REQ_FOLDER -> {
                pending = null
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    r?.success(null)
                } else {
                    try {
                        ctx.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    } catch (_: Exception) {}
                    r?.success(mapOf("id" to uri.toString(), "name" to (uri.lastPathSegment ?: uri.toString())))
                }
                return true
            }
        }
        return false
    }

    fun handle(ctx: Context, activity: Activity?, call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "networkStatus" -> result.success(isOnline(ctx))
                // Belvin am ganzen Gerät (JunelsHands.kt)
                "hands" -> @Suppress("UNCHECKED_CAST") JunelsHands.run(ctx.applicationContext, call.arguments as? Map<String, Any?> ?: emptyMap()) { result.success(it) }
                // ---- Apps steuern (nur Apps aus der Freigabeliste; die Prüfung macht die App vorher)
                "listApps" -> {
                    val pm = ctx.packageManager
                    val i = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                    val found = pm.queryIntentActivities(i, 0)
                        .map { mapOf("name" to it.loadLabel(pm).toString(), "id" to it.activityInfo.packageName) }
                        .toMutableList()
                    // Bekannte Apps zusätzlich direkt nachsehen (falls die Liste sie nicht liefert)
                    for (pkg in listOf("com.spotify.music", "com.google.android.apps.youtube.music", "com.google.android.youtube",
                                       "deezer.android.app", "com.aspiro.tidal", "com.apple.android.music", "au.com.shiftyjelly.pocketcasts")) {
                        try {
                            if (pm.getLaunchIntentForPackage(pkg) != null) {
                                val info = pm.getApplicationInfo(pkg, 0)
                                found.add(mapOf("name" to pm.getApplicationLabel(info).toString(), "id" to pkg))
                            }
                        } catch (_: Throwable) {}
                    }
                    val apps = found
                        .distinctBy { it["id"] }
                        .filter { it["id"] != ctx.packageName }
                        .sortedBy { it["name"]?.lowercase() }
                    result.success(apps)
                }
                "launchApp" -> {
                    val pkg = call.argument<String>("id") ?: ""
                    val launch = ctx.packageManager.getLaunchIntentForPackage(pkg)
                    if (launch == null) {
                        result.error("app", "App nicht installiert", null)
                    } else {
                        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        ctx.startActivity(launch)
                        result.success(true)
                    }
                }
                "mediaKey" -> {
                    // an die gerade aktive Wiedergabe (z. B. Spotify) – ohne Berechtigung, ohne Bildschirmzugriff
                    val code = when (call.argument<String>("key")) {
                        "play" -> android.view.KeyEvent.KEYCODE_MEDIA_PLAY
                        "pause" -> android.view.KeyEvent.KEYCODE_MEDIA_PAUSE
                        "next" -> android.view.KeyEvent.KEYCODE_MEDIA_NEXT
                        "previous" -> android.view.KeyEvent.KEYCODE_MEDIA_PREVIOUS
                        else -> android.view.KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
                    }
                    val am = ctx.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
                    am.dispatchMediaKeyEvent(android.view.KeyEvent(android.view.KeyEvent.ACTION_DOWN, code))
                    am.dispatchMediaKeyEvent(android.view.KeyEvent(android.view.KeyEvent.ACTION_UP, code))
                    result.success(true)
                }
                "playSearch" -> {
                    // „Abspielen aus Suche“ (wie bei Google Assistant): Spotify spielt das Gesuchte direkt; ohne Suche: App öffnen und weiterspielen
                    val pkg = call.argument<String>("id") ?: ""
                    val q = call.argument<String>("query") ?: ""
                    val am = ctx.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
                    val before = am.isMusicActive
                    val play = Intent(android.provider.MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH)
                        .putExtra(android.app.SearchManager.QUERY, q)
                        .putExtra(android.provider.MediaStore.EXTRA_MEDIA_FOCUS, "vnd.android.cursor.item/*")
                    if (pkg.isNotEmpty()) play.setPackage(pkg)
                    val uri = call.argument<String>("uri") ?: "spotify:search:${Uri.encode(q)}"
                    val view = Intent(Intent.ACTION_VIEW, Uri.parse(uri)).apply { if (pkg.isNotEmpty()) setPackage(pkg) }
                    val ways = if (q.isBlank()) listOfNotNull(ctx.packageManager.getLaunchIntentForPackage(pkg)) else listOf(play, view)
                    val opened = ways.any { i ->
                        try { ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true } catch (_: Throwable) { false }
                    }
                    if (!opened) {
                        result.error("app", "Abspielen aus der Suche geht in dieser App nicht", null)
                    } else {
                        // Viele Apps öffnen nur ihre Suche: nachsehen, ob etwas läuft, sonst „Play“ drücken und nochmals nachsehen
                        val h = android.os.Handler(android.os.Looper.getMainLooper())
                        var n = 0
                        val look = object : Runnable {
                            override fun run() {
                                n++
                                if (am.isMusicActive && (!before || n >= 5)) { result.success(true); return }
                                if (n == 5 || n == 9) {
                                    am.dispatchMediaKeyEvent(android.view.KeyEvent(android.view.KeyEvent.ACTION_DOWN, android.view.KeyEvent.KEYCODE_MEDIA_PLAY))
                                    am.dispatchMediaKeyEvent(android.view.KeyEvent(android.view.KeyEvent.ACTION_UP, android.view.KeyEvent.KEYCODE_MEDIA_PLAY))
                                }
                                if (n >= 14) result.success(false) else h.postDelayed(this, 700)
                            }
                        }
                        h.postDelayed(look, 900)
                    }
                }
                "openInApp" -> {
                    val url = call.argument<String>("url") ?: ""
                    val pkg = call.argument<String>("id")
                    val view = Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    if (!pkg.isNullOrEmpty()) view.setPackage(pkg)
                    try {
                        ctx.startActivity(view)
                        result.success(true)
                    } catch (e: Throwable) {
                        try {  // ohne festes Paket noch einmal (das System wählt die passende App)
                            ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            result.success(true)
                        } catch (e2: Throwable) {
                            result.error("app", "Kann den Link in der App nicht öffnen", null)
                        }
                    }
                }
                // Tresor: Geheimnisse (Passwörter, Tokens) mit einem Schlüssel aus dem Android-Keystore verschlüsselt
                "vaultSet" -> {
                    Vault.put(ctx, call.argument<String>("key") ?: "", call.argument<String>("value"))
                    result.success(true)
                }
                "vaultGet" -> result.success(Vault.get(ctx, call.argument<String>("key") ?: ""))
                "vaultKeys" -> result.success(Vault.keys(ctx))
                "composeEmail" -> {
                    val to = call.argument<String>("to") ?: ""
                    val intent = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:"))
                    if (to.isNotBlank()) intent.putExtra(Intent.EXTRA_EMAIL, arrayOf(to))
                    intent.putExtra(Intent.EXTRA_SUBJECT, call.argument<String>("subject") ?: "")
                    intent.putExtra(Intent.EXTRA_TEXT, call.argument<String>("body") ?: "")
                    start(ctx, Intent.createChooser(intent, "E-Mail schreiben mit"))
                    result.success(true)
                }
                "whatsapp" -> {
                    val phone = (call.argument<String>("phone") ?: "").filter { it.isDigit() }
                    val text = Uri.encode(call.argument<String>("text") ?: "")
                    start(ctx, Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/$phone?text=$text")))
                    result.success(true)
                }
                "dial" -> {
                    val n = call.argument<String>("number") ?: ""
                    start(ctx, Intent(Intent.ACTION_DIAL, Uri.parse("tel:" + Uri.encode(n))))
                    result.success(true)
                }
                "calendarInsert" -> {
                    val intent = Intent(Intent.ACTION_INSERT).setData(CalendarContract.Events.CONTENT_URI)
                        .putExtra(CalendarContract.Events.TITLE, call.argument<String>("title") ?: "")
                        .putExtra(CalendarContract.Events.EVENT_LOCATION, call.argument<String>("location") ?: "")
                        .putExtra(CalendarContract.Events.DESCRIPTION, call.argument<String>("notes") ?: "")
                        .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, (call.argument<Number>("begin") ?: 0).toLong())
                        .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, (call.argument<Number>("end") ?: 0).toLong())
                        .putExtra(CalendarContract.EXTRA_EVENT_ALL_DAY, call.argument<Boolean>("allDay") ?: false)
                    start(ctx, intent)
                    result.success(true)
                }
                // Ungefährer Standort fürs Wetter. ask=false: nur, wenn die Berechtigung schon erteilt ist (fragt nie von selbst).
                "location" -> {
                    val perm = Manifest.permission.ACCESS_COARSE_LOCATION
                    if (call.argument<Boolean>("ask") != true && !granted(ctx, perm)) {
                        result.error("permission", "Standort ist für Belvin noch nicht erlaubt", null)
                    } else withPermission(ctx, activity, perm, result) {
                        try {
                            val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as android.location.LocationManager
                            var best: android.location.Location? = null
                            for (p in lm.getProviders(true)) {
                                val l = try { lm.getLastKnownLocation(p) } catch (_: SecurityException) { null } ?: continue
                                if (best == null || l.time > best!!.time) best = l
                            }
                            fun send(l: android.location.Location) = result.success(mapOf("lat" to l.latitude, "lon" to l.longitude))
                            val known = best
                            if (known != null && System.currentTimeMillis() - known.time < 2 * 3600_000L) {
                                send(known)
                            } else {
                                val provider = when {
                                    lm.isProviderEnabled(android.location.LocationManager.NETWORK_PROVIDER) -> android.location.LocationManager.NETWORK_PROVIDER
                                    lm.isProviderEnabled(android.location.LocationManager.GPS_PROVIDER) -> android.location.LocationManager.GPS_PROVIDER
                                    else -> null
                                }
                                if (provider == null) {
                                    if (known != null) send(known) else result.error("location", "Der Standort ist am Gerät ausgeschaltet", null)
                                } else {
                                    var done = false
                                    val main = Handler(Looper.getMainLooper())
                                    val listener = object : android.location.LocationListener {
                                        override fun onLocationChanged(l: android.location.Location) {
                                            if (done) return
                                            done = true
                                            lm.removeUpdates(this)
                                            send(l)
                                        }
                                        override fun onProviderEnabled(provider: String) {}
                                        override fun onProviderDisabled(provider: String) {}
                                        @Deprecated("alt") override fun onStatusChanged(provider: String?, status: Int, extras: android.os.Bundle?) {}
                                    }
                                    @Suppress("DEPRECATION")
                                    lm.requestSingleUpdate(provider, listener, Looper.getMainLooper())
                                    main.postDelayed({
                                        if (!done) {
                                            done = true
                                            lm.removeUpdates(listener)
                                            if (known != null) send(known) else result.error("location", "Kein Standort gefunden", null)
                                        }
                                    }, 12000)
                                }
                            }
                        } catch (e: Exception) {
                            result.error("location", e.message ?: "Standort nicht verfügbar", null)
                        }
                    }
                }
                "calendarChange" -> withPermission(ctx, activity, Manifest.permission.READ_CALENDAR, result) {
                    withPermission(ctx, activity, Manifest.permission.WRITE_CALENDAR, result) {
                        Thread {
                            try {
                                val title = (call.argument<String>("title") ?: "").lowercase()
                                val begin = (call.argument<Number>("begin") ?: 0).toLong()
                                val del = call.argument<Boolean>("delete") == true
                                val nb = call.argument<Number>("newBegin")?.toLong()
                                val ne = call.argument<Number>("newEnd")?.toLong()
                                val b = CalendarContract.Instances.CONTENT_URI.buildUpon()
                                ContentUris.appendId(b, begin - 120_000)
                                ContentUris.appendId(b, begin + 120_000)
                                var id = -1L
                                var recurring = false
                                ctx.contentResolver.query(
                                    b.build(),
                                    arrayOf(CalendarContract.Instances.EVENT_ID, CalendarContract.Instances.TITLE,
                                        CalendarContract.Instances.BEGIN, CalendarContract.Instances.RRULE),
                                    null, null, null
                                )?.use { c ->
                                    while (c.moveToNext()) {
                                        if ((c.getString(1) ?: "").lowercase() == title && kotlin.math.abs(c.getLong(2) - begin) < 90_000) {
                                            id = c.getLong(0)
                                            recurring = !c.getString(3).isNullOrBlank()
                                            break
                                        }
                                    }
                                }
                                val main = Handler(Looper.getMainLooper())
                                if (id < 0) { main.post { result.success(false) }; return@Thread }
                                if (recurring) {
                                    main.post { result.error("calendar", "Serientermin – bitte im Kalender selbst ändern", null) }
                                    return@Thread
                                }
                                val uri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id)
                                val n = if (del) {
                                    ctx.contentResolver.delete(uri, null, null)
                                } else {
                                    val v = android.content.ContentValues()
                                    if (nb != null) v.put(CalendarContract.Events.DTSTART, nb)
                                    if (ne != null) v.put(CalendarContract.Events.DTEND, ne)
                                    ctx.contentResolver.update(uri, v, null, null)
                                }
                                main.post { result.success(n > 0) }
                            } catch (e: Exception) {
                                Handler(Looper.getMainLooper()).post { result.error("calendar", e.message ?: "Kalender nicht änderbar", null) }
                            }
                        }.start()
                    }
                }
                "calendarList" -> withPermission(ctx, activity, Manifest.permission.READ_CALENDAR, result) {
                    Thread {
                        try {
                            val from = (call.argument<Number>("from") ?: 0).toLong()
                            val to = (call.argument<Number>("to") ?: 0).toLong()
                            val b = CalendarContract.Instances.CONTENT_URI.buildUpon()
                            ContentUris.appendId(b, from)
                            ContentUris.appendId(b, to)
                            val out = ArrayList<Map<String, Any?>>()
                            ctx.contentResolver.query(
                                b.build(),
                                arrayOf(
                                    CalendarContract.Instances.TITLE, CalendarContract.Instances.BEGIN,
                                    CalendarContract.Instances.END, CalendarContract.Instances.ALL_DAY,
                                    CalendarContract.Instances.EVENT_LOCATION, CalendarContract.Instances.CALENDAR_DISPLAY_NAME,
                                    CalendarContract.Instances.DESCRIPTION, CalendarContract.Instances.ORGANIZER
                                ),
                                null, null, CalendarContract.Instances.BEGIN + " ASC"
                            )?.use { c ->
                                while (c.moveToNext() && out.size < 100) {
                                    out.add(mapOf(
                                        "title" to (c.getString(0) ?: ""), "begin" to c.getLong(1), "end" to c.getLong(2),
                                        "allDay" to (c.getInt(3) == 1), "location" to (c.getString(4) ?: ""),
                                        "calendar" to (c.getString(5) ?: ""),
                                        "notes" to ((c.getString(6) ?: "") + (if (c.getString(7).isNullOrBlank()) "" else "\nOrganisator: " + c.getString(7)))
                                    ))
                                }
                            }
                            if (out.isEmpty()) {
                                // Rückfall: Termine direkt aus der Events-Tabelle (falls Instances nicht befüllt ist)
                                ctx.contentResolver.query(
                                    CalendarContract.Events.CONTENT_URI,
                                    arrayOf(
                                        CalendarContract.Events.TITLE, CalendarContract.Events.DTSTART, CalendarContract.Events.DTEND,
                                        CalendarContract.Events.ALL_DAY, CalendarContract.Events.EVENT_LOCATION,
                                        CalendarContract.Events.CALENDAR_DISPLAY_NAME, CalendarContract.Events.DESCRIPTION
                                    ),
                                    "${CalendarContract.Events.DTSTART} < ? AND ${CalendarContract.Events.DTEND} > ? AND ${CalendarContract.Events.DELETED} = 0 AND (${CalendarContract.Events.RRULE} IS NULL OR ${CalendarContract.Events.RRULE} = '')",
                                    arrayOf(to.toString(), from.toString()), CalendarContract.Events.DTSTART + " ASC"
                                )?.use { c ->
                                    while (c.moveToNext() && out.size < 100) {
                                        val b0 = c.getLong(1)
                                        val e0 = c.getLong(2)
                                        out.add(mapOf(
                                            "title" to (c.getString(0) ?: ""), "begin" to b0, "end" to e0,
                                            "allDay" to (c.getInt(3) == 1), "location" to (c.getString(4) ?: ""),
                                            "calendar" to (c.getString(5) ?: ""), "notes" to (c.getString(6) ?: "")
                                        ))
                                    }
                                }
                            }
                            // Ganztägige Termine liegen in UTC (00:00 UTC) – auf den lokalen Kalendertag umrechnen, sonst rutschen sie
                            // in Wien einen Tag weiter (z. B. gestriger Geburtstag erscheint heute)
                            val fixed = out.mapNotNull { e ->
                                if (e["allDay"] != true) return@mapNotNull e
                                fun localDay(utcMs: Long): Long {
                                    val u = java.util.Calendar.getInstance(java.util.TimeZone.getTimeZone("UTC")).apply { timeInMillis = utcMs }
                                    return java.util.Calendar.getInstance().apply {
                                        clear()
                                        set(u.get(java.util.Calendar.YEAR), u.get(java.util.Calendar.MONTH), u.get(java.util.Calendar.DAY_OF_MONTH))
                                    }.timeInMillis
                                }
                                val b0 = localDay(e["begin"] as Long)
                                val e0 = localDay(e["end"] as Long)
                                if (e0 <= from || b0 >= to) null else e + mapOf("begin" to b0, "end" to e0)
                            }
                            out.clear()
                            out.addAll(fixed)
                            main.post { result.success(out) }
                        } catch (e: Throwable) {
                            main.post { result.error("calendar", e.message ?: e.toString(), null) }
                        }
                    }.start()
                }
                "calendarInfo" -> withPermission(ctx, activity, Manifest.permission.READ_CALENDAR, result) {
                    // Welche Kalender sieht Belvin? (Fehlersuche, wenn keine Termine kommen)
                    Thread {
                        try {
                            val cals = ArrayList<Map<String, Any?>>()
                            ctx.contentResolver.query(
                                CalendarContract.Calendars.CONTENT_URI,
                                arrayOf(
                                    CalendarContract.Calendars._ID, CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
                                    CalendarContract.Calendars.ACCOUNT_NAME, CalendarContract.Calendars.ACCOUNT_TYPE,
                                    CalendarContract.Calendars.VISIBLE, CalendarContract.Calendars.SYNC_EVENTS
                                ), null, null, null
                            )?.use { c ->
                                while (c.moveToNext()) {
                                    var n = 0
                                    ctx.contentResolver.query(
                                        CalendarContract.Events.CONTENT_URI, arrayOf(CalendarContract.Events._ID),
                                        "${CalendarContract.Events.CALENDAR_ID} = ?", arrayOf(c.getLong(0).toString()), null
                                    )?.use { e -> n = e.count }
                                    cals.add(mapOf(
                                        "name" to (c.getString(1) ?: ""), "account" to (c.getString(2) ?: ""),
                                        "type" to (c.getString(3) ?: ""), "visible" to (c.getInt(4) == 1),
                                        "sync" to (c.getInt(5) == 1), "events" to n
                                    ))
                                }
                            }
                            main.post { result.success(cals) }
                        } catch (e: Throwable) {
                            main.post { result.error("calendar", e.message ?: e.toString(), null) }
                        }
                    }.start()
                }
                "contacts" -> withPermission(ctx, activity, Manifest.permission.READ_CONTACTS, result) {
                    Thread {
                        try {
                            val q = call.argument<String>("query") ?: ""
                            val people = LinkedHashMap<String, MutableMap<String, Any>>()
                            fun entry(name: String): MutableMap<String, Any> = people.getOrPut(name) {
                                mutableMapOf("name" to name, "phones" to ArrayList<String>(), "emails" to ArrayList<String>())
                            }
                            ctx.contentResolver.query(
                                Uri.withAppendedPath(ContactsContract.CommonDataKinds.Phone.CONTENT_FILTER_URI, Uri.encode(q)),
                                arrayOf(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME, ContactsContract.CommonDataKinds.Phone.NUMBER),
                                null, null, null
                            )?.use { c ->
                                while (c.moveToNext() && people.size < 10) {
                                    @Suppress("UNCHECKED_CAST")
                                    val l = entry(c.getString(0) ?: "?")["phones"] as ArrayList<String>
                                    val n = c.getString(1) ?: ""
                                    if (n.isNotBlank() && !l.contains(n)) l.add(n)
                                }
                            }
                            ctx.contentResolver.query(
                                Uri.withAppendedPath(ContactsContract.CommonDataKinds.Email.CONTENT_FILTER_URI, Uri.encode(q)),
                                arrayOf(ContactsContract.CommonDataKinds.Email.DISPLAY_NAME_PRIMARY, ContactsContract.CommonDataKinds.Email.ADDRESS),
                                null, null, null
                            )?.use { c ->
                                while (c.moveToNext() && people.size < 10) {
                                    @Suppress("UNCHECKED_CAST")
                                    val l = entry(c.getString(0) ?: "?")["emails"] as ArrayList<String>
                                    val n = c.getString(1) ?: ""
                                    if (n.isNotBlank() && !l.contains(n)) l.add(n)
                                }
                            }
                            main.post { result.success(ArrayList(people.values)) }
                        } catch (e: Throwable) {
                            main.post { result.error("contacts", e.message ?: e.toString(), null) }
                        }
                    }.start()
                }
                // Barcode/QR-Code: eigener Scanner (CameraX + ML Kit in der App) – vorher Kamera-Berechtigung.
                // Stürzte die App beim letzten Scannen ab (Merker blieb liegen), nimmt Belvin ab dann
                // „Foto aufnehmen + Code lesen“ über die Kamera-App.
                "scanCode" -> {
                    if (activity == null) return result.error("scan", "App nicht sichtbar", null)
                    val prefs = ctx.getSharedPreferences("junels_scan", Context.MODE_PRIVATE)
                    val flag = File(ctx.filesDir, "scan_running")
                    if (flag.exists()) {
                        flag.delete()
                        prefs.edit().putBoolean("photo", true).apply()
                    }
                    val photo = prefs.getBoolean("photo", false) || call.argument<Boolean>("photo") == true
                    withPermission(ctx, activity, Manifest.permission.CAMERA, result) {
                        fun viaPhoto() {
                            val dir = File(ctx.cacheDir, "shared").apply { mkdirs() }
                            val f = File(dir, "Code_${System.currentTimeMillis()}.jpg")
                            val uri = FileProvider.getUriForFile(ctx, ctx.packageName + ".files", f)
                            val intent = Intent(android.provider.MediaStore.ACTION_IMAGE_CAPTURE)
                                .putExtra(android.provider.MediaStore.EXTRA_OUTPUT, uri)
                                .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            pending = result
                            photoPath = f.absolutePath
                            @Suppress("DEPRECATION")
                            activity.startActivityForResult(intent, REQ_SCAN_PHOTO)
                        }
                        try {
                            if (photo) {
                                viaPhoto()
                            } else {
                                flag.writeText("1")
                                pending = result
                                @Suppress("DEPRECATION")
                                activity.startActivityForResult(Intent(activity, JunelsScanActivity::class.java), REQ_SCAN)
                            }
                        } catch (e: Throwable) {
                            flag.delete()
                            pending = null
                            // Live-Scanner startet auf diesem Gerät nicht: ab jetzt über die Kamera-App (Foto + Erkennung)
                            try {
                                prefs.edit().putBoolean("photo", true).apply()
                                if (!photo) viaPhoto() else result.error("scan", e.message ?: e.toString(), null)
                            } catch (e2: Throwable) {
                                pending = null
                                result.error("scan", "Scanner nicht verfügbar: ${e2.message ?: e2}", null)
                            }
                        }
                    }
                }
                // Live-Scanner wieder versuchen (Einstellung)
                "scanReset" -> {
                    ctx.getSharedPreferences("junels_scan", Context.MODE_PRIVATE).edit().clear().apply()
                    File(ctx.filesDir, "scan_running").delete()
                    File(ctx.filesDir, "decode_running").delete()
                    result.success(true)
                }
                // Letzter Absturz (Java/Kotlin-Fehler oder Grund vom System), einmal abholen
                "takeCrash" -> result.success(takeCrash(ctx))
                // Codes in einem Foto finden (ML Kit über die Play-Dienste)
                "decodeImage" -> {
                    val path = call.argument<String>("path") ?: return result.error("scan", "Kein Bild", null)
                    try {
                        val img = InputImage.fromFilePath(ctx, Uri.fromFile(File(path)))
                        BarcodeScanning.getClient().process(img)
                            .addOnSuccessListener { list ->
                                result.success(ArrayList(list.mapNotNull { b ->
                                    val v = b.rawValue ?: b.displayValue
                                    if (v.isNullOrEmpty()) null else mapOf("value" to v, "format" to barcodeFormat(b.format))
                                }))
                            }
                            .addOnFailureListener { e -> result.error("scan", e.message ?: e.toString(), null) }
                    } catch (e: Throwable) {
                        result.error("scan", e.message ?: e.toString(), null)
                    }
                }
                "takePhoto" -> {
                    if (activity == null) return result.error("photo", "App nicht sichtbar", null)
                    if (!granted(ctx, Manifest.permission.CAMERA)) {
                        withPermission(ctx, activity, Manifest.permission.CAMERA, result) { handle(ctx, activity, call, result) }
                        return
                    }
                    val dir = File(ctx.cacheDir, "shared").apply { mkdirs() }
                    val f = File(dir, "Foto_${System.currentTimeMillis()}.jpg")
                    val uri = FileProvider.getUriForFile(ctx, ctx.packageName + ".files", f)
                    val intent = Intent(android.provider.MediaStore.ACTION_IMAGE_CAPTURE)
                        .putExtra(android.provider.MediaStore.EXTRA_OUTPUT, uri)
                        .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    pending = result
                    photoPath = f.absolutePath
                    @Suppress("DEPRECATION")
                    activity.startActivityForResult(intent, REQ_PHOTO)
                }
                // Privater Chat: Fingerabdruck / Gesicht / Gerätecode (Bildschirm der Gerätesperre)
                "authenticate" -> {
                    if (activity == null) return result.error("auth", "App nicht sichtbar", null)
                    val km = ctx.getSystemService(Context.KEYGUARD_SERVICE) as android.app.KeyguardManager
                    if (!km.isDeviceSecure) return result.success("nolock")
                    @Suppress("DEPRECATION")
                    val i = km.createConfirmDeviceCredentialIntent(call.argument<String>("title") ?: "Belvin", call.argument<String>("reason") ?: "")
                        ?: return result.success("nolock")
                    pending = result
                    @Suppress("DEPRECATION")
                    activity.startActivityForResult(i, REQ_AUTH)
                }
                "pickFolder" -> {
                    if (activity == null) return result.error("folder", "App nicht sichtbar", null)
                    pending = result
                    @Suppress("DEPRECATION")
                    activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), REQ_FOLDER)
                }
                "scanFolder" -> Thread {
                    try {
                        val tree = Uri.parse(call.argument<String>("id") ?: "")
                        val since = (call.argument<Number>("since") ?: 0).toLong()
                        val max = (call.argument<Number>("max") ?: 30).toInt()
                        val dirs = call.argument<Boolean>("dirs") ?: false
                        val outDir = File(ctx.cacheDir, "watch").apply { mkdirs() }
                        val out = ArrayList<Map<String, Any>>()
                        fun walk(docId: String, depth: Int, rel: String) {
                            val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, docId)
                            ctx.contentResolver.query(
                                children,
                                arrayOf(
                                    DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                                    DocumentsContract.Document.COLUMN_MIME_TYPE, DocumentsContract.Document.COLUMN_LAST_MODIFIED
                                ), null, null, null
                            )?.use { c ->
                                while (c.moveToNext() && out.size < max) {
                                    val id = c.getString(0)
                                    val name = c.getString(1) ?: ""
                                    val mime = c.getString(2) ?: ""
                                    val mod = c.getLong(3)
                                    val lower = name.lowercase()
                                    val wanted = lower.endsWith(".pdf") || lower.endsWith(".txt") || lower.endsWith(".md")
                                    if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                                        if (dirs && depth == 0 && !name.startsWith(".")) out.add(mapOf("dir" to true, "name" to name, "rel" to ""))
                                        if (depth < 2) walk(id, depth + 1, if (rel.isEmpty()) name else "$rel/$name")
                                    } else if (name.isNotEmpty() && mod > since && wanted) {
                                        val f = File(outDir, if (rel.isEmpty()) name else rel.replace('/', '_') + "_" + name)
                                        val input = ctx.contentResolver.openInputStream(DocumentsContract.buildDocumentUriUsingTree(tree, id))
                                        if (input != null) {
                                            input.use { inp -> f.outputStream().use { inp.copyTo(it) } }
                                            out.add(mapOf("path" to f.absolutePath, "name" to name, "modified" to mod, "rel" to rel))
                                        }
                                    }
                                }
                            }
                        }
                        walk(DocumentsContract.getTreeDocumentId(tree), 0, "")
                        main.post { result.success(out) }
                    } catch (e: Throwable) {
                        main.post { result.error("folder", e.message ?: e.toString(), null) }
                    }
                }.start()
                "setQuickActions" -> {
                    if (Build.VERSION.SDK_INT >= 26) {
                        val sm = ctx.getSystemService(ShortcutManager::class.java)
                        val items = call.argument<List<Map<String, String>>>("items") ?: emptyList()
                        val max = sm.maxShortcutCountPerActivity
                        sm.setDynamicShortcuts(items.take(max).mapIndexed { i, m -> shortcut(ctx, m["id"] ?: "", m["label"] ?: "", i) })
                    }
                    result.success(true)
                }
                "pinQuickAction" -> {
                    if (Build.VERSION.SDK_INT >= 26) {
                        val sm = ctx.getSystemService(ShortcutManager::class.java)
                        if (sm.isRequestPinShortcutSupported) {
                            sm.requestPinShortcut(shortcut(ctx, call.argument<String>("id") ?: "", call.argument<String>("label") ?: "", 0), null)
                            result.success(true)
                            return
                        }
                    }
                    result.success(false)
                }
                else -> result.notImplemented()
            }
        } catch (e: Throwable) {
            result.error("device", e.message ?: e.toString(), null)
        }
    }

    @androidx.annotation.RequiresApi(26)
    private fun shortcut(ctx: Context, id: String, label: String, rank: Int): ShortcutInfo {
        val intent = Intent(ctx, MainActivity::class.java)
            .setAction(Intent.ACTION_VIEW)
            .putExtra("junels_action", id)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val icon = if (id == "conversation") android.R.drawable.ic_btn_speak_now
            else if (id == "newchat") android.R.drawable.ic_input_add
            else android.R.drawable.ic_media_play
        return ShortcutInfo.Builder(ctx, "junels_" + id.replace(":", "_"))
            .setShortLabel(label.take(24))
            .setLongLabel(label.take(40))
            .setIcon(Icon.createWithResource(ctx, icon))
            .setIntent(intent)
            .setRank(rank)
            .build()
    }

    /** Geteilte Inhalte (Text, Links, Fotos, PDFs) aus einem SEND-Intent auslesen. */
    fun readShared(ctx: Context, intent: Intent?): Map<String, Any>? {
        if (intent == null) return null
        val action = intent.action ?: return null
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return null
        val text = listOfNotNull(intent.getStringExtra(Intent.EXTRA_SUBJECT), intent.getStringExtra(Intent.EXTRA_TEXT))
            .filter { it.isNotBlank() }.joinToString("\n")
        val uris = ArrayList<Uri>()
        if (action == Intent.ACTION_SEND) {
            @Suppress("DEPRECATION")
            val one: Uri? = intent.getParcelableExtra(Intent.EXTRA_STREAM)
            if (one != null) uris.add(one)
        } else {
            @Suppress("DEPRECATION")
            val many: ArrayList<Uri>? = intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
            if (many != null) uris.addAll(many)
        }
        val dir = File(ctx.cacheDir, "shared_in").apply { mkdirs() }
        val files = ArrayList<Map<String, String>>()
        for (u in uris.take(10)) {
            try {
                var name = "Datei_${System.currentTimeMillis()}"
                ctx.contentResolver.query(u, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                    if (c.moveToFirst()) c.getString(0)?.let { name = it }
                }
                if (!name.contains('.')) {
                    val mime = ctx.contentResolver.getType(u) ?: ""
                    name += when {
                        mime.contains("pdf") -> ".pdf"
                        mime.contains("png") -> ".png"
                        mime.startsWith("image/") -> ".jpg"
                        else -> ".txt"
                    }
                }
                val f = File(dir, name)
                ctx.contentResolver.openInputStream(u)?.use { input -> f.outputStream().use { input.copyTo(it) } }
                files.add(mapOf("path" to f.absolutePath, "name" to name))
            } catch (_: Exception) {}
        }
        if (text.isBlank() && files.isEmpty()) return null
        return mapOf("text" to text, "files" to files)
    }
}


/** Tresor: AES-GCM mit Schlüssel im Android-Keystore (verlässt die Hardware nicht), Daten in SharedPreferences. */
object Vault {
    private const val ALIAS = "junels_vault"
    private const val PREFS = "junels_vault"

    private fun key(): javax.crypto.SecretKey {
        val ks = java.security.KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getEntry(ALIAS, null) as? java.security.KeyStore.SecretKeyEntry)?.let { return it.secretKey }
        val gen = javax.crypto.KeyGenerator.getInstance(android.security.keystore.KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        gen.init(
            android.security.keystore.KeyGenParameterSpec.Builder(
                ALIAS,
                android.security.keystore.KeyProperties.PURPOSE_ENCRYPT or android.security.keystore.KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(android.security.keystore.KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(android.security.keystore.KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return gen.generateKey()
    }

    fun put(ctx: Context, k: String, v: String?) {
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (v == null) {
            prefs.edit().remove(k).apply()
            return
        }
        val c = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding")
        c.init(javax.crypto.Cipher.ENCRYPT_MODE, key())
        val enc = c.doFinal(v.toByteArray(Charsets.UTF_8))
        val blob = android.util.Base64.encodeToString(c.iv + enc, android.util.Base64.NO_WRAP)
        prefs.edit().putString(k, blob).apply()
    }

    fun get(ctx: Context, k: String): String? {
        val blob = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(k, null) ?: return null
        return try {
            val raw = android.util.Base64.decode(blob, android.util.Base64.NO_WRAP)
            val c = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding")
            c.init(javax.crypto.Cipher.DECRYPT_MODE, key(), javax.crypto.spec.GCMParameterSpec(128, raw, 0, 12))
            String(c.doFinal(raw, 12, raw.size - 12), Charsets.UTF_8)
        } catch (e: Exception) {
            null
        }
    }

    fun keys(ctx: Context): List<String> = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).all.keys.toList()
}
