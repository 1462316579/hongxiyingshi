package hongxi.flutter.tv.ui

import android.os.Bundle
import android.view.View
import android.widget.EditText
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import hongxi.flutter.tv.BuildConfig
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient

class SettingsActivity : FragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_settings)
        val et = findViewById<EditText>(R.id.etApiBase)
        et.setText(ApiClient.getBaseUrl(this))
        findViewById<TextView>(R.id.tvInfo).text = "默认: ${BuildConfig.DEFAULT_API_BASE}\n输入服务根地址或 /api 接口地址。TV 端使用 maccms-go /api/v1 接口。"

        findViewById<View>(R.id.btnSave).setOnClickListener {
            val input = et.text.toString().trim().trimEnd('/')
            if (input.isEmpty()) { Toast.makeText(this, "请输入地址", Toast.LENGTH_SHORT).show(); return@setOnClickListener }
            val v = when {
                input.endsWith("/api", ignoreCase = true) -> input
                input.endsWith("/index.php/api", ignoreCase = true) -> input
                else -> "$input/api"
            }
            ApiClient.setBaseUrl(this, v)
            Toast.makeText(this, "已保存", Toast.LENGTH_SHORT).show()
        }
        findViewById<View>(R.id.btnReset).setOnClickListener {
            ApiClient.setBaseUrl(this, BuildConfig.DEFAULT_API_BASE)
            et.setText(BuildConfig.DEFAULT_API_BASE)
            Toast.makeText(this, "已恢复默认", Toast.LENGTH_SHORT).show()
        }
        et.setOnFocusChangeListener { _, _ ->
            findViewById<View>(R.id.apiBaseLabel).visibility = View.GONE
        }
    }
}
