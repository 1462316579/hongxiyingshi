package com.hx7386.video947.ui

import android.os.Bundle
import android.widget.EditText
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import com.hx7386.video947.BuildConfig
import com.hx7386.video947.R
import com.hx7386.video947.api.ApiClient

class SettingsActivity : FragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_settings)
        val et = findViewById<EditText>(R.id.etApiBase)
        val info = findViewById<TextView>(R.id.tvInfo)
        info.text = "默认地址：${BuildConfig.DEFAULT_API_BASE}\n可输入 2026.homes 或完整 /api 地址。"
        et.setText(ApiClient.getBaseUrl(this))
        findViewById<TextView>(R.id.btnSave).setOnClickListener {
            val v = et.text.toString().trim()
            if (v.isBlank()) { Toast.makeText(this, "地址不能为空", Toast.LENGTH_SHORT).show(); return@setOnClickListener }
            ApiClient.setBaseUrl(this, v)
            et.setText(ApiClient.getBaseUrl(this))
            Toast.makeText(this, "已保存", Toast.LENGTH_SHORT).show()
            finish()
        }
        findViewById<TextView>(R.id.btnReset).setOnClickListener {
            ApiClient.setBaseUrl(this, BuildConfig.DEFAULT_API_BASE)
            et.setText(ApiClient.getBaseUrl(this))
            Toast.makeText(this, "已恢复默认", Toast.LENGTH_SHORT).show()
        }
    }
}
