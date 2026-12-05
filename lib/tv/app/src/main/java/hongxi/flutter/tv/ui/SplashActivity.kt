package hongxi.flutter.tv.ui

import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.widget.Button
import androidx.fragment.app.FragmentActivity
import hongxi.flutter.tv.R
import hongxi.flutter.tv.VpnDetector

/** 启动页：显示启动图 3 秒后进入首页；检测到VPN时阻断进入。 */
class SplashActivity : FragmentActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private var navigated = false

    private val vpnRecheck = object : Runnable {
        override fun run() {
            if (navigated || isFinishing) return
            if (VpnDetector.isVpnActive(this@SplashActivity)) {
                showBlocked()
            } else {
                showSplashAndProceed()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (VpnDetector.isVpnActive(this)) {
            showBlocked()
        } else {
            showSplashAndProceed()
        }
    }

    private fun showSplashAndProceed() {
        if (navigated || isFinishing) return
        setContentView(R.layout.splash)
        loadCustomSplashAd()
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed({
            if (navigated || isFinishing) return@postDelayed
            if (VpnDetector.isVpnActive(this)) {
                showBlocked()
            } else {
                navigated = true
                startActivity(Intent(this, MainActivity::class.java))
                finish()
            }
        }, SPLASH_DURATION_MS)
    }

    private fun loadCustomSplashAd() {
        val adView = findViewById<android.widget.ImageView>(R.id.splash) ?: return
        Thread {
            try {
                val base = hongxi.flutter.tv.util.Prefs.apiBase(this).trimEnd('/')
                val url = java.net.URL("$base/v1/advert/config?platform=tv")
                val conn = (url.openConnection() as java.net.HttpURLConnection).apply {
                    connectTimeout = 4000
                    readTimeout = 4000
                    requestMethod = "GET"
                }
                val body = conn.inputStream.bufferedReader().readText()
                conn.disconnect()
                val root = org.json.JSONObject(body)
                val data = root.optJSONObject("data") ?: root
                val adverts = data.optJSONArray("adverts") ?: return@Thread
                var picked: org.json.JSONObject? = null
                for (i in 0 until adverts.length()) {
                    val a = adverts.optJSONObject(i) ?: continue
                    val pos = a.optInt("position", -1)
                    val content = a.optString("content", "").trim()
                    val uiMode = a.optInt("ui_mode", 0)
                    if (content.isEmpty()) continue
                    if (pos == 6 && (uiMode == 0 || uiMode == 1)) { picked = a; break }
                }
                if (picked == null) return@Thread
                val imgUrl = picked.optString("content", "")
                val bmp = java.net.URL(imgUrl).openStream().use { android.graphics.BitmapFactory.decodeStream(it) }
                if (bmp != null) {
                    runOnUiThread {
                        if (isFinishing || navigated) return@runOnUiThread
                        adView.setImageBitmap(bmp)
                        adView.scaleType = android.widget.ImageView.ScaleType.CENTER_CROP
                    }
                }
            } catch (_: Exception) {
            }
        }.start()
    }

    private fun showBlocked() {
        handler.removeCallbacksAndMessages(null)
        setContentView(R.layout.activity_vpn_blocked)
        handler.postDelayed(vpnRecheck, 3000L)
    }

    override fun onResume() {
        super.onResume()
        if (!navigated && VpnDetector.isVpnActive(this)) {
            showBlocked()
        }
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    companion object {
        const val SPLASH_DURATION_MS = 3000L
    }
}
