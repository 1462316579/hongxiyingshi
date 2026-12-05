package hongxi.flutter.tv.ui

import android.content.Intent
import android.graphics.Typeface
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.ProgressBar
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.TextView
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import androidx.viewpager.widget.PagerAdapter
import androidx.viewpager.widget.ViewPager
import com.shenma.tvlauncher.view.AlwaysMarqueeTextView
import hongxi.flutter.tv.R
import hongxi.flutter.tv.VpnDetector
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.Category
import hongxi.flutter.tv.data.Video
import hongxi.flutter.tv.util.loadUrl
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MainActivity : FragmentActivity() {
    private lateinit var pager: ViewPager
    private lateinit var progress: ProgressBar
    private var homeView: View? = null
    private var recommendations: List<Video> = emptyList()

    private val clockHandler = Handler(Looper.getMainLooper())
    private val clockTick = object : Runnable {
        override fun run() {
            findViewById<TextView>(R.id.tv_main_time).text =
                SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date())
            clockHandler.postDelayed(this, 30_000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (VpnDetector.isVpnActive(this)) {
            startActivity(Intent(this, SplashActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
            finish()
            return
        }
        setContentView(R.layout.activity_main)
        progress = findViewById(R.id.progress)
        setupPager()
        setupTopBar()
        clockHandler.post(clockTick)
        loadHome()
        loadCategories()
        loadNotice()
    }

    override fun onResume() {
        super.onResume()
        if (VpnDetector.isVpnActive(this)) {
            startActivity(Intent(this, SplashActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
            finish()
        }
    }

    private fun setupTopBar() {
        findViewById<View>(R.id.home_top_search).setOnClickListener {
            startActivity(Intent(this, SearchActivity::class.java))
        }
        findViewById<View>(R.id.home_top_record).setOnClickListener {
            startActivity(Intent(this, HistoryActivity::class.java))
        }
        findViewById<View>(R.id.home_user)?.setOnClickListener {
            startActivity(Intent(this, ProfileActivity::class.java))
        }
        findViewById<View>(R.id.home_top_search).nextFocusDownId = R.id.rb_recommend

        val recommend = findViewById<RadioButton>(R.id.rb_recommend)
        recommend.setOnFocusChangeListener { _, hasFocus -> if (hasFocus) recommend.isChecked = true }
        recommend.isChecked = true
    }

    private fun setupPager() {
        pager = findViewById(R.id.pager)
        pager.offscreenPageLimit = 1
        pager.adapter = object : PagerAdapter() {
            override fun getCount(): Int = 1

            override fun instantiateItem(container: ViewGroup, position: Int): Any {
                val view = layoutInflater.inflate(R.layout.layout_recommend, container, false)
                container.addView(view)
                homeView = view
                renderRecommendations()
                return view
            }

            override fun destroyItem(container: ViewGroup, position: Int, obj: Any) {
                container.removeView(obj as View)
                if (position == 0) homeView = null
            }

            override fun isViewFromObject(view: View, obj: Any): Boolean = view === obj
        }
        pager.addOnPageChangeListener(object : ViewPager.SimpleOnPageChangeListener() {
            override fun onPageSelected(position: Int) {
                findViewById<RadioButton>(R.id.rb_recommend).isChecked = true
                val indicator = findViewById<View>(R.id.iv_titile)
                val recommend = findViewById<RadioButton>(R.id.rb_recommend)
                indicator.post { indicator.translationX = recommend.left.toFloat() }
            }
        })
    }

    private fun loadHome() {
        val notice = findViewById<View>(R.id.notice)
        notice?.visibility = View.GONE
        progress.visibility = View.VISIBLE
        lifecycleScope.launch {
            try {
                recommendations = withContext(Dispatchers.IO) {
                    runCatching { TvApi.recommended(this@MainActivity).list }
                        .getOrDefault(emptyList()).ifEmpty {
                            runCatching { TvApi.classify(this@MainActivity, 0, 1, 6).list }
                                .getOrDefault(emptyList())
                        }
                }
                renderRecommendations()
            } finally {
                progress.visibility = View.GONE
            }
        }
    }

    private fun renderRecommendations() {
        val root = homeView ?: return
        val imageIds = listOf(
            R.id.iv_re_3, R.id.iv_re_4, R.id.iv_re_5,
            R.id.iv_re_6, R.id.iv_re_7, R.id.iv_re_8
        )
        val titleIds = listOf(
            R.id.tv_re_3, R.id.tv_re_4, R.id.tv_re_5,
            R.id.tv_re_6, R.id.tv_re_7, R.id.tv_re_8
        )
        bindRecommendations(root, imageIds, titleIds, recommendations)
    }

    private fun bindRecommendations(root: View, imageIds: List<Int>, titleIds: List<Int>, videos: List<Video>) {
        imageIds.forEachIndexed { index, imageId ->
            val image = root.findViewById<ImageView>(imageId) ?: return@forEachIndexed
            val title = titleIds.getOrNull(index)?.let { root.findViewById<TextView>(it) }
            val video = videos.getOrNull(index)
            image.visibility = if (video == null) View.INVISIBLE else View.VISIBLE
            if (title != null) title.visibility = if (video == null) View.GONE else View.VISIBLE
            if (video == null) {
                image.setOnClickListener(null)
            } else {
                image.loadUrl(ApiClient.imageUrl(this, video.vodPic))
                title?.text = "${video.vodName}  ${video.vodRemarks}".trim()
                image.setOnClickListener { openVideo(video) }
            }
        }
    }

    private fun loadCategories() {
        lifecycleScope.launch {
            val categories = withContext(Dispatchers.IO) {
                runCatching { TvApi.categories(this@MainActivity) }
                    .getOrElse {
                        runCatching {
                            val raw = ApiClient.getRaw(this@MainActivity, "v1/types", mapOf("type_mid" to 1))
                            val data = raw.asJsonObject.get("data")
                            if (data != null && data.isJsonArray) {
                                data.asJsonArray.mapNotNull { el ->
                                    runCatching { ApiClient.gson.fromJson(el, Category::class.java) }.getOrNull()
                                }
                            } else emptyList()
                        }.getOrDefault(emptyList())
                    }
                    .filter { it.typeId > 0 && it.typeName.isNotBlank() }
            }
            if (categories.isNotEmpty()) {
                renderCategories(categories)
            } else {
                // 兜底：至少显示常用分类入口，避免首页推荐后无分类
                renderCategories(
                    listOf(
                        Category(typeId = 1, typeName = "电影"),
                        Category(typeId = 2, typeName = "电视剧"),
                        Category(typeId = 3, typeName = "综艺"),
                        Category(typeId = 4, typeName = "动漫"),
                    )
                )
            }
        }
    }

    private fun renderCategories(categories: List<Category>) {
        val group = findViewById<RadioGroup>(R.id.rg_video_type_bottom)
        group.removeAllViews()
        categories.forEachIndexed { index, category ->
            val button = RadioButton(this).apply {
                id = if (index == 0) R.id.rb_bm_tvplay else View.generateViewId()
                text = category.typeName
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                setTextSize(TypedValue.COMPLEX_UNIT_PX, resources.getDimension(R.dimen.sm_25))
                setTextColor(0xccffffff.toInt())
                setButtonDrawable(android.R.color.transparent)
                ellipsize = TextUtils.TruncateAt.MARQUEE
                marqueeRepeatLimit = Integer.MAX_VALUE
                setSingleLine(true)
                setBackgroundDrawable(resources.getDrawable(R.drawable.tv_focus_bg))
                gravity = Gravity.CENTER
                isFocusable = true
                isFocusableInTouchMode = true
                isClickable = true
            }
            val params = RadioGroup.LayoutParams(
                resources.getDimensionPixelSize(R.dimen.sm_120),
                resources.getDimensionPixelSize(R.dimen.sm_60)
            )
            button.layoutParams = params
            button.setOnFocusChangeListener { _, hasFocus -> if (hasFocus) button.isChecked = true }
            button.setOnClickListener {
                startActivity(
                    Intent(this, CategoryActivity::class.java)
                        .putExtra("type_id", category.typeId)
                        .putExtra("type_name", category.typeName)
                )
            }
            group.addView(button)
        }
        group.check(R.id.rb_bm_tvplay)
    }

    private fun loadNotice() {
        lifecycleScope.launch {
            val notice = withContext(Dispatchers.IO) {
                runCatching { TvApi.notices(this@MainActivity).list.firstOrNull() }.getOrNull()
            }
            val marquee = findViewById<AlwaysMarqueeTextView>(R.id.gonggao)
            marquee.text = notice?.title?.ifBlank { notice.intro }.orEmpty()
                .ifBlank { "欢迎使用宏曦影视" }
            marquee.startFor0()
        }
    }

    private fun openVideo(video: Video) {
        startActivity(Intent(this, DetailActivity::class.java).putExtra("vod_id", video.vodId))
    }

    override fun onBackPressed() {
        super.onBackPressed()
    }

    override fun onDestroy() {
        clockHandler.removeCallbacks(clockTick)
        super.onDestroy()
    }

    private fun loadCustomAd() {
        val adView = findViewById<android.widget.ImageView>(R.id.home_custom_ad) ?: return
        Thread {
            try {
                val base = hongxi.flutter.tv.util.Prefs.apiBase(this).trimEnd('/')
                val url = java.net.URL("$base/v1/advert/config")
                val conn = (url.openConnection() as java.net.HttpURLConnection).apply {
                    connectTimeout = 5000
                    readTimeout = 5000
                    requestMethod = "GET"
                }
                val body = conn.inputStream.bufferedReader().readText()
                conn.disconnect()
                val root = org.json.JSONObject(body)
                val data = root.optJSONObject("data") ?: root
                val adverts = data.optJSONArray("adverts") ?: return@Thread
                var picked: org.json.JSONObject? = null
                for (i in 0 until adverts.length()) {
                    val a = adverts.optJSONObject(i) ?: continue
                    val pos = a.optInt("position", -1)
                    val content = a.optString("content", "").trim()
                    val uiMode = a.optInt("ui_mode", 0)
                    if (content.isEmpty()) continue
                    if (pos == 0 || pos == 2) { // 首页轮播/轮播下方
                        if (uiMode == 0 || uiMode == 1) { picked = a; break }
                    }
                }
                if (picked == null) return@Thread
                val imgUrl = picked.optString("content", "")
                val bmp = java.net.URL(imgUrl).openStream().use { android.graphics.BitmapFactory.decodeStream(it) }
                if (bmp != null) {
                    runOnUiThread {
                        adView.setImageBitmap(bmp)
                        adView.visibility = android.view.View.VISIBLE
                        val link = picked?.optString("req_content", "")?.trim().orEmpty()
                        if (link.isNotEmpty()) {
                            adView.setOnClickListener {
                                try { startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(link))) } catch (_: Exception) {}
                            }
                        }
                    }
                }
            } catch (_: Exception) {
            }
        }.start()
    }
}
