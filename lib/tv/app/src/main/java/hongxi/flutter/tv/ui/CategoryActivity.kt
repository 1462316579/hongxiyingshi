package hongxi.flutter.tv.ui

import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.Paged
import hongxi.flutter.tv.data.Video

class CategoryActivity : VideoGridActivity() {
    override val screenTitle: String
        get() = intent.getStringExtra("type_name").orEmpty().ifBlank { "影视分类" }
    override val requireLogin: Boolean = false

    override suspend fun loadPage(page: Int): Paged<Video> =
        TvApi.classifyFiltered(this, intent.getIntExtra("type_id", 0), page, 30)
}
