package hongxi.flutter.tv.ui

import android.content.Intent
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.TextView
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.UserInfo
import hongxi.flutter.tv.util.loadUrl
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class ProfileActivity : FragmentActivity() {
    private var profileJob: Job? = null
    private var loginForm: TvLoginForm? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_profile)
        findViewById<View>(R.id.btnProfileBack).setOnClickListener { finish() }
        val formRoot = findViewById<ViewGroup>(R.id.tvLoginForm)
        loginForm = TvLoginForm(this, formRoot) { loadProfile() }
        formRoot.descendantFocusability = ViewGroup.FOCUS_AFTER_DESCENDANTS
        findViewById<View>(R.id.btnProfileLogin).setOnClickListener {
            findViewById<View>(R.id.tvLoginForm).visibility = View.VISIBLE
            loginForm?.start()
            formRoot.requestFocus()
        }
        findViewById<View>(R.id.btnProfileLogout).setOnClickListener {
            profileJob?.cancel()
            ApiClient.setToken(this, "")
            renderLoggedOut()
        }
        findViewById<View>(R.id.btnProfileFavorites).setOnClickListener {
            startActivity(Intent(this, FavoritesActivity::class.java))
        }
        findViewById<View>(R.id.btnProfileHistory).setOnClickListener {
            startActivity(Intent(this, HistoryActivity::class.java))
        }
        findViewById<View>(R.id.btnProfileRanking).setOnClickListener {
            startActivity(Intent(this, RankingActivity::class.java))
        }
        findViewById<View>(R.id.btnProfileNotices).setOnClickListener {
            startActivity(Intent(this, NoticesActivity::class.java))
        }
        findViewById<View>(R.id.btnProfileSettings).setOnClickListener {
            startActivity(Intent(this, SettingsActivity::class.java))
        }
    }

    override fun onResume() {
        super.onResume()
        if (ApiClient.getToken(this).isBlank() || findViewById<View>(R.id.tvLoginForm).visibility != View.VISIBLE) {
            loadProfile()
        }
    }

    private fun loadProfile() {
        profileJob?.cancel()
        if (ApiClient.getToken(this).isBlank()) {
            renderLoggedOut()
            return
        }
        loginForm?.stop()
        findViewById<View>(R.id.tvLoginForm).visibility = View.GONE
        findViewById<View>(R.id.btnProfileLogin).visibility = View.GONE
        findViewById<View>(R.id.btnProfileLogout).visibility = View.VISIBLE
        findViewById<TextView>(R.id.tvProfileStatus).text = "正在读取账号信息..."
        profileJob = lifecycleScope.launch {
            try {
                val user = withContext(Dispatchers.IO) { TvApi.userInfo(this@ProfileActivity) }
                if (isFinishing || isDestroyed) return@launch
                renderUser(user)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                if (isFinishing || isDestroyed) return@launch
                findViewById<TextView>(R.id.tvProfileStatus).text = "账号信息加载失败：${e.message ?: "未知错误"}"
            }
        }
    }

    private fun renderUser(user: UserInfo) {
        val displayName = user.userNickName.ifBlank { user.userName.ifBlank { "已登录" } }
        findViewById<TextView>(R.id.tvProfileName).text = displayName
        findViewById<TextView>(R.id.tvProfileAccount).text = "账号：${user.userName.ifBlank { "-" }}    ID：${user.userId}"
        findViewById<TextView>(R.id.tvProfilePoints).text = "积分：${user.userPoints}"
        findViewById<TextView>(R.id.tvProfileEmail).text = "邮箱：${user.userEmail.ifBlank { "未绑定" }}"
        findViewById<TextView>(R.id.tvProfileStatus).text = "账号数据已与服务器同步"
        findViewById<View>(R.id.tvLoginForm).visibility = View.GONE
        findViewById<View>(R.id.btnProfileLogin).visibility = View.GONE
        findViewById<View>(R.id.btnProfileLogout).visibility = View.VISIBLE
        findViewById<ImageView>(R.id.imgProfileAvatar).loadUrl(ApiClient.imageUrl(this, user.userPortrait))
    }

    private fun renderLoggedOut() {
        findViewById<View>(R.id.tvLoginForm).visibility = View.VISIBLE
        findViewById<View>(R.id.btnProfileLogin).visibility = View.VISIBLE
        findViewById<View>(R.id.btnProfileLogout).visibility = View.GONE
        loginForm?.start()
        findViewById<TextView>(R.id.tvProfileName).text = "未登录"
        findViewById<TextView>(R.id.tvProfileAccount).text = "登录后同步收藏与观看历史"
        findViewById<TextView>(R.id.tvProfilePoints).text = "积分：-"
        findViewById<TextView>(R.id.tvProfileEmail).text = "邮箱：-"
        findViewById<TextView>(R.id.tvProfileStatus).text = "可使用手机端扫码或账号密码登录"
        findViewById<ImageView>(R.id.imgProfileAvatar).setImageResource(R.drawable.user_icon)
    }

    override fun onStop() {
        profileJob?.cancel()
        loginForm?.stop()
        super.onStop()
    }

}
