package hongxi.flutter.tv.ui

import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.os.Bundle
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.Button
import android.widget.GridView
import android.widget.ImageView
import android.widget.ProgressBar
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.PlayEpisode
import hongxi.flutter.tv.data.PlaySource
import hongxi.flutter.tv.data.Video
import hongxi.flutter.tv.util.loadUrl
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class DetailActivity : FragmentActivity() {
    private lateinit var progress: ProgressBar
    private lateinit var sourceGroup: RadioGroup
    private lateinit var episodeGrid: GridView
    private lateinit var episodeAdapter: EpisodeGridAdapter
    private lateinit var choosePanel: View
    private lateinit var introducePanel: View
    private lateinit var recommendPanel: View
    private var video: Video? = null
    private var sources: List<PlaySource> = emptyList()
    private var episodes: List<PlayEpisode> = emptyList()
    private var selectedSource = 0
    private var selectedEpisode = 0
    private var isFavorite = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_detail)
        progress = findViewById(R.id.progress)
        sourceGroup = findViewById(R.id.rg_video_details_resources)
        episodeGrid = findViewById(R.id.details_key_lists)
        choosePanel = findViewById(R.id.details_key_arts)
        introducePanel = findViewById(R.id.details_video_introduce)
        recommendPanel = findViewById(R.id.details_recommend)
        setupSourcesAndEpisodes()
        findViewById<Button>(R.id.b_details_play).setOnClickListener { playSelected() }
        findViewById<Button>(R.id.b_details_choose).setOnClickListener { toggleEpisodes() }
        findViewById<Button>(R.id.b_details_favicon).setOnClickListener { toggleFavorite() }
        findViewById<Button>(R.id.b_details_introduce).setOnClickListener { toggleIntroduce() }
        val vodId = intent.getIntExtra("vod_id", 0)
        findViewById<Button>(R.id.b_details_play).text = "立即播放"
        if (vodId <= 0) { finish(); return }
        load(vodId)
    }

    private fun setupSourcesAndEpisodes() {
        sourceGroup.setOnCheckedChangeListener { _, checkedId ->
            val index = checkedId - 1
            if (index in sources.indices) selectSource(index)
        }
        findViewById<View>(R.id.details_key_list).visibility = View.GONE
        findViewById<View>(R.id.details_key_grid).visibility = View.GONE
        findViewById<View>(R.id.details_key_list_and_grid).visibility = View.GONE
        episodeGrid.setSelector(ColorDrawable(Color.TRANSPARENT))
        episodeAdapter = EpisodeGridAdapter()
        episodeGrid.adapter = episodeAdapter
        episodeGrid.setOnItemClickListener { _, _, position, _ ->
            selectedEpisode = position
            playSelected()
        }
    }

    private fun toggleEpisodes() {
        recommendPanel.visibility = View.GONE
        if (choosePanel.visibility == View.VISIBLE) {
            choosePanel.visibility = View.GONE
        } else {
            introducePanel.visibility = View.GONE
            choosePanel.visibility = View.VISIBLE
        }
    }

    private fun toggleIntroduce() {
        recommendPanel.visibility = View.GONE
        if (introducePanel.visibility == View.VISIBLE) {
            introducePanel.visibility = View.GONE
            choosePanel.visibility = View.VISIBLE
        } else {
            choosePanel.visibility = View.GONE
            introducePanel.visibility = View.VISIBLE
        }
    }

    private fun load(vodId: Int) {
        progress.visibility = View.VISIBLE
        lifecycleScope.launch {
            try {
                val detail = withContext(Dispatchers.IO) { TvApi.detail(this@DetailActivity, vodId) }
                video = detail
                bind(detail)
                loadFavoriteState(vodId)
            } catch (e: Exception) {
                findViewById<TextView>(R.id.tv_details_name).text = "加载失败: ${e.message}"
            } finally {
                progress.visibility = View.GONE
            }
        }
    }

    private fun bind(v: Video) {
        findViewById<ImageView>(R.id.iv_details_poster).loadUrl(ApiClient.imageUrl(this, v.vodPic))
        findViewById<TextView>(R.id.tv_details_name).text = v.vodName
        findViewById<TextView>(R.id.tv_details_year).text = v.vodYear
        findViewById<TextView>(R.id.tv_details_rate).text = listOf(
            v.vodRemarks,
            if (v.vodScore.isBlank()) "" else "评分: ${v.vodScore}"
        ).filter { it.isNotBlank() }.joinToString(" | ")
        intent.getStringExtra("vod_remarks")
            ?.takeIf { it.startsWith("第 ") }
            ?.let { findViewById<Button>(R.id.b_details_play).text = "继续播放 · $it" }
        findViewById<TextView>(R.id.tv_details_director).text = v.vodDirector.ifBlank { "未知" }
        findViewById<TextView>(R.id.tv_details_actors).text = v.vodActor.ifBlank { "未知" }
        findViewById<TextView>(R.id.tv_details_playTimes).text = v.vodYear
        findViewById<TextView>(R.id.tv_details_type).text = v.typeName
        findViewById<TextView>(R.id.tv_details_area).text = v.vodArea
        findViewById<TextView>(R.id.tv_details_video_introduce).text =
            "简介：${v.vodContent.ifBlank { v.vodBlurb.ifBlank { "暂无简介" } }}"

        sources = v.play_list ?: emptyList()
        sourceGroup.clearCheck()
        sourceGroup.removeAllViews()
        sources.forEachIndexed { index, source ->
            val radioButton = RadioButton(this)
            val accent = resources.getColor(R.color.detail_point)
            radioButton.setTextColor(
                ColorStateList(
                    arrayOf(
                        intArrayOf(android.R.attr.state_focused),
                        intArrayOf(android.R.attr.state_selected),
                        intArrayOf(android.R.attr.state_checked),
                        intArrayOf()
                    ),
                    intArrayOf(accent, accent, accent, resources.getColor(R.color.white))
                )
            )
            radioButton.setTextSize(
                TypedValue.COMPLEX_UNIT_PX,
                resources.getDimensionPixelSize(R.dimen.sm_22).toFloat()
            )
            radioButton.gravity = Gravity.CENTER_HORIZONTAL
            radioButton.text = source.show.ifBlank { source.source.ifBlank { "源${index + 1}" } }
            radioButton.setButtonDrawable(R.drawable.detailsource_bg_s)
            radioButton.setPadding(0, 0, resources.getDimensionPixelSize(R.dimen.sm_15), 0)
            radioButton.id = index + 1
            radioButton.ellipsize = TextUtils.TruncateAt.MARQUEE
            radioButton.marqueeRepeatLimit = Int.MAX_VALUE
            radioButton.setSingleLine(true)
            sourceGroup.addView(
                radioButton,
                resources.getDimensionPixelSize(R.dimen.sm_130),
                resources.getDimensionPixelSize(R.dimen.sm_36)
            )
        }
        if (sources.isEmpty()) {
            episodes = emptyList()
            episodeAdapter.submit(episodes)
        } else {
            val savedSource = intent.getStringExtra("history_source").orEmpty()
            val requestedSource = intent.getStringExtra("source_key").orEmpty()
            val episodeUrl = intent.getStringExtra("episode_url").orEmpty()
            val index = sources.indexOfFirst { wanted ->
                val sourceMatches = (savedSource.isNotBlank() &&
                    (wanted.source == savedSource || wanted.show == savedSource)) ||
                    (requestedSource.isNotBlank() && wanted.source == requestedSource)
                sourceMatches && wanted.episodes.any { it.url == episodeUrl }
            }.takeIf { it >= 0 } ?: sources.indexOfFirst { wanted ->
                savedSource.isNotBlank() && (wanted.source == savedSource || wanted.show == savedSource)
            }
            sourceGroup.check(sourceGroup.getChildAt(if (index >= 0) index else 0).id)
            if (index >= 0) {
                selectedSource = index
                episodes = sources[index].episodes
                episodeAdapter.submit(episodes)
            }
            val savedEpisode = intent.getIntExtra("history_episode", -1)
            if (savedEpisode in episodes.indices) {
                selectedEpisode = savedEpisode
                episodeGrid.setSelection(savedEpisode)
            }
        }
        findViewById<Button>(R.id.b_details_choose).visibility = View.VISIBLE
                findViewById<Button>(R.id.b_details_favicon).visibility = View.VISIBLE
        recommendPanel.visibility = View.GONE
        introducePanel.visibility = View.GONE
        choosePanel.visibility = View.VISIBLE
        findViewById<Button>(R.id.b_details_play).requestFocus()
    }

    private fun selectSource(idx: Int) {
        if (sources.isEmpty()) return
        selectedSource = idx.coerceIn(0, sources.lastIndex)
        selectedEpisode = 0
        episodes = sources[selectedSource].episodes
        episodeAdapter.submit(episodes)
        episodeGrid.setSelection(0)
    }

    private fun loadFavoriteState(vodId: Int) {
        lifecycleScope.launch {
            isFavorite = withContext(Dispatchers.IO) {
                runCatching { TvApi.isFavorite(this@DetailActivity, vodId) }.getOrDefault(false)
            }
            updateFavoriteState()
        }
    }

    private fun updateFavoriteState() {
        findViewById<Button>(R.id.b_details_favicon).setBackgroundResource(
            if (isFavorite) R.drawable.video_details_yifavicon_selector
            else R.drawable.video_details_favicon_selector
        )
    }

    private fun toggleFavorite() {
        val v = video ?: return
        val token = ApiClient.getToken(this)
        if (token.isBlank()) { Toast.makeText(this, "请先登录", Toast.LENGTH_SHORT).show(); return }
        lifecycleScope.launch {
            try {
                val target = !isFavorite
                withContext(Dispatchers.IO) { TvApi.toggleFavorite(this@DetailActivity, v.vodId, target) }
                isFavorite = target
                updateFavoriteState()
                Toast.makeText(this@DetailActivity, if (target) "已收藏" else "已取消收藏", Toast.LENGTH_SHORT).show()
            } catch (e: Exception) {
                isFavorite = withContext(Dispatchers.IO) {
                    runCatching { TvApi.isFavorite(this@DetailActivity, v.vodId) }.getOrDefault(isFavorite)
                }
                updateFavoriteState()
                Toast.makeText(this@DetailActivity, "操作失败: ${e.message}", Toast.LENGTH_SHORT).show()
            }
        }
    }

    private fun playSelected() {
        val v = video ?: return
        val src = sources.getOrNull(selectedSource)
        val ep = episodes.getOrNull(selectedEpisode) ?: episodes.firstOrNull() ?: return
        val i = Intent(this, PlayerActivity::class.java)
        i.putExtra("vod_id", v.vodId)
        i.putExtra("vod_name", v.vodName)
        i.putExtra("vod_pic", v.vodPic)
        i.putExtra("source_index", selectedSource)
        i.putExtra("episode_index", selectedEpisode)
        i.putExtra("episode_name", ep.name)
        i.putExtra("episode_url", ep.url)
        i.putExtra("source_name", src?.show ?: src?.source ?: "")
        i.putExtra("source_key", src?.source.orEmpty())
        val savedSource = intent.getStringExtra("history_source").orEmpty()
        if (selectedEpisode == intent.getIntExtra("history_episode", -1) &&
            (savedSource.isBlank() || savedSource == src?.source)) {
            i.putExtra("history_progress", intent.getLongExtra("history_progress", 0L))
            i.putExtra("history_resuming", true)
        }
        i.putExtra("referer", src?.referer ?: "")
        i.putExtra("needs_parse", src?.type == "json" || ep.url.contains("PLAYER-CODE-") || ep.url.startsWith("section:"))
        startActivity(i)
    }

    private inner class EpisodeGridAdapter : BaseAdapter() {
        private val items = mutableListOf<PlayEpisode>()

        fun submit(list: List<PlayEpisode>) {
            items.clear()
            items.addAll(list)
            notifyDataSetChanged()
        }

        override fun getCount() = items.size

        override fun getItem(position: Int): PlayEpisode = items[position]

        override fun getItemId(position: Int) = position.toLong()

        override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
            val view = convertView ?: LayoutInflater.from(this@DetailActivity)
                .inflate(R.layout.mv_details_key_list_items, parent, false)
            view.findViewById<TextView>(R.id.lv_text).text = items[position].name
            return view
        }
    }
}
