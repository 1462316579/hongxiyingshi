package com.shijieyulian.tv.ui

import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.ListView
import android.widget.ProgressBar
import android.widget.TextView
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import com.shijieyulian.tv.R
import com.shijieyulian.tv.api.TvApi
import com.shijieyulian.tv.data.Notice
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class NoticesActivity : FragmentActivity() {
    private val items = mutableListOf<Notice>()
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_notices)
        val list = findViewById<ListView>(R.id.list)
        val grid = findViewById<View>(R.id.grid)
        grid.visibility = View.GONE
        list.visibility = View.VISIBLE
        val adapter = object : BaseAdapter() {
            override fun getCount() = items.size
            override fun getItem(position: Int) = items[position]
            override fun getItemId(position: Int) = items[position].id.toLong()
            override fun getView(position: Int, convertView: View?, parent: ViewGroup?): View {
                val v = convertView ?: layoutInflater.inflate(R.layout.item_notice, parent, false)
                val n = items[position]
                v.findViewById<TextView>(R.id.notice_title).text = n.title
                v.findViewById<TextView>(R.id.notice_content).text = n.intro.ifBlank { n.content }
                return v
            }
        }
        list.adapter = adapter
        val progress = findViewById<ProgressBar>(R.id.progress)
        val empty = findViewById<TextView>(R.id.empty_text)
        progress.visibility = View.VISIBLE
        lifecycleScope.launch {
            try {
                val listData = withContext(Dispatchers.IO) { TvApi.notices(this@NoticesActivity).list }
                items.clear(); items.addAll(listData); adapter.notifyDataSetChanged()
                empty.visibility = if (items.isEmpty()) View.VISIBLE else View.GONE
            } catch (_: Exception) {
                empty.visibility = if (items.isEmpty()) View.VISIBLE else View.GONE
            } finally { progress.visibility = View.GONE }
        }
    }
}
