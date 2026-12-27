package cz.rosta177.zapisnik

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Záznamy o pádech, které jdou zkopírovat a poslat. */
object Diagnostics {
  fun dir(context: Context): File = File(context.filesDir, "zapisnik").apply { mkdirs() }

  /** Zapíše pád v Javě/Kotlinu, dřív než ho systém ukončí. */
  fun installHandler(context: Context) {
    val previous = Thread.getDefaultUncaughtExceptionHandler()
    Thread.setDefaultUncaughtExceptionHandler { thread, error ->
      try {
        File(dir(context), "pad-java.log").appendText(
            "${Date()} vlákno ${thread.name}\n${error.stackTraceToString()}\n\n")
      } catch (_: Throwable) {}
      previous?.uncaughtException(thread, error)
    }
  }

  /** Popis pádů od posledního dotazu, nebo null, když žádné nebyly. */
  fun newCrashes(context: Context): String? {
    val sb = StringBuilder()
    val seenFile = File(dir(context), "pady-videno.txt")
    val seen = try { seenFile.readText().trim().toLong() } catch (_: Throwable) { 0L }
    var newest = seen
    val am = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
    if (Build.VERSION.SDK_INT >= 30) {
      val fmt = SimpleDateFormat("d. M. yyyy HH:mm:ss", Locale.ROOT)
      val exits = try {
        am.getHistoricalProcessExitReasons(context.packageName, 0, 10)
      } catch (_: Throwable) { emptyList() }
      for (info in exits) {
        if (info.timestamp <= seen) continue
        if (info.timestamp > newest) newest = info.timestamp
        val reason = when (info.reason) {
          ApplicationExitInfo.REASON_SIGNALED -> "SIGNALED"
          ApplicationExitInfo.REASON_LOW_MEMORY -> "LOW_MEMORY"
          ApplicationExitInfo.REASON_CRASH -> "CRASH (Java)"
          ApplicationExitInfo.REASON_CRASH_NATIVE -> "CRASH_NATIVE"
          ApplicationExitInfo.REASON_ANR -> "ANR"
          ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "INITIALIZATION_FAILURE"
          ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "EXCESSIVE_RESOURCE_USAGE"
          else -> null
        } ?: continue
        sb.append("${fmt.format(Date(info.timestamp))}: $reason, stav ${info.status}, ")
            .append("${info.description ?: ""}, PSS ${info.pss / 1024} MB, RSS ${info.rss / 1024} MB\n")
        if (info.reason == ApplicationExitInfo.REASON_CRASH_NATIVE ||
            info.reason == ApplicationExitInfo.REASON_ANR) {
          try {
            val bytes = info.traceInputStream?.use { it.readBytes() }
            if (bytes != null) sb.append(printable(bytes, 8000)).append('\n')
          } catch (_: Throwable) {}
        }
      }
    }
    val javaLog = File(dir(context), "pad-java.log")
    if (javaLog.exists()) {
      sb.append(javaLog.readText().take(12000)).append('\n')
      javaLog.renameTo(File(dir(context), "pad-java.log.precteno"))
    }
    try { seenFile.writeText(newest.toString()) } catch (_: Throwable) {}
    if (sb.isEmpty()) return null
    val version = try {
      context.packageManager.getPackageInfo(context.packageName, 0).versionName
    } catch (_: Throwable) { "?" }
    sb.append("\nVerze $version, ${Build.MANUFACTURER} ${Build.MODEL}, ")
        .append("Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT}), ")
        .append("paměť ${am.memoryClass}/${am.largeMemoryClass} MB\n")
    sb.append(storedData(context))
    return sb.toString()
  }

  private fun storedData(context: Context): String {
    val files = listOf(
        File(dir(context), "sesity.json"),
        File(dir(context), "bloky.json"),
        File(context.filesDir, "datastore/FlutterSharedPreferences.preferences_pb"))
    return "Uložená data: " + files.joinToString(", ") {
      "${it.name} " + if (it.exists()) "${it.length() / 1024} kB" else "není"
    }
  }

  /** Čitelné úseky z binárního záznamu pádu (tombstone). */
  private fun printable(bytes: ByteArray, limit: Int): String {
    val out = StringBuilder()
    val run = StringBuilder()
    for (b in bytes) {
      val c = b.toInt() and 0xff
      if (c in 0x20..0x7e) {
        run.append(c.toChar())
      } else {
        if (run.length >= 6) out.append(run).append('\n')
        run.setLength(0)
        if (out.length > limit) break
      }
    }
    if (run.length >= 6) out.append(run)
    return out.take(limit).toString()
  }
}
