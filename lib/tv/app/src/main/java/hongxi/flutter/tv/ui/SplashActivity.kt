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

    private fun showBlocked() {
        handler.removeCallbacksAndMessages(null)
        setContentView(R.layout.activity_vpn_blocked)
        findViewById<Button>(R.id.btn_retry_vpn)?.setOnClickListener {
            if (!VpnDetector.isVpnActive(this)) {
                showSplashAndProceed()
            }
        }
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
