package com.hx7386.video947.ui

import android.graphics.Bitmap
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.view.View
import android.widget.CheckBox
import android.widget.EditText
import android.widget.ImageView
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import com.hx7386.video947.R
import com.hx7386.video947.api.ApiClient
import com.hx7386.video947.api.TvApi
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class LoginActivity : FragmentActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private var poll: Runnable? = null
    private var ticket = ""
    private var secret = ""

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_login)
        val user = findViewById<EditText>(R.id.etUsername)
        val pass = findViewById<EditText>(R.id.etPassword)
        val progress = findViewById<ProgressBar>(R.id.progress)
        val cbRemember = findViewById<CheckBox>(R.id.cbRemember)
        val btnToggle = findViewById<TextView>(R.id.btnTogglePassword)

        val prefs = getSharedPreferences("tv_login", MODE_PRIVATE)
        val savedUser = prefs.getString("username", "") ?: ""
        val savedPass = prefs.getString("password", "") ?: ""
        val remember = prefs.getBoolean("remember", false)
        cbRemember.isChecked = remember
        if (remember) {
            user.setText(savedUser)
            pass.setText(savedPass)
        }

        var passwordVisible = false
        fun applyPasswordVisibility() {
            val selection = pass.selectionEnd.coerceAtLeast(0)
            pass.inputType = if (passwordVisible)
                InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
            else
                InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
            pass.setSelection(selection)
            btnToggle.text = if (passwordVisible) "隐藏" else "显示"
        }
        applyPasswordVisibility()
        btnToggle.setOnClickListener {
            passwordVisible = !passwordVisible
            applyPasswordVisibility()
        }

        findViewById<View>(R.id.btnLogin).setOnClickListener {
            val u = user.text.toString().trim(); val p = pass.text.toString().trim()
            if (u.isBlank() || p.isBlank()) { Toast.makeText(this, "请输入用户名和密码", Toast.LENGTH_SHORT).show(); return@setOnClickListener }
            progress.visibility = View.VISIBLE
            lifecycleScope.launch {
                try {
                    val res = withContext(Dispatchers.IO) { TvApi.login(this@LoginActivity, u, p) }
                    if (!res.token.isNullOrBlank()) ApiClient.setToken(this@LoginActivity, res.token)
                    val editor = prefs.edit()
                    if (cbRemember.isChecked) {
                        editor.putBoolean("remember", true)
                        editor.putString("username", u)
                        editor.putString("password", p)
                    } else {
                        editor.clear()
                    }
                    editor.apply()
                    Toast.makeText(this@LoginActivity, "登录成功", Toast.LENGTH_SHORT).show()
                    finish()
                } catch (e: Exception) {
                    Toast.makeText(this@LoginActivity, "登录失败: ${e.message}", Toast.LENGTH_SHORT).show()
                } finally { progress.visibility = View.GONE }
            }
        }
        findViewById<View>(R.id.btnRegister).setOnClickListener {
            val u = user.text.toString().trim(); val p = pass.text.toString().trim()
            if (u.isBlank() || p.isBlank()) { Toast.makeText(this, "请输入用户名和密码", Toast.LENGTH_SHORT).show(); return@setOnClickListener }
            progress.visibility = View.VISIBLE
            lifecycleScope.launch {
                try {
                    val ok = withContext(Dispatchers.IO) { TvApi.register(this@LoginActivity, u, p) }
                    if (ok) {
                        Toast.makeText(this@LoginActivity, "注册成功，请点击登录", Toast.LENGTH_SHORT).show()
                    } else {
                        Toast.makeText(this@LoginActivity, "注册失败", Toast.LENGTH_SHORT).show()
                    }
                } catch (e: Exception) {
                    Toast.makeText(this@LoginActivity, "注册失败: ${e.message}", Toast.LENGTH_SHORT).show()
                } finally { progress.visibility = View.GONE }
            }
        }
        findViewById<View>(R.id.btnQrLogin).setOnClickListener { startQrLogin() }
        startQrLogin()
    }

    private fun startQrLogin() {
        val progress = findViewById<ProgressBar>(R.id.progress)
        progress.visibility = View.VISIBLE
        lifecycleScope.launch {
            try {
                val obj = withContext(Dispatchers.IO) { TvApi.createLoginTicket(this@LoginActivity, android.os.Build.MODEL ?: "Android TV") }
                val data = obj.getAsJsonObject("data") ?: obj
                ticket = data.get("ticket")?.asString.orEmpty()
                secret = data.get("secret")?.asString.orEmpty()
                val url = data.get("url")?.asString.orEmpty().ifBlank {
                    val base = ApiClient.getBaseUrl(this@LoginActivity).trimEnd('/')
                    "$base/tv/qrlogin?ticket=${java.net.URLEncoder.encode(ticket, "UTF-8")}"
                }
                if (ticket.isBlank()) throw IllegalStateException("ticket为空")
                val iv = findViewById<ImageView>(R.id.ivQr)
                iv.setImageBitmap(createQr(url, 500))
                iv.visibility = View.VISIBLE
                val hint = findViewById<TextView>(R.id.tvQrHint)
                hint.text = "请使用手机端扫码登录，等待确认中..."
                hint.visibility = View.VISIBLE
                findViewById<TextView>(R.id.btnQrLogin).text = "刷新二维码"
                startPolling()
            } catch (e: Exception) {
                Toast.makeText(this@LoginActivity, "扫码登录失败: ${e.message}", Toast.LENGTH_SHORT).show()
            } finally { progress.visibility = View.GONE }
        }
    }

    private fun startPolling() {
        stopPolling()
        val r = object : Runnable {
            override fun run() {
                lifecycleScope.launch {
                    val obj = withContext(Dispatchers.IO) { runCatching { TvApi.pollLoginTicket(this@LoginActivity, ticket, secret) }.getOrNull() } ?: return@launch
                    val data = obj.getAsJsonObject("data") ?: obj
                    val status = data.get("status")?.asString.orEmpty()
                    val token = data.get("token")?.asString.orEmpty()
                    when {
                        token.isNotBlank() || status == "confirmed" -> {
                            if (token.isNotBlank()) ApiClient.setToken(this@LoginActivity, token)
                            Toast.makeText(this@LoginActivity, "登录成功", Toast.LENGTH_SHORT).show()
                            finish()
                        }
                        status == "expired" -> { Toast.makeText(this@LoginActivity, "二维码已过期", Toast.LENGTH_SHORT).show(); stopPolling() }
                        else -> { val next = poll ?: return@launch; handler.postDelayed(next, 2000) }
                    }
                }
            }
        }
        poll = r
        handler.postDelayed(r, 2000)
    }

    private fun stopPolling() { poll?.let { handler.removeCallbacks(it) }; poll = null }
    private fun createQr(content: String, size: Int): Bitmap {
        val matrix = QRCodeWriter().encode(content, BarcodeFormat.QR_CODE, size, size)
        return Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).also { bmp ->
            for (x in 0 until size) for (y in 0 until size) bmp.setPixel(x, y, if (matrix[x, y]) Color.BLACK else Color.WHITE)
        }
    }
    override fun onDestroy() { stopPolling(); super.onDestroy() }
}
