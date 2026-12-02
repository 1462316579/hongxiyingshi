package hongxi.flutter.tv.ui

import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.Notice
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class NoticesActivity : FragmentActivity() {
    private lateinit var adapter: NoticeAdapter
    private lateinit var progress: ProgressBar
    private lateinit var emptyView: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_notices)
        findViewById<View>(R.id.btnNoticesBack).setOnClickListener { finish() }
        progress = findViewById(R.id.noticesProgress)
        emptyView = findViewById(R.id.tvNoticesEmpty)
        emptyView.setOnClickListener { loadNotices() }
        adapter = NoticeAdapter { notice -> showNotice(notice) }
        findViewById<RecyclerView>(R.id.rvNotices).apply {
            layoutManager = LinearLayoutManager(this@NoticesActivity)
            adapter = this@NoticesActivity.adapter
        }
        loadNotices()
    }

    private fun loadNotices() {
        progress.visibility = View.VISIBLE
        emptyView.visibility = View.GONE
        lifecycleScope.launch {
            try {
                val result = withContext(Dispatchers.IO) { TvApi.notices(this@NoticesActivity) }
                adapter.submit(result.list)
                emptyView.visibility = if (result.list.isEmpty()) View.VISIBLE else View.GONE
                if (result.list.isNotEmpty()) showNotice(result.list.first())
                else showNotice(null)
            } catch (e: Exception) {
                emptyView.text = "公告加载失败：${e.message ?: "未知错误"}\n按 OK 重试"
                emptyView.visibility = View.VISIBLE
                Toast.makeText(this@NoticesActivity, "公告加载失败", Toast.LENGTH_SHORT).show()
            } finally {
                progress.visibility = View.GONE
            }
        }
    }

    private fun showNotice(notice: Notice?) {
        findViewById<TextView>(R.id.tvNoticeTitle).text = notice?.title?.ifBlank { "公告" } ?: "暂无公告"
        findViewById<TextView>(R.id.tvNoticeTime).text = notice?.let { formatTime(it.createTime) }.orEmpty()
        findViewById<TextView>(R.id.tvNoticeContent).text = notice?.let {
            it.content.ifBlank { it.intro.ifBlank { "暂无详细内容" } }
        } ?: "暂无站内公告"
        findViewById<ScrollView>(R.id.noticeScroll).scrollTo(0, 0)
    }

    private fun formatTime(timestamp: Long): String {
        if (timestamp <= 0) return ""
        val millis = if (timestamp < 10_000_000_000L) timestamp * 1000 else timestamp
        return SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.getDefault()).format(Date(millis))
    }
}

private class NoticeAdapter(
    private val onSelect: (Notice) -> Unit
) : RecyclerView.Adapter<NoticeAdapter.VH>() {
    private val items = mutableListOf<Notice>()

    fun submit(list: List<Notice>) {
        items.clear()
        items.addAll(list)
        notifyDataSetChanged()
    }

    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): VH {
        val view = LayoutInflater.from(parent.context).inflate(R.layout.item_notice, parent, false)
        return VH(view)
    }

    override fun getItemCount(): Int = items.size

    override fun onBindViewHolder(holder: VH, position: Int) {
        val notice = items[position]
        holder.title.text = notice.title.ifBlank { "公告" }
        holder.intro.text = notice.intro.ifBlank { notice.content }
        holder.top.visibility = if (notice.isTop == 1) View.VISIBLE else View.GONE
        holder.itemView.setOnClickListener { onSelect(notice) }
        holder.itemView.setOnFocusChangeListener { _, hasFocus ->
            if (hasFocus) onSelect(notice)
        }
    }

    class VH(view: View) : RecyclerView.ViewHolder(view) {
        val title: TextView = view.findViewById(R.id.tvNoticeItemTitle)
        val intro: TextView = view.findViewById(R.id.tvNoticeItemIntro)
        val top: TextView = view.findViewById(R.id.tvNoticeItemTop)
    }
}
