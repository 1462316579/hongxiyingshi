package hongxi.flutter.tv.ui

import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.widget.BaseAdapter
import android.widget.EditText
import android.widget.GridView
import android.widget.ImageView
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.Video
import hongxi.flutter.tv.util.loadUrl
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class SearchActivity : FragmentActivity() {
    private lateinit var adapter: SearchResultsAdapter
    private lateinit var progress: ProgressBar
    private lateinit var et: EditText
    private lateinit var resultsGrid: GridView
    private lateinit var emptyView: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_search)
        et = findViewById(R.id.search_keybord_input)
        progress = findViewById(R.id.progress)
        resultsGrid = findViewById(R.id.search_result)
        emptyView = findViewById(R.id.search_empty_text)
        adapter = SearchResultsAdapter()
        resultsGrid.setSelector(ColorDrawable(Color.TRANSPARENT))
        resultsGrid.adapter = adapter
        resultsGrid.setOnItemClickListener { _, _, position, _ ->
            val video = adapter.getItem(position)
            lifecycleScope.launch {
                try {
                    val detail = withContext(Dispatchers.IO) { TvApi.detail(this@SearchActivity, video.vodId) }
                    PlayerActivity.play(this@SearchActivity, detail, 0, 0L, "")
                } catch (error: Exception) {
                    Toast.makeText(this@SearchActivity, "无法播放：${error.message}", Toast.LENGTH_SHORT).show()
                }
            }
        }
        updateEmptyState(true)
        et.setOnEditorActionListener { _, actionId, _ ->
            if (actionId == EditorInfo.IME_ACTION_SEARCH) { doSearch(); true } else false
        }
    }

    fun doClick(target: View) {
        when (target.id) {
            R.id.search_keybord_full_clear -> clearSearch()
            R.id.search_keybord_full_del -> {
                val value = et.text.toString()
                if (value.isEmpty()) return
                et.setText(value.dropLast(1))
                et.setSelection(et.text.length)
                if (et.text.toString().trim().isEmpty()) clearSearch() else doSearch()
            }
            R.id.search_keybord_sp -> doSearch()
            R.id.search_keybord_sj -> appendKey(" ")
            R.id.search_keybord_full_voice ->
                Toast.makeText(this, "当前版本不支持语音搜索", Toast.LENGTH_SHORT).show()
            else -> appendKey(target.tag?.toString().orEmpty())
        }
    }

    private fun appendKey(key: String) {
        if (key.isEmpty()) return
        et.append(key)
        et.setSelection(et.text.length)
        doSearch()
    }

    private fun clearSearch() {
        et.setText("")
        adapter.submit(emptyList())
        updateEmptyState(true)
    }

    private fun updateEmptyState(isEmpty: Boolean) {
        resultsGrid.visibility = if (isEmpty) View.GONE else View.VISIBLE
        emptyView.visibility = if (isEmpty) View.VISIBLE else View.GONE
    }

    private fun doSearch() {
        val kw = et.text.toString().trim()
        if (kw.isEmpty()) {
            clearSearch()
            return
        }
        progress.visibility = View.VISIBLE
        lifecycleScope.launch {
            try {
                val list = withContext(Dispatchers.IO) { TvApi.search(this@SearchActivity, kw).list }
                adapter.submit(list)
                updateEmptyState(list.isEmpty())
            } catch (_: Exception) {
            } finally { progress.visibility = View.GONE }
        }
    }

    private inner class SearchResultsAdapter : BaseAdapter() {
        private val items = mutableListOf<Video>()

        fun submit(list: List<Video>) {
            items.clear()
            items.addAll(list)
            notifyDataSetChanged()
        }

        override fun getCount() = items.size

        override fun getItem(position: Int): Video = items[position]

        override fun getItemId(position: Int) = position.toLong()

        override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
            val view = convertView ?: LayoutInflater.from(this@SearchActivity)
                .inflate(R.layout.mv_type_details_item, parent, false)
            val video = items[position]
            view.findViewById<ImageView>(R.id.video_poster)
                .loadUrl(ApiClient.imageUrl(this@SearchActivity, video.vodPic))
            view.findViewById<TextView>(R.id.video_name).text = video.vodName
            view.findViewById<TextView>(R.id.video_state).text =
                video.vodRemarks.ifBlank { video.typeName }
            val score = view.findViewById<TextView>(R.id.video_item_Score)
            score.text = video.vodScore
            score.visibility = if (video.vodScore.isBlank()) View.GONE else View.VISIBLE
            return view
        }
    }
}
