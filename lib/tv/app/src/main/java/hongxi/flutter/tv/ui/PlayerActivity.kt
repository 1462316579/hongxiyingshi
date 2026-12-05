package hongxi.flutter.tv.ui

import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import android.view.View
import android.widget.ImageButton
import android.widget.ProgressBar
import android.widget.SeekBar
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import com.google.gson.reflect.TypeToken
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.PlaySource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class PlayerActivity : FragmentActivity() {
    private lateinit var playerView: PlayerView
    private var player: ExoPlayer? = null
    private lateinit var progress: ProgressBar
    private lateinit var tvError: TextView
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
        progress = findViewById(R.id.progress)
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
        vodName = intent.getStringExtra("vod_name") ?: ""
        sourceIndex = intent.getIntExtra("source_index", 0)
        episodeIndex = intent.getIntExtra("episode_index", 0)
        val json = intent.getStringExtra("play_json").orEmpty()
        sources = runCatching { ApiClient.gson.fromJson<List<PlaySource>>(json, object : TypeToken<List<PlaySource>>() {}.type) }.getOrDefault(emptyList())

        val prefs = getSharedPreferences("idsfun_tv_player", MODE_PRIVATE)
        speed = prefs.getFloat("playback_speed", 1.0f)
        skipIntro = prefs.getInt("skip_intro", 0)
        skipOutro = prefs.getInt("skip_outro", 0)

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
        playCurrent()
    }

    private fun initPlayer() {
        val p = ExoPlayer.Builder(this).build()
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
                progress.visibility = View.GONE
                tvError.visibility = View.VISIBLE
                tvError.text = "播放失败：${error.errorCodeName}"
            }
            override fun onIsPlayingChanged(isPlaying: Boolean) { updatePlayIcon() }
        })
    }

    private fun currentEpisode() = sources.getOrNull(sourceIndex)?.episodes?.getOrNull(episodeIndex)

    private fun playCurrent() {
        val ep = currentEpisode()
        if (ep == null) { tvError.visibility = View.VISIBLE; tvError.text = "没有可播放的剧集"; progress.visibility = View.GONE; return }
        val url = ApiClient.resolveMediaUrl(this, ep.url)
        if (url.isBlank()) { tvError.visibility = View.VISIBLE; tvError.text = "播放地址为空"; progress.visibility = View.GONE; return }
        progress.visibility = View.VISIBLE; tvError.visibility = View.GONE
        updateTitle()
        val p = player ?: return
        p.setMediaItem(MediaItem.fromUri(Uri.parse(url)))
        p.prepare()
        p.playWhenReady = true
        saveHistory(0, 0)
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
        val p = player ?: return
        if (p.isPlaying) p.pause() else p.play()
        updatePlayIcon(); showControls()
    }

    private fun updatePlayIcon() {
        val playing = player?.isPlaying == true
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
        val eps = sources.getOrNull(sourceIndex)?.episodes ?: emptyList()
        if (eps.isEmpty()) return
        val names = eps.mapIndexed { i, e -> if (i == episodeIndex) "▶ ${e.name}" else e.name }.toTypedArray()
        android.app.AlertDialog.Builder(this).setTitle("选集").setItems(names) { _, which -> episodeIndex = which; playCurrent() }.show()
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
    override fun onDestroy() { handler.removeCallbacksAndMessages(null); playerView.player = null; player?.release(); player = null; super.onDestroy() }
}
