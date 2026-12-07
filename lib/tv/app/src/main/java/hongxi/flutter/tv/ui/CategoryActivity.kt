package hongxi.flutter.tv.ui

import android.content.Intent
import android.os.Bundle
import android.view.KeyEvent
import android.view.View
import android.widget.GridView
import android.widget.ProgressBar
import android.widget.TextView
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.Video
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class CategoryActivity : FragmentActivity() {
    private lateinit var grid: GridView
    private lateinit var progress: ProgressBar
    private lateinit var empty: TextView
    private lateinit var pageInfo: TextView
    private lateinit var filterHint: TextView
    private var typeId = 0
    private var typeName = "分类"
    private var page = 1
    private var totalPages = 1
    private var loading = false
    private val items = mutableListOf<Video>()
    private lateinit var adapter: VideoGridAdapter

    private var filterArea = ""
    private var filterYear = ""
    private var filterSort = ""

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_category)
        typeId = intent.getIntExtra("type_id", 0)
        typeName = intent.getStringExtra("type_name") ?: "分类"
        grid = findViewById(R.id.category_grid)
        progress = findViewById(R.id.progress)
        empty = findViewById(R.id.empty_text)
        pageInfo = findViewById(R.id.category_page_info)
        filterHint = findViewById(R.id.filter_hint)
        val titleView = findViewById<TextView>(R.id.category_title)
        titleView.text = "筛选"
        titleView.isFocusable = true
        titleView.isFocusableInTouchMode = true
        titleView.setOnClickListener { openFilterDialog() }
        filterHint.text = "上键/菜单键打开筛选 · $typeName"
        filterHint.isFocusable = true
        filterHint.isFocusableInTouchMode = true
        filterHint.setOnClickListener { openFilterDialog() }
        val dm = resources.displayMetrics
        val widthDp = dm.widthPixels / dm.density
        grid.numColumns = when {
            widthDp >= 1400 -> 8
            widthDp >= 1100 -> 7
            widthDp >= 800 -> 6
            widthDp >= 600 -> 5
            else -> 4
        }
        adapter = VideoGridAdapter(this, items) { openVideo(it) }
        grid.adapter = adapter
        grid.setOnItemClickListener { _, _, position, _ -> items.getOrNull(position)?.let { openVideo(it) } }
        load()
    }

    private fun hasFilter(): Boolean = filterArea.isNotBlank() || filterYear.isNotBlank() || filterSort.isNotBlank()
    private fun mapSortName(v: String): String = when (v) { "time" -> "最新"; "hits" -> "最热"; "score" -> "评分"; else -> "默认" }

    private fun load() {
        if (loading) return
        loading = true
        progress.visibility = View.VISIBLE
        empty.visibility = View.GONE
        lifecycleScope.launch {
            try {
                val result = withContext(Dispatchers.IO) {
                    if (hasFilter()) {
                        TvApi.classifyFiltered(
                            this@CategoryActivity, typeId, page, 18,
                            area = filterArea, year = filterYear, sort = filterSort
                        )
                    } else {
                        TvApi.classify(this@CategoryActivity, typeId, page, 18)
                    }
                }
                items.clear()
                items.addAll(result.list)
                totalPages = if (result.pages > 0) result.pages else 1
                adapter.notifyDataSetChanged()
                val parts = mutableListOf<String>()
                if (filterSort.isNotBlank()) parts.add("排序:${mapSortName(filterSort)}")
                if (filterYear.isNotBlank()) parts.add("年份:$filterYear")
                if (filterArea.isNotBlank()) parts.add("地区:$filterArea")
                val filterText = if (parts.isNotEmpty()) "  ${parts.joinToString(" ")}" else ""
                findViewById<TextView>(R.id.filter_hint).text = if (parts.isNotEmpty()) "当前筛选：${parts.joinToString(" / ")} · $typeName" else "上键/菜单键打开筛选 · $typeName"
                pageInfo.text = "第 ${page}/${totalPages} 页  左右键翻页$filterText"
                empty.visibility = if (items.isEmpty()) View.VISIBLE else View.GONE
                if (items.isNotEmpty()) grid.requestFocus()
            } catch (_: Exception) {
                if (items.isEmpty()) empty.visibility = View.VISIBLE
            } finally {
                progress.visibility = View.GONE
                loading = false
            }
        }
    }

    private fun openFilterDialog() {
        val sortOptions = arrayOf("默认", "最新", "最热", "评分")
        val sortValues = arrayOf("", "time", "hits", "score")
        val yearOptions = arrayOf("全部年份", "2026", "2025", "2024", "2023", "2022", "2021", "2020")
        val yearValues = arrayOf("", "2026", "2025", "2024", "2023", "2022", "2021", "2020")
        val areaOptions = arrayOf("全部地区", "大陆", "香港", "台湾", "美国", "韩国", "日本", "英国")
        val areaValues = arrayOf("", "大陆", "香港", "台湾", "美国", "韩国", "日本", "英国")

        val itemsMenu = arrayOf("排序", "年份", "地区", "清空筛选")
        android.app.AlertDialog.Builder(this)
            .setTitle("筛选")
            .setItems(itemsMenu) { _, which ->
                when (which) {
                    0 -> android.app.AlertDialog.Builder(this).setTitle("排序").setItems(sortOptions) { _, i ->
                        filterSort = sortValues[i]; page = 1; load()
                    }.show()
                    1 -> android.app.AlertDialog.Builder(this).setTitle("年份").setItems(yearOptions) { _, i ->
                        filterYear = yearValues[i]; page = 1; load()
                    }.show()
                    2 -> android.app.AlertDialog.Builder(this).setTitle("地区").setItems(areaOptions) { _, i ->
                        filterArea = areaValues[i]; page = 1; load()
                    }.show()
                    3 -> { filterSort = ""; filterYear = ""; filterArea = ""; page = 1; load() }
                }
            }.show()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_DPAD_UP -> {
                    val pos = grid.selectedItemPosition
                    val numCols = if (grid.numColumns > 0) grid.numColumns else 6
                    if (pos < numCols || pos == GridView.INVALID_POSITION) {
                        openFilterDialog()
                        return true
                    }
                }
                KeyEvent.KEYCODE_MENU -> {
                    openFilterDialog(); return true
                }
            }
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        when (keyCode) {
            KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_PAGE_DOWN -> {
                val pos = grid.selectedItemPosition
                val count = items.size
                val numCols = if (grid.numColumns > 0) grid.numColumns else 6
                val onLastRow = pos >= count - numCols
                val onLastItem = pos == count - 1
                if ((onLastRow || onLastItem) && page < totalPages) { page++; load(); return true }
            }
            KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_PAGE_UP -> {
                val pos = grid.selectedItemPosition
                val numCols = if (grid.numColumns > 0) grid.numColumns else 6
                val onFirstCol = pos % numCols == 0
                if (onFirstCol && page > 1) { page--; load(); return true }
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    private fun openVideo(video: Video) {
        startActivity(Intent(this, DetailActivity::class.java).putExtra("vod_id", video.vodId))
    }
}
