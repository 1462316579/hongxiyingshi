package hongxi.flutter.tv.ui

import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.Paged
import hongxi.flutter.tv.data.Video

class RankingActivity : VideoGridActivity() {
    override val screenTitle: String = "排行榜"
    override val requireLogin: Boolean = false
    override val showCategoryFilters: Boolean = true

    override suspend fun loadPage(page: Int): Paged<Video> {
        if (selectedTypeId == 0) {
            if (page > 1) return Paged(list = emptyList(), page = page, pages = 1)
            val ranked = TvApi.topDay(this, 50).mapIndexed { index, video ->
                video.copy(vodScore = "#${index + 1}")
            }
            return Paged(list = ranked, total = ranked.size, page = 1, limit = ranked.size, pages = 1)
        }
        val result = TvApi.top(this, selectedTypeId, page, 30)
        val ranked = result.list.mapIndexed { index, video ->
            video.copy(vodScore = "#${(page - 1) * 30 + index + 1}")
        }
        return Paged(
            list = ranked,
            total = result.total,
            page = result.page,
            limit = result.limit,
            pages = result.pages
        )
    }
}
