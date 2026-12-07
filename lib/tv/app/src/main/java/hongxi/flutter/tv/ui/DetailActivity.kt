package hongxi.flutter.tv.ui

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.GridLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.PlayerView
import com.bumptech.glide.Glide
import com.bumptech.glide.load.resource.bitmap.CenterCrop
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.PlaySource
import hongxi.flutter.tv.data.Video
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class DetailActivity : FragmentActivity() {
    private var vodId = 0
    private var detail: Video? = null
    private var selectedSource = 0
    private var selectedEpisode = 0
    private var isFav = false
    private var player: ExoPlayer? = null
    private lateinit var playerView: PlayerView
    private lateinit var playerFrame: View
    private lateinit var httpFactory: DefaultHttpDataSource.Factory
    private var playGeneration = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_detail)
        vodId = intent.getIntExtra("vod_id", 0)
        playerView = findViewById(R.id.detail_player)
        playerFrame = findViewById(R.id.player_frame)

        httpFactory = DefaultHttpDataSource.Factory()
            .setAllowCrossProtocolRedirects(true)
            .setUserAgent("Mozilla/5.0 (Linux; Android 10; Android TV) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124 Safari/537.36")
        player = ExoPlayer.Builder(this)
            .setMediaSourceFactory(DefaultMediaSourceFactory(httpFactory))
            .build()
            .also {
                playerView.player = it
                it.playWhenReady = true
                it.addListener(object : Player.Listener {
                    override fun onPlayerError(error: PlaybackException) {
                        Toast.makeText(
                            this@DetailActivity,
                            "播放失败：${error.errorCodeName}",
                            Toast.LENGTH_SHORT
                        ).show()
                    }
                })
            }

        playerFrame.setOnClickListener { autoPlay() }
        playerFrame.requestFocus()
        findViewById<View>(R.id.btn_favorite).setOnClickListener { toggleFavorite() }
        findViewById<View>(R.id.btn_intro).setOnClickListener {
            val desc = findViewById<TextView>(R.id.detail_desc)
            desc.maxLines = if (desc.maxLines == 4) 20 else 4
        }
        findViewById<View>(R.id.btn_play_full).setOnClickListener { autoPlay() }
        bindActionFocus(findViewById(R.id.btn_play_full))
        bindActionFocus(findViewById(R.id.btn_intro))
        bindActionFocus(findViewById(R.id.btn_favorite))
        bindActionFocus(playerFrame)
        load()
    }

    private fun load() {
        val progress = findViewById<ProgressBar>(R.id.progress)
        progress.visibility = View.VISIBLE
        lifecycleScope.launch {
            try {
                val v = withContext(Dispatchers.IO) { TvApi.detail(this@DetailActivity, vodId) }
                detail = v
                bind(v)
                checkFavorite()
                autoPlay()
            } catch (e: Exception) {
                Toast.makeText(this@DetailActivity, "加载失败: ${e.message}", Toast.LENGTH_SHORT).show()
            } finally {
                progress.visibility = View.GONE
                playerFrame.requestFocus()
            }
        }
    }

    private fun bind(v: Video) {
        findViewById<TextView>(R.id.detail_name).text = v.vodName
        findViewById<TextView>(R.id.detail_subtitle).text = v.vodRemarks.ifBlank { "正片" }

        val metaParts = mutableListOf<String>()
        if (v.typeName.isNotBlank()) metaParts.add("分类：${v.typeName}")
        val year = v.vodYear.trim()
        val yearInt = year.toIntOrNull()
        if (year.isNotBlank() && (yearInt == null || yearInt in 1900..2030)) metaParts.add("年份：${year}")
        if (v.vodArea.isNotBlank()) metaParts.add("地区：${v.vodArea}")
        if (v.vodRemarks.isNotBlank()) metaParts.add("状态：${v.vodRemarks}")
        val score = v.vodScore.trim()
        val scoreVal = score.toDoubleOrNull()
        if (score.isNotBlank() && scoreVal != null && scoreVal > 0.0 && scoreVal <= 10.0) metaParts.add("评分：${score}")
        findViewById<TextView>(R.id.detail_meta).text = metaParts.joinToString("    ")

        val director = v.vodDirector.trim()
        val directorView = findViewById<TextView>(R.id.detail_director)
        if (director.isNotBlank()) {
            directorView.visibility = View.VISIBLE
            directorView.text = "导演：${normalizeNames(director)}"
        } else {
            directorView.visibility = View.GONE
        }

        val actor = v.vodActor.trim()
        findViewById<TextView>(R.id.detail_actor).text = if (actor.isNotBlank()) "演员：${normalizeNames(actor)}" else ""

        val desc = v.vodContent.ifBlank { v.vodBlurb }.replace(Regex("<[^>]+>"), "").trim()
        findViewById<TextView>(R.id.detail_desc).text = desc

        val bg = findViewById<ImageView>(R.id.detail_bg)
        val pic = v.vodPic.trim()
        if (pic.isNotBlank()) {
            Glide.with(this).load(pic).transform(CenterCrop()).into(bg)
        }

        renderSources(v.play_list ?: emptyList())
    }

    private fun normalizeNames(raw: String): String {
        return raw.replace("·", "、")
            .replace("/", "、")
            .replace("|", "、")
            .replace(Regex("[,，\s]+"), "、")
            .replace(Regex("、+"), "、")
            .trim('、')
    }

    private fun friendlySourceName(source: PlaySource, index: Int): String {
        val show = source.show.trim()
        if (show.isNotBlank() && !looksLikeCode(show)) return show
        val code = source.source.trim()
        if (code.isNotBlank() && !looksLikeCode(code)) return code
        return "线路${index + 1}"
    }

    private fun looksLikeCode(s: String): Boolean {
        val lower = s.lowercase()
        return lower.contains("m3u8") || lower.contains("modu") || lower.contains("yun") && lower.length < 12 || Regex("^[a-z0-9_\-]{2,20}$").matches(lower)
    }

    private fun renderSources(sources: List<PlaySource>) {
        val container = findViewById<LinearLayout>(R.id.source_container)
        container.removeAllViews()
        if (sources.isEmpty()) {
            val tv = TextView(this)
            tv.text = "暂无播放源"; tv.setTextColor(resources.getColor(R.color.tv_text_muted, theme))
            container.addView(tv); return
        }
        sources.forEachIndexed { index, source ->
            val tv = TextView(this)
            tv.text = friendlySourceName(source, index)
            tv.textSize = 16f
            tv.setPadding(30, 16, 30, 16)
            tv.isFocusable = true; tv.isFocusableInTouchMode = true
            tv.setBackgroundResource(R.drawable.tv_action_btn_bg)
            tv.setTextColor(0xFFFFFFFF.toInt())
            val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            lp.marginEnd = 12; tv.layoutParams = lp
            tv.setOnClickListener { selectedSource = index; selectedEpisode = 0; renderEpisodes(sources[index]); autoPlay() }
            bindActionFocus(tv)
            container.addView(tv)
        }
        selectedSource = selectedSource.coerceIn(0, sources.lastIndex)
        renderEpisodes(sources[selectedSource])
    }

    private fun renderEpisodes(source: PlaySource) {
        val container = findViewById<GridLayout>(R.id.episode_container)
        container.removeAllViews()
        if (source.episodes.isEmpty()) {
            return
        }
        source.episodes.forEachIndexed { i, ep ->
            val tv = TextView(this)
            tv.text = ep.name.ifBlank { "第${i + 1}集" }
            tv.textSize = 15f
            tv.setPadding(24, 14, 24, 14)
            tv.isFocusable = true; tv.isFocusableInTouchMode = true
            tv.setBackgroundResource(R.drawable.tv_action_btn_bg)
            tv.setTextColor(0xFFFFFFFF.toInt())
            tv.setOnClickListener {
                selectedEpisode = i
                findViewById<TextView>(R.id.detail_subtitle).text = ep.name.ifBlank { "正片" }
                autoPlay()
            }
            bindActionFocus(tv)
            val lp = GridLayout.LayoutParams()
            lp.width = GridLayout.LayoutParams.WRAP_CONTENT
            lp.height = GridLayout.LayoutParams.WRAP_CONTENT
            lp.setMargins(0, 0, 12, 12)
            container.addView(tv, lp)
        }
        if (source.episodes.isNotEmpty()) {
            val ep = source.episodes.getOrNull(selectedEpisode)
            findViewById<TextView>(R.id.detail_subtitle).text = ep?.name?.ifBlank { "正片" } ?: "正片"
        }
    }

    private fun autoPlay() {
        val v = detail ?: return
        val sources = v.play_list ?: return
        val src = sources.getOrNull(selectedSource) ?: return
        val ep = src.episodes.getOrNull(selectedEpisode) ?: return
        val generation = ++playGeneration
        lifecycleScope.launch {
            // 与移动端一致：非直链先调用后端 /v1/parse，再交给播放器。
            val resolved = withContext(Dispatchers.IO) {
                runCatching { TvApi.resolvePlay(this@DetailActivity, src, ep.url) }.getOrElse { "" }
            }
            if (generation != playGeneration || isFinishing || isDestroyed) return@launch
            val url = ApiClient.resolveMediaUrl(this@DetailActivity, resolved)
            val isHttp = url.startsWith("http://", true) || url.startsWith("https://", true)
            if (url.isBlank() || !isHttp) {
                Toast.makeText(this@DetailActivity, "解析失败：未获取到可播放地址", Toast.LENGTH_SHORT).show()
                return@launch
            }
            val referer = src.referer
            httpFactory.setDefaultRequestProperties(
                if (referer.isBlank()) emptyMap() else mapOf("Referer" to referer)
            )
            val p = player ?: return@launch
            p.setMediaItem(MediaItem.fromUri(Uri.parse(url)))
            p.prepare()
            p.playWhenReady = true
        }
    }

    private fun openFullPlayer() {
        val v = detail ?: return
        val sources = v.play_list ?: return
        val src = selectedSource.coerceIn(0, (sources.size - 1).coerceAtLeast(0))
        val eps = sources.getOrNull(src)?.episodes ?: return
        if (eps.isEmpty()) return
        val idx = selectedEpisode.coerceIn(0, eps.lastIndex)
        val intent = Intent(this, PlayerActivity::class.java)
        intent.putExtra("vod_id", v.vodId)
        intent.putExtra("vod_name", v.vodName)
        intent.putExtra("source_index", src)
        intent.putExtra("episode_index", idx)
        intent.putExtra("play_json", ApiClient.gson.toJson(sources))
        startActivity(intent)
    }

    private fun bindActionFocus(view: View) {
        view.setOnFocusChangeListener { v, hasFocus ->
            val scale = if (hasFocus) 1.05f else 1.0f
            v.animate().scaleX(scale).scaleY(scale).setDuration(120).start()
            v.alpha = if (hasFocus) 1.0f else 0.92f
        }
    }

    private fun checkFavorite() {
        lifecycleScope.launch {
            val res = withContext(Dispatchers.IO) { runCatching { TvApi.isFavorite(this@DetailActivity, vodId) }.getOrDefault(false) }
            isFav = res
            findViewById<TextView>(R.id.btn_favorite).text = if (isFav) "已收藏" else "收藏"
        }
    }

    private fun toggleFavorite() {
        lifecycleScope.launch {
            val ok = withContext(Dispatchers.IO) { runCatching { TvApi.toggleFavorite(this@DetailActivity, vodId, !isFav); true }.getOrDefault(false) }
            if (ok) { isFav = !isFav; findViewById<TextView>(R.id.btn_favorite).text = if (isFav) "已收藏" else "收藏"; Toast.makeText(this@DetailActivity, if (isFav) "已收藏" else "已取消收藏", Toast.LENGTH_SHORT).show() }
            else Toast.makeText(this@DetailActivity, "操作失败，请先登录", Toast.LENGTH_SHORT).show()
        }
    }

    override fun onStop() {
        super.onStop()
        player?.pause()
    }

    override fun onDestroy() {
        playerView.player = null
        player?.release()
        player = null
        super.onDestroy()
    }
}
