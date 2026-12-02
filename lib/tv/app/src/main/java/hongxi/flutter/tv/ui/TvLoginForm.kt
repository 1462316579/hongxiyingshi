package hongxi.flutter.tv.ui

import android.graphics.Bitmap
import android.graphics.Color
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.Button
import android.widget.EditText
import android.widget.ImageView
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

internal class TvLoginForm(
    private val activity: FragmentActivity,
    private val root: View,
    private val onLogin: () -> Unit
) {
    private val username = root.findViewById<EditText>(R.id.user_name_et)
    private val password = root.findViewById<EditText>(R.id.user_pass_et)
    private val submit = root.findViewById<Button>(R.id.tvLoginSubmit)
    private val image = root.findViewById<ImageView>(R.id.tvLoginQr)
    private val status = root.findViewById<TextView>(R.id.tvLoginQrStatus)
    private val refresh = root.findViewById<Button>(R.id.tvLoginQrRefresh)
    private var scanJob: Job? = null
    private var passwordJob: Job? = null

    init {
        username.inputType = android.text.InputType.TYPE_CLASS_TEXT
        password.inputType = android.text.InputType.TYPE_CLASS_TEXT or
            android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD
        refresh.setOnClickListener { start(replaceTicket = true) }
        image.isFocusable = false
        status.isFocusable = false
        submit.setOnClickListener {
            val name = username.text.toString().trim()
            val value = password.text.toString()
            if (name.isBlank() || value.isBlank()) {
                Toast.makeText(activity, "请输入用户名和密码", Toast.LENGTH_SHORT).show()
                return@setOnClickListener
            }
            scanJob?.cancel()
            image.setImageDrawable(null)
            status.text = "正在登录…"
            submit.isEnabled = false
            refresh.isEnabled = false
            passwordJob = activity.lifecycleScope.launch {
                try {
                    val data = withContext(Dispatchers.IO) { TvApi.login(activity, name, value) }
                    complete(data.token)
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    Toast.makeText(activity, e.message ?: "登录失败", Toast.LENGTH_SHORT).show()
                    status.text = "请刷新二维码或重新登录"
                } finally {
                    submit.isEnabled = true
                    refresh.isEnabled = true
                }
            }
        }
    }

    fun start(replaceTicket: Boolean = false) {
        if (passwordJob?.isActive == true || (!replaceTicket && scanJob?.isActive == true)) return
        scanJob?.cancel()
        image.setImageDrawable(null)
        status.text = "正在生成二维码…"
        scanJob = activity.lifecycleScope.launch {
            try {
                submit.text = "用户名登录"
                val ticket = withContext(Dispatchers.IO) {
                    TvApi.createLoginTicket(activity, Build.MODEL.ifBlank { "TV 设备" })
                }
                val id = ticket.get("ticket").asString
                val secret = ticket.get("secret").asString
                val deadline = SystemClock.elapsedRealtime() + ticket.get("expires_in").asLong * 1000
                val interval = ticket.get("poll_interval").asLong.coerceAtLeast(2L) * 1000
                image.setImageBitmap(withContext(Dispatchers.Default) { qrBitmap(ticket.get("qr_url").asString) })
                status.text = "手机端「我的」→ TV 扫码登录"
                while (SystemClock.elapsedRealtime() < deadline) {
                    delay(interval)
                    if (SystemClock.elapsedRealtime() >= deadline) break
                    val result = withContext(Dispatchers.IO) { TvApi.pollLoginTicket(activity, id, secret) }
                    val token = result.get("token")?.asString.orEmpty()
                    if (token.isNotBlank()) {
                        complete(token)
                        return@launch
                    }
                    when (result.get("status")?.asString) {
                        "expired", "consumed" -> break
                    }
                }
                status.text = "二维码已过期，请刷新"
                scanJob = null
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                scanJob = null
                status.text = "二维码不可用：${e.message ?: "请刷新"}"
            }
            image.setImageDrawable(null)
        }
    }

    fun stop() {
        scanJob?.cancel()
        scanJob = null
        passwordJob?.cancel()
        image.setImageDrawable(null)
        password.text.clear()
    }

    private fun complete(token: String) {
        require(token.isNotBlank()) { "服务器未返回登录凭证" }
        ApiClient.setToken(activity, token)
        password.text.clear()
        image.setImageDrawable(null)
        scanJob?.cancel()
        submit.isEnabled = true
        refresh.isEnabled = true
        submit.text = "已登录"
        status.text = "登录成功"
        onLogin()
    }

    private fun qrBitmap(url: String): Bitmap {
        val size = (240 * activity.resources.displayMetrics.density).toInt().coerceAtLeast(240)
        val matrix = QRCodeWriter().encode(url, BarcodeFormat.QR_CODE, size, size)
        val pixels = IntArray(size * size) { i ->
            if (matrix.get(i % size, i / size)) Color.BLACK else Color.WHITE
        }
        return Bitmap.createBitmap(pixels, size, size, Bitmap.Config.ARGB_8888)
    }
}
