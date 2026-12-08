package hongxi.flutter.tv.ui

import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.GridView
import android.widget.ImageView
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import com.bumptech.glide.Glide
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.Video
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class ProfileActivity : FragmentActivity() {
    private val items = mutableListOf<Video>()
    private lateinit var adapter: VideoGridAdapter

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_profile)

        val grid = findViewById<GridView>(R.id.fav_grid)
        adapter = VideoGridAdapter(this, items) { v ->
            startActivity(Intent(this, DetailActivity::class.java).putExtra("vod_id", v.vodId))
        }
        grid.adapter = adapter

        findViewById<TextView>(R.id.btnLogin).setOnClickListener { startActivity(Intent(this, LoginActivity::class.java)) }
        findViewById<TextView>(R.id.btnLogout).setOnClickListener {
            ApiClient.setToken(this, "")
            Toast.makeText(this, "已退出登录", Toast.LENGTH_SHORT).show()
            loadUser()
            loadFavorites()
        }
        findViewById<TextView>(R.id.btnOpenFavorites).setOnClickListener { startActivity(Intent(this, FavoritesActivity::class.java)) }
        findViewById<TextView>(R.id.btnHistory).setOnClickListener { startActivity(Intent(this, HistoryActivity::class.java)) }
        findViewById<TextView>(R.id.btnGoHome).setOnClickListener {
            startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP))
        }
        findViewById<TextView>(R.id.btnVip).setOnClickListener {
            Toast.makeText(this, "请在手机端或网页端开通会员", Toast.LENGTH_SHORT).show()
        }

        bindFocus(findViewById(R.id.btnVip))
        bindFocus(findViewById(R.id.btnLogin))
        bindFocus(findViewById(R.id.btnLogout))
        bindFocus(findViewById(R.id.btnOpenFavorites))
        bindFocus(findViewById(R.id.btnHistory))
        bindFocus(findViewById(R.id.btnGoHome))
    }

    override fun onResume() {
        super.onResume()
        loadUser()
        loadFavorites()
    }

    private fun bindFocus(v: TextView) {
        v.setOnFocusChangeListener { _, hasFocus ->
            v.animate().scaleX(if (hasFocus) 1.04f else 1f).scaleY(if (hasFocus) 1.04f else 1f).setDuration(120).start()
        }
    }

    private fun loadUser() {
        val name = findViewById<TextView>(R.id.tvUser)
        val info = findViewById<TextView>(R.id.tvUserInfo)
        val tag = findViewById<TextView>(R.id.tvUserTag)
        val btnLogin = findViewById<TextView>(R.id.btnLogin)
        val btnLogout = findViewById<TextView>(R.id.btnLogout)
        val token = ApiClient.getToken(this)
        if (token.isBlank()) {
            name.text = "未登录"
            info.text = "登录后可同步收藏和历史"
            tag.text = "游客"
            btnLogin.visibility = View.VISIBLE
            btnLogout.visibility = View.GONE
            return
        }
        btnLogin.visibility = View.GONE
        btnLogout.visibility = View.VISIBLE
        lifecycleScope.launch {
            val u = withContext(Dispatchers.IO) { runCatching { TvApi.userInfo(this@ProfileActivity) }.getOrNull() }
            if (u == null) {
                name.text = "已登录"
                info.text = ""
                tag.text = "普通用户"
                return@launch
            }
            val displayName = u.userNickName.ifBlank { u.userName.ifBlank { "用户${u.userId}" } }
            name.text = displayName
            info.text = "积分：${u.userPoints}"
            tag.text = if (u.groupId > 1) "会员用户" else "普通用户"
            val bg = findViewById<ImageView>(R.id.profile_bg)
            // no avatar image field; keep default backdrop
        }
    }

    private fun loadFavorites() {
        val token = ApiClient.getToken(this)
        val empty = findViewById<View>(R.id.empty_state)
        val grid = findViewById<GridView>(R.id.fav_grid)
        if (token.isBlank()) {
            items.clear()
            adapter.notifyDataSetChanged()
            empty.visibility = View.VISIBLE
            grid.visibility = View.GONE
            return
        }
        lifecycleScope.launch {
            val list = withContext(Dispatchers.IO) {
                runCatching { TvApi.favorites(this@ProfileActivity, 1, 20).list }.getOrDefault(emptyList())
            }
            items.clear()
            items.addAll(list.map {
                Video(
                    vodId = it.vodId,
                    vodName = it.vodName,
                    vodPic = it.vodPic,
                    vodRemarks = it.vodRemarks
                )
            })
            adapter.notifyDataSetChanged()
            val isEmpty = items.isEmpty()
            empty.visibility = if (isEmpty) View.VISIBLE else View.GONE
            grid.visibility = if (isEmpty) View.GONE else View.VISIBLE
            if (isEmpty) findViewById<View>(R.id.btnGoHome).requestFocus() else grid.requestFocus()
        }
    }
}
