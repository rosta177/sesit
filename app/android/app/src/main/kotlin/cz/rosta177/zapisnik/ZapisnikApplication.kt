package cz.rosta177.zapisnik

import android.app.Application
import android.content.Context

class ZapisnikApplication : Application() {
  override fun attachBaseContext(base: Context) {
    super.attachBaseContext(base)
    Diagnostics.installHandler(this)
  }
}
