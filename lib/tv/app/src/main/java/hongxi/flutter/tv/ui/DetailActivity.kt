package hongxi.flutter.tv.ui

import android.content.Intent
import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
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
import hongxi.flutter.tv.data.PlayEpisode
import hongxi.flutter.tv.data.PlaySource
import hongxi.flutter.tv.data.Video
import hongxi.flutter.tv.util.loadUrl
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class DetailActivity : FragmentActivity() {
    private lateinit var progress: ProgressBar
    private lateinit var playerPreview: View
    private lateinit var playerCover: ImageView
    private lateinit var tagRow1: LinearLayout
    private lateinit var tagRow2: LinearLayout
    private lateinit var tagRow3: LinearLayout
    private lateinit var episodeLabel: TextView
    private lateinit var episodeList: RecyclerView
    private lateinit var introView: TextView
    private lateinit var favoriteIcon: ImageView
    private lateinit var favoriteText: TextView

    private var video: Video? = null
    private var sources: List<PlaySource> = emptyList()
    private var episodes: List<PlayEpisode> = emptyList()
    private var selectedSource = 0
    private var selectedEpisode = 0
    private var isFavorite = false
    private var episodeAdapter = EpisodeChipAdapter { pos -> onEpisodeSelected(pos, playNow = true) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_detail)
        bindViews()
        val vodId = intent.getIntExtra("vod_id", 0)
        if (vodId <= 0) { finish(); return }
        load(vodId)
    }

    private fun bindViews() {
        progress = findViewById(R.id.progress)
        playerPreview = findViewById(R.id.detail_player_preview)
        playerCover = findViewById(R.id.detail_player_cover)
        tagRow1 = findViewById(R.id.detail_tag_row1)
        tagRow2 = findViewById(R.id.detail_tag_row2)
        tagRow3 = findViewById(R.id.detail_tag_row3)
        episodeLabel = findViewById(R.id.detail_episode_label)
        episodeList = findViewById(R.id.detail_episode_list)
        introView = findViewById(R.id.tv_details_intro)
        favoriteIcon = findViewById(R.id.img_detail_favorite)
        favoriteText = findViewById(R.id.tv_detail_favorite)

        episodeList.layoutManager = LinearLayoutManager(this, LinearLayoutManager.HORIZONTAL, false)
        episodeList.adapter = episodeAdapter

        // 遥控器在播放器区域点击/确认 -> 全屏播放
        playerPreview.setOnClickListener { playSelected() }
        playerPreview.isFocusable = true
        playerPreview.isFocusableInTouchMode = true

        findViewById<View>(R.id.btn_detail_intro).setOnClickListener { toggleIntro() }
        findViewById<View>(R.id.btn_detail_favorite).setOnClickListener { toggleFavorite() }
        findViewById<View>(R.id.btn_detail_switch_source).setOnClickListener { switchSource() }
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
                Toast.makeText(this@DetailActivity, "加载失败: ${e.message}", Toast.LENGTH_SHORT).show()
            } finally {
                progress.visibility = View.GONE
            }
        }
    }

    private fun bind(v: Video) {
        playerCover.loadUrl(ApiClient.imageUrl(this, v.vodPic))
        findViewById<TextView>(R.id.tv_details_name).text = v.vodName
        findViewById<TextView>(R.id.tv_details_rate).text = v.vodRemarks.ifBlank { if (v.vodScore.isBlank()) "" else "评分 ${v.vodScore}" }
        findViewById<TextView>(R.id.tv_details_year).text = "年份：${v.vodYear.ifBlank { "未知" }}"
        findViewById<TextView>(R.id.tv_details_area).text = "地区：${v.vodArea.ifBlank { "未知" }}"
        findViewById<TextView>(R.id.tv_details_type).text = "类型：${v.typeName.ifBlank { "未知" }}"
        findViewById<TextView>(R.id.tv_details_director).text = "导演：${v.vodDirector.ifBlank { "未知" }}"
        findViewById<TextView>(R.id.tv_details_actors).text = "演员：${v.vodActor.ifBlank { "未知" }}"
        introView.text = v.vodContent.ifBlank { v.vodBlurb.ifBlank { "暂无简介" } }

        sources = v.play_list.orEmpty()
        restoreSelectionFromIntent()
        applySource(selectedSource, fromRestore = true)
        renderTags()

        // 默认焦点给播放器预览，方便遥控器直接确认全屏
        playerPreview.post { playerPreview.requestFocus() }
    }

    private fun restoreSelectionFromIntent() {
        if (sources.isEmpty()) return
        val savedSource = intent.getStringExtra("history_source").orEmpty()
        val requestedSource = intent.getStringExtra("source_key").orEmpty()
        val episodeUrl = intent.getStringExtra("episode_url").orEmpty()
        val byUrl = sources.indexOfFirst { s ->
            val sourceMatches = (savedSource.isNotBlank() && (s.source == savedSource || s.show == savedSource)) ||
                (requestedSource.isNotBlank() && s.source == requestedSource)
            sourceMatches && s.episodes.any { it.url == episodeUrl }
        }
        val bySource = sources.indexOfFirst { s ->
            savedSource.isNotBlank() && (s.source == savedSource || s.show == savedSource)
        }
        selectedSource = when {
            byUrl >= 0 -> byUrl
            bySource >= 0 -> bySource
            else -> 0
        }.coerceIn(0, sources.lastIndex)
        episodes = sources[selectedSource].episodes
        val savedEpisode = intent.getIntExtra("history_episode", -1)
        val byEpUrl = episodes.indexOfFirst { it.url == episodeUrl }.takeIf { it >= 0 }
        selectedEpisode = when {
            savedEpisode in episodes.indices -> savedEpisode
            byEpUrl != null -> byEpUrl
            else -> 0
        }
    }

    private fun applySource(index: Int, fromRestore: Boolean = false) {
        if (sources.isEmpty()) {
            episodes = emptyList()
            episodeAdapter.submit(emptyList(), -1)
            episodeLabel.visibility = View.GONE
            episodeList.visibility = View.GONE
            findViewById<TextView>(R.id.tv_details_site).text = "站源：未知"
            return
        }
        selectedSource = index.coerceIn(0, sources.lastIndex)
        val src = sources[selectedSource]
        episodes = src.episodes
        if (!fromRestore) selectedEpisode = 0
        selectedEpisode = selectedEpisode.coerceIn(0, (episodes.size - 1).coerceAtLeast(0))
        findViewById<TextView>(R.id.tv_details_site).text = "站源：${src.show.ifBlank { src.source.ifBlank { "默认" } }}"
        episodeLabel.visibility = if (episodes.isNotEmpty()) View.VISIBLE else View.GONE
        episodeList.visibility = if (episodes.isNotEmpty()) View.VISIBLE else View.GONE
        episodeAdapter.submit(episodes, selectedEpisode)
        if (episodes.isNotEmpty()) episodeList.scrollToPosition(selectedEpisode)
    }

    private fun renderTags() {
        tagRow1.removeAllViews()
        tagRow2.removeAllViews()
        tagRow3.removeAllViews()
        val v = video ?: return

        // 第一排：播放源标签
        sources.forEachIndexed { i, s ->
            val label = s.show.ifBlank { s.source.ifBlank { "源${i + 1}" } }
            tagRow1.addView(makeTag(label, selected = i == selectedSource) {
                applySource(i)
                renderTags()
            })
        }

        // 第二排：清晰度/备注标签
        val remark = v.vodRemarks.ifBlank { "高清" }
        tagRow2.addView(makeTag(remark, selected = true, clickable = false))
        val src = sources.getOrNull(selectedSource)
        val typeTag = src?.type?.uppercase()?.takeIf { it.isNotBlank() && it != "AUTO" }
        if (typeTag != null) tagRow2.addView(makeTag(typeTag, selected = false, clickable = false))
        if (v.vodScore.isNotBlank()) tagRow2.addView(makeTag("评分 ${v.vodScore}", selected = false, clickable = false))

        // 第三排：当前选中剧集
        val epName = episodes.getOrNull(selectedEpisode)?.name ?: v.vodName
        tagRow3.addView(makeTag(epName, selected = true, clickable = false))
    }

    private fun makeTag(text: String, selected: Boolean, clickable: Boolean = true, onClick: (() -> Unit)? = null): TextView {
        val tv = TextView(this)
        tv.text = text
        tv.setTextColor(0xFFFFFFFF.toInt())
        tv.textSize = 16f
        tv.setPadding(dp(14), dp(7), dp(14), dp(7))
        tv.background = resources.getDrawable(R.drawable.tv_tag_bg, theme)
        tv.isSelected = selected
        tv.isFocusable = clickable
        tv.isFocusableInTouchMode = clickable
        tv.isClickable = clickable
        if (clickable && onClick != null) tv.setOnClickListener { onClick() }
        val lp = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        lp.marginEnd = dp(10)
        tv.layoutParams = lp
        return tv
    }

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    private fun onEpisodeSelected(pos: Int, playNow: Boolean) {
        if (pos !in episodes.indices) return
        selectedEpisode = pos
        episodeAdapter.selected = pos
        episodeAdapter.notifyDataSetChanged()
        renderTags()
        if (playNow) playSelected()
    }

    private fun switchSource() {
        if (sources.size <= 1) {
            Toast.makeText(this, if (sources.isEmpty()) "暂无可用播放源" else "当前只有一个播放源", Toast.LENGTH_SHORT).show()
            return
        }
        applySource((selectedSource + 1) % sources.size)
        renderTags()
        Toast.makeText(this, "已切换到 ${sources[selectedSource].show.ifBlank { sources[selectedSource].source }}", Toast.LENGTH_SHORT).show()
    }

    private fun toggleIntro() {
        introView.visibility = if (introView.visibility == View.VISIBLE) View.GONE else View.VISIBLE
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
        favoriteIcon.setImageResource(if (isFavorite) R.drawable.ic_star_filled else R.drawable.ic_star_outline)
        favoriteText.text = if (isFavorite) "已收藏" else "收藏"
    }

    private fun toggleFavorite() {
        val v = video ?: return
        val token = ApiClient.getToken(this)
        if (token.isBlank()) {
            Toast.makeText(this, "请先登录后再收藏", Toast.LENGTH_SHORT).show()
            return
        }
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
        val ep = episodes.getOrNull(selectedEpisode) ?: episodes.firstOrNull()
        if (ep == null) {
            Toast.makeText(this, "暂无可播放资源", Toast.LENGTH_SHORT).show()
            return
        }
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
        i.putExtra("referer", src?.referer ?: "")
        i.putExtra("needs_parse", src?.type == "json" || ep.url.contains("PLAYER-CODE-") || ep.url.startsWith("section:"))
        i.putExtra("play_sources", ApiClient.gson.toJson(sources))
        val savedSource = intent.getStringExtra("history_source").orEmpty()
        if (selectedEpisode == intent.getIntExtra("history_episode", -1) &&
            (savedSource.isBlank() || savedSource == src?.source || savedSource == src?.show)) {
            i.putExtra("history_progress", intent.getLongExtra("history_progress", 0L))
            i.putExtra("history_resuming", true)
        }
        startActivity(i)
    }

    private class EpisodeChipAdapter(
        val onClick: (Int) -> Unit
    ) : RecyclerView.Adapter<EpisodeChipAdapter.VH>() {
        private val items = mutableListOf<PlayEpisode>()
        var selected: Int = 0

        fun submit(list: List<PlayEpisode>, selected: Int) {
            items.clear()
            items.addAll(list)
            this.selected = selected
            notifyDataSetChanged()
        }

        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): VH {
            val v = LayoutInflater.from(parent.context).inflate(R.layout.item_detail_episode, parent, false)
            return VH(v)
        }

        override fun onBindViewHolder(holder: VH, position: Int) {
            val ep = items[position]
            holder.tv.text = ep.name
            holder.tv.isSelected = position == selected
            holder.tv.setOnClickListener { onClick(position) }
        }

        override fun getItemCount(): Int = items.size

        class VH(v: View) : RecyclerView.ViewHolder(v) {
            val tv: TextView = v.findViewById(R.id.tvEpisode)
        }
    }
}
