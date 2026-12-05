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
    private var typeId = 0
    private var typeName = "分类"
    private var page = 1
    private var totalPages = 1
    private var loading = false
    private val items = mutableListOf<Video>()
    private lateinit var adapter: VideoGridAdapter

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_category)
        typeId = intent.getIntExtra("type_id", 0)
        typeName = intent.getStringExtra("type_name") ?: "分类"
        grid = findViewById(R.id.category_grid)
        progress = findViewById(R.id.progress)
        empty = findViewById(R.id.empty_text)
        pageInfo = findViewById(R.id.category_page_info)
        findViewById<TextView>(R.id.category_title).text = typeName
        adapter = VideoGridAdapter(this, items) { openVideo(it) }
        grid.adapter = adapter
        grid.setOnItemClickListener { _, _, position, _ -> items.getOrNull(position)?.let { openVideo(it) } }
        load()
    }

    private fun load() {
        if (loading) return
        loading = true
        progress.visibility = View.VISIBLE
        empty.visibility = View.GONE
        lifecycleScope.launch {
            try {
                val result = withContext(Dispatchers.IO) { TvApi.classify(this@CategoryActivity, typeId, page, 18) }
                items.clear()
                items.addAll(result.list)
                totalPages = if (result.pages > 0) result.pages else 1
                adapter.notifyDataSetChanged()
                pageInfo.text = "第 ${page}/${totalPages} 页  左右键翻页"
                empty.visibility = if (items.isEmpty()) View.VISIBLE else View.GONE
            } catch (_: Exception) {
                if (items.isEmpty()) empty.visibility = View.VISIBLE
            } finally {
                progress.visibility = View.GONE
                loading = false
            }
        }
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        when (keyCode) {
            KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_PAGE_DOWN -> {
                if (page < totalPages) { page++; load(); return true }
            }
            KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_PAGE_UP -> {
                if (page > 1) { page--; load(); return true }
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    private fun openVideo(video: Video) {
        startActivity(Intent(this, DetailActivity::class.java).putExtra("vod_id", video.vodId))
    }
}
