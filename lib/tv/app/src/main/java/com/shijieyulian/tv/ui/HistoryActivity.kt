package com.shijieyulian.tv.ui

import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.GridView
import android.widget.ProgressBar
import android.widget.TextView
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import com.shijieyulian.tv.R
import com.shijieyulian.tv.api.TvApi
import com.shijieyulian.tv.data.Video
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class HistoryActivity : FragmentActivity() {
    private val items = mutableListOf<Video>()
    private lateinit var adapter: VideoGridAdapter

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_history)
        val grid = findViewById<GridView>(R.id.grid)
        adapter = VideoGridAdapter(this, items) { open(it) }
        grid.adapter = adapter
        grid.setOnItemClickListener { _, _, position, _ -> items.getOrNull(position)?.let { open(it) } }
        load()
    }

    private fun load() {
        val progress = findViewById<ProgressBar>(R.id.progress)
        val empty = findViewById<TextView>(R.id.empty_text)
        progress.visibility = View.VISIBLE
        lifecycleScope.launch {
            try {
                val list = withContext(Dispatchers.IO) { TvApi.history(this@HistoryActivity).list }
                items.clear()
                items.addAll(list.map { Video(vodId = it.vodId, vodName = it.vodName, vodPic = it.vodPic, vodRemarks = it.playSource.ifBlank { it.vodRemarks }) })
                adapter.notifyDataSetChanged()
                empty.visibility = if (items.isEmpty()) View.VISIBLE else View.GONE
            } catch (_: Exception) {
                empty.visibility = if (items.isEmpty()) View.VISIBLE else View.GONE
            } finally { progress.visibility = View.GONE }
        }
    }

    private fun open(v: Video) { startActivity(Intent(this, DetailActivity::class.java).putExtra("vod_id", v.vodId)) }
}
