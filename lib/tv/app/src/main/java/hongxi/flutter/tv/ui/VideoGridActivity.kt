package hongxi.flutter.tv.ui

import android.content.Intent
import android.graphics.Rect
import android.os.Bundle
import android.view.View
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import androidx.recyclerview.widget.GridLayoutManager
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.Category
import hongxi.flutter.tv.data.Paged
import hongxi.flutter.tv.data.Video
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** 遥控器友好的分页海报网格，供历史、收藏和排行榜复用。 */
abstract class VideoGridActivity : FragmentActivity() {
    protected abstract val screenTitle: String
    protected open val requireLogin: Boolean = true
    protected open val showCategoryFilters: Boolean = false
    protected open val contentLayout: Int = R.layout.activity_video_list
    protected open val gridColumns: Int = 6
    protected var selectedTypeId: Int = 0
        private set

    private lateinit var posterAdapter: PosterAdapter
    private lateinit var categoryAdapter: CategoryTabAdapter
    private lateinit var progress: ProgressBar
    private lateinit var emptyView: TextView
    private var filterPanel: View? = null
    private val items = mutableListOf<Video>()
    private var currentPage = 0
    private var endReached = false
    private var loading = false
    private var loadJob: kotlinx.coroutines.Job? = null
    private var loginPending = false
    private val loginRequestCode = 7301

    protected abstract suspend fun loadPage(page: Int): Paged<Video>

    protected open fun onVideoLongPress(video: Video): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(contentLayout)
        findViewById<TextView>(R.id.tvListTitle).text = screenTitle
        findViewById<View>(R.id.btnListBack).setOnClickListener {
            if (showCategoryFilters) toggleFilters() else finish()
        }
        progress = findViewById(R.id.listProgress)
        emptyView = findViewById(R.id.tvListEmpty)
        emptyView.setOnClickListener { refresh() }

        posterAdapter = PosterAdapter { video -> playVideo(video) }
        posterAdapter.onLongClick = ::onVideoLongPress
        val grid = findViewById<RecyclerView>(R.id.rvVideoList)
        val layoutManager = GridLayoutManager(this, gridColumns)
        grid.layoutManager = layoutManager
        grid.adapter = posterAdapter
        if (contentLayout == R.layout.activity_history) {
            val spacing = resources.getDimensionPixelSize(R.dimen.sm_15)
            grid.addItemDecoration(object : RecyclerView.ItemDecoration() {
                override fun getItemOffsets(outRect: Rect, view: View, parent: RecyclerView, state: RecyclerView.State) {
                    outRect.bottom = spacing
                }
            })
        }
        grid.addOnScrollListener(object : RecyclerView.OnScrollListener() {
            override fun onScrolled(recyclerView: RecyclerView, dx: Int, dy: Int) {
                if (dy > 0 && posterAdapter.itemCount > 0 &&
                    layoutManager.findLastVisibleItemPosition() >= posterAdapter.itemCount - gridColumns
                ) {
                    load(false)
                }
            }
        })

        if (showCategoryFilters) {
            val filters = findViewById<RecyclerView>(R.id.rvListFilters)
            filterPanel = findViewById(R.id.listFilterPanel)
            filters.layoutManager = LinearLayoutManager(this)
            categoryAdapter = CategoryTabAdapter(R.layout.item_list_filter) { category, _ ->
                if (selectedTypeId != category.typeId) {
                    selectedTypeId = category.typeId
                    refresh()
                }
            }
            filters.adapter = categoryAdapter
            loadCategories()
        }
    }

    private fun toggleFilters() {
        val panel = filterPanel ?: return
        val show = panel.visibility != View.VISIBLE
        panel.visibility = if (show) View.VISIBLE else View.GONE
        if (show) {
            findViewById<RecyclerView>(R.id.rvListFilters).requestFocus()
        } else {
            findViewById<View>(R.id.btnListBack).requestFocus()
        }
    }

    override fun onBackPressed() {
        if (filterPanel?.visibility == View.VISIBLE) {
            toggleFilters()
        } else {
            super.onBackPressed()
        }
    }

    override fun onResume() {
        super.onResume()
        if (!loginPending && !loading && !isFinishing) {
            if (requireLogin && ApiClient.getToken(this).isBlank()) {
                loginPending = true
                Toast.makeText(this, "请先登录", Toast.LENGTH_SHORT).show()
                startActivityForResult(Intent(this, LoginActivity::class.java), loginRequestCode)
            } else {
                refresh()
            }
        }
    }

    @Deprecated("Legacy Activity result API is used to support API 14 devices.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != loginRequestCode) return
        loginPending = false
        if (ApiClient.getToken(this).isBlank()) finish() else refresh()
    }

    private fun loadCategories() {
        lifecycleScope.launch {
            val categories = withContext(Dispatchers.IO) {
                runCatching { TvApi.categories(this@VideoGridActivity) }.getOrDefault(emptyList())
            }
            categoryAdapter.submit(listOf(Category(typeId = 0, typeName = "今日榜")) + categories.filter { it.typeId > 0 })
        }
    }

    protected fun refresh() {
        if (!::posterAdapter.isInitialized) return
        load(true)
    }

    private fun load(reset: Boolean) {
        if (reset) {
            loadJob?.cancel()
            loading = false
        }
        if (loading || (!reset && endReached)) return
        loading = true
        if (reset) {
            currentPage = 0
            endReached = false
            items.clear()
            posterAdapter.submit(emptyList())
            progress.visibility = View.VISIBLE
            emptyView.visibility = View.GONE
        }
        val targetPage = if (reset) 1 else currentPage + 1
        loadJob = lifecycleScope.launch {
            try {
                val result = withContext(Dispatchers.IO) { loadPage(targetPage) }
                if (!isActive) return@launch
                items.addAll(result.list)
                currentPage = targetPage
                endReached = when {
                    result.pages > 0 -> targetPage >= result.pages
                    result.total > 0 -> items.size >= result.total
                    else -> result.list.size < 30
                }
                posterAdapter.submit(items.toList())
                emptyView.text = if (items.isEmpty()) "暂无内容" else ""
                emptyView.visibility = if (items.isEmpty()) View.VISIBLE else View.GONE
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                if (!isActive) return@launch
                if (items.isEmpty()) {
                    emptyView.text = "加载失败：${e.message ?: "未知错误"}\n按 OK 重试"
                    emptyView.visibility = View.VISIBLE
                } else {
                    Toast.makeText(this@VideoGridActivity, "加载失败：${e.message}", Toast.LENGTH_SHORT).show()
                }
            } finally {
                if (isActive) {
                    loading = false
                    progress.visibility = View.GONE
                }
            }
        }
    }

    private fun playVideo(video: Video) {
        lifecycleScope.launch {
            try {
                val detail = withContext(Dispatchers.IO) { TvApi.detail(this@VideoGridActivity, video.vodId) }
                val history = video.historyItem
                val source = history?.playSource.orEmpty()
                val sources = detail.play_list.orEmpty()
                val sourceIndex = sources.indexOfFirst {
                    it.source == source || it.show == source
                }.takeIf { it >= 0 } ?: 0
                val selectedSource = sources.getOrNull(sourceIndex)
                val episodeIndex = history?.episodeIndex ?: 0
                val requestedEpisode = selectedSource?.episodes?.getOrNull(episodeIndex)
                if (sources.isEmpty()) {
                    PlayerActivity.play(this@VideoGridActivity, detail, 0, 0L, "")
                    return@launch
                }
                val playableEpisode = requestedEpisode ?: selectedSource?.episodes?.firstOrNull()
                if (playableEpisode == null) {
                    Toast.makeText(this@VideoGridActivity, "该视频暂无可播放剧集", Toast.LENGTH_SHORT).show()
                    return@launch
                }
                val target = PlayerActivity.intent(this@VideoGridActivity, detail.vodId, detail.vodName, detail.vodPic)
                    .putExtra("source_index", sourceIndex)
                    .putExtra("episode_index", episodeIndex)
                    .putExtra("episode_name", playableEpisode.name)
                    .putExtra("episode_url", playableEpisode.url)
                    .putExtra("source_key", selectedSource?.source.orEmpty())
                    .putExtra("play_sources", ApiClient.gson.toJson(sources))
                if (history != null) {
                    target.putExtra("history_source", selectedSource?.show ?: history.playSource)
                    target.putExtra("history_progress", history.playProgress)
                    target.putExtra("history_resuming", true)
                }
                startActivity(target)
            } catch (error: Exception) {
                Toast.makeText(this@VideoGridActivity, "无法播放：${error.message}", Toast.LENGTH_SHORT).show()
            }
        }
    }

}

internal fun <T> Paged<T>.mapItems(transform: (T) -> Video): Paged<Video> = Paged(
    list = list.map(transform),
    total = total,
    page = page,
    limit = limit,
    pages = pages
)
