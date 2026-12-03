package hongxi.flutter.tv.ui

import android.app.AlertDialog
import android.view.ViewGroup
import android.widget.Toast
import androidx.lifecycle.lifecycleScope
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.HistoryItem
import hongxi.flutter.tv.data.Paged
import hongxi.flutter.tv.data.Video
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class HistoryActivity : VideoGridActivity() {
    override val requireLogin: Boolean = false
    override val screenTitle: String = "观看历史"
    override val contentLayout: Int = R.layout.activity_history
    override val gridColumns: Int = 5

    override suspend fun loadPage(page: Int): Paged<Video> =
        TvApi.history(this, page, 30).mapItems { it.toVideo() }

    override fun onResume() {
        super.onResume()
        findViewById<android.view.View>(R.id.btnListBack)?.setOnLongClickListener {
            AlertDialog.Builder(this)
                .setTitle("清空观看历史")
                .setMessage("确定清空账号的全部影视播放历史吗？")
                .setNegativeButton("取消", null)
                .setPositiveButton("清空") { _, _ ->
                    lifecycleScope.launch {
                        try {
                            withContext(Dispatchers.IO) { TvApi.clearHistory(this@HistoryActivity) }
                            refresh()
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (error: Exception) {
                            android.widget.Toast.makeText(this@HistoryActivity, "清空失败：${error.message}", android.widget.Toast.LENGTH_SHORT).show()
                        }
                    }
                }
                .show()
                .window?.setLayout(
                    resources.getDimensionPixelSize(R.dimen.sm_480),
                    ViewGroup.LayoutParams.WRAP_CONTENT
                )
            true
        }
    }

    private fun HistoryItem.toVideo(): Video {
        val episode = "第 ${episodeIndex + 1} 集"
        val progress = if (playDuration > 0) {
            " · 已看 ${((playProgress * 100) / playDuration).coerceIn(0, 100)}%"
        } else ""
        return Video(
            vodId = vodId,
            vodName = vodName,
            vodPic = vodPic,
            vodRemarks = episode + progress,
            historyItem = this
        )
    }

    override fun onVideoLongPress(video: Video): Boolean {
        val historyId = video.historyItem?.recordId?.takeIf { it > 0 } ?: return false
        AlertDialog.Builder(this)
            .setTitle("删除观看记录")
            .setMessage("确定删除《${video.vodName}》的这条观看记录吗？")
            .setNegativeButton("取消", null)
            .setPositiveButton("删除") { _, _ ->
                lifecycleScope.launch {
                    try {
                        withContext(Dispatchers.IO) { TvApi.deleteHistory(this@HistoryActivity, historyId) }
                        refresh()
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (error: Exception) {
                        Toast.makeText(this@HistoryActivity, "删除失败：${error.message}", Toast.LENGTH_SHORT).show()
                    }
                }
            }
            .show()
        return true
    }
}
