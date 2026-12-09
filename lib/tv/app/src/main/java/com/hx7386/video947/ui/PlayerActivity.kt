package com.hx7386.video947.ui

import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.GestureDetector
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.SeekBar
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
import com.google.gson.reflect.TypeToken
import com.bumptech.glide.Glide
import com.hx7386.video947.R
import com.hx7386.video947.api.ApiClient
import com.hx7386.video947.api.TvApi
import com.hx7386.video947.data.PlaySource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class PlayerActivity : FragmentActivity() {
    private lateinit var playerView: PlayerView
    private var videoView: android.widget.VideoView? = null
    private var usingVideoView = false
    private enum class PlayerKernel { EXO, SYSTEM }
    private var playerKernel = PlayerKernel.EXO
    private var player: ExoPlayer? = null
    private lateinit var progress: ImageView
    private lateinit var tvError: TextView
    private var lastPlayUrl: String = ""
    private var triedHlsFallback: Boolean = false
    private lateinit var tvName: TextView
    private lateinit var tvClock: TextView
    private lateinit var tvCurrent: TextView
    private lateinit var tvTotal: TextView
    private lateinit var seekBar: SeekBar
    private lateinit var btnPlayPause: ImageButton
    private lateinit var btnSpeed: TextView
    private lateinit var btnIntro: TextView
    private lateinit var btnOutro: TextView
    private lateinit var topBar: View
    private lateinit var bottomBar: View

    private var vodId = 0
    private var vodName = ""
    private var sourceIndex = 0
    private var episodeIndex = 0
    private var sources: List<PlaySource> = emptyList()
    private var speed = 1.0f
    private var skipIntro = 0
    private var skipOutro = 0
    private var dragging = false
    private var playGeneration = 0
    private lateinit var httpFactory: DefaultHttpDataSource.Factory
    private val handler = Handler(Looper.getMainLooper())
    private val hideRunnable = Runnable { setControlsVisible(false) }
    private lateinit var gestureDetector: GestureDetector
    private val tick = object : Runnable {
        override fun run() {
            updateClock(); updateProgress()
            handler.postDelayed(this, 1000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        try {
        setContentView(R.layout.activity_player)
        playerView = findViewById(R.id.player_view)
        videoView = findViewById(R.id.video_view)
        progress = findViewById(R.id.progress)
        Glide.with(this).asGif().load(R.drawable.loading).into(progress)
        tvError = findViewById(R.id.tv_error)
        tvName = findViewById(R.id.tv_name)
        tvClock = findViewById(R.id.tv_clock)
        tvCurrent = findViewById(R.id.tv_current_time)
        tvTotal = findViewById(R.id.tv_total_time)
        seekBar = findViewById(R.id.seek_bar)
        btnPlayPause = findViewById(R.id.btn_play_pause)
        btnSpeed = findViewById(R.id.btn_speed)
        btnIntro = findViewById(R.id.btn_intro)
        btnOutro = findViewById(R.id.btn_outro)
        topBar = findViewById(R.id.player_top)
        bottomBar = findViewById(R.id.player_bottom)

        vodId = intent.getIntExtra("vod_id", 0)
        vodName = intent.getStringExtra("vod_name") ?: intent.getStringExtra("name") ?: ""
        sourceIndex = intent.getIntExtra("source_index", 0)
        episodeIndex = intent.getIntExtra("episode_index", 0)
        val json = intent.getStringExtra("play_json").orEmpty()
        sources = runCatching { ApiClient.gson.fromJson<List<PlaySource>>(json, object : TypeToken<List<PlaySource>>() {}.type) }.getOrDefault(emptyList())
        val directUrl = intent.getStringExtra("url").orEmpty()

        val prefs = getSharedPreferences("idsfun_tv_player", MODE_PRIVATE)
        speed = prefs.getFloat("playback_speed", 1.0f)
        skipIntro = prefs.getInt("skip_intro", 0)
        skipOutro = prefs.getInt("skip_outro", 0)
        playerKernel = runCatching { PlayerKernel.valueOf(prefs.getString("player_kernel", PlayerKernel.EXO.name) ?: PlayerKernel.EXO.name) }.getOrDefault(PlayerKernel.EXO)

        btnPlayPause.setOnClickListener { togglePlay() }
        btnSpeed.setOnClickListener { cycleSpeed() }
        btnIntro.setOnClickListener { adjustIntro() }
        btnOutro.setOnClickListener { adjustOutro() }
        findViewById<View>(R.id.btn_menu).setOnClickListener { showMenu() }

        gestureDetector = GestureDetector(this, object : GestureDetector.SimpleOnGestureListener() {
            override fun onSingleTapConfirmed(e: MotionEvent): Boolean {
                if (topBar.visibility == View.VISIBLE) setControlsVisible(false) else showControls()
                return true
            }
            override fun onDoubleTap(e: MotionEvent): Boolean {
                val w = (playerView.width.takeIf { it > 0 } ?: resources.displayMetrics.widthPixels).coerceAtLeast(1)
                val x = e.x
                when {
                    x < w * 0.35f -> {
                        player?.let { it.seekTo((it.currentPosition - 10000).coerceAtLeast(0)) }
                        showControls()
                    }
                    x > w * 0.65f -> {
                        player?.let { val d = it.duration; if (d > 0) it.seekTo((it.currentPosition + 10000).coerceAtMost(d)) }
                        showControls()
                    }
                    else -> {
                        togglePlay(); showControls()
                    }
                }
                return true
            }
        })

        seekBar.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(sb: SeekBar?, p: Int, fromUser: Boolean) { if (fromUser) tvCurrent.text = fmt(p.toLong()) }
            override fun onStartTrackingTouch(sb: SeekBar?) { dragging = true }
            override fun onStopTrackingTouch(sb: SeekBar?) {
                dragging = false
                val d = player?.duration ?: 0L
                if (d > 0) player?.seekTo((seekBar.progress.coerceIn(0, 1000).toLong() * d / 1000L))
            }
        })

        initPlayer()
        updateSpeedLabel(); updateSkipLabels(); updateTitle()
        tick.run()
        loadSourcesThenPlay(directUrl)
        } catch (e: Throwable) {
            runCatching {
                Toast.makeText(this, "播放器初始化失败: ${e.message}", Toast.LENGTH_LONG).show()
            }
            finish()
        }
    }

    private fun loadSourcesThenPlay(directUrl: String) {
        if (sources.isNotEmpty()) {
            playCurrent()
            return
        }
        progress.visibility = View.VISIBLE
        lifecycleScope.launch {
            if (sources.isEmpty() && vodId > 0) {
                val v = withContext(Dispatchers.IO) { runCatching { TvApi.detail(this@PlayerActivity, vodId) }.getOrNull() }
                val list = v?.play_list ?: emptyList()
                if (list.isNotEmpty()) {
                    sources = list
                    sourceIndex = sourceIndex.coerceIn(0, list.lastIndex)
                    val eps = sources.getOrNull(sourceIndex)?.episodes ?: emptyList()
                    episodeIndex = episodeIndex.coerceIn(0, (eps.size - 1).coerceAtLeast(0))
                }
            }
            if (sources.isEmpty() && directUrl.isNotBlank()) {
                val epName = intent.getStringExtra("sub_name") ?: intent.getStringExtra("name") ?: vodName
                sources = listOf(PlaySource(source = "direct", show = "默认线路", episodes = listOf(com.hx7386.video947.data.PlayEpisode(name = epName, url = directUrl))))
            }
            playCurrent()
        }
    }

    private fun initPlayer() {
        httpFactory = DefaultHttpDataSource.Factory()
            .setAllowCrossProtocolRedirects(true)
            .setConnectTimeoutMs(15000)
            .setReadTimeoutMs(30000)
            .setUserAgent("Mozilla/5.0 (Linux; Android 13; Android TV) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36")
        val mediaSourceFactory = DefaultMediaSourceFactory(this)
            .setDataSourceFactory(androidx.media3.datasource.DefaultDataSource.Factory(this, httpFactory))
        val renderersFactory = androidx.media3.exoplayer.DefaultRenderersFactory(this)
            .setExtensionRendererMode(androidx.media3.exoplayer.DefaultRenderersFactory.EXTENSION_RENDERER_MODE_PREFER)
        val p = ExoPlayer.Builder(this, renderersFactory)
            .setMediaSourceFactory(mediaSourceFactory)
            .build()
        player = p
        playerView.player = p
        p.setPlaybackSpeed(speed)
        p.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                when (state) {
                    Player.STATE_BUFFERING -> progress.visibility = View.VISIBLE
                    Player.STATE_READY -> {
                        progress.visibility = View.GONE
                        tvError.visibility = View.GONE
                        tvTotal.text = fmt(p.duration.coerceAtLeast(0))
                        applyIntroSkip()
                    }
                    Player.STATE_ENDED -> nextEpisode(true)
                    Player.STATE_IDLE -> {}
                }
                updatePlayIcon()
            }
            override fun onPlayerError(error: PlaybackException) {
                val p = player ?: return
                val msg = error.errorCodeName
                if (tryPlayNextCandidate(p, msg)) return
                lastExoError = "$msg (${error.errorCode}) ${error.cause?.message ?: ""}".trim()
                if (lastPlayUrl.startsWith("http")) {
                    when {
                        !usingVideoView -> { playWithVideoView(lastPlayUrl); return }
                    }
                }
                progress.visibility = View.GONE
                tvError.visibility = View.VISIBLE
                tvError.text = when (error.errorCode) {
                    PlaybackException.ERROR_CODE_IO_BAD_HTTP_STATUS ->
                        "播放失败：资源返回异常状态(HTTP)，请检查解析接口与播放源"
                    PlaybackException.ERROR_CODE_IO_FILE_NOT_FOUND ->
                        "播放失败：资源不存在"
                    PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED ->
                        "播放失败：网络连接失败"
                    else -> "播放失败：$msg"
                }
            }
            override fun onIsPlayingChanged(isPlaying: Boolean) { updatePlayIcon() }
        })
    }

    private fun currentEpisode() = sources.getOrNull(sourceIndex)?.episodes?.getOrNull(episodeIndex)

    private fun currentSource() = sources.getOrNull(sourceIndex)

    private var playCandidates: List<MediaItem> = emptyList()
    private var playCandidateIndex: Int = 0

    private fun buildMediaCandidates(url: String): List<MediaItem> {
        val lower = url.lowercase()
        val path = lower.substringBefore('?').substringBefore('#')
        val items = mutableListOf<MediaItem>()
        fun add(mime: String?) {
            val b = MediaItem.Builder().setUri(Uri.parse(url))
            if (!mime.isNullOrBlank()) b.setMimeType(mime)
            val item = b.build()
            if (items.none { it.localConfiguration?.mimeType == item.localConfiguration?.mimeType }) items.add(item)
        }
        // 先按 URL 特征猜测
        when {
            path.endsWith(".m3u8") || lower.contains(".m3u8?") || lower.contains("format=m3u8") || lower.contains("type=m3u8") -> add(androidx.media3.common.MimeTypes.APPLICATION_M3U8)
            path.endsWith(".mpd") -> add(androidx.media3.common.MimeTypes.APPLICATION_MPD)
            path.endsWith(".mp4") -> add(androidx.media3.common.MimeTypes.VIDEO_MP4)
            path.endsWith(".webm") -> add(androidx.media3.common.MimeTypes.VIDEO_WEBM)
            path.endsWith(".flv") -> add(androidx.media3.common.MimeTypes.VIDEO_FLV)
        }
        // 通用兜底：自动嗅探 + 常见格式强制尝试
        add(null)
        add(androidx.media3.common.MimeTypes.APPLICATION_M3U8)
        add(androidx.media3.common.MimeTypes.VIDEO_MP4)
        add(androidx.media3.common.MimeTypes.APPLICATION_MPD)
        add(androidx.media3.common.MimeTypes.VIDEO_FLV)
        return items
    }

    private fun startPlayUrl(url: String) {
        lastPlayUrl = url
        when (playerKernel) {
            PlayerKernel.SYSTEM -> playWithVideoView(url)
            else -> playWithExo(url)
        }
    }

    private fun playWithExo(url: String, allowFallback: Boolean = true) {
        val p = player ?: return
        usingVideoView = false
        videoView?.visibility = View.GONE
        playerView.visibility = View.VISIBLE
        playCandidates = buildMediaCandidates(url)
        playCandidateIndex = 0
        progress.visibility = View.VISIBLE
        tvError.visibility = View.GONE
        p.stop()
        p.clearMediaItems()
        var i = 0
        while (i < playCandidates.size) {
            if (playCandidateAt(p, i)) return
            i++
        }
        if (allowFallback) playWithVideoView(url) else {
            progress.visibility = View.GONE
            tvError.visibility = View.VISIBLE
            tvError.text = "播放失败：无法创建播放器源"
        }
    }

    private var lastExoError: String = ""

    private fun playWithVideoView(url: String) {
        val vv = videoView ?: run {
            progress.visibility = View.GONE
            tvError.visibility = View.VISIBLE
            tvError.text = "播放失败：系统播放器不可用\n${lastExoError}\n$url"
            return
        }
        usingVideoView = true
        runCatching { player?.stop(); player?.clearMediaItems() }
        playerView.visibility = View.GONE
        vv.visibility = View.VISIBLE
        progress.visibility = View.VISIBLE
        tvError.visibility = View.GONE
        vv.setOnPreparedListener { progress.visibility = View.GONE; tvError.visibility = View.GONE }
        vv.setOnErrorListener { _, what, extra ->
            progress.visibility = View.GONE
            tvError.visibility = View.VISIBLE
            val shortUrl = if (url.length > 120) url.take(120) + "..." else url
            val dbg = TvApi.lastParseDebug.take(180)
            tvError.text = "播放失败：所有播放器内核均无法播放该地址\nExo: ${lastExoError.ifBlank { "unknown" }}\nVideoView: what=$what extra=$extra\n${if (dbg.isNotBlank()) "Parse:$dbg\n" else ""}$shortUrl"
            true
        }
        vv.setVideoURI(Uri.parse(url))
        vv.start()
    }

    private fun playCandidateAt(p: ExoPlayer, index: Int): Boolean {
        if (index < 0 || index >= playCandidates.size) return false
        return try {
            playCandidateIndex = index
            p.setMediaItem(playCandidates[index])
            p.prepare()
            p.playWhenReady = true
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun tryPlayNextCandidate(p: ExoPlayer, lastError: String): Boolean {
        val recoverable = lastError.contains("PARSING", true) ||
            lastError.contains("UNSUPPORTED", true) ||
            lastError.contains("SOURCE", true) ||
            lastError.contains("RENDERER", true) ||
            lastError.contains("MANIFEST", true) ||
            lastError.contains("MALFORMED", true) ||
            lastError.contains("DECODER", true)
        if (!recoverable) return false
        var next = playCandidateIndex + 1
        while (next < playCandidates.size) {
            progress.visibility = View.VISIBLE
            tvError.visibility = View.GONE
            if (playCandidateAt(p, next)) return true
            next++
        }
        return false
    }

    private fun startSniffing(
        sniffUrl: String,
        headers: Map<String, String>,
        conditions: Map<String, String>,
        exclude: String,
        generation: Int
    ) {
        progress.visibility = View.VISIBLE
        tvError.visibility = View.GONE
        val webView = findViewById<android.webkit.WebView>(R.id.sniff_webview)
        webView.settings.javaScriptEnabled = true
        webView.settings.domStorageEnabled = true
        webView.settings.userAgentString = headers["User-Agent"] ?: headers["user-agent"]
        webView.stopLoading()
        var found = false
        webView.webViewClient = object : android.webkit.WebViewClient() {
            override fun shouldInterceptRequest(view: android.webkit.WebView?, request: android.webkit.WebResourceRequest?): android.webkit.WebResourceResponse? {
                val reqUrl = request?.url?.toString().orEmpty()
                if (reqUrl.isBlank() || found) return super.shouldInterceptRequest(view, request)
                val lower = reqUrl.lowercase()
                val matched = if (conditions.isEmpty()) {
                    lower.contains(".m3u8") || lower.contains(".mp4") || lower.contains(".flv")
                } else {
                    conditions.values.any { v -> v.isNotBlank() && reqUrl.contains(v, ignoreCase = true) }
                }
                val blocked = exclude.isNotBlank() && reqUrl.contains(exclude, ignoreCase = true)
                if (matched && !blocked) {
                    found = true
                    val sniffedHeaders = mutableMapOf<String, String>()
                    val reqHeaders = request?.requestHeaders ?: emptyMap()
                    reqHeaders.forEach { (k, v) ->
                        if (k.equals("user-agent", true) || k.equals("referer", true) || k.equals("origin", true)) sniffedHeaders[k] = v
                    }
                    runOnUiThread {
                        if (generation != playGeneration || isFinishing || isDestroyed) return@runOnUiThread
                        webView.stopLoading()
                        webView.loadUrl("about:blank")
                        if (sniffedHeaders.isNotEmpty()) httpFactory.setDefaultRequestProperties(sniffedHeaders)
                        startPlayUrl(reqUrl)
                        saveHistory(0, 0)
                    }
                }
                return super.shouldInterceptRequest(view, request)
            }
        }
        webView.loadUrl(sniffUrl, headers)
        // 超时兜底
        handler.postDelayed({
            if (!found && generation == playGeneration && !isFinishing && !isDestroyed) {
                webView.stopLoading()
                progress.visibility = View.GONE
                tvError.visibility = View.VISIBLE
                tvError.text = "嗅探失败：未捕获到可播放地址"
            }
        }, 15000)
    }

    private fun playCurrent() {
        val ep = currentEpisode()
        if (ep == null) { tvError.visibility = View.VISIBLE; tvError.text = "没有可播放的剧集"; progress.visibility = View.GONE; return }
        val source = currentSource()
        progress.visibility = View.VISIBLE
        tvError.visibility = View.GONE
        updateTitle()
        val generation = ++playGeneration
        lifecycleScope.launch {
            val resolved = withContext(Dispatchers.IO) {
                runCatching { TvApi.resolvePlayResult(this@PlayerActivity, source, ep.url) }.getOrElse { com.hx7386.video947.api.ResolvedPlay() }
            }
            if (generation != playGeneration || isFinishing || isDestroyed) return@launch
            val playUrl = ApiClient.resolveMediaUrl(this@PlayerActivity, resolved.url)
            val isHttp = playUrl.startsWith("http://", true) || playUrl.startsWith("https://", true)
            val ua = resolved.userAgent.ifBlank { "Mozilla/5.0 (Linux; Android 13; Android TV) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36" }
            val referer = resolved.referer.ifBlank { source?.referer.orEmpty() }
            val headers = mutableMapOf<String, String>(
                "User-Agent" to ua,
                "Accept" to "*/*",
                "Connection" to "keep-alive"
            )
            if (referer.isNotBlank()) headers["Referer"] = referer
            resolved.headers.forEach { (k, v) -> if (k.isNotBlank() && v.isNotBlank()) headers[k] = v.trim() }
            httpFactory.setDefaultRequestProperties(headers)

            if (resolved.sniff && isHttp) {
                startSniffing(playUrl, headers, resolved.conditions, resolved.exclude, generation)
                return@launch
            }

            if (playUrl.isBlank() || !isHttp) {
                progress.visibility = View.GONE
                tvError.visibility = View.VISIBLE
                tvError.text = "播放失败"
                return@launch
            }
            startPlayUrl(playUrl)
            saveHistory(0, 0)
        }
    }

    private fun applyIntroSkip() {
        val p = player ?: return
        val introMs = skipIntro * 1000L
        val d = p.duration
        if (introMs > 0 && d > 0 && introMs < d - 5000) p.seekTo(introMs)
    }

    private fun updateTitle() {
        val ep = currentEpisode()
        tvName.text = listOf(vodName, ep?.name.orEmpty()).filter { it.isNotBlank() }.joinToString(" · ")
    }

    private fun togglePlay() {
        if (usingVideoView) {
            val vv = videoView ?: return
            if (vv.isPlaying) vv.pause() else vv.start()
            updatePlayIcon(); showControls(); return
        }
        val p = player ?: return
        if (p.isPlaying) p.pause() else p.play()
        updatePlayIcon(); showControls()
    }

    private fun updatePlayIcon() {
        val playing = when {
            usingVideoView -> (videoView?.isPlaying == true)
            else -> (player?.isPlaying == true)
        }
        btnPlayPause.setImageResource(if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play)
    }

    private fun cycleSpeed() {
        val options = listOf(0.75f, 1.0f, 1.25f, 1.5f, 2.0f, 3.0f)
        val idx = options.indexOfFirst { kotlin.math.abs(it - speed) < 0.01f }
        speed = options[(idx + 1) % options.size]
        getSharedPreferences("idsfun_tv_player", MODE_PRIVATE).edit().putFloat("playback_speed", speed).apply()
        player?.setPlaybackSpeed(speed)
        updateSpeedLabel(); showControls()
        Toast.makeText(this, "倍速 ${speed}x", Toast.LENGTH_SHORT).show()
    }
    private fun updateSpeedLabel() { btnSpeed.text = "倍速 ${speed}x" }

    private fun adjustIntro() {
        val options = listOf(0, 30, 60, 90, 120)
        val idx = options.indexOf(skipIntro); skipIntro = options[(if (idx < 0) 0 else idx + 1) % options.size]
        getSharedPreferences("idsfun_tv_player", MODE_PRIVATE).edit().putInt("skip_intro", skipIntro).apply()
        updateSkipLabels(); showControls()
    }
    private fun adjustOutro() {
        val options = listOf(0, 30, 60, 90, 120)
        val idx = options.indexOf(skipOutro); skipOutro = options[(if (idx < 0) 0 else idx + 1) % options.size]
        getSharedPreferences("idsfun_tv_player", MODE_PRIVATE).edit().putInt("skip_outro", skipOutro).apply()
        updateSkipLabels(); showControls()
    }
    private fun updateSkipLabels() { btnIntro.text = if (skipIntro > 0) "片头 ${skipIntro}s" else "片头 关"; btnOutro.text = if (skipOutro > 0) "片尾 ${skipOutro}s" else "片尾 关" }

    private fun showMenu() {
        val kernelName = when (playerKernel) {
            PlayerKernel.EXO -> "ExoPlayer"
            PlayerKernel.SYSTEM -> "系统MediaPlayer"
        }
        val options = arrayOf("选集", "播放器内核（当前：$kernelName）")
        android.app.AlertDialog.Builder(this).setTitle("播放器菜单").setItems(options) { _, which ->
            when (which) {
                0 -> showEpisodeMenu()
                1 -> showKernelMenu()
            }
        }.show()
    }

    private fun showEpisodeMenu() {
        val eps = sources.getOrNull(sourceIndex)?.episodes ?: emptyList()
        if (eps.isEmpty()) return

        val density = resources.displayMetrics.density
        fun dp(v: Int): Int = (v * density).toInt()

        val listLayout = android.widget.LinearLayout(this).apply {
            orientation = android.widget.LinearLayout.VERTICAL
            setPadding(dp(12), dp(8), dp(12), dp(8))
        }
        val animators = mutableListOf<android.animation.ObjectAnimator>()
        var dialog: android.app.AlertDialog? = null

        eps.forEachIndexed { i, e ->
            val selected = i == episodeIndex
            val row = android.widget.LinearLayout(this).apply {
                orientation = android.widget.LinearLayout.HORIZONTAL
                gravity = android.view.Gravity.CENTER_VERTICAL
                minimumHeight = dp(48)
                setPadding(dp(16), dp(10), dp(16), dp(10))
                isFocusable = true
                isFocusableInTouchMode = true
                isSelected = selected
                setBackgroundResource(R.drawable.tv_focus_bg)
                alpha = if (selected) 1f else 0.88f
            }

            if (selected) {
                val wave = android.widget.LinearLayout(this).apply {
                    orientation = android.widget.LinearLayout.HORIZONTAL
                    gravity = android.view.Gravity.BOTTOM or android.view.Gravity.CENTER_HORIZONTAL
                    layoutParams = android.widget.LinearLayout.LayoutParams(dp(16), dp(16)).also { it.marginEnd = dp(8) }
                }
                fun bar(delay: Long): View {
                    val v = View(this).apply {
                        layoutParams = android.widget.LinearLayout.LayoutParams(dp(3), dp(14)).also { it.marginEnd = dp(2) }
                        setBackgroundColor(resources.getColor(R.color.tv_text, null))
                        pivotY = dp(14).toFloat()
                        scaleY = 0.35f
                    }
                    val anim = android.animation.ObjectAnimator.ofFloat(v, "scaleY", 0.35f, 1f).apply {
                        duration = 700
                        startDelay = delay
                        repeatCount = android.animation.ValueAnimator.INFINITE
                        repeatMode = android.animation.ValueAnimator.REVERSE
                        interpolator = android.view.animation.AccelerateDecelerateInterpolator()
                    }
                    anim.start()
                    animators.add(anim)
                    return v
                }
                wave.addView(bar(0)); wave.addView(bar(180)); wave.addView(bar(360))
                row.addView(wave)
            }

            val tv = TextView(this).apply {
                text = e.name
                textSize = 16f
                setTextColor(resources.getColor(R.color.tv_text, null))
            }
            row.addView(tv)
            row.setOnClickListener {
                episodeIndex = i
                playCurrent()
                dialog?.dismiss()
            }
            row.setOnFocusChangeListener { v, hasFocus ->
                v.alpha = if (hasFocus || v.isSelected) 1f else 0.88f
            }
            val lp = android.widget.LinearLayout.LayoutParams(
                android.widget.LinearLayout.LayoutParams.MATCH_PARENT,
                android.widget.LinearLayout.LayoutParams.WRAP_CONTENT
            ).also { it.bottomMargin = dp(8) }
            listLayout.addView(row, lp)
        }

        val scroll = android.widget.ScrollView(this).apply { addView(listLayout) }
        dialog = android.app.AlertDialog.Builder(this)
            .setTitle("选集")
            .setView(scroll)
            .setNegativeButton("关闭", null)
            .create()
        dialog.setOnDismissListener { animators.forEach { it.cancel() } }
        dialog.show()
        // TV 场景下自动聚焦当前选集，便于遥控器直接上下切换
        val focusIndex = episodeIndex.coerceIn(0, (listLayout.childCount - 1).coerceAtLeast(0))
        listLayout.getChildAt(focusIndex)?.post { listLayout.getChildAt(focusIndex)?.requestFocus() }
    }

    private fun showKernelMenu() {
        val names = arrayOf("ExoPlayer 内核", "系统 MediaPlayer 内核")
        android.app.AlertDialog.Builder(this).setTitle("选择播放器内核").setItems(names) { _, which ->
            playerKernel = if (which == 1) PlayerKernel.SYSTEM else PlayerKernel.EXO
            getSharedPreferences("idsfun_tv_player", MODE_PRIVATE).edit().putString("player_kernel", playerKernel.name).apply()
            Toast.makeText(this, "已切换内核，重新播放", Toast.LENGTH_SHORT).show()
            playCurrent()
        }.show()
    }

    private fun nextEpisode(auto: Boolean) {
        val eps = sources.getOrNull(sourceIndex)?.episodes ?: return
        if (episodeIndex + 1 < eps.size) { episodeIndex++; playCurrent() } else if (auto) Toast.makeText(this, "已是最后一集", Toast.LENGTH_SHORT).show()
    }
    private fun prevEpisode() { if (episodeIndex > 0) { episodeIndex--; playCurrent() } else Toast.makeText(this, "已是第一集", Toast.LENGTH_SHORT).show() }

    private fun updateClock() { tvClock.text = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date()) }
    private fun updateProgress() {
        val p = player ?: return
        val d = p.duration.coerceAtLeast(0)
        val pos = p.currentPosition.coerceAtLeast(0)
        if (!dragging && d > 0) {
            seekBar.progress = (pos * 1000L / d).toInt()
            tvCurrent.text = fmt(pos); tvTotal.text = fmt(d)
            maybeSkipOutro(pos, d)
        }
        if (p.isPlaying) saveHistory(pos.toInt(), d.toInt())
    }
    private fun maybeSkipOutro(pos: Long, d: Long) {
        val outroMs = skipOutro * 1000L
        if (outroMs <= 0 || d <= 0) return
        if (d - pos in 1501 until outroMs) nextEpisode(true)
    }

    private fun fmt(ms: Long): String {
        val total = (ms / 1000).coerceAtLeast(0)
        val h = total / 3600; val m = (total % 3600) / 60; val s = total % 60
        return if (h > 0) String.format(Locale.getDefault(), "%d:%02d:%02d", h, m, s) else String.format(Locale.getDefault(), "%02d:%02d", m, s)
    }

    private fun setControlsVisible(visible: Boolean) {
        topBar.visibility = if (visible) View.VISIBLE else View.GONE
        bottomBar.visibility = if (visible) View.VISIBLE else View.GONE
        if (visible) { handler.removeCallbacks(hideRunnable); handler.postDelayed(hideRunnable, 5000); btnPlayPause.requestFocus() }
    }
    private fun showControls() { setControlsVisible(true) }

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        if (::gestureDetector.isInitialized) {
            val inControls = isInView(topBar, ev) || isInView(bottomBar, ev)
            if (!inControls) gestureDetector.onTouchEvent(ev)
        }
        return super.dispatchTouchEvent(ev)
    }

    private fun isInView(view: View, ev: MotionEvent): Boolean {
        if (view.visibility != View.VISIBLE) return false
        val loc = IntArray(2)
        view.getLocationOnScreen(loc)
        val x = ev.rawX.toInt()
        val y = ev.rawY.toInt()
        return x >= loc[0] && x <= loc[0] + view.width && y >= loc[1] && y <= loc[1] + view.height
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        when (keyCode) {
            KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER -> { if (topBar.visibility != View.VISIBLE) { showControls(); return true } }
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE -> { togglePlay(); showControls(); return true }
            KeyEvent.KEYCODE_DPAD_LEFT -> { if (topBar.visibility != View.VISIBLE) { player?.let { it.seekTo((it.currentPosition - 10000).coerceAtLeast(0)) }; showControls(); return true } }
            KeyEvent.KEYCODE_DPAD_RIGHT -> { if (topBar.visibility != View.VISIBLE) { player?.let { val d = it.duration; if (d > 0) it.seekTo((it.currentPosition + 10000).coerceAtMost(d)) }; showControls(); return true } }
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN -> { if (topBar.visibility != View.VISIBLE) { showControls(); return true } }
            KeyEvent.KEYCODE_MEDIA_NEXT, KeyEvent.KEYCODE_PAGE_DOWN -> { nextEpisode(false); return true }
            KeyEvent.KEYCODE_MEDIA_PREVIOUS, KeyEvent.KEYCODE_PAGE_UP -> { prevEpisode(); return true }
            KeyEvent.KEYCODE_MENU -> { showMenu(); return true }
            KeyEvent.KEYCODE_BACK -> { if (topBar.visibility == View.VISIBLE) { setControlsVisible(false); return true } }
        }
        return super.onKeyDown(keyCode, event)
    }

    private fun saveHistory(pos: Int, dur: Int) {
        if (vodId <= 0) return
        val ep = currentEpisode()?.name.orEmpty()
        lifecycleScope.launch(Dispatchers.IO) {
            runCatching { TvApi.addHistory(this@PlayerActivity, vodId, episodeIndex, (pos / 1000).toLong(), (dur / 1000).toLong(), ep) }
        }
    }

    override fun onPause() { super.onPause(); player?.pause() }
    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        playerView.player = null
        player?.release(); player = null
        runCatching { videoView?.stopPlayback() }
        runCatching {
            val w = findViewById<android.webkit.WebView>(R.id.sniff_webview)
            w.stopLoading(); w.loadUrl("about:blank"); w.destroy()
        }
        super.onDestroy()
    }
}
