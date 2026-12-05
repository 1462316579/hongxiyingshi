package hongxi.flutter.tv.ui

import android.content.Intent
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
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.PlaySource
import hongxi.flutter.tv.data.Video
import hongxi.flutter.tv.util.loadUrl
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class DetailActivity : FragmentActivity() {
    private var vodId = 0
    private var detail: Video? = null
    private var selectedSource = 0
    private var isFav = false
    private var favId = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_detail)
        vodId = intent.getIntExtra("vod_id", 0)
        findViewById<View>(R.id.btn_play).setOnClickListener { playEpisode(0) }
        findViewById<View>(R.id.btn_favorite).setOnClickListener { toggleFavorite() }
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
            } catch (e: Exception) {
                Toast.makeText(this@DetailActivity, "加载失败: ${e.message}", Toast.LENGTH_SHORT).show()
            } finally {
                progress.visibility = View.GONE
            }
        }
    }

    private fun bind(v: Video) {
        findViewById<ImageView>(R.id.detail_poster).loadUrl(ApiClient.imageUrl(this, v.vodPic))
        findViewById<TextView>(R.id.detail_name).text = v.vodName
        val meta = listOf(v.typeName, v.vodYear, v.vodArea, v.vodRemarks).filter { it.isNotBlank() }.joinToString(" · ")
        findViewById<TextView>(R.id.detail_meta).text = meta
        findViewById<TextView>(R.id.detail_actor).text = if (v.vodActor.isNotBlank()) "演员：${v.vodActor}" else ""
        val desc = v.vodContent.ifBlank { v.vodBlurb }.replace(Regex("<[^>]+>"), "").trim()
        findViewById<TextView>(R.id.detail_desc).text = desc
        renderSources(v.play_list ?: emptyList())
    }

    private fun renderSources(sources: List<PlaySource>) {
        val container = findViewById<LinearLayout>(R.id.source_container)
        container.removeAllViews()
        if (sources.isEmpty()) {
            val tv = TextView(this)
            tv.text = "暂无播放源"
            tv.setTextColor(resources.getColor(R.color.tv_text_muted, theme))
            container.addView(tv)
            return
        }
        sources.forEachIndexed { index, source ->
            val tv = TextView(this)
            tv.text = source.show.ifBlank { source.source.ifBlank { "线路${index + 1}" } }
            tv.textSize = 16f
            tv.setPadding(28, 16, 28, 16)
            tv.isFocusable = true
            tv.isFocusableInTouchMode = true
            tv.setBackgroundResource(R.drawable.tv_focus_bg)
            tv.setTextColor(resources.getColor(R.color.tv_text, theme))
            val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            lp.marginEnd = 12
            tv.layoutParams = lp
            tv.setOnClickListener { selectedSource = index; renderEpisodes(sources[index]) }
            container.addView(tv)
        }
        selectedSource = selectedSource.coerceIn(0, sources.lastIndex)
        renderEpisodes(sources[selectedSource])
    }

    private fun renderEpisodes(source: PlaySource) {
        val container = findViewById<GridLayout>(R.id.episode_container)
        container.removeAllViews()
        val eps = source.episodes
        for (i in eps.indices) {
            val ep = eps[i]
            val tv = TextView(this)
            tv.text = ep.name.ifBlank { "第${i + 1}集" }
            tv.textSize = 15f
            tv.setPadding(24, 14, 24, 14)
            tv.isFocusable = true
            tv.isFocusableInTouchMode = true
            tv.setBackgroundResource(R.drawable.tv_focus_bg)
            tv.setTextColor(resources.getColor(R.color.tv_text, theme))
            tv.setOnClickListener { playEpisode(i) }
            val lp = GridLayout.LayoutParams()
            lp.width = GridLayout.LayoutParams.WRAP_CONTENT
            lp.height = GridLayout.LayoutParams.WRAP_CONTENT
            lp.setMargins(0, 0, 12, 12)
            container.addView(tv, lp)
        }
    }

    private fun playEpisode(epIndex: Int) {
        val v = detail ?: return
        val sources = v.play_list ?: emptyList()
        if (sources.isEmpty()) {
            Toast.makeText(this, "暂无可播放地址", Toast.LENGTH_SHORT).show()
            return
        }
        val src = selectedSource.coerceIn(0, sources.lastIndex)
        val eps = sources[src].episodes
        if (eps.isEmpty()) {
            Toast.makeText(this, "暂无剧集", Toast.LENGTH_SHORT).show()
            return
        }
        val idx = epIndex.coerceIn(0, eps.lastIndex)
        val intent = Intent(this, PlayerActivity::class.java)
            intent.putExtra("vod_id", v.vodId)
            intent.putExtra("vod_name", v.vodName)
            intent.putExtra("source_index", src)
            intent.putExtra("episode_index", idx)
            intent.putExtra("play_json", ApiClient.gson.toJson(sources))
        startActivity(intent)
    }

    private fun checkFavorite() {
        lifecycleScope.launch {
            val res = withContext(Dispatchers.IO) { runCatching { TvApi.isFavorite(this@DetailActivity, vodId) }.getOrDefault(false) }
            isFav = res
            updateFavBtn()
        }
    }

    private fun updateFavBtn() {
        findViewById<TextView>(R.id.btn_favorite).text = if (isFav) "已收藏" else "收藏"
    }

    private fun toggleFavorite() {
        lifecycleScope.launch {
            val ok = withContext(Dispatchers.IO) {
                runCatching { TvApi.toggleFavorite(this@DetailActivity, vodId, !isFav); true }.getOrDefault(false)
            }
            if (ok) {
                isFav = !isFav
                updateFavBtn()
                Toast.makeText(this@DetailActivity, if (isFav) "已收藏" else "已取消收藏", Toast.LENGTH_SHORT).show()
            } else {
                Toast.makeText(this@DetailActivity, "操作失败，请先登录", Toast.LENGTH_SHORT).show()
            }
        }
    }
}
