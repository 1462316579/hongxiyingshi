package hongxi.flutter.tv.ui

import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.widget.ImageView
import android.widget.ProgressBar
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.TextView
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import hongxi.flutter.tv.R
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
    private lateinit var progress: ProgressBar
    private var recommendations: List<Video> = emptyList()
    private val clockHandler = Handler(Looper.getMainLooper())
    private val clockTick = object : Runnable {
        override fun run() {
            findViewById<TextView>(R.id.tv_clock)?.text = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date())
            clockHandler.postDelayed(this, 30_000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        progress = findViewById(R.id.progress)
        findViewById<View>(R.id.btn_search).setOnClickListener { startActivity(Intent(this, SearchActivity::class.java)) }
        findViewById<View>(R.id.btn_history).setOnClickListener { startActivity(Intent(this, HistoryActivity::class.java)) }
        findViewById<View>(R.id.btn_favorites).setOnClickListener { startActivity(Intent(this, FavoritesActivity::class.java)) }
        findViewById<View>(R.id.btn_profile).setOnClickListener { startActivity(Intent(this, ProfileActivity::class.java)) }
        findViewById<View>(R.id.btn_settings).setOnClickListener { startActivity(Intent(this, SettingsActivity::class.java)) }

        clockTick.run()
        loadNotice()
        loadHome()
        loadCategories()
    }

    private fun loadHome() {
        progress.visibility = View.VISIBLE
        lifecycleScope.launch {
            try {
                recommendations = withContext(Dispatchers.IO) {
                    runCatching { TvApi.recommended(this@MainActivity).list }.getOrDefault(emptyList()).ifEmpty {
                        runCatching { TvApi.classify(this@MainActivity, 0, 1, 6).list }.getOrDefault(emptyList())
                    }
                }
                renderRecommendations()
            } finally {
                progress.visibility = View.GONE
            }
        }
    }

    private fun renderRecommendations() {
        val imageIds = listOf(R.id.iv_re_3, R.id.iv_re_4, R.id.iv_re_5, R.id.iv_re_6, R.id.iv_re_7, R.id.iv_re_8)
        val titleIds = listOf(R.id.tv_re_3, R.id.tv_re_4, R.id.tv_re_5, R.id.tv_re_6, R.id.tv_re_7, R.id.tv_re_8)
        val cardIds = listOf(R.id.hero_card, R.id.card_4_wrap, R.id.card_5_wrap, R.id.card_6_wrap, R.id.card_7_wrap, R.id.card_8_wrap)
        imageIds.forEachIndexed { index, imageId ->
            val image = findViewById<ImageView>(imageId) ?: return@forEachIndexed
            val title = titleIds.getOrNull(index)?.let { findViewById<TextView>(it) }
            val card = cardIds.getOrNull(index)?.let { findViewById<View>(it) }
            val video = recommendations.getOrNull(index)
            if (video == null) {
                image.setImageResource(R.drawable.ic_placeholder)
                title?.text = ""
                card?.visibility = if (index == 0) View.VISIBLE else View.INVISIBLE
                card?.setOnClickListener(null)
                image.setOnClickListener(null)
            } else {
                image.loadUrl(ApiClient.imageUrl(this, video.vodPic))
                title?.text = listOf(video.vodName, video.vodRemarks).filter { it.isNotBlank() }.joinToString("  ")
                val click = View.OnClickListener { openVideo(video) }
                card?.setOnClickListener(click)
                image.setOnClickListener(click)
                card?.visibility = View.VISIBLE
            }
        }
    }

    private fun loadCategories() {
        lifecycleScope.launch {
            val categories = withContext(Dispatchers.IO) {
                runCatching { TvApi.categories(this@MainActivity) }.getOrElse {
                    runCatching {
                        val raw = ApiClient.getRaw(this@MainActivity, "v1/types", mapOf("type_mid" to 1))
                        val data = raw.asJsonObject.get("data")
                        if (data != null && data.isJsonArray) {
                            data.asJsonArray.mapNotNull { el -> runCatching { ApiClient.gson.fromJson(el, Category::class.java) }.getOrNull() }
                        } else emptyList()
                    }.getOrDefault(emptyList())
                }.filter { it.typeId > 0 && it.typeName.isNotBlank() }
            }
            renderCategories(if (categories.isNotEmpty()) categories else listOf(
                Category(typeId = 1, typeName = "电影"),
                Category(typeId = 2, typeName = "电视剧"),
                Category(typeId = 3, typeName = "综艺"),
                Category(typeId = 4, typeName = "动漫"),
            ))
        }
    }

    private fun renderCategories(categories: List<Category>) {
        val group = findViewById<RadioGroup>(R.id.rg_video_type_bottom)
        group.removeAllViews()
        categories.forEach { category ->
            val btn = RadioButton(this).apply {
                text = category.typeName
                setButtonDrawable(android.R.color.transparent)
                setBackgroundResource(R.drawable.tv_focus_bg)
                setTextColor(resources.getColor(R.color.tv_text, theme))
                textSize = 18f
                setPadding(28, 14, 28, 14)
                isFocusable = true
                isFocusableInTouchMode = true
                setOnClickListener {
                    startActivity(Intent(this@MainActivity, CategoryActivity::class.java)
                        .putExtra("type_id", category.typeId)
                        .putExtra("type_name", category.typeName))
                }
            }
            val lp = RadioGroup.LayoutParams(RadioGroup.LayoutParams.WRAP_CONTENT, RadioGroup.LayoutParams.WRAP_CONTENT)
            lp.marginEnd = 10
            group.addView(btn, lp)
        }
    }

    private fun loadNotice() {
        lifecycleScope.launch {
            val notice = withContext(Dispatchers.IO) {
                runCatching { TvApi.notices(this@MainActivity).list.firstOrNull() }.getOrNull()
            }
            val text = notice?.title?.ifBlank { notice.intro }.orEmpty()
            val bar = findViewById<View>(R.id.notice_bar)
            val marquee = findViewById<AlwaysMarqueeTextView>(R.id.gonggao)
            if (text.isNotBlank()) {
                bar.visibility = View.VISIBLE
                marquee.text = text
                marquee.startFor0()
                bar.setOnClickListener { startActivity(Intent(this@MainActivity, NoticesActivity::class.java)) }
            } else {
                bar.visibility = View.GONE
            }
        }
    }

    private fun openVideo(video: Video) {
        startActivity(Intent(this, DetailActivity::class.java).putExtra("vod_id", video.vodId))
    }

    override fun onDestroy() {
        clockHandler.removeCallbacks(clockTick)
        super.onDestroy()
    }
}
