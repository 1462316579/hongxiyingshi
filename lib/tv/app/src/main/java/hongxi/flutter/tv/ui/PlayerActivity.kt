package hongxi.flutter.tv.ui

import android.content.Context
import android.content.SharedPreferences
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.AttributeSet
import android.view.Gravity
import android.view.KeyEvent
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.ImageButton
import android.widget.ListView
import android.widget.PopupWindow
import android.widget.ProgressBar
import android.widget.SeekBar
import android.widget.TextView
import android.widget.Toast
import android.widget.VideoView
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.PlayEpisode
import hongxi.flutter.tv.data.PlaySource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors

class PlayerActivity : FragmentActivity() {
    private var player: MediaPlayer? = null
    private lateinit var playerView: CompatibleVideoView
    private lateinit var progress: ProgressBar
    private lateinit var tvError: TextView
    private lateinit var tvProgressTime: TextView
    private lateinit var tvName: TextView
    private lateinit var tvClock: TextView
    private lateinit var tvCurrentTime: TextView
    private lateinit var tvTotalTime: TextView
    private lateinit var btnPlayPause: ImageButton
    private lateinit var seekBar: SeekBar
    private lateinit var btnSpeed: TextView
    private lateinit var btnIntro: TextView
    private lateinit var btnOutro: TextView
    private lateinit var controller: PopupWindow
    private lateinit var timeController: PopupWindow
    private lateinit var menuPopup: PopupWindow
    private lateinit var menuList: ListView

    private var vodId = 0
    private var vodName = ""
    private var sourceIndex = 0
    private var episodeIndex = 0
    private var episodes: List<PlayEpisode> = emptyList()
    private var sources: List<PlaySource> = emptyList()
    private var selectedQuality = 0
    private var speed = 1.0f
    private var loadJob: Job? = null
    private var activeEpisodeIndex = 0
    private var activeSource = ""
    private var historyResumePending = false
    private var lastHistory: HistoryProgress? = null
    private var lastHistorySyncAt = 0L
    private var serverResumeMs: Long? = null
    private var skipIntro = 90
    private var skipOutro = 60
    private var introSkipped = false
    private var outroSkipped = false
    private var introBoundaryMs = 0L
    private var outroBoundaryMs = 0L
    private var outroStartMs = 0L
    private var aspectMode = CompatibleVideoView.ASPECT_FIT
    private var decodeMode = 1
    private var playPreference = 0
    private var kernelMode = 0
    private var userDraggingSeek = false
    private var pendingResumeMs: Long = -1L
    private var pendingQualitySeekMs: Long = -1L
    private var resumeHandledForMedia = false
    private var resumePromptShowing = false
    private var restartFromBeginning = false
    private var menuSection = MENU_ROOT
    private var rootMenuItems: List<Pair<String, Int>> = emptyList()

    private lateinit var prefs: SharedPreferences
    private lateinit var audioManager: AudioManager
    private val uiHandler = Handler(Looper.getMainLooper())
    private val controlsRunnable = Runnable { hideControls() }
    private val resumeHideRunnable = Runnable { dismissResumePrompt(accept = false) }
    private val timeRunnable = object : Runnable {
        override fun run() {
            updateTime()
            if (playerView.isPlaying) saveHistory(periodic = true)
            uiHandler.postDelayed(this, 500)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_player)
        prefs = getSharedPreferences("idsfun_tv_player", MODE_PRIVATE)
        speed = prefs.getFloat("playback_speed", 1.0f)
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        skipIntro = prefs.getInt("skip_intro", 90)
        skipOutro = prefs.getInt("skip_outro", 60)
        aspectMode = prefs.getInt("aspect_mode", CompatibleVideoView.ASPECT_FIT)
        decodeMode = prefs.getInt("decode_mode", 1)
        playPreference = prefs.getInt("play_preference", 0)
        kernelMode = prefs.getInt("player_kernel", 0)

        vodId = intent.getIntExtra("vod_id", 0)
        vodName = intent.getStringExtra("vod_name").orEmpty()
        introBoundaryMs = prefs.getLong("intro_boundary_$vodId", 0L)
        outroBoundaryMs = prefs.getLong("outro_boundary_$vodId", 0L)
        outroStartMs = prefs.getLong("outro_start_$vodId", 0L)
        sourceIndex = intent.getIntExtra("source_index", 0)
        episodeIndex = intent.getIntExtra("episode_index", 0)
        activeEpisodeIndex = episodeIndex
        activeSource = intent.getStringExtra("source_key").orEmpty()
        historyResumePending = intent.getBooleanExtra("history_resuming", false)
        bindPlayerViews()
        createControllerPopups()
        createMenuPopup()
        initPlayer()
        updateTitle(intent.getStringExtra("episode_name").orEmpty())
        if (intent.hasExtra("history_progress")) {
            serverResumeMs = intent.getLongExtra("history_progress", 0L) * 1000L
        }
        loadDetailThenPlay(intent.getStringExtra("episode_url").orEmpty())
    }

    private fun bindPlayerViews() {
        playerView = findViewById(R.id.i_video_view)
        progress = findViewById(R.id.progressBar)
        tvError = findViewById(R.id.tvError)
        tvProgressTime = findViewById(R.id.tv_progress_time)
        progress.visibility = View.GONE
        tvError.setOnClickListener {
            tvError.visibility = View.GONE
            progress.visibility = View.VISIBLE
            playerView.resume()
        }
    }

    private fun createControllerPopups() {
        val controlView = layoutInflater.inflate(R.layout.mv_media_controler, null)
        val timeControlView = layoutInflater.inflate(R.layout.mv_media_time_controler, null)
        controller = PopupWindow(controlView)
        timeController = PopupWindow(timeControlView)

        tvName = timeControlView.findViewById(R.id.tv_mv_name)
        tvClock = timeControlView.findViewById(R.id.tv_time)
        tvCurrentTime = controlView.findViewById(R.id.tv_currentTime)
        tvTotalTime = controlView.findViewById(R.id.tv_totalTime)
        btnPlayPause = controlView.findViewById(R.id.ib_playStatus)
        seekBar = controlView.findViewById(R.id.seekbar)
        btnPlayPause.visibility = View.VISIBLE
        btnPlayPause.layoutParams = btnPlayPause.layoutParams.apply {
            width = resources.getDimensionPixelSize(R.dimen.sm_72)
            height = resources.getDimensionPixelSize(R.dimen.sm_72)
        }

        btnSpeed = controlView.findViewById(R.id.btn_speed)
        btnIntro = controlView.findViewById(R.id.btn_intro)
        btnOutro = controlView.findViewById(R.id.btn_outro)
        controlView.findViewById<View>(R.id.btn_next).setOnClickListener { nextEpisode() }
        controlView.findViewById<View>(R.id.btn_prev).setOnClickListener { prevEpisode() }
        controlView.findViewById<View>(R.id.btn_refresh).setOnClickListener { refreshCurrentEpisode() }
        controlView.findViewById<View>(R.id.btn_refresh).setOnLongClickListener {
            replayCurrentEpisode()
            true
        }
        btnSpeed.setOnClickListener { cycleSpeed() }
        btnIntro.setOnClickListener { setIntroBoundary() }
        btnOutro.setOnClickListener { setOutroBoundary() }
        updateSpeedLabel()
        updateSkipLabels()

        btnPlayPause.setOnClickListener { togglePlay() }
        btnPlayPause.setOnLongClickListener {
            replayCurrentEpisode()
            true
        }
        controlView.findViewById<View>(R.id.tv_menu).setOnClickListener { openMenu() }
        seekBar.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(sb: SeekBar?, value: Int, fromUser: Boolean) {
                if (fromUser) tvCurrentTime.text = fmt(value * 1000L)
            }

            override fun onStartTrackingTouch(sb: SeekBar?) {
                userDraggingSeek = true
                showControls()
            }

            override fun onStopTrackingTouch(sb: SeekBar?) {
                seekTo((sb?.progress ?: 0) * 1000L)
                userDraggingSeek = false
                showControls()
            }
        })
    }

    private fun createMenuPopup() {
        val menuView = layoutInflater.inflate(R.layout.mv_controler_menu, null)
        menuList = menuView.findViewById(R.id.media_controler_menu)
        menuList.choiceMode = ListView.CHOICE_MODE_SINGLE
        menuPopup = PopupWindow(
            menuView,
            resources.getDimensionPixelSize(R.dimen.sm_350),
            ViewGroup.LayoutParams.MATCH_PARENT,
            true
        )
        menuPopup.isOutsideTouchable = true
        menuPopup.animationStyle = R.style.AnimationMenu
        menuList.setOnItemClickListener { _, _, position, _ -> onMenuItemClick(position) }
        menuList.setOnKeyListener { _, keyCode, event ->
            if (event.action != KeyEvent.ACTION_DOWN) {
                return@setOnKeyListener false
            }
            when (keyCode) {
                KeyEvent.KEYCODE_MENU -> {
                    if (resumePromptShowing) dismissResumePrompt(accept = false) else {
                        hideMenu()
                        showControls()
                    }
                    true
                }
                KeyEvent.KEYCODE_BACK -> {
                    when {
                        resumePromptShowing -> dismissResumePrompt(accept = false)
                        menuSection != MENU_ROOT -> showRootMenu()
                        else -> {
                            hideMenu()
                            showControls()
                        }
                    }
                    true
                }
                else -> false
            }
        }
    }

    private fun initPlayer() {
        playerView.aspectMode = aspectMode
        playerView.setOnPreparedListener { mediaPlayer ->
            player = mediaPlayer
            activeEpisodeIndex = episodeIndex
            activeSource = sources.getOrNull(sourceIndex)?.source
                ?: intent.getStringExtra("source_key").orEmpty()
            playerView.setVideoSize(mediaPlayer.videoWidth, mediaPlayer.videoHeight)
            mediaPlayer.setOnInfoListener { _, what, _ ->
                when (what) {
                    MediaPlayer.MEDIA_INFO_BUFFERING_START -> progress.visibility = View.VISIBLE
                    MediaPlayer.MEDIA_INFO_BUFFERING_END -> progress.visibility = View.GONE
                }
                false
            }
            progress.visibility = View.GONE
            applyPlaybackSpeed()
            when {
                pendingQualitySeekMs >= 0 -> {
                    seekTo(pendingQualitySeekMs)
                    pendingQualitySeekMs = -1L
                    resumeHandledForMedia = true
                }
                !resumeHandledForMedia -> {
                    resumeHandledForMedia = true
                    if (restartFromBeginning) {
                        restartFromBeginning = false
                        clearLocalResume()
                    } else {
                        offerResumeIfNeeded()
                    }
                }
            }
            if (!resumePromptShowing) maybeSkip()
            playerView.start()
            if (resumePromptShowing) playerView.pause()
            updatePlayPauseButton()
        }
        playerView.setOnCompletionListener { nextEpisode() }
        playerView.setOnErrorListener { _, what, extra ->
            player = null
            progress.visibility = View.GONE
            tvError.visibility = View.VISIBLE
            tvError.text = "播放失败: $what / $extra\n按确认键重试"
            tvError.requestFocus()
            true
        }
    }

    private fun loadDetailThenPlay(rawUrl: String) {
        if (rawUrl.isNotBlank()) playByUrl(rawUrl, intent.getStringExtra("episode_name").orEmpty())
        val serializedSources = intent.getStringExtra("play_sources")
        if (!serializedSources.isNullOrBlank()) {
            sources = runCatching {
                ApiClient.gson.fromJson(serializedSources, Array<PlaySource>::class.java).toList()
            }.getOrDefault(emptyList())
            if (sources.isNotEmpty()) {
                sourceIndex = sourceIndex.coerceIn(0, sources.lastIndex)
                selectedQuality = sourceIndex
                episodes = sources[sourceIndex].episodes
                episodeIndex = episodeIndex.coerceIn(0, (episodes.size - 1).coerceAtLeast(0))
                activeSource = sources[sourceIndex].source
                updateTitle()
            }
            return
        }
        if (vodId <= 0) return
        lifecycleScope.launch {
            val detail = withContext(Dispatchers.IO) {
                runCatching { TvApi.detail(this@PlayerActivity, vodId) }.getOrNull()
            } ?: return@launch
            // 详情里的 play_list 每条是一个播放线路，也就是播放器里的「清晰度」。
            sources = detail.play_list ?: emptyList()
            if (sources.isNotEmpty()) {
                sourceIndex = sourceIndex.coerceIn(0, sources.lastIndex)
                selectedQuality = sourceIndex
                episodes = sources[sourceIndex].episodes
                episodeIndex = episodeIndex.coerceIn(0, (episodes.size - 1).coerceAtLeast(0))
            }
            updateTitle()
        }
    }

    private fun lineLabel(source: PlaySource, index: Int): String {
        val label = source.show.ifBlank { source.player.ifBlank { source.source } }
        return label.ifBlank { "线路${index + 1}" }
    }

    private fun playEpisode(ep: PlayEpisode) {
        serverResumeMs = null
        historyResumePending = false
        introBoundaryMs = prefs.getLong("intro_boundary_$vodId", 0L)
        outroBoundaryMs = prefs.getLong("outro_boundary_$vodId", 0L)
        outroStartMs = prefs.getLong("outro_start_$vodId", 0L)
        updateTitle(ep.name)
        playByUrl(ep.url, ep.name)
    }

    private fun updateTitle(episodeName: String? = null) {
        val ep = episodes.getOrNull(episodeIndex)
        val name = episodeName ?: ep?.name.orEmpty()
        tvName.text = if (name.isBlank()) vodName else "$vodName - $name"
    }

    private fun playByUrl(rawUrl: String, epName: String) {
        if (rawUrl.isBlank()) return
        loadJob?.cancel()
        player = null
        playerView.stopPlayback()
        progress.visibility = View.VISIBLE
        tvError.visibility = View.GONE
        if (pendingQualitySeekMs < 0) pendingResumeMs = -1L
        resumeHandledForMedia = false
        resumePromptShowing = false
        hideMenu()
        loadJob = lifecycleScope.launch {
            val finalUrl = withContext(Dispatchers.IO) {
                runCatching { TvApi.resolvePlay(this@PlayerActivity, rawUrl) }.getOrDefault(rawUrl)
            }
            playerView.setVideoURI(Uri.parse(finalUrl))
            playerView.start()
            if (epName.isNotBlank()) updateTitle(epName)
            showControls()
        }
    }

    private fun nextEpisode() {
        if (episodeIndex + 1 >= episodes.size) {
            showControls()
            return
        }
        saveHistory()
        episodeIndex++
        introSkipped = false
        outroSkipped = false
        episodes.getOrNull(episodeIndex)?.let { playEpisode(it) }
    }

    private fun refreshCurrentEpisode() {
        val episode = episodes.getOrNull(episodeIndex)
            ?: intent.getStringExtra("episode_url")?.takeIf { it.isNotBlank() }?.let {
                PlayEpisode(intent.getStringExtra("episode_name").orEmpty(), it)
            }
            ?: return
        playEpisode(episode)
    }

    private fun replayCurrentEpisode() {
        restartFromBeginning = true
        pendingResumeMs = -1L
        serverResumeMs = null
        historyResumePending = false
        clearLocalResume()
        refreshCurrentEpisode()
    }

    private fun cycleSpeed() {
        val currentIndex = SPEEDS.indexOf(speed).coerceAtLeast(0)
        speed = SPEEDS[(currentIndex + 1) % SPEEDS.size]
        prefs.edit().putFloat("playback_speed", speed).apply()
        applyPlaybackSpeed()
        updateSpeedLabel()
        showControls()
    }

    private fun updateSpeedLabel() {
        if (::btnSpeed.isInitialized) btnSpeed.text = String.format(Locale.US, "%.2f", speed)
    }

    private fun updateSkipLabels() {
        if (::btnIntro.isInitialized) btnIntro.text = "片头${if (introBoundaryMs > 0L) " ✓" else ""}"
        if (::btnOutro.isInitialized) btnOutro.text = "片尾${if (outroStartMs > 0L) " ✓" else ""}"
    }

    private fun setIntroBoundary() {
        val position = playerView.currentPosition.toLong().coerceAtLeast(0L)
        if (position <= 0L) {
            Toast.makeText(this, "请播放到片头结束位置后再点击", Toast.LENGTH_SHORT).show()
            return
        }
        if (!playerView.isPlaying) {
            Toast.makeText(this, "请在播放时设置片头位置", Toast.LENGTH_SHORT).show()
            return
        }
        introBoundaryMs = position
        prefs.edit().putLong("intro_boundary_$vodId", position).apply()
        updateSkipLabels()
        introSkipped = true
        Toast.makeText(this, "片头跳过位置已设为 ${fmt(position)}", Toast.LENGTH_SHORT).show()
        showControls()
    }

    private fun setOutroBoundary() {
        val duration = player?.duration?.toLong()?.coerceAtLeast(0L) ?: 0L
        val position = playerView.currentPosition.toLong().coerceAtLeast(0L)
        if (duration <= 0L || position <= 0L || position >= duration) {
            Toast.makeText(this, "请播放到片尾开始位置后再点击", Toast.LENGTH_SHORT).show()
            return
        }
        if (!playerView.isPlaying) {
            Toast.makeText(this, "请在播放时设置片尾位置", Toast.LENGTH_SHORT).show()
            return
        }
        outroBoundaryMs = duration - position
        outroStartMs = position
        prefs.edit().putLong("outro_boundary_$vodId", outroBoundaryMs)
            .putLong("outro_start_$vodId", outroStartMs).apply()
        updateSkipLabels()
        outroSkipped = false
        Toast.makeText(this, "片尾开始位置已设为 ${fmt(position)}", Toast.LENGTH_SHORT).show()
        showControls()
    }

    private fun prevEpisode() {
        if (episodeIndex <= 0) return
        saveHistory()
        episodeIndex--
        introSkipped = false
        outroSkipped = false
        episodes.getOrNull(episodeIndex)?.let { playEpisode(it) }
    }

    private fun togglePlay() {
        val p = player ?: return
        if (p.isPlaying) p.pause() else playerView.start()
        updatePlayPauseButton()
        showControls()
    }

    private fun updatePlayPauseButton() {
        btnPlayPause.setImageResource(
            if (player?.isPlaying == true) R.drawable.media_pause else R.drawable.media_playstatus
        )
    }

    private fun updateTime() {
        tvClock.text = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date())
        val p = player ?: return
        val pos = playerView.currentPosition.toLong().coerceAtLeast(0L)
        val dur = p.duration.toLong().coerceAtLeast(0L)
        introBoundaryMs = prefs.getLong("intro_boundary_$vodId", introBoundaryMs)
        outroBoundaryMs = prefs.getLong("outro_boundary_$vodId", outroBoundaryMs)
        outroStartMs = prefs.getLong("outro_start_$vodId", outroStartMs)
        if (!userDraggingSeek) {
            tvCurrentTime.text = fmt(pos)
            tvTotalTime.text = fmt(dur)
            seekBar.max = (dur / 1000L).coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
            seekBar.progress = (pos / 1000L).coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
        }
        updatePlayPauseButton()
        maybeSkip()
        if (pos > 0 && pos % 5000 < 1100) saveLocalResume(pos / 1000)
    }

    private fun maybeSkip() {
        if (resumePromptShowing) return
        val p = player ?: return
        val pos = playerView.currentPosition.toLong()
        val dur = p.duration.toLong()
        if (introBoundaryMs > 0L && !introSkipped && pos in 1..introBoundaryMs && introBoundaryMs < dur) {
            introSkipped = true
            seekTo(introBoundaryMs)
            return
        }
        if (!introSkipped && skipIntro > 0 && pos in 1000..((skipIntro + 5) * 1000L)) {
            introSkipped = true
            seekTo(skipIntro * 1000L)
        }
        val outroStart = outroStartMs.takeIf { it > 0L }
            ?: if (outroBoundaryMs > 0L) dur - outroBoundaryMs else dur - skipOutro * 1000L
        if (!outroSkipped && (outroStartMs > 0L || outroBoundaryMs > 0L || skipOutro > 0) && dur > 0 && pos > 0 && pos >= outroStart) {
            outroSkipped = true
            nextEpisode()
        }
    }

    private fun localResumeKey() = "resume_${vodId}_$episodeIndex"

    private fun saveLocalResume(posSec: Long) {
        if (vodId <= 0) return
        prefs.edit().putLong(localResumeKey(), posSec).apply()
    }

    private fun loadLocalResume(): Long = prefs.getLong(localResumeKey(), 0L)

    private fun clearLocalResume() {
        prefs.edit().remove(localResumeKey()).apply()
    }

    private fun offerResumeIfNeeded() {
        val saved = serverResumeMs
        serverResumeMs = null
        val last = saved ?: loadLocalResume() * 1000L
        val wasRestoringHistory = historyResumePending
        historyResumePending = false
        if (last <= 0L || (saved == null && (wasRestoringHistory || last < 30_000L))) return
        val p = player ?: return
        val dur = p.duration.toLong()
        if (dur > 0 && last >= dur - 10_000) {
            clearLocalResume()
            return
        }
        pendingResumeMs = last
        resumePromptShowing = true
        hideControls()
        showMenuSection(MENU_RESUME)
        uiHandler.removeCallbacks(resumeHideRunnable)
        uiHandler.postDelayed(resumeHideRunnable, 10_000)
    }

    private fun dismissResumePrompt(accept: Boolean) {
        uiHandler.removeCallbacks(resumeHideRunnable)
        resumePromptShowing = false
        hideMenu()
        if (accept && pendingResumeMs > 0) seekTo(pendingResumeMs) else clearLocalResume()
        pendingResumeMs = -1L
        playerView.start()
        updatePlayPauseButton()
        showControls()
    }

    private fun adjustVolume(up: Boolean) {
        val direction = if (up) AudioManager.ADJUST_RAISE else AudioManager.ADJUST_LOWER
        audioManager.adjustStreamVolume(AudioManager.STREAM_MUSIC, direction, AudioManager.FLAG_SHOW_UI)
    }

    private fun seekBy(deltaMs: Long) {
        val p = player ?: return
        val dur = p.duration.toLong().coerceAtLeast(0L)
        val target = (playerView.currentPosition.toLong() + deltaMs)
            .coerceIn(0L, if (dur > 0) dur else Long.MAX_VALUE)
        seekTo(target)
        tvProgressTime.text = fmt(target)
        tvProgressTime.visibility = View.VISIBLE
        uiHandler.postDelayed({ tvProgressTime.visibility = View.GONE }, 1200)
        showControls()
    }

    private fun seekTo(positionMs: Long) {
        playerView.seekTo(positionMs.coerceIn(0L, Int.MAX_VALUE.toLong()).toInt())
    }

    private fun applyPlaybackSpeed() {
        val mediaPlayer = player ?: return
        if (Build.VERSION.SDK_INT < 23) return
        try {
            val params = mediaPlayer.playbackParams
            params.setSpeed(speed)
            mediaPlayer.playbackParams = params
        } catch (_: Exception) {
            Toast.makeText(this, "当前设备无法设置倍速", Toast.LENGTH_SHORT).show()
        }
    }

    private fun fmt(ms: Long): String {
        val total = ms / 1000
        val h = total / 3600
        val m = (total % 3600) / 60
        val s = total % 60
        return String.format(Locale.US, "%02d:%02d:%02d", h, m, s)
    }

    private fun showControls() {
        if (menuPopup.isShowing) return
        if (controller.isShowing) {
            uiHandler.removeCallbacks(controlsRunnable)
            uiHandler.postDelayed(controlsRunnable, 5000)
            return
        }
        tvClock.text = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date())
        val display = windowManager.defaultDisplay
        val screenWidth = display.width
        val controlHeight = display.height / 3
        if (!timeController.isShowing) {
            timeController.animationStyle = R.style.AnimationTimeFade
            timeController.showAtLocation(playerView, Gravity.TOP, 0, 0)
        }
        if (!controller.isShowing) {
            controller.animationStyle = R.style.AnimationFade
            controller.showAtLocation(playerView, Gravity.BOTTOM, 0, 0)
        }
        timeController.update(0, 0, screenWidth, controlHeight / 3)
        controller.update(0, 0, screenWidth, controlHeight)
        updatePlayPauseButton()
        uiHandler.removeCallbacks(controlsRunnable)
        uiHandler.postDelayed(controlsRunnable, 5000)
    }

    private fun hideControls() {
        uiHandler.removeCallbacks(controlsRunnable)
        if (controller.isShowing) controller.dismiss()
        if (timeController.isShowing) timeController.dismiss()
    }

    private fun openMenu() {
        if (resumePromptShowing || !playerView.isPlaying) return
        hideControls()
        showRootMenu()
    }

    private fun showRootMenu() {
        resumePromptShowing = false
        menuSection = MENU_ROOT
        // 与 SMTVCESHI 保持一致：选集/清晰度/倍速/解码/比例/偏好/片头/片尾/内核。
        val items = mutableListOf<Pair<String, Int>>()
        items.add("选集列表" to MENU_EPISODES)
        items.add("清晰度" to MENU_QUALITY)
        items.add("倍速播放" to MENU_SPEED)
        items.add("视频解码" to MENU_DECODE)
        items.add("画面比例" to MENU_ASPECT)
        items.add("偏好设置" to MENU_PREFS)
        items.add("跳过片头" to MENU_INTRO)
        items.add("跳过片尾" to MENU_OUTRO)
        items.add("播放内核" to MENU_KERNEL)
        rootMenuItems = items
        setMenuItems(items.map { it.first }, -1)
        showMenuPopup()
    }

    private fun showMenuSection(section: Int) {
        menuSection = section
        when (section) {
            MENU_EPISODES -> setMenuItems(
                episodes.map { it.name }.ifEmpty { listOf("暂无选集") }, episodeIndex
            )
            MENU_SPEED -> setMenuItems(
                listOf("0.50倍速", "0.75倍速", "1.00倍速", "1.25倍速", "1.50倍速", "2.00倍速"),
                SPEEDS.indexOf(speed).coerceAtLeast(0)
            )
            MENU_DECODE -> setMenuItems(DECODE_MODES, decodeMode)
            MENU_ASPECT -> setMenuItems(
                ASPECT_MODES.map { it.first },
                ASPECT_MODES.indexOfFirst { it.second == aspectMode }.coerceAtLeast(0)
            )
            MENU_PREFS -> setMenuItems(PREFERENCE_MODES, playPreference)
            MENU_INTRO -> setMenuItems(SKIP_TIMES.map { "${it}秒" }, SKIP_TIMES.indexOf(skipIntro).coerceAtLeast(0))
            MENU_OUTRO -> setMenuItems(SKIP_TIMES.map { "${it}秒" }, SKIP_TIMES.indexOf(skipOutro).coerceAtLeast(0))
            MENU_KERNEL -> setMenuItems(KERNEL_MODES, kernelMode)
            MENU_QUALITY -> setMenuItems(
                sources.mapIndexed { index, source -> lineLabel(source, index) }.ifEmpty { listOf("默认") },
                selectedQuality
            )
            MENU_RESUME -> setMenuItems(listOf("续播  ${fmt(pendingResumeMs)}", "从头开始"), 0)
        }
        showMenuPopup()
    }

    private fun setMenuItems(items: List<String>, selected: Int) {
        menuList.adapter = PlayerMenuAdapter(layoutInflater, items, selected)
        if (selected >= 0) {
            menuList.setItemChecked(selected, true)
            menuList.setSelection(selected)
        }
    }

    private fun showMenuPopup() {
        if (!menuPopup.isShowing) {
            menuPopup.showAtLocation(playerView, Gravity.TOP or Gravity.RIGHT, 0, 0)
            menuPopup.update(
                0,
                0,
                resources.getDimensionPixelSize(R.dimen.sm_350),
                windowManager.defaultDisplay.height
            )
        }
        menuList.post { menuList.requestFocus() }
    }

    private fun hideMenu() {
        if (menuPopup.isShowing) menuPopup.dismiss()
    }

    private fun onMenuItemClick(position: Int) {
        if (menuSection == MENU_ROOT) {
            rootMenuItems.getOrNull(position)?.let { showMenuSection(it.second) }
            return
        }
        when (menuSection) {
            MENU_EPISODES -> {
                val ep = episodes.getOrNull(position) ?: return
                saveHistory()
                episodeIndex = position
                introSkipped = false
                outroSkipped = false
                playEpisode(ep)
            }
            MENU_SPEED -> {
                val value = SPEEDS.getOrNull(position) ?: return
                if (Build.VERSION.SDK_INT < 23 && value != 1.0f) {
                    Toast.makeText(this, "当前系统不支持倍速播放", Toast.LENGTH_SHORT).show()
                } else {
                    speed = value
                    prefs.edit().putFloat("playback_speed", speed).apply()
                    applyPlaybackSpeed()
                    updateSpeedLabel()
                }
            }
            MENU_DECODE -> {
                decodeMode = position.coerceIn(0, DECODE_MODES.lastIndex)
                prefs.edit().putInt("decode_mode", decodeMode).apply()
                if (decodeMode == 0) {
                    Toast.makeText(this, "当前播放器固定使用系统硬解，软解将在后续内核支持", Toast.LENGTH_SHORT).show()
                }
            }
            MENU_ASPECT -> {
                aspectMode = ASPECT_MODES.getOrNull(position)?.second ?: return
                prefs.edit().putInt("aspect_mode", aspectMode).apply()
                playerView.aspectMode = aspectMode
            }
            MENU_PREFS -> {
                playPreference = position.coerceIn(0, PREFERENCE_MODES.lastIndex)
                prefs.edit().putInt("play_preference", playPreference).apply()
                Toast.makeText(
                    this,
                    if (playPreference == 0) "上下键切换选集" else "上下键调节音量",
                    Toast.LENGTH_SHORT
                ).show()
            }
            MENU_INTRO -> {
                skipIntro = SKIP_TIMES.getOrNull(position) ?: return
                prefs.edit().putInt("skip_intro", skipIntro).apply()
                introBoundaryMs = 0L
                prefs.edit().remove("intro_boundary_$vodId").apply()
                introSkipped = false
                updateSkipLabels()
            }
            MENU_OUTRO -> {
                skipOutro = SKIP_TIMES.getOrNull(position) ?: return
                prefs.edit().putInt("skip_outro", skipOutro).apply()
                outroBoundaryMs = 0L
                outroStartMs = 0L
                prefs.edit().remove("outro_boundary_$vodId").remove("outro_start_$vodId").apply()
                outroSkipped = false
                updateSkipLabels()
            }
            MENU_KERNEL -> {
                kernelMode = position.coerceIn(0, KERNEL_MODES.lastIndex)
                prefs.edit().putInt("player_kernel", kernelMode).apply()
                if (kernelMode > 1) {
                    Toast.makeText(this, "当前仅内置系统播放器，已回退到系统内核", Toast.LENGTH_SHORT).show()
                }
            }
            MENU_QUALITY -> {
                val target = sources.getOrNull(position)
                if (target == null || target.episodes.isEmpty()) {
                    Toast.makeText(this, "当前视频只有一个清晰度", Toast.LENGTH_SHORT).show()
                    hideMenu()
                    showControls()
                    return
                }
                if (position != selectedQuality) {
                    saveHistory()
                    val currentPos = player?.currentPosition?.toLong()?.coerceAtLeast(0L) ?: -1L
                    sourceIndex = position
                    selectedQuality = position
                    episodes = target.episodes
                    episodeIndex = episodeIndex.coerceIn(0, episodes.lastIndex)
                    pendingQualitySeekMs = currentPos
                    playEpisode(episodes[episodeIndex])
                    return
                }
            }
            MENU_RESUME -> {
                dismissResumePrompt(accept = position == 0)
                return
            }
        }
        hideMenu()
        showControls()
    }

    private fun saveHistory(periodic: Boolean = false) {
        val now = android.os.SystemClock.elapsedRealtime()
        if (periodic && now - lastHistorySyncAt < 15_000L) return
        val mediaPlayer = player ?: return
        if (resumePromptShowing) return
        val pos = playerView.currentPosition.toLong().coerceAtLeast(0L)
        val dur = mediaPlayer.duration.toLong().coerceAtLeast(0L)
        if (vodId <= 0) return
        if (pos > 0 && activeEpisodeIndex == episodeIndex) saveLocalResume(pos / 1000)
        val context = applicationContext
        val token = ApiClient.getToken(context)
        if (token.isBlank() || pos < 1000) return
        val base = ApiClient.getBaseUrl(context)
        val history = HistoryProgress(vodId, activeEpisodeIndex, activeSource, pos / 1000, dur / 1000)
        if (history == lastHistory) return
        lastHistory = history
        lastHistorySyncAt = now
        runCatching { historyExecutor.execute {
            if (ApiClient.getToken(context) == token && ApiClient.getBaseUrl(context) == base) {
                runCatching {
                    TvApi.addHistory(context, history.vodId, history.episode, history.position, history.duration, history.source)
                }.onFailure {
                    android.util.Log.w("PlayerActivity", "保存观看历史失败", it)
                    uiHandler.post { if (lastHistory === history) lastHistory = null }
                }
            }
        } }.onFailure {
            if (lastHistory == history) lastHistory = null
            android.util.Log.w("PlayerActivity", "无法排队保存观看历史", it)
        }
    }

    private data class HistoryProgress(
        val vodId: Int,
        val episode: Int,
        val source: String,
        val position: Long,
        val duration: Long
    )

    @android.annotation.SuppressLint("RestrictedApi")
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action != KeyEvent.ACTION_DOWN) return super.dispatchKeyEvent(event)
        if (menuPopup.isShowing) {
            // 菜单弹出时方向键/确认键交给列表处理，菜单键用于直接关闭菜单。
            if (event.keyCode == KeyEvent.KEYCODE_MENU) {
                hideMenu()
                showControls()
                return true
            }
            return super.dispatchKeyEvent(event)
        }
        when (event.keyCode) {
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE -> {
                togglePlay()
                return true
            }
            KeyEvent.KEYCODE_MEDIA_NEXT -> {
                nextEpisode()
                return true
            }
            KeyEvent.KEYCODE_MEDIA_PREVIOUS -> {
                prevEpisode()
                return true
            }
            KeyEvent.KEYCODE_MENU -> {
                openMenu()
                return true
            }
            KeyEvent.KEYCODE_DPAD_CENTER -> {
                if (!controller.isShowing) {
                    showControls()
                    btnSpeed.post { btnSpeed.requestFocus() }
                }
                return true
            }
            KeyEvent.KEYCODE_BACK -> {
                if (controller.isShowing || timeController.isShowing) {
                    hideControls()
                    return true
                }
            }
            KeyEvent.KEYCODE_DPAD_RIGHT -> {
                if (!controller.isShowing) {
                    showControls()
                    btnSpeed.requestFocus()
                    return true
                }
                seekBy(10_000)
                return true
            }
            KeyEvent.KEYCODE_DPAD_LEFT -> {
                if (!controller.isShowing) {
                    showControls()
                    btnSpeed.requestFocus()
                    return true
                }
                seekBy(-10_000)
                return true
            }
            KeyEvent.KEYCODE_DPAD_UP -> {
                when {
                    controller.isShowing || timeController.isShowing -> openMenu()
                    playPreference != 0 -> adjustVolume(up = true)
                    else -> nextEpisode()
                }
                return true
            }
            KeyEvent.KEYCODE_DPAD_DOWN -> {
                when {
                    controller.isShowing || timeController.isShowing -> openMenu()
                    playPreference != 0 -> adjustVolume(up = false)
                    else -> prevEpisode()
                }
                return true
            }
            KeyEvent.KEYCODE_ENTER -> {
                if (!controller.isShowing) {
                    showControls()
                    btnSpeed.requestFocus()
                }
                return true
            }
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onResume() {
        super.onResume()
        uiHandler.post(timeRunnable)
        playerView.post { showControls() }
    }

    override fun onPause() {
        super.onPause()
        saveHistory()
        uiHandler.removeCallbacksAndMessages(null)
        if (resumePromptShowing) {
            resumePromptShowing = false
            pendingResumeMs = -1L
        }
        hideMenu()
        hideControls()
    }

    override fun onStop() {
        super.onStop()
        playerView.pause()
    }

    override fun onDestroy() {
        loadJob?.cancel()
        uiHandler.removeCallbacksAndMessages(null)
        hideMenu()
        hideControls()
        playerView.stopPlayback()
        player = null
        super.onDestroy()
    }

    companion object {
        fun intent(context: Context, vodId: Int, name: String, picture: String) =
            android.content.Intent(context, PlayerActivity::class.java)
                .putExtra("vod_id", vodId)
                .putExtra("vod_name", name)
                .putExtra("vod_pic", picture)

        fun play(context: Context, video: hongxi.flutter.tv.data.Video, episodeIndex: Int, progress: Long, source: String = "") {
            val sources = video.play_list.orEmpty()
            val sourceIndex = sources.indexOfFirst { it.source == source || it.show == source }
                .takeIf { it >= 0 } ?: 0
            val selected = sources.getOrNull(sourceIndex)
            val episodes = selected?.episodes.orEmpty()
            val index = episodeIndex.coerceIn(0, (episodes.size - 1).coerceAtLeast(0))
            val episode = episodes.getOrNull(index)
            if (episode == null) {
                android.widget.Toast.makeText(context, "该视频暂无可播放线路", android.widget.Toast.LENGTH_SHORT).show()
                return
            }
            val target = intent(context, video.vodId, video.vodName, video.vodPic)
                .putExtra("source_index", sourceIndex)
                .putExtra("episode_index", index)
                .putExtra("episode_name", episode.name)
                .putExtra("episode_url", episode.url)
                .putExtra("source_name", selected?.show ?: selected?.source.orEmpty())
                .putExtra("source_key", selected?.source.orEmpty())
                .putExtra("referer", selected?.referer.orEmpty())
                .putExtra("needs_parse", selected?.type == "json" || episode.url.contains("PLAYER-CODE-") || episode.url.startsWith("section:"))
                .putExtra("play_sources", ApiClient.gson.toJson(sources))
            if (progress > 0) {
                target.putExtra("history_progress", progress)
                target.putExtra("history_resuming", true)
            }
            if (source.isNotBlank()) target.putExtra("history_source", selected?.show ?: source)
            context.startActivity(target)
        }

        private val historyExecutor = Executors.newSingleThreadExecutor()
        private const val MENU_ROOT = -1
        private const val MENU_EPISODES = 0
        private const val MENU_QUALITY = 1
        private const val MENU_SPEED = 2
        private const val MENU_DECODE = 3
        private const val MENU_ASPECT = 4
        private const val MENU_PREFS = 5
        private const val MENU_INTRO = 6
        private const val MENU_OUTRO = 7
        private const val MENU_KERNEL = 8
        private const val MENU_RESUME = 9

        private val SPEEDS = listOf(0.5f, 0.75f, 1.0f, 1.25f, 1.5f, 2.0f)
        private val SKIP_TIMES = listOf(0, 10, 15, 20, 30, 60, 90, 120, 150, 180, 240, 300)
        private val DECODE_MODES = listOf("软解码", "硬解码")
        private val PREFERENCE_MODES = listOf("上下键切换选集", "上下键调节音量")
        private val KERNEL_MODES = listOf("自动", "系统", "IJK", "EXO", "阿里")
        private val ASPECT_MODES = listOf(
            "原始比例" to CompatibleVideoView.ASPECT_ORIGINAL,
            "4:3 缩放" to CompatibleVideoView.ASPECT_4_3,
            "16:9缩放" to CompatibleVideoView.ASPECT_16_9,
            "全屏拉伸" to CompatibleVideoView.ASPECT_FILL,
            "等比缩放" to CompatibleVideoView.ASPECT_FIT,
            "全屏裁剪" to CompatibleVideoView.ASPECT_ZOOM
        )
    }
}

private class PlayerMenuAdapter(
    private val inflater: LayoutInflater,
    private val items: List<String>,
    private val selected: Int
) : BaseAdapter() {
    override fun getCount(): Int = items.size
    override fun getItem(position: Int): String = items[position]
    override fun getItemId(position: Int): Long = position.toLong()

    override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
        val view = convertView ?: inflater.inflate(R.layout.mv_controler_menu_item, parent, false)
        val text = view.findViewById<TextView>(R.id.tv_menu_item)
        text.text = items[position]
        text.isSelected = position == selected
        return view
    }
}

class CompatibleVideoView @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null,
    defStyleAttr: Int = 0
) : VideoView(context, attrs, defStyleAttr) {
    var aspectMode = ASPECT_FIT
        set(value) {
            field = value
            requestLayout()
        }

    private var videoWidth = 0
    private var videoHeight = 0

    fun setVideoSize(width: Int, height: Int) {
        videoWidth = width
        videoHeight = height
        requestLayout()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val width = View.getDefaultSize(suggestedMinimumWidth, widthMeasureSpec)
        val height = View.getDefaultSize(suggestedMinimumHeight, heightMeasureSpec)
        if (videoWidth <= 0 || videoHeight <= 0 || width <= 0 || height <= 0) {
            super.onMeasure(widthMeasureSpec, heightMeasureSpec)
            return
        }

        val measured = when (aspectMode) {
            ASPECT_ORIGINAL -> videoWidth to videoHeight
            ASPECT_FILL -> width to height
            ASPECT_ZOOM -> scaleVideo(width, height, videoWidth.toFloat() / videoHeight, crop = true)
            ASPECT_4_3 -> scaleVideo(width, height, 4f / 3f, crop = false)
            ASPECT_16_9 -> scaleVideo(width, height, 16f / 9f, crop = false)
            ASPECT_FIXED_WIDTH -> width to (width.toFloat() * videoHeight / videoWidth).toInt()
            else -> scaleVideo(width, height, videoWidth.toFloat() / videoHeight, crop = false)
        }
        setMeasuredDimension(measured.first.coerceAtLeast(1), measured.second.coerceAtLeast(1))
    }

    private fun scaleVideo(width: Int, height: Int, ratio: Float, crop: Boolean): Pair<Int, Int> {
        val scale = if (crop) {
            maxOf(width.toFloat() / videoWidth, height.toFloat() / videoHeight)
        } else {
            minOf(width.toFloat() / (ratio * videoHeight), height.toFloat() / videoHeight)
        }
        return if (crop) {
            (videoWidth * scale).toInt() to (videoHeight * scale).toInt()
        } else {
            (ratio * videoHeight * scale).toInt() to (videoHeight * scale).toInt()
        }
    }

    companion object {
        const val ASPECT_FIT = 0
        const val ASPECT_FILL = 1
        const val ASPECT_ZOOM = 2
        const val ASPECT_FIXED_WIDTH = 3
        const val ASPECT_ORIGINAL = 4
        const val ASPECT_4_3 = 5
        const val ASPECT_16_9 = 6
    }
}
