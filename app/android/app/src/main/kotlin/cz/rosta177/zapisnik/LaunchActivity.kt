package cz.rosta177.zapisnik

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Typeface
import android.os.Bundle
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast

/**
 * Spouštěcí obrazovka bez Flutteru. Když aplikace minule spadla, ukáže
 * hlášení k zkopírování dřív, než se spustí Flutter, takže funguje
 * i při pádu, který Flutter nestihne zachytit. Jinak hned otevře aplikaci.
 */
class LaunchActivity : Activity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    val report = try { Diagnostics.newCrashes(this) } catch (t: Throwable) { null }
    if (report == null) {
      openApp()
      return
    }
    val pad = (16 * resources.displayMetrics.density).toInt()
    val layout = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      setPadding(pad, pad * 2, pad, pad)
    }
    layout.addView(TextView(this).apply {
      text = "Zápisník minule spadl"
      textSize = 24f
    })
    layout.addView(TextView(this).apply {
      text = "Zápisy v tabletu zůstaly beze změny. Zkopírujte prosím hlášení " +
          "a pošlete ho, pak zkuste Zápisník spustit."
      textSize = 16f
      setPadding(0, pad / 2, 0, pad)
    })
    val buttons = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
    buttons.addView(Button(this).apply {
      text = "Zkopírovat hlášení"
      setOnClickListener {
        val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        cm.setPrimaryClip(ClipData.newPlainText("Hlášení Zápisníku", report))
        Toast.makeText(this@LaunchActivity, "Zkopírováno", Toast.LENGTH_SHORT).show()
      }
    })
    buttons.addView(Button(this).apply {
      text = "Spustit Zápisník"
      setOnClickListener { openApp() }
    })
    layout.addView(buttons)
    val scroll = ScrollView(this)
    scroll.addView(TextView(this).apply {
      text = report
      textSize = 12f
      typeface = Typeface.MONOSPACE
      setTextIsSelectable(true)
      setPadding(0, pad, 0, pad)
    })
    layout.addView(scroll, LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f))
    setContentView(layout)
  }

  private fun openApp() {
    startActivity(Intent(this, MainActivity::class.java).apply {
      intent?.extras?.let { putExtras(it) }
    })
    finish()
    overridePendingTransition(0, 0)
  }
}
