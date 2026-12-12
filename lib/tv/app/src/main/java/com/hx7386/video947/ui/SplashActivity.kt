package com.hx7386.video947.ui

import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.widget.ImageView
import androidx.fragment.app.FragmentActivity
import com.hx7386.video947.R
import com.hx7386.video947.VpnDetector
import com.hx7386.video947.api.TvApi
import com.hx7386.video947.util.Prefs

class SplashActivity : FragmentActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private var navigated = false

    private val vpnRecheck = object : Runnable {
        override fun run() {
            if (navigated || isFinishing) return
            if (Prefs.vpnCheckEnabled(this@SplashActivity) && VpnDetector.isVpnActive(this@SplashActivity)) showBlocked() else showSplashAndProceed()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Prefs.vpnCheckEnabled(this) && VpnDetector.isVpnActive(this)) showBlocked() else showSplashAndProceed()
    }

    private fun showSplashAndProceed() {
        if (navigated || isFinishing) return
        setContentView(R.layout.splash)
        loadCustomSplashAd()
        prefetchHomeData()
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed({
            if (navigated || isFinishing) return@postDelayed
            if (Prefs.vpnCheckEnabled(this) && VpnDetector.isVpnActive(this)) showBlocked() else {
                navigated = true
                startActivity(Intent(this, MainActivity::class.java))
                finish()
            }
        }, 3000L)
    }

    private fun prefetchHomeData() {
        Thread {
            try { TvApi.categories(this) } catch (_: Exception) {}
            try { TvApi.recommended(this) } catch (_: Exception) {}
            try { TvApi.classify(this, 0, 1, 18) } catch (_: Exception) {}
            try { TvApi.banners(this) } catch (_: Exception) {}
            try { TvApi.hot(this) } catch (_: Exception) {}
        }.start()
    }

    private fun loadCustomSplashAd() {
        val adView = findViewById<ImageView>(R.id.splash) ?: return
        Thread {
            try {
                val base = Prefs.apiBase(this).trimEnd('/')
                val conn = (java.net.URL("$base/v1/advert/config?platform=tv").openConnection() as java.net.HttpURLConnection).apply {
                    connectTimeout = 4000
                    readTimeout = 4000
                    requestMethod = "GET"
                }
                val body = conn.inputStream.bufferedReader().readText()
                conn.disconnect()
                val root = org.json.JSONObject(body)
                val data = root.optJSONObject("data") ?: root
                val vpnEnabled = data.optBoolean("system_vpn_check", data.optBoolean("vpn_check", false))
                Prefs.setVpnCheckEnabled(this, vpnEnabled)
                Prefs.setParseEnabled(
                    this,
                    data.optBoolean("system_vod_parse", false),
                    data.optBoolean("system_drama_parse", false),
                    data.optBoolean("system_novel_parse", false),
                    data.optBoolean("system_manga_parse", false)
                )
                if (vpnEnabled && VpnDetector.isVpnActive(this)) {
                    runOnUiThread { if (!isFinishing && !navigated) showBlocked() }
                }
                val adverts = data.optJSONArray("adverts") ?: return@Thread
                var imgUrlRaw = ""
                for (i in 0 until adverts.length()) {
                    val a = adverts.optJSONObject(i) ?: continue
                    val pos = a.optInt("position", -1)
                    val content = a.optString("content", "").trim()
                    val uiMode = a.optInt("ui_mode", 0)
                    if (pos == 6 && content.isNotEmpty() && (uiMode == 0 || uiMode == 1)) { imgUrlRaw = content; break }
                }
                if (imgUrlRaw.isBlank()) return@Thread
                val imgUrl = when {
                    imgUrlRaw.startsWith("http://") || imgUrlRaw.startsWith("https://") -> imgUrlRaw
                    imgUrlRaw.startsWith("/") -> base + imgUrlRaw
                    else -> "$base/$imgUrlRaw"
                }
                val bmp = java.net.URL(imgUrl).openStream().use { android.graphics.BitmapFactory.decodeStream(it) } ?: return@Thread
                runOnUiThread {
                    if (isFinishing || navigated) return@runOnUiThread
                    adView.setImageBitmap(bmp)
                    adView.scaleType = ImageView.ScaleType.CENTER_CROP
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
        if (!navigated && Prefs.vpnCheckEnabled(this) && VpnDetector.isVpnActive(this)) showBlocked()
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }
}
