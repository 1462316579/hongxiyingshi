package hongxi.flutter.tv.ui

import android.content.Intent
import android.os.Bundle
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class ProfileActivity : FragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_profile)
        findViewById<TextView>(R.id.btnLogin).setOnClickListener { startActivity(Intent(this, LoginActivity::class.java)) }
        findViewById<TextView>(R.id.btnLogout).setOnClickListener {
            ApiClient.setToken(this, "")
            Toast.makeText(this, "已退出登录", Toast.LENGTH_SHORT).show()
            loadUser()
        }
        findViewById<TextView>(R.id.btnFavorites).setOnClickListener { startActivity(Intent(this, FavoritesActivity::class.java)) }
        findViewById<TextView>(R.id.btnHistory).setOnClickListener { startActivity(Intent(this, HistoryActivity::class.java)) }
    }

    override fun onResume() { super.onResume(); loadUser() }

    private fun loadUser() {
        val name = findViewById<TextView>(R.id.tvUser)
        val info = findViewById<TextView>(R.id.tvUserInfo)
        val token = ApiClient.getToken(this)
        if (token.isBlank()) { name.text = "未登录"; info.text = "登录后可同步收藏和历史"; return }
        lifecycleScope.launch {
            val u = withContext(Dispatchers.IO) { runCatching { TvApi.userInfo(this@ProfileActivity) }.getOrNull() }
            if (u == null) { name.text = "已登录"; info.text = ""; return@launch }
            name.text = u.userNickName.ifBlank { u.userName.ifBlank { "用户${u.userId}" } }
            info.text = "积分：${u.userPoints}  邮箱：${u.userEmail}"
        }
    }
}
