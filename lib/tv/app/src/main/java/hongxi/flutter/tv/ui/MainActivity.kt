package hongxi.flutter.tv.ui

import android.app.AlertDialog
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.widget.GridView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.Category
import hongxi.flutter.tv.data.Video
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MainActivity : FragmentActivity() {
    private lateinit var progress: ProgressBar
    private lateinit var grid: GridView
    private lateinit var empty: TextView
    private lateinit var tabs: LinearLayout
    private val items = mutableListOf<Video>()
    private lateinit var adapter: VideoGridAdapter
    private var selectedTabId = -1
    private val clockHandler = Handler(Looper.getMainLooper())
    private val clockTick = object : Runnable {
        override fun run() {
            // 顶部系统状态栏已显示时间，应用内不重复显示。
            clockHandler.postDelayed(this, 60_000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)
        progress = findViewById(R.id.progress)
        grid = findViewById(R.id.main_grid)
        empty = findViewById(R.id.empty_text)
        tabs = findViewById(R.id.category_tabs)
        adapter = VideoGridAdapter(this, items) { openVideo(it) }
        grid.adapter = adapter
        grid.setOnItemClickListener { _, _, position, _ -> items.getOrNull(position)?.let { openVideo(it) } }

        findViewById<View>(R.id.btn_search).setOnClickListener { startActivity(Intent(this, SearchActivity::class.java)) }
        findViewById<View>(R.id.btn_history).setOnClickListener { startActivity(Intent(this, HistoryActivity::class.java)) }
        findViewById<View>(R.id.btn_favorites).setOnClickListener { startActivity(Intent(this, FavoritesActivity::class.java)) }
        findViewById<View>(R.id.btn_profile).setOnClickListener { showAuthDialog() }
        findViewById<View>(R.id.tab_recommend).setOnClickListener { selectRecommendTab() }

        clockTick.run()
        loadNotice()
        selectRecommendTab()
        loadCategories()
    }

    private fun selectRecommendTab() {
        selectedTabId = -1
        highlightTabs()
        loadRecommend()
    }

    private fun highlightTabs() {
        for (i in 0 until tabs.childCount) {
            val v = tabs.getChildAt(i)
            val selected = (v.tag as? Int) == selectedTabId || (selectedTabId == -1 && v.id == R.id.tab_recommend)
            v.isSelected = selected
            if (v is TextView) {
                v.setTextColor(resources.getColor(if (selected) R.color.tv_text else R.color.tv_text_muted, theme))
                v.alpha = 1.0f
                v.paint.isFakeBoldText = selected
                v.scaleX = if (selected && !v.isFocused) 1.02f else 1.0f
                v.scaleY = if (selected && !v.isFocused) 1.02f else 1.0f
            }
        }
    }

    private fun loadRecommend() {
        progress.visibility = View.VISIBLE
        empty.visibility = View.GONE
        lifecycleScope.launch {
            try {
                val list = withContext(Dispatchers.IO) {
                    runCatching { TvApi.recommended(this@MainActivity).list }.getOrDefault(emptyList()).ifEmpty {
                        runCatching { TvApi.classify(this@MainActivity, 0, 1, 18).list }.getOrDefault(emptyList())
                    }
                }
                showItems(list)
            } finally { progress.visibility = View.GONE }
        }
    }

    private fun loadCategory(typeId: Int) {
        progress.visibility = View.VISIBLE
        empty.visibility = View.GONE
        lifecycleScope.launch {
            try {
                val list = withContext(Dispatchers.IO) { TvApi.classify(this@MainActivity, typeId, 1, 18).list }
                showItems(list)
            } catch (_: Exception) {
                showItems(emptyList())
            } finally { progress.visibility = View.GONE }
        }
    }

    private fun showItems(list: List<Video>) {
        items.clear(); items.addAll(list); adapter.notifyDataSetChanged()
        empty.visibility = if (items.isEmpty()) View.VISIBLE else View.GONE
        if (items.isNotEmpty()) grid.setSelection(0)
    }

    private fun loadCategories() {
        lifecycleScope.launch {
            val categories = withContext(Dispatchers.IO) {
                runCatching { TvApi.categories(this@MainActivity) }.getOrElse {
                    runCatching {
                        val raw = ApiClient.getRaw(this@MainActivity, "v1/types", mapOf("type_mid" to 1))
                        val data = raw.asJsonObject.get("data")
                        if (data != null && data.isJsonArray) data.asJsonArray.mapNotNull { el -> runCatching { ApiClient.gson.fromJson(el, Category::class.java) }.getOrNull() } else emptyList()
                    }.getOrDefault(emptyList())
                }.filter { it.typeId > 0 && it.typeName.isNotBlank() }
            }
            renderCategoryTabs(if (categories.isNotEmpty()) categories else listOf(
                Category(typeId = 1, typeName = "电影"), Category(typeId = 2, typeName = "电视剧"),
                Category(typeId = 3, typeName = "综艺"), Category(typeId = 4, typeName = "动漫"),
            ))
        }
    }

    private fun renderCategoryTabs(categories: List<Category>) {
        // keep first child (recommend tab)
        while (tabs.childCount > 1) tabs.removeViewAt(1)
        categories.forEach { category ->
            val tv = TextView(this)
            tv.text = category.typeName
            tv.tag = category.typeId
            tv.setBackgroundResource(R.drawable.tv_focus_bg)
            tv.setPadding(36, 20, 36, 20)
            tv.textSize = 22f
            tv.setTextColor(resources.getColor(R.color.tv_text_muted, theme))
            tv.isFocusable = true
            tv.isFocusableInTouchMode = true
            val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            lp.marginStart = 14
            tv.layoutParams = lp
            tv.setOnFocusChangeListener { view, hasFocus ->
                view.animate().scaleX(if (hasFocus) 1.08f else 1.0f).scaleY(if (hasFocus) 1.08f else 1.0f).setDuration(120).start()
                val isCurrent = (view.tag as? Int) == selectedTabId
                (view as? TextView)?.setTextColor(resources.getColor(if (hasFocus || isCurrent) R.color.tv_text else R.color.tv_text_muted, theme))
            }
            tv.setOnClickListener { selectedTabId = category.typeId; highlightTabs(); loadCategory(category.typeId) }
            tabs.addView(tv)
        }
        val rec = findViewById<TextView>(R.id.tab_recommend)
        rec.setOnFocusChangeListener { view, hasFocus ->
            view.animate().scaleX(if (hasFocus) 1.08f else 1.0f).scaleY(if (hasFocus) 1.08f else 1.0f).setDuration(120).start()
            val isCurrent = selectedTabId == -1
            (view as? TextView)?.setTextColor(resources.getColor(if (hasFocus || isCurrent) R.color.tv_text else R.color.tv_text_muted, theme))
        }
        highlightTabs()
    }

    private fun loadNotice() {
        lifecycleScope.launch {
            val notice = withContext(Dispatchers.IO) { runCatching { TvApi.notices(this@MainActivity).list.firstOrNull() }.getOrNull() }
            val text = notice?.title?.ifBlank { notice.intro }.orEmpty()
            val bar = findViewById<View>(R.id.notice_bar)
            val marquee = findViewById<AlwaysMarqueeTextView>(R.id.gonggao)
            if (text.isNotBlank()) { bar.visibility = View.VISIBLE; marquee.text = text; marquee.startFor0(); bar.setOnClickListener { startActivity(Intent(this@MainActivity, NoticesActivity::class.java)) } }
            else bar.visibility = View.GONE
        }
    }

    private fun showAuthDialog() {
        val token = ApiClient.getToken(this)
        if (token.isNotBlank()) {
            AlertDialog.Builder(this).setTitle("账号").setMessage("当前已登录").setPositiveButton("退出登录") { _, _ ->
                ApiClient.setToken(this, ""); Toast.makeText(this, "已退出登录", Toast.LENGTH_SHORT).show()
            }.setNegativeButton("关闭", null).show()
            return
        }
        val container = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(48, 24, 48, 8) }
        val etUser = android.widget.EditText(this).apply { hint = "用户名"; setSingleLine(true) }
        val etPass = android.widget.EditText(this).apply { hint = "密码"; setSingleLine(true); inputType = android.text.InputType.TYPE_CLASS_TEXT or android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD }
        val etPass2 = android.widget.EditText(this).apply { hint = "确认密码（注册时填写）"; setSingleLine(true); inputType = android.text.InputType.TYPE_CLASS_TEXT or android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD }
        container.addView(etUser); container.addView(etPass); container.addView(etPass2)
        val dialog = AlertDialog.Builder(this).setTitle("登录 / 注册").setView(container)
            .setPositiveButton("登录", null)
            .setNegativeButton("注册", null)
            .setNeutralButton("取消", null)
            .create()
        dialog.setOnShowListener {
            dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener {
                val u = etUser.text.toString().trim(); val p = etPass.text.toString().trim()
                if (u.isBlank() || p.isBlank()) { Toast.makeText(this, "请输入用户名和密码", Toast.LENGTH_SHORT).show(); return@setOnClickListener }
                lifecycleScope.launch {
                    val ok = withContext(Dispatchers.IO) { runCatching { TvApi.login(this@MainActivity, u, p) }.getOrNull() }
                    if (ok != null && !ok.token.isNullOrBlank()) { ApiClient.setToken(this@MainActivity, ok.token); Toast.makeText(this@MainActivity, "登录成功", Toast.LENGTH_SHORT).show(); dialog.dismiss() }
                    else Toast.makeText(this@MainActivity, "登录失败", Toast.LENGTH_SHORT).show()
                }
            }
            dialog.getButton(AlertDialog.BUTTON_NEGATIVE).setOnClickListener {
                val u = etUser.text.toString().trim(); val p = etPass.text.toString().trim(); val p2 = etPass2.text.toString().trim()
                if (u.isBlank() || p.isBlank()) { Toast.makeText(this, "请输入用户名和密码", Toast.LENGTH_SHORT).show(); return@setOnClickListener }
                if (p != p2) { Toast.makeText(this, "两次密码不一致", Toast.LENGTH_SHORT).show(); return@setOnClickListener }
                lifecycleScope.launch {
                    val ok = withContext(Dispatchers.IO) { runCatching { TvApi.register(this@MainActivity, u, p) }.getOrDefault(false) }
                    if (ok) { Toast.makeText(this@MainActivity, "注册成功，请登录", Toast.LENGTH_SHORT).show() }
                    else Toast.makeText(this@MainActivity, "注册失败（账号可能已存在）", Toast.LENGTH_SHORT).show()
                }
            }
        }
        dialog.show()
    }

    private fun openVideo(video: Video) { startActivity(Intent(this, DetailActivity::class.java).putExtra("vod_id", video.vodId)) }
    override fun onDestroy() { clockHandler.removeCallbacks(clockTick); super.onDestroy() }
}
