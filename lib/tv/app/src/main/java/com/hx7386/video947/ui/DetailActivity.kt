package com.hx7386.video947.ui

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.GridLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import com.bumptech.glide.Glide
import com.bumptech.glide.load.resource.bitmap.CenterCrop
import com.hx7386.video947.R
import com.hx7386.video947.api.ApiClient
import com.hx7386.video947.api.TvApi
import com.hx7386.video947.data.PlaySource
import com.hx7386.video947.data.Video
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class DetailActivity : FragmentActivity() {
    private var vodId = 0
    private var detail: Video? = null
    private var selectedSource = 0
    private var selectedEpisode = 0
    private var isFav = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_detail)
        vodId = intent.getIntExtra("vod_id", 0)

        findViewById<View>(R.id.btn_favorite).setOnClickListener { toggleFavorite() }
        findViewById<View>(R.id.btn_play_full).setOnClickListener { autoPlay() }
        bindActionFocus(findViewById(R.id.btn_play_full))
        bindActionFocus(findViewById(R.id.btn_favorite))
        findViewById<View>(R.id.btn_play_full).requestFocus()
        load()
    }

    private fun load() {
        lifecycleScope.launch {
            try {
                val v = withContext(Dispatchers.IO) { TvApi.detail(this@DetailActivity, vodId) }
                detail = v
                bind(v)
                checkFavorite()
            } catch (e: Exception) {
                Toast.makeText(this@DetailActivity, "加载失败: ${e.message}", Toast.LENGTH_SHORT).show()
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

        val director = v.vodDirector.ifBlank { "未知" }
        val actor = v.vodActor.ifBlank { "未知" }
        findViewById<TextView>(R.id.detail_director).text = "导演：$director"
        findViewById<TextView>(R.id.detail_actor).text = "演员：$actor"

        val desc = v.vodContent.ifBlank { v.vodBlurb.ifBlank { "暂无简介" } }
        findViewById<TextView>(R.id.detail_desc).text = desc

        val bg = findViewById<ImageView>(R.id.detail_bg)
        val pic = ApiClient.imageUrl(this, v.vodPic.trim())
        if (pic.isNotBlank()) {
            Glide.with(this).load(pic).transform(CenterCrop()).into(bg)
        }

        renderSources(v.play_list ?: emptyList())
    }

    private fun normalizeNames(raw: String): String {
        return raw.replace("·", "、")
            .replace("/", "、")
            .replace("|", "、")
            .replace(Regex("[,，\\s]+"), "、")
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
        return lower.contains("m3u8") || lower.contains("modu") || lower.contains("yun") && lower.length < 12 || Regex("^[a-z0-9_-]{2,20}$").matches(lower)
    }

    private fun renderSources(sources: List<PlaySource>) {
        val container = findViewById<LinearLayout>(R.id.source_container)
        container.removeAllViews()
        if (sources.isEmpty()) {
            container.addView(makeChip("暂无线路", false) {})
            renderEpisodes(null)
            return
        }
        selectedSource = selectedSource.coerceIn(0, sources.lastIndex)
        sources.forEachIndexed { index, source ->
            val tv = makeChip(friendlySourceName(source, index), index == selectedSource) { selectSource(index) }
            container.addView(tv)
        }
        selectSource(selectedSource)
    }

    private fun selectSource(index: Int) {
        val list = detail?.play_list ?: return
        if (index < 0 || index >= list.size) return
        selectedSource = index
        val sourceContainer = findViewById<LinearLayout>(R.id.source_container)
        for (i in 0 until sourceContainer.childCount) {
            val v = sourceContainer.getChildAt(i) as? TextView ?: continue
            val selected = i == index
            v.setBackgroundResource(if (selected) R.drawable.tv_action_btn_bg else R.drawable.tv_focus_bg)
            v.setTextColor(resources.getColor(if (selected) R.color.tv_bg else R.color.tv_text, null))
        }
        selectedEpisode = 0
        renderEpisodes(list[index])
    }

    private fun renderEpisodes(source: PlaySource?) {
        val container = findViewById<LinearLayout>(R.id.episode_container)
        container.removeAllViews()
        val episodes = source?.episodes ?: emptyList()
        if (episodes.isEmpty()) {
            container.addView(makeChip("暂无选集", false) {})
            return
        }
        episodes.forEachIndexed { index, ep ->
            val tv = makeChip(ep.name.ifBlank { "${index + 1}" }, index == selectedEpisode) {
                selectedEpisode = index
                renderEpisodes(source)
                focus(container.getChildAt(index))
            }
            val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, dp(48))
            lp.marginEnd = dp(10)
            tv.layoutParams = lp
            container.addView(tv)
        }
        findViewById<View>(R.id.btn_play_full).nextFocusDownId = R.id.source_container
    }

    private fun makeChip(text: String, selected: Boolean, onClick: () -> Unit): TextView {
        return TextView(this).apply {
            this.text = text
            textSize = 14f
            setPadding(dp(16), dp(8), dp(16), dp(8))
            setBackgroundResource(if (selected) R.drawable.tv_action_btn_bg else R.drawable.tv_focus_bg)
            setTextColor(resources.getColor(if (selected) R.color.tv_bg else R.color.tv_text, null))
            isFocusable = true
            isFocusableInTouchMode = true
            isClickable = true
            setOnClickListener { onClick() }
            setOnFocusChangeListener { v, hasFocus ->
                val tv = v as TextView
                tv.alpha = if (hasFocus) 1f else 0.92f
            }
            val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, dp(48))
            lp.marginEnd = dp(10)
            layoutParams = lp
        }
    }

    private fun focus(view: View?) { view?.requestFocus() }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    private fun autoPlay() {
        val v = detail ?: run {
            Toast.makeText(this, "视频信息未加载", Toast.LENGTH_SHORT).show(); return
        }
        val sources = v.play_list ?: emptyList()
        val source = sources.getOrNull(selectedSource) ?: run {
            Toast.makeText(this, "暂无可播放线路", Toast.LENGTH_SHORT).show(); return
        }
        val ep = source.episodes.getOrNull(selectedEpisode) ?: run {
            Toast.makeText(this, "暂无可播放选集", Toast.LENGTH_SHORT).show(); return
        }
        val parsedUrl = ep.url
        if (parsedUrl.isBlank()) { Toast.makeText(this, "播放地址为空", Toast.LENGTH_SHORT).show(); return }

        val intent = Intent(this, PlayerActivity::class.java)
            .putExtra("vod_id", v.vodId)
            .putExtra("vod_name", v.vodName)
            .putExtra("name", v.vodName)
            .putExtra("sub_name", ep.name)
            .putExtra("url", parsedUrl)
            .putExtra("play_json", ApiClient.gson.toJson(sources))
            .putExtra("source_index", selectedSource)
            .putExtra("episode_index", selectedEpisode)
        startActivity(intent)
    }

    private fun toggleFavorite() {
        val v = detail ?: return
        val token = ApiClient.getToken(this)
        if (token.isBlank()) {
            Toast.makeText(this, "请先在我的页面登录后再收藏", Toast.LENGTH_SHORT).show()
            return
        }
        lifecycleScope.launch {
            try {
                val next = !isFav
                withContext(Dispatchers.IO) { TvApi.toggleFavorite(this@DetailActivity, v.vodId, next) }
                isFav = next
                Toast.makeText(this@DetailActivity, if (isFav) "已收藏" else "已取消收藏", Toast.LENGTH_SHORT).show()
                syncFavoriteUi()
            } catch (_: Exception) {
                Toast.makeText(this@DetailActivity, "操作失败，请稍后重试", Toast.LENGTH_SHORT).show()
            }
        }
    }

    private fun syncFavoriteUi() {
        val btn = findViewById<TextView>(R.id.btn_favorite)
        btn.text = if (isFav) "已收藏" else "收藏"
    }

    private fun checkFavorite() {
        val token = ApiClient.getToken(this)
        if (token.isBlank()) {
            isFav = false
            syncFavoriteUi()
            return
        }
        lifecycleScope.launch {
            isFav = withContext(Dispatchers.IO) { runCatching { TvApi.isFavorite(this@DetailActivity, vodId) }.getOrDefault(false) }
            syncFavoriteUi()
        }
    }

    private fun bindActionFocus(view: View) {
        view.setOnFocusChangeListener { v, hasFocus ->
            v.alpha = if (hasFocus) 1.0f else 0.92f
            v.scaleX = if (hasFocus) 1.03f else 1.0f
            v.scaleY = if (hasFocus) 1.03f else 1.0f
        }
    }
}
