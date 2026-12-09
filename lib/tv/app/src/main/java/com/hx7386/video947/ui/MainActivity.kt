package com.hx7386.video947.ui

import android.app.AlertDialog
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.GridView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import androidx.recyclerview.widget.GridLayoutManager
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import com.hx7386.video947.R
import com.hx7386.video947.api.ApiClient
import com.hx7386.video947.api.TvApi
import com.hx7386.video947.data.Category
import com.hx7386.video947.data.Video
import com.hx7386.video947.util.loadUrl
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
    private var gridMode = false
    private var filterArea = ""
    private var filterYear = ""
    private var filterSort = ""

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
        row.adapter = adapter
        setGridMode(false)

        bindNavAction(findViewById(R.id.btn_search)) { startActivity(Intent(this, SearchActivity::class.java)) }
        bindNavAction(findViewById(R.id.btn_history)) { showHistoryInline() }
        findViewById<View>(R.id.btn_favorites).visibility = View.GONE
        bindNavAction(findViewById(R.id.btn_profile)) { showProfilePanel() }
        navHome.setOnClickListener { selectRecommendTab() }
        navHome.setOnFocusChangeListener { v, hasFocus ->
            val tv = v as? TextView ?: return@setOnFocusChangeListener
            val selected = selectedTabId == -1
            tv.setTextColor(resources.getColor(if (hasFocus || selected) R.color.tv_text else R.color.tv_text_muted, theme))
            tv.alpha = if (hasFocus || selected) 1.0f else 0.85f
            tv.paint.isFakeBoldText = selected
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
        return (selectedTabId == -1 && tv.id == R.id.nav_home) ||
            (selectedTabId == -2 && tv.id == R.id.btn_history) ||
            (tv.tag as? Int) == selectedTabId
    }

    private fun setGridMode(grid: Boolean) {
        gridMode = grid
        findViewById<View>(R.id.hero_area).visibility = if (grid) View.GONE else View.VISIBLE
        rowTitle.visibility = if (grid) View.GONE else View.VISIBLE
        val rowContainer = row.parent as View
        val lp = rowContainer.layoutParams as LinearLayout.LayoutParams
        if (grid) {
            lp.height = 0
            lp.weight = 1f
        } else {
            lp.height = dp(330)
            lp.weight = 0f
        }
        rowContainer.layoutParams = lp
        if (grid) {
            row.layoutManager = GridLayoutManager(this, 3)
        } else {
            row.layoutManager = LinearLayoutManager(this, LinearLayoutManager.HORIZONTAL, false)
        }
        row.adapter = adapter
    }

    private fun selectRecommendTab(force: Boolean = false) {
        if (!force && selectedTabId == -1 && items.isNotEmpty()) {
            showMainContent(true)
            highlightNav()
            return
        }
        selectedTabId = -1
        selectedTabName = "热门推荐"
        showMainContent(true)
        setGridMode(false)
        highlightNav()
        loadRecommend()
    }

    private fun showHistoryInline() {
        selectedTabId = -2
        selectedTabName = "最近观看"
        showMainContent(true)
        setGridMode(true)
        highlightNav()
        loadHistoryInline()
    }

    private fun loadHistoryInline() {
        progress.visibility = View.VISIBLE
        empty.visibility = View.GONE
        lifecycleScope.launch {
            try {
                val list = withContext(Dispatchers.IO) { TvApi.history(this@MainActivity).list }
                items.clear()
                items.addAll(list.map { Video(vodId = it.vodId, vodName = it.vodName, vodPic = it.vodPic, vodRemarks = it.playSource.ifBlank { it.vodRemarks }) })
                adapter.notifyDataSetChanged()
                rowTitle.text = "最近观看"
                rowTitle.visibility = View.VISIBLE
                empty.visibility = if (items.isEmpty()) View.VISIBLE else View.GONE
                if (items.isNotEmpty()) row.post { row.requestFocus() }
            } catch (_: Exception) {
                empty.visibility = if (items.isEmpty()) View.VISIBLE else View.GONE
            } finally {
                progress.visibility = View.GONE
            }
        }
    }

    private fun highlightNav() {
        val views = mutableListOf<TextView>(navHome)
        for (i in 0 until categoryNav.childCount) {
            val v = categoryNav.getChildAt(i)
            if (v is TextView) views.add(v)
        }
        views.add(findViewById(R.id.btn_search))
        views.add(findViewById(R.id.btn_history))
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
        showMainContent(true)
        setGridMode(true)
        rowTitle.text = ""
        lifecycleScope.launch {
            try {
                val list = withContext(Dispatchers.IO) {
                    if (hasFilter()) {
                        TvApi.classifyFiltered(this@MainActivity, typeId, 1, 30, area = filterArea, year = filterYear, sort = filterSort).list
                    } else {
                        TvApi.classify(this@MainActivity, typeId, 1, 30).list
                    }
                }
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

    private fun hasFilter(): Boolean = filterArea.isNotBlank() || filterYear.isNotBlank() || filterSort.isNotBlank()

    private fun openFilterDialog() {
        if (!gridMode || selectedTabId <= 0) return
        val sortOptions = arrayOf("默认", "最新", "最热", "评分")
        val sortValues = arrayOf("", "time", "hits", "score")
        val yearOptions = arrayOf("全部年份", "2026", "2025", "2024", "2023", "2022", "2021", "2020")
        val yearValues = arrayOf("", "2026", "2025", "2024", "2023", "2022", "2021", "2020")
        val areaOptions = arrayOf("全部地区", "大陆", "香港", "台湾", "美国", "韩国", "日本", "英国")
        val areaValues = arrayOf("", "大陆", "香港", "台湾", "美国", "韩国", "日本", "英国")

        val root = android.widget.LinearLayout(this).apply {
            orientation = android.widget.LinearLayout.VERTICAL
            setPadding(dp(28), dp(20), dp(28), dp(24))
            setBackgroundColor(0xFF1A2A22.toInt())
        }
        fun title(t: String) = TextView(this).apply {
            text = t
            setTextColor(0xFFFFFFFF.toInt())
            textSize = 18f
            setPadding(0, dp(8), 0, dp(10))
        }
        fun chipGroup(options: Array<String>, selectedIndex: Int, onSelect: (Int) -> Unit): android.widget.HorizontalScrollView {
            val row = android.widget.LinearLayout(this).apply { orientation = android.widget.LinearLayout.HORIZONTAL }
            options.forEachIndexed { i, label ->
                val tv = TextView(this).apply {
                    text = label
                    textSize = 16f
                    isFocusable = true
                    isFocusableInTouchMode = true
                    setPadding(dp(18), dp(10), dp(18), dp(10))
                    val selected = i == selectedIndex
                    isSelected = selected
                    setBackgroundResource(R.drawable.tv_focus_bg)
                    setTextColor(0xFFE6FFFFFF.toInt())
                    alpha = if (selected) 1f else 0.88f
                    setOnClickListener { onSelect(i) }
                    setOnFocusChangeListener { v, hasFocus ->
                        v.alpha = if (hasFocus || v.isSelected) 1f else 0.88f
                    }
                }
                val lp = android.widget.LinearLayout.LayoutParams(android.widget.LinearLayout.LayoutParams.WRAP_CONTENT, android.widget.LinearLayout.LayoutParams.WRAP_CONTENT)
                lp.marginEnd = dp(10)
                tv.layoutParams = lp
                row.addView(tv)
            }
            return android.widget.HorizontalScrollView(this).apply {
                isHorizontalScrollBarEnabled = false
                addView(row)
            }
        }

        val sortIdx = sortValues.indexOf(filterSort).let { if (it < 0) 0 else it }
        val yearIdx = yearValues.indexOf(filterYear).let { if (it < 0) 0 else it }
        val areaIdx = areaValues.indexOf(filterArea).let { if (it < 0) 0 else it }

        root.addView(title("排序"))
        root.addView(chipGroup(sortOptions, sortIdx) { i -> filterSort = sortValues[i]; loadCategory(selectedTabId, selectedTabName) })
        root.addView(title("年份"))
        root.addView(chipGroup(yearOptions, yearIdx) { i -> filterYear = yearValues[i]; loadCategory(selectedTabId, selectedTabName) })
        root.addView(title("地区"))
        root.addView(chipGroup(areaOptions, areaIdx) { i -> filterArea = areaValues[i]; loadCategory(selectedTabId, selectedTabName) })

        val clear = TextView(this).apply {
            text = "清空筛选"
            textSize = 16f
            isFocusable = true
            isFocusableInTouchMode = true
            setPadding(dp(18), dp(10), dp(18), dp(10))
            setBackgroundResource(R.drawable.tv_focus_bg)
            setTextColor(0xFFE6FFFFFF.toInt())
            setOnClickListener { filterSort = ""; filterYear = ""; filterArea = ""; loadCategory(selectedTabId, selectedTabName) }
        }
        val lp = android.widget.LinearLayout.LayoutParams(android.widget.LinearLayout.LayoutParams.WRAP_CONTENT, android.widget.LinearLayout.LayoutParams.WRAP_CONTENT)
        lp.topMargin = dp(16)
        clear.layoutParams = lp
        root.addView(clear)

        val dialog = android.app.AlertDialog.Builder(this).setView(root).create()
        dialog.window?.setGravity(android.view.Gravity.BOTTOM)
        dialog.window?.setLayout(android.view.WindowManager.LayoutParams.MATCH_PARENT, android.view.WindowManager.LayoutParams.WRAP_CONTENT)
        dialog.window?.setBackgroundDrawableResource(android.R.color.transparent)
        dialog.show()
    }

    private fun showMainContent(show: Boolean) {
        findViewById<View>(R.id.profile_panel_root).visibility = if (show) View.GONE else View.VISIBLE
        findViewById<View>(R.id.notice_bar).visibility = if (show && findViewById<android.widget.TextView>(R.id.gonggao).text.isNotEmpty()) View.VISIBLE else View.GONE
        findViewById<View>(R.id.hero_area).visibility = if (show && !gridMode) View.VISIBLE else View.GONE
        findViewById<View>(R.id.row_title).visibility = if (show && !gridMode) View.VISIBLE else View.GONE
        (row.parent as View).visibility = if (show) View.VISIBLE else View.GONE
    }

    private fun showProfilePanel() {
        showMainContent(false)
        val token = ApiClient.getToken(this)
        val loginPanel = findViewById<View>(R.id.profile_login_panel)
        val infoPanel = findViewById<View>(R.id.profile_info_panel)
        if (token.isNotBlank()) {
            loginPanel.visibility = View.GONE
            infoPanel.visibility = View.VISIBLE
            loadMainProfile()
        } else {
            infoPanel.visibility = View.GONE
            loginPanel.visibility = View.VISIBLE
            findViewById<TextView>(R.id.main_login_status).text = ""
            findViewById<TextView>(R.id.main_btn_qr).setOnClickListener { loadMainQr() }
            findViewById<TextView>(R.id.main_btn_login).setOnClickListener { doMainLogin(false) }
            findViewById<TextView>(R.id.main_btn_register).setOnClickListener { doMainLogin(true) }
            loadMainQr()
            findViewById<TextView>(R.id.main_btn_qr).requestFocus()
        }
    }

    private fun loadMainProfile() {
        val name = findViewById<TextView>(R.id.main_tv_user)
        val info = findViewById<TextView>(R.id.main_tv_user_info)
        val tag = findViewById<TextView>(R.id.main_tv_user_tag)
        val token = ApiClient.getToken(this)
        if (token.isBlank()) { showProfilePanel(); return }
        findViewById<TextView>(R.id.main_btn_logout).setOnClickListener {
            ApiClient.setToken(this, "")
            Toast.makeText(this, "已退出登录", Toast.LENGTH_SHORT).show()
            showProfilePanel()
        }
        findViewById<TextView>(R.id.main_btn_open_favorites).setOnClickListener { startActivity(Intent(this, FavoritesActivity::class.java)) }
        findViewById<TextView>(R.id.main_btn_open_history).setOnClickListener { showHistoryInline() }
        findViewById<TextView>(R.id.main_btn_go_home).setOnClickListener { selectRecommendTab(force = true) }
        findViewById<TextView>(R.id.main_btn_vip).setOnClickListener { Toast.makeText(this, "请在手机端或网页端开通会员", Toast.LENGTH_SHORT).show() }
        lifecycleScope.launch {
            val u = withContext(Dispatchers.IO) { runCatching { TvApi.userInfo(this@MainActivity) }.getOrNull() }
            if (u == null) {
                name.text = "已登录"; info.text = ""; tag.text = "普通用户"
            } else {
                name.text = u.userNickName.ifBlank { u.userName.ifBlank { "用户${u.userId}" } }
                info.text = "积分：${u.userPoints}"
                tag.text = "普通用户"
            }
            val favs = withContext(Dispatchers.IO) { runCatching { TvApi.favorites(this@MainActivity, 1, 20).list }.getOrDefault(emptyList()) }
            val grid = findViewById<GridView>(R.id.main_fav_grid)
            val empty = findViewById<View>(R.id.main_empty_state)
            val favVideos = favs.map { Video(vodId = it.vodId, vodName = it.vodName, vodPic = it.vodPic, vodRemarks = it.vodRemarks) }
            grid.adapter = VideoGridAdapter(this@MainActivity, favVideos) { v -> startActivity(Intent(this@MainActivity, DetailActivity::class.java).putExtra("vod_id", v.vodId)) }
            val isEmpty = favVideos.isEmpty()
            grid.visibility = if (isEmpty) View.GONE else View.VISIBLE
            empty.visibility = if (isEmpty) View.VISIBLE else View.GONE
            if (isEmpty) findViewById<View>(R.id.main_btn_go_home).requestFocus() else grid.requestFocus()
        }
    }

    private fun doMainLogin(register: Boolean) {
        val u = findViewById<android.widget.EditText>(R.id.main_et_username).text.toString().trim()
        val p = findViewById<android.widget.EditText>(R.id.main_et_password).text.toString().trim()
        val status = findViewById<TextView>(R.id.main_login_status)
        if (u.isBlank() || p.isBlank()) { status.text = "请输入用户名和密码"; return }
        status.text = if (register) "注册中..." else "登录中..."
        lifecycleScope.launch {
            try {
                if (register) {
                    val ok = withContext(Dispatchers.IO) { TvApi.register(this@MainActivity, u, p) }
                    status.text = if (ok) "注册成功，请点击登录" else "注册失败"
                } else {
                    val res = withContext(Dispatchers.IO) { TvApi.login(this@MainActivity, u, p) }
                    if (!res.token.isNullOrBlank()) ApiClient.setToken(this@MainActivity, res.token)
                    status.text = "登录成功"
                    showProfilePanel()
                }
            } catch (e: Exception) {
                status.text = (if (register) "注册失败：" else "登录失败：") + (e.message ?: "")
            }
        }
    }

    private fun loadMainQr() {
        val status = findViewById<TextView>(R.id.main_tv_qr_hint)
        status.text = "正在获取二维码..."
        lifecycleScope.launch {
            try {
                val obj = withContext(Dispatchers.IO) { TvApi.createLoginTicket(this@MainActivity, android.os.Build.MODEL ?: "Android TV") }
                val data = obj.getAsJsonObject("data") ?: obj
                val ticket = data.get("ticket")?.asString.orEmpty()
                val url = data.get("url")?.asString.orEmpty().ifBlank { ApiClient.getBaseUrl(this@MainActivity).trimEnd('/') + "/tv/qrlogin?ticket=" + java.net.URLEncoder.encode(ticket, "UTF-8") }
                if (ticket.isBlank()) throw IllegalStateException("ticket为空")
                val iv = findViewById<android.widget.ImageView>(R.id.main_iv_qr)
                iv.setImageBitmap(createQrBitmap(url, 500))
                iv.visibility = View.VISIBLE
                status.text = "请使用手机端扫码登录"
            } catch (e: Exception) {
                status.text = "二维码获取失败：" + (e.message ?: "")
            }
        }
    }

    private fun createQrBitmap(content: String, size: Int): android.graphics.Bitmap {
        val matrix = com.google.zxing.qrcode.QRCodeWriter().encode(content, com.google.zxing.BarcodeFormat.QR_CODE, size, size)
        return android.graphics.Bitmap.createBitmap(size, size, android.graphics.Bitmap.Config.ARGB_8888).also { bmp ->
            for (x in 0 until size) for (y in 0 until size) bmp.setPixel(x, y, if (matrix[x, y]) android.graphics.Color.BLACK else android.graphics.Color.WHITE)
        }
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

    override fun dispatchKeyEvent(event: android.view.KeyEvent): Boolean {
        if (event.action == android.view.KeyEvent.ACTION_DOWN && gridMode && selectedTabId > 0) {
            if (event.keyCode == android.view.KeyEvent.KEYCODE_DPAD_UP) {
                val focused = currentFocus
                if (focused != null && isDescendantOf(focused, row)) {
                    val pos = row.getChildAdapterPosition(focused)
                    val lm = row.layoutManager as? androidx.recyclerview.widget.GridLayoutManager
                    val span = lm?.spanCount ?: 6
                    if (pos in 0 until span) {
                        openFilterDialog()
                        return true
                    }
                }
            } else if (event.keyCode == android.view.KeyEvent.KEYCODE_MENU) {
                val focused = currentFocus
                if (focused != null && isDescendantOf(focused, row)) {
                    openFilterDialog()
                    return true
                }
            }
        }
        return super.dispatchKeyEvent(event)
    }

    private fun isDescendantOf(view: View, parent: View): Boolean {
        var v: View? = view
        while (v != null) {
            if (v == parent) return true
            val p = v.parent
            v = if (p is View) p else null
        }
        return false
    }

    private fun openVideo(video: Video) { startActivity(Intent(this, DetailActivity::class.java).putExtra("vod_id", video.vodId)) }
}
