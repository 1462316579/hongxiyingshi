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
        setContentView(R.layout.activity_main)
        progress = findViewById(R.id.progress)
        setupPager()
        setupTopBar()
        clockHandler.post(clockTick)
        loadHome()
        loadCategories()
        loadNotice()
    }

    private fun setupTopBar() {
        findViewById<View>(R.id.home_top_search).setOnClickListener {
            startActivity(Intent(this, SearchActivity::class.java))
        }
        findViewById<View>(R.id.home_top_record).setOnClickListener {
            startActivity(Intent(this, HistoryActivity::class.java))
        }
        findViewById<View>(R.id.rb_video_type)?.setOnClickListener {
            startActivity(Intent(this, RankingActivity::class.java))
        }
        findViewById<View>(R.id.home_user)?.setOnClickListener {
            startActivity(Intent(this, ProfileActivity::class.java))
        }
        findViewById<View>(R.id.home_top_search).nextFocusDownId = R.id.rb_recommend

        val titleGroup = findViewById<RadioGroup>(R.id.title_group)
        val recommend = findViewById<RadioButton>(R.id.rb_recommend)
        val settings = findViewById<RadioButton>(R.id.rb_settings)
        findViewById<RadioButton>(R.id.rb_video_type).setOnClickListener {
            startActivity(Intent(this, RankingActivity::class.java))
        }
        titleGroup.setOnCheckedChangeListener { _, checkedId ->
            val targetPage = when (checkedId) {
                R.id.rb_recommend -> 0
                R.id.rb_settings -> 1
                else -> return@setOnCheckedChangeListener
            }
            if (pager.currentItem != targetPage) pager.currentItem = targetPage
        }
        recommend.setOnFocusChangeListener { _, hasFocus -> if (hasFocus) recommend.isChecked = true }
        settings.setOnFocusChangeListener { _, hasFocus -> if (hasFocus) settings.isChecked = true }
        recommend.isChecked = true
    }

    private fun setupPager() {
        pager = findViewById(R.id.pager)
        pager.offscreenPageLimit = 1
        pager.adapter = object : PagerAdapter() {
            override fun getCount(): Int = 2

            override fun instantiateItem(container: ViewGroup, position: Int): Any {
                val layout = if (position == 0) R.layout.layout_recommend else R.layout.layout_setting
                val view = layoutInflater.inflate(layout, container, false)
                container.addView(view)
                if (position == 0) {
                    homeView = view
                    renderRecommendations()
                } else {
                    setupSettings(view)
                }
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
                val button = findViewById<RadioButton>(if (position == 0) R.id.rb_recommend else R.id.rb_settings)
                button.isChecked = true
                val indicator = findViewById<View>(R.id.iv_titile)
                indicator.post {
                    indicator.translationX = button.left.toFloat()
                }
            }
        })
    }

    private fun setupSettings(view: View) {
        view.findViewById<View>(R.id.setting_iv_act).setOnClickListener {
            startActivity(Intent(this, ProfileActivity::class.java))
        }
        view.findViewById<View>(R.id.setting_iv_remote).setOnClickListener {
            startActivity(Intent(this, SettingsActivity::class.java))
        }
        view.findViewById<View>(R.id.setting_iv_play).setOnClickListener {
            startActivity(Intent(this, HistoryActivity::class.java))
        }
        view.findViewById<View>(R.id.setting_iv_clean).setOnClickListener {
            startActivity(Intent(this, FavoritesActivity::class.java))
        }
        view.findViewById<View>(R.id.setting_iv_wallpaper).setOnClickListener {
            startActivity(Intent(this, NoticesActivity::class.java))
        }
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
                image.setOnClickListener { openPlayer(video) }
            }
        }
    }

    private fun loadCategories() {
        lifecycleScope.launch {
            val list = withContext(Dispatchers.IO) {
                runCatching {
                    TvApi.categories(this@MainActivity).ifEmpty {
                        ApiClient.get(this@MainActivity, "v1/types?type_mid=1")
                    }
                }.getOrDefault(emptyList())
            }
            val categories = list.filter { it.typeId > 0 }
            renderCategories(categories)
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
                setBackgroundDrawable(resources.getDrawable(R.drawable.home_top_item_bgs))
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

    private fun openPlayer(video: Video) {
        lifecycleScope.launch {
            try {
                val detail = withContext(Dispatchers.IO) { TvApi.detail(this@MainActivity, video.vodId) }
                PlayerActivity.play(this@MainActivity, detail, 0, 0L, "")
            } catch (error: Exception) {
                android.widget.Toast.makeText(this@MainActivity, "无法播放：${error.message}", android.widget.Toast.LENGTH_SHORT).show()
            }
        }
    }

    override fun onBackPressed() {
        if (::pager.isInitialized && pager.currentItem != 0) {
            pager.currentItem = 0
        } else {
            super.onBackPressed()
        }
    }

    override fun onDestroy() {
        clockHandler.removeCallbacks(clockTick)
        super.onDestroy()
    }
}
