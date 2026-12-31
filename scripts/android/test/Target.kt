package io.t24.ziel

import android.app.Activity
import android.os.Bundle
import android.widget.*

/** App, die Belvin im Prüflauf bedient */
class TargetActivity : Activity() {
    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        intent.getStringExtra("artikel")?.let { return article(it == "en") }
        title = "Prüfliste"
        val col = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(40, 220, 40, 40) }
        val state = TextView(this).apply { text = "Stand 0"; textSize = 20f }
        var n = 0
        col.addView(TextView(this).apply { text = "Einkauf für Silvester"; textSize = 26f })
        col.addView(state)
        col.addView(Button(this).apply { text = "Zählen"; setOnClickListener { n++; state.text = "Stand $n" } })
        col.addView(Button(this).apply { text = "Tot" })
        val a = Button(this).apply { text = "Wandel A" }
        col.addView(a)
        col.addView(Button(this).apply { text = "Umbenennen"; setOnClickListener { a.text = "Löschen" } })
        col.addView(EditText(this).apply { hint = "Was fehlt noch?"; isSingleLine = true
            imeOptions = android.view.inputmethod.EditorInfo.IME_ACTION_DONE
            setOnEditorActionListener { v, _, _ -> state.text = "Gesendet: ${v.text}"; true } })
        col.addView(EditText(this).apply { hint = "Kennwort"; inputType = android.text.InputType.TYPE_CLASS_TEXT or android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD })
        col.addView(Switch(this).apply { text = "Erinnern" })
        for (i in 1..30) col.addView(LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; setPadding(0, 24, 0, 24); isClickable = true
            setOnClickListener { state.text = "Zeile $i" }
            addView(TextView(context).apply { text = "Artikel $i" }); addView(TextView(context).apply { text = "Menge ${i * 2}" })
        })
        setContentView(ScrollView(this).apply { addView(col) })
    }

    /** Ruhiger Artikel für das Bild auf der Webseite */
    private fun article(en: Boolean) {
        actionBar?.hide()
        window.statusBarColor = 0xFFF2F0EA.toInt()
        window.decorView.systemUiVisibility = android.view.View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
        val col = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(56, 60, 56, 56); setBackgroundColor(0xFFF2F0EA.toInt()) }
        fun t(s: String, size: Float, bold: Boolean = false, top: Int = 0) = col.addView(TextView(this).apply {
            text = s; textSize = size; setTextColor(0xFF20242C.toInt()); setPadding(0, top, 0, 0); setLineSpacing(0f, 1.25f)
            if (bold) typeface = android.graphics.Typeface.create("sans-serif-medium", 0)
        })
        t(if (en) "Travel magazine" else "Reisemagazin", 14f, true)
        t(if (en) "Three winter days in Trieste" else "Drei Tage Triest im Winter", 28f, true, 16)
        col.addView(android.view.View(this).apply {
            background = android.graphics.drawable.GradientDrawable(android.graphics.drawable.GradientDrawable.Orientation.TOP_BOTTOM, intArrayOf(0xFFE9D9C4.toInt(), 0xFF9DB7C9.toInt(), 0xFF5F8298.toInt())).apply { cornerRadius = 48f }
            layoutParams = LinearLayout.LayoutParams(-1, 520).apply { topMargin = 44; bottomMargin = 36 }
        })
        t(if (en) "In January the city belongs to the locals. The coffee houses are full, rooms are cheap, and the bora sweeps the sky clean." else "Im Jänner gehört die Stadt den Einheimischen. Die Kaffeehäuser sind voll, die Zimmer günstig, und die Bora fegt den Himmel blank.", 17f)
        t(if (en) "Day one starts on the Molo Audace. Walk out to the end, turn round, and the whole city lies in front of you." else "Der erste Tag beginnt am Molo Audace. Geh bis ans Ende, dreh dich um, und die ganze Stadt liegt vor dir.", 17f, false, 28)
        setContentView(ScrollView(this).apply { setBackgroundColor(0xFFF2F0EA.toInt()); addView(col) })
    }
}
