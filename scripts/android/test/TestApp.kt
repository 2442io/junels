package io.t24.test

import android.app.Activity
import android.app.Application
import android.os.Bundle
import android.view.View
import android.widget.*
import org.json.JSONObject
import java.net.ServerSocket
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/** Nur für den Prüflauf: nimmt Befehle über adb forward an und reicht sie an JunelsHands weiter. */
class TestServer : Application() {
    companion object { val events = java.util.Collections.synchronizedList(ArrayList<String>()) }
    private fun map(o: JSONObject): Map<String, Any?> = o.keys().asSequence().associateWith { o.get(it) }
    override fun onCreate() {
        super.onCreate()
        JunelsHands.emit = { events.add(JSONObject(it).toString()) }
        thread {
            val s = ServerSocket(47311)
            while (true) {
                val c = s.accept()
                thread {
                    try {
                        val q = JSONObject(c.getInputStream().bufferedReader().readLine())
                        val r = if (q.optString("cmd") == "events") "{\"events\":" + events.toList().joinToString(",", "[", "]") + "}" else {
                            val f = CompletableFuture<Map<String, Any?>>()
                            android.os.Handler(mainLooper).post { JunelsHands.run(this, map(q)) { m -> f.complete(m) } }
                            JSONObject(f.get(60, TimeUnit.SECONDS)).toString()
                        }
                        c.getOutputStream().write((r + "\n").toByteArray())
                    } catch (e: Throwable) { android.util.Log.e("Test", "Server", e) } finally { c.close() }
                }
            }
        }
    }
}

/** Platzhalter für „Belvin selbst“ */
class HomeActivity : Activity() {
    override fun onCreate(b: Bundle?) { super.onCreate(b); setContentView(TextView(this).apply { text = "Belvin selbst"; textSize = 30f; setPadding(40, 200, 40, 40) }) }
}
