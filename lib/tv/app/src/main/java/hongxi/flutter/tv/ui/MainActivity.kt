package hongxi.flutter.tv.ui

import android.app.AlertDialog
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.Category
import hongxi.flutter.tv.data.Video
import hongxi.flutter.tv.util.loadUrl
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : FragmentActivity() {
    private lateinit var progress: ProgressBar
    private lateinit var row: RecyclerView
    private lateinit var empty: TextView
    private lateinit var heroBg: ImageView
    private lateinit var heroTitle: TextView
    private lateinit var heroMeta: TextView
    private lateinit var heroBadge: TextView
    private lateinit var heroDesc: TextView
    private lateinit var rowTitle: TextView
    private lateinit var categoryNav: LinearLayout
    private lateinit var navHome: TextView

    private val items = mutableListOf<Video>()
    private lateinit var adapter: VideoPosterAdapter
    private var selectedTabId = -1
    private var selectedTabName = "热门推荐"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.decorView.systemUiVisibility = (View.SYSTEM_UI_FLAG_FULLSCREEN
            or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
            or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY)
        setContentView(R.layout.activity_main)

        progress = findViewById(R.id.progress)
        row = findViewById(R.id.main_row)
        empty = findViewById(R.id.empty_text)
        heroBg = findViewById(R.id.hero_bg)
        heroTitle = findViewById(R.id.hero_title)
        heroMeta = findViewById(R.id.hero_meta)
        heroBadge = findViewById(R.id.hero_badge)
        heroDesc = findViewById(R.id.hero_desc)
        rowTitle = findViewById(R.id.row_title)
        categoryNav = findViewById(R.id.category_nav)
        navHome = findViewById(R.id.nav_home)

        adapter = VideoPosterAdapter(
            this,
            items,
            onClick = { openVideo(it) },
            onFocused = { showHero(it) }
        )
        row.layoutManager = LinearLayoutManager(this, LinearLayoutManager.HORIZONTAL, false)
        row.adapter = adapter

        bindNavAction(findViewById(R.id.btn_search)) { startActivity(Intent(this, SearchActivity::class.java)) }
        bindNavAction(findViewById(R.id.btn_history)) { startActivity(Intent(this, HistoryActivity::class.java)) }
        bindNavAction(findViewById(R.id.btn_favorites)) { startActivity(Intent(this, FavoritesActivity::class.java)) }
        bindNavAction(findViewById(R.id.btn_profile)) {
            val token = ApiClient.getToken(this)
            if (token.isNotBlank()) startActivity(Intent(this, ProfileActivity::class.java))
            else startActivity(Intent(this, LoginActivity::class.java))
        }
        navHome.setOnClickListener { selectRecommendTab() }
        navHome.setOnFocusChangeListener { v, hasFocus ->
            val tv = v as? TextView ?: return@setOnFocusChangeListener
            val selected = selectedTabId == -1
            tv.setTextColor(resources.getColor(if (hasFocus || selected) R.color.tv_text else R.color.tv_text_muted, theme))
            tv.alpha = if (hasFocus || selected) 1.0f else 0.85f
            tv.paint.isFakeBoldText = selected
            if (hasFocus && selectedTabId != -1) {
                selectRecommendTab(force = true)
            }
        }
        navHome.nextFocusLeftId = R.id.nav_home

        loadNotice()
        selectRecommendTab()
        loadCategories()
    }

    private fun bindNavAction(view: TextView, action: () -> Unit) {
        view.setOnClickListener { action() }
        view.setOnFocusChangeListener { v, hasFocus ->
            val tv = v as? TextView ?: return@setOnFocusChangeListener
            tv.setTextColor(resources.getColor(if (hasFocus || isSelectedNav(tv)) R.color.tv_text else R.color.tv_text_muted, theme))
            tv.alpha = if (hasFocus || isSelectedNav(tv)) 1.0f else 0.85f
        }
    }

    private fun isSelectedNav(tv: TextView): Boolean {
        return (selectedTabId == -1 && tv.id == R.id.nav_home) || (tv.tag as? Int) == selectedTabId
    }

    private fun selectRecommendTab(force: Boolean = false) {
        if (!force && selectedTabId == -1 && items.isNotEmpty()) {
            highlightNav()
            return
        }
        selectedTabId = -1
        selectedTabName = "热门推荐"
        highlightNav()
        loadRecommend()
    }

    private fun highlightNav() {
        val views = mutableListOf<TextView>(navHome)
        for (i in 0 until categoryNav.childCount) {
            val v = categoryNav.getChildAt(i)
            if (v is TextView) views.add(v)
        }
        views.add(findViewById(R.id.btn_search))
        views.add(findViewById(R.id.btn_history))
        views.add(findViewById(R.id.btn_favorites))
        views.add(findViewById(R.id.btn_profile))
        for (v in views) {
            val selected = isSelectedNav(v)
            v.setTextColor(resources.getColor(if (selected) R.color.tv_text else R.color.tv_text_muted, theme))
            v.paint.isFakeBoldText = selected
            v.alpha = if (selected) 1.0f else 0.85f
        }
        rowTitle.text = selectedTabName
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

    private fun loadCategory(typeId: Int, name: String) {
        progress.visibility = View.VISIBLE
        empty.visibility = View.GONE
        selectedTabName = name
        rowTitle.text = name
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
        adapter.replaceAll(list)
        empty.visibility = if (list.isEmpty()) View.VISIBLE else View.GONE
        if (list.isNotEmpty()) {
            row.scrollToPosition(0)
            showHero(list.first())
        } else {
            heroTitle.text = selectedTabName
            heroMeta.text = ""
            heroDesc.text = "暂无内容，请稍后重试"
            heroBadge.visibility = View.GONE
        }
    }

    private fun showHero(video: Video) {
        heroTitle.text = video.vodName.ifBlank { "未命名" }
        val metaParts = mutableListOf<String>()
        val year = video.vodYear.trim()
        // Avoid prominently showing bogus future test years.
        val yearInt = year.toIntOrNull()
        if (year.isNotBlank() && (yearInt == null || yearInt in 1900..2030)) {
            metaParts.add(year)
        }
        if (video.typeName.isNotBlank()) metaParts.add(video.typeName)
        if (video.vodArea.isNotBlank()) metaParts.add(video.vodArea)
        if (video.vodRemarks.isNotBlank()) metaParts.add(video.vodRemarks)
        heroMeta.text = metaParts.joinToString(" · ")
        val desc = video.vodContent.ifBlank { video.vodActor.ifBlank { "按确定键查看详情" } }
        heroDesc.text = desc.replace(Regex("<[^>]+>"), "").trim().ifBlank { "按确定键查看详情" }
        val badge = when {
            video.vodScore.isNotBlank() && video.vodScore != "0" && video.vodScore != "0.0" -> "评分 ${video.vodScore}"
            video.vodRemarks.contains("高清") || video.vodRemarks.contains("HD", true) -> "HD"
            else -> "HD"
        }
        heroBadge.text = badge
        heroBadge.visibility = View.VISIBLE
        heroBg.loadUrl(ApiClient.imageUrl(this, video.vodPic))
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
            renderCategoryNav(categories)
        }
    }

    private fun renderCategoryNav(categories: List<Category>) {
        categoryNav.removeAllViews()
        val topLevel = categories.filter { it.typePid == 0 }
        val navItems = (if (topLevel.isNotEmpty()) topLevel else categories)
            .filter { it.typeName != "首页" && it.typeName != "推荐" }
        navItems.forEachIndexed { index, category ->
            val tv = TextView(this)
            tv.text = category.typeName
            tv.tag = category.typeId
            tv.id = View.generateViewId()
            tv.isFocusable = true
            tv.isFocusableInTouchMode = true
            tv.setBackgroundResource(R.drawable.tv_focus_bg)
            tv.setPadding(dp(14), 0, dp(14), 0)
            tv.textSize = 18f
            tv.setTextColor(resources.getColor(R.color.tv_text_muted, theme))
            val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(44))
            lp.topMargin = if (index == 0) 0 else dp(2)
            tv.layoutParams = lp
            tv.gravity = android.view.Gravity.CENTER
            tv.nextFocusLeftId = tv.id
            tv.setOnClickListener {
                selectedTabId = category.typeId
                selectedTabName = category.typeName
                highlightNav()
                loadCategory(category.typeId, category.typeName)
            }
            tv.setOnFocusChangeListener { v, hasFocus ->
                val t = v as TextView
                val selected = isSelectedNav(t)
                t.setTextColor(resources.getColor(if (hasFocus || selected) R.color.tv_text else R.color.tv_text_muted, theme))
                t.alpha = if (hasFocus || selected) 1.0f else 0.85f
                t.paint.isFakeBoldText = selected
                // 焦点切换时自动切换分类（无需确认）
                if (hasFocus && selectedTabId != category.typeId) {
                    selectedTabId = category.typeId
                    selectedTabName = category.typeName
                    highlightNav()
                    loadCategory(category.typeId, category.typeName)
                }
            }
            categoryNav.addView(tv)
        }
        highlightNav()
        navHome.nextFocusRightId = R.id.main_row
        findViewById<TextView>(R.id.btn_search).nextFocusRightId = R.id.main_row
        findViewById<TextView>(R.id.btn_history).nextFocusRightId = R.id.main_row
        findViewById<TextView>(R.id.btn_favorites).nextFocusRightId = R.id.main_row
        findViewById<TextView>(R.id.btn_profile).nextFocusRightId = R.id.main_row
        for (i in 0 until categoryNav.childCount) {
            categoryNav.getChildAt(i).nextFocusRightId = R.id.main_row
        }
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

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
}
