package hongxi.flutter.tv.ui

import android.app.AlertDialog
import android.widget.Toast
import androidx.lifecycle.lifecycleScope
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.FavoriteItem
import hongxi.flutter.tv.data.Paged
import hongxi.flutter.tv.data.Video
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class FavoritesActivity : VideoGridActivity() {
    override val requireLogin: Boolean = false
    override val screenTitle: String = "我的收藏"
    override val contentLayout: Int = R.layout.activity_history
    override val gridColumns: Int = 5

    override suspend fun loadPage(page: Int): Paged<Video> =
        TvApi.favorites(this, page, 30).mapItems { it.toVideo() }

    override fun onVideoLongPress(video: Video): Boolean {
        if (video.favoriteId <= 0) return false
        AlertDialog.Builder(this)
            .setTitle("取消收藏")
            .setMessage("确定取消收藏《${video.vodName}》吗？")
            .setNegativeButton("取消", null)
            .setPositiveButton("确定") { _, _ ->
                lifecycleScope.launch {
                    try {
                        withContext(Dispatchers.IO) { TvApi.removeFavorite(this@FavoritesActivity, video.favoriteId) }
                        refresh()
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (error: Exception) {
                        Toast.makeText(this@FavoritesActivity, "取消失败：${error.message}", Toast.LENGTH_SHORT).show()
                    }
                }
            }
            .show()
        return true
    }

    private fun FavoriteItem.toVideo(): Video = Video(
        vodId = vodId,
        vodName = vodName,
        vodPic = vodPic,
        vodRemarks = vodRemarks,
        favoriteId = favoriteId
    )
}
