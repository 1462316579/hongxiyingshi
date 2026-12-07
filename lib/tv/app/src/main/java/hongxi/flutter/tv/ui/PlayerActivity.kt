package hongxi.flutter.tv.ui

import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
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
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.PlaySource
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
    private var usingIjk = false
    private var usingCyber = false
    private var cyberVideoView: com.baidu.cyberplayer.core.BVideoView? = null
    private enum class PlayerKernel { EXO, IJK, CYBER, ALIYUN, SYSTEM }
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
    private val tick = object : Runnable {
        override fun run() {
            updateClock(); updateProgress()
            handler.postDelayed(this, 1000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_player)
        playerView = findViewById(R.id.player_view)
        videoView = findViewById(R.id.video_view)
        ijkVideoView = findViewById(R.id.ijk_video_view)
        cyberVideoView = findViewById(R.id.cyber_video_view)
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
                sources = listOf(PlaySource(source = "direct", show = "默认线路", episodes = listOf(hongxi.flutter.tv.data.PlayEpisode(name = epName, url = directUrl))))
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
                // 自动回退：Exo -> Ijk -> 系统
                if (lastPlayUrl.startsWith("http")) {
                    when {
                        !usingIjk && !usingVideoView -> { playWithIjk(lastPlayUrl); return }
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
            PlayerKernel.EXO -> playWithExo(url)
            PlayerKernel.IJK -> playWithIjk(url)
            PlayerKernel.CYBER -> playWithCyber(url)
            PlayerKernel.ALIYUN -> playWithAliyun(url)
            PlayerKernel.SYSTEM -> playWithVideoView(url)
        }
    }

    private fun playWithExo(url: String) {
        val p = player ?: return
        usingVideoView = false
        usingIjk = false
        usingCyber = false
        videoView?.visibility = View.GONE
        ijkVideoView?.visibility = View.GONE
        cyberVideoView?.visibility = View.GONE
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
        // Exo 内核失败自动回退 Ijk 内核
        playWithIjk(url)
    }

    private fun playWithCyber(url: String) {
        val vv = cyberVideoView ?: run { playWithAliyun(url); return }
        usingCyber = true; usingIjk = false; usingVideoView = false
        runCatching { player?.stop(); player?.clearMediaItems() }
        runCatching { videoView?.stopPlayback() }
        runCatching { ijkVideoView?.stopPlayback() }
        playerView.visibility = View.GONE
        videoView?.visibility = View.GONE
        ijkVideoView?.visibility = View.GONE
        vv.visibility = View.VISIBLE
        progress.visibility = View.VISIBLE
        tvError.visibility = View.GONE
        try {
            vv.stopPlayback()
            vv.setVideoPath(url)
            vv.setOnPreparedListener { progress.visibility = View.GONE; tvError.visibility = View.GONE }
            vv.setOnErrorListener { _, _, _ ->
                if (usingCyber) { usingCyber = false; playWithAliyun(url); true } else false
            }
            vv.start()
        } catch (_: Throwable) {
            usingCyber = false
            playWithAliyun(url)
        }
    }

    private fun playWithAliyun(url: String) {
        // AliyunPlayer SDK 已打包接入；当前播放器UI使用 Exo/Ijk/Cyber/系统内核自动回退。
        playWithVideoView(url)
    }

    private fun playWithIjk(url: String) {
        val ijk = ijkVideoView ?: run {
            playWithExo(url)
            return
        }
        usingIjk = true
        usingVideoView = false
        usingCyber = false
        runCatching { player?.stop(); player?.clearMediaItems() }
        runCatching { videoView?.stopPlayback() }
        runCatching { cyberVideoView?.stopPlayback() }
        playerView.visibility = View.GONE
        videoView?.visibility = View.GONE
        cyberVideoView?.visibility = View.GONE
        ijk.visibility = View.VISIBLE
        progress.visibility = View.VISIBLE
        tvError.visibility = View.GONE
        try {
            ijk.stopPlayback()
            ijk.setVideoPath(url)
            ijk.setOnPreparedListener { progress.visibility = View.GONE; tvError.visibility = View.GONE }
            ijk.setOnErrorListener { _, _, _ ->
                if (lastPlayUrl.startsWith("http") && usingIjk) {
                    usingIjk = false
                    playWithExo(url)
                    true
                } else false
            }
            ijk.start()
        } catch (_: Throwable) {
            usingIjk = false
            playWithExo(url)
        }
    }

    private fun playWithVideoView(url: String) {
        val vv = videoView ?: run {
            progress.visibility = View.GONE
            tvError.visibility = View.VISIBLE
            tvError.text = "播放失败：系统播放器不可用"
            return
        }
        usingVideoView = true
        usingIjk = false
        usingCyber = false
        runCatching { player?.stop(); player?.clearMediaItems() }
        runCatching { ijkVideoView?.stopPlayback() }
        runCatching { cyberVideoView?.stopPlayback() }
        playerView.visibility = View.GONE
        ijkVideoView?.visibility = View.GONE
        cyberVideoView?.visibility = View.GONE
        vv.visibility = View.VISIBLE
        progress.visibility = View.VISIBLE
        tvError.visibility = View.GONE
        vv.setOnPreparedListener { progress.visibility = View.GONE; tvError.visibility = View.GONE }
        vv.setOnErrorListener { _, _, _ ->
            progress.visibility = View.GONE
            tvError.visibility = View.VISIBLE
            tvError.text = "播放失败：所有播放器内核均无法播放该地址"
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

    private fun playCurrent() {
        val ep = currentEpisode()
        if (ep == null) { tvError.visibility = View.VISIBLE; tvError.text = "没有可播放的剧集"; progress.visibility = View.GONE; return }
        val source = currentSource()
        progress.visibility = View.VISIBLE
        tvError.visibility = View.GONE
        updateTitle()
        val generation = ++playGeneration
        lifecycleScope.launch {
            // 与移动端一致：非直链先调用后端 /v1/parse，再交给播放器。
            val resolved = withContext(Dispatchers.IO) {
                runCatching { TvApi.resolvePlay(this@PlayerActivity, source, ep.url) }.getOrElse { "" }
            }
            if (generation != playGeneration || isFinishing || isDestroyed) return@launch
            val url = ApiClient.resolveMediaUrl(this@PlayerActivity, resolved)
            val isHttp = url.startsWith("http://", true) || url.startsWith("https://", true)
            if (url.isBlank() || !isHttp) {
                progress.visibility = View.GONE
                tvError.visibility = View.VISIBLE
                tvError.text = "解析失败：未获取到可播放地址"
                return@launch
            }
            val referer = source?.referer.orEmpty()
            val headers = mutableMapOf<String, String>(
                "User-Agent" to "Mozilla/5.0 (Linux; Android 13; Android TV) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
                "Accept" to "*/*",
                "Connection" to "keep-alive"
            )
            if (referer.isNotBlank()) headers["Referer"] = referer
            httpFactory.setDefaultRequestProperties(headers)
            startPlayUrl(url)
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
        if (usingIjk) {
            val ijk = ijkVideoView ?: return
            if (ijk.isPlaying) ijk.pause() else ijk.start()
            updatePlayIcon(); showControls(); return
        }
        if (usingCyber) {
            val cv = cyberVideoView ?: return
            if (cv.isPlaying) cv.pause() else cv.start()
            updatePlayIcon(); showControls(); return
        }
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
            usingIjk -> (ijkVideoView?.isPlaying == true)
            usingCyber -> (cyberVideoView?.isPlaying == true)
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
            PlayerKernel.IJK -> "IjkPlayer"
            PlayerKernel.CYBER -> "CyberPlayer"
            PlayerKernel.ALIYUN -> "AliyunPlayer"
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
        val names = eps.mapIndexed { i, e -> if (i == episodeIndex) "▶ ${e.name}" else e.name }.toTypedArray()
        android.app.AlertDialog.Builder(this).setTitle("选集").setItems(names) { _, which -> episodeIndex = which; playCurrent() }.show()
    }

    private fun showKernelMenu() {
        val names = arrayOf("ExoPlayer 内核", "IjkPlayer 内核", "CyberPlayer 内核", "AliyunPlayer 内核", "系统 MediaPlayer 内核")
        android.app.AlertDialog.Builder(this).setTitle("选择播放器内核").setItems(names) { _, which ->
            playerKernel = when (which) {
                1 -> PlayerKernel.IJK
                2 -> PlayerKernel.CYBER
                3 -> PlayerKernel.ALIYUN
                4 -> PlayerKernel.SYSTEM
                else -> PlayerKernel.EXO
            }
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
        runCatching { ijkVideoView?.stopPlayback(); ijkVideoView?.release(true) }
        runCatching { cyberVideoView?.stopPlayback() }
        super.onDestroy()
    }
}
