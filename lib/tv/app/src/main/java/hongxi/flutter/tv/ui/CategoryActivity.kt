package hongxi.flutter.tv.ui

import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.ListView
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.Paged
import hongxi.flutter.tv.data.Video
import java.util.Calendar

/**
 * 分类页。筛选面板与 SMTVCESHI `mv_type_details_filter` 完全一致：
 * 搜索 / 类型 / 年份 / 地区 / 排序。过滤参数映射到 maccms `v1/vod_extend_list`。
 */
class CategoryActivity : VideoGridActivity() {
    override val screenTitle: String
        get() = intent.getStringExtra("type_name").orEmpty().ifBlank { "影视分类" }
    override val requireLogin: Boolean = false
    override val contentLayout: Int = R.layout.activity_category

    private var filterPanel: View? = null

    private var filterArea: String = ""
    private var filterYear: String = ""
    private var filterClass: String = ""
    private var filterSort: String = ""

    private lateinit var seachAdapter: TypeDetailsSubMenuAdapter
    private lateinit var typeAdapter: TypeDetailsSubMenuAdapter
    private lateinit var yearAdapter: TypeDetailsSubMenuAdapter
    private lateinit var areaAdapter: TypeDetailsSubMenuAdapter
    private lateinit var sortAdapter: TypeDetailsSubMenuAdapter

    private val typeId: Int get() = intent.getIntExtra("type_id", 0)

    override suspend fun loadPage(page: Int): Paged<Video> =
        TvApi.classifyFiltered(
            this, typeId, page, 30,
            area = filterArea, year = filterYear, lang = "",
            className = filterClass, sort = filterSort
        )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 筛选按钮（覆盖 VideoGridActivity 的返回逻辑）
        findViewById<View>(R.id.btnListBack).setOnClickListener { toggleFilter() }
        setupFilters()
    }

    private fun setupFilters() {
        filterPanel = findViewById(R.id.filter)

        val seachs = listOf("搜索", "清除筛选")
        val types = listOf("全部")
        val currentYear = Calendar.getInstance().get(Calendar.YEAR)
        val years = listOf("全部") + (currentYear downTo currentYear - 20).map { it.toString() }
        val areas = listOf(
            "全部", "中国大陆", "大陆", "内地", "香港", "台湾", "中国香港", "中国台湾",
            "美国", "日本", "韩国", "英国", "法国", "德国", "泰国", "印度", "其他"
        )
        val sorts = listOf("最新", "最热", "评分", "评论")

        seachAdapter = TypeDetailsSubMenuAdapter(seachs)
        typeAdapter = TypeDetailsSubMenuAdapter(types)
        yearAdapter = TypeDetailsSubMenuAdapter(years)
        areaAdapter = TypeDetailsSubMenuAdapter(areas)
        sortAdapter = TypeDetailsSubMenuAdapter(sorts)

        val filterRoot = filterPanel ?: return

        val filterSeach = filterRoot.findViewById<ListView>(R.id.filter_list_seach)
        val filterType = filterRoot.findViewById<ListView>(R.id.filter_list_type)
        val filterYearList = filterRoot.findViewById<ListView>(R.id.filter_list_year)
        val filterAreaList = filterRoot.findViewById<ListView>(R.id.filter_list_area)
        val filterSortList = filterRoot.findViewById<ListView>(R.id.filter_list_sort)

        filterSeach.choiceMode = ListView.CHOICE_MODE_SINGLE
        filterType.choiceMode = ListView.CHOICE_MODE_SINGLE
        filterYearList.choiceMode = ListView.CHOICE_MODE_SINGLE
        filterAreaList.choiceMode = ListView.CHOICE_MODE_SINGLE
        filterSortList.choiceMode = ListView.CHOICE_MODE_SINGLE

        filterSeach.adapter = seachAdapter
        filterType.adapter = typeAdapter
        filterYearList.adapter = yearAdapter
        filterAreaList.adapter = areaAdapter
        filterSortList.adapter = sortAdapter

        filterSeach.setOnItemClickListener { _, _, position, _ ->
            when (position) {
                0 -> startActivity(Intent(this, SearchActivity::class.java))
                else -> clearFilter()
            }
        }
        filterType.setOnItemClickListener { _, _, position, _ ->
            typeAdapter.setSelctItem(position)
            filterType.setItemChecked(position, true)
            filterClass = "" // 类型（vod_class）不在公开 API 中枚举，保持“全部”
            refresh()
        }
        filterYearList.setOnItemClickListener { _, _, position, _ ->
            yearAdapter.setSelctItem(position)
            filterYearList.setItemChecked(position, true)
            val v = years.getOrNull(position).orEmpty()
            filterYear = if (v == "全部") "" else v
            refresh()
        }
        filterAreaList.setOnItemClickListener { _, _, position, _ ->
            areaAdapter.setSelctItem(position)
            filterAreaList.setItemChecked(position, true)
            val v = areas.getOrNull(position).orEmpty()
            filterArea = if (v == "全部") "" else v
            refresh()
        }
        filterSortList.setOnItemClickListener { _, _, position, _ ->
            sortAdapter.setSelctItem(position)
            filterSortList.setItemChecked(position, true)
            filterSort = when (position) {
                1 -> "hot"
                2 -> "score"
                3 -> "comments"
                else -> ""
            }
            refresh()
        }
    }

    private fun clearFilter() {
        filterArea = ""; filterYear = ""; filterClass = ""; filterSort = ""
        if (::seachAdapter.isInitialized) seachAdapter.setSelctItem(-1)
        if (::typeAdapter.isInitialized) typeAdapter.setSelctItem(-1)
        if (::yearAdapter.isInitialized) yearAdapter.setSelctItem(-1)
        if (::areaAdapter.isInitialized) areaAdapter.setSelctItem(-1)
        if (::sortAdapter.isInitialized) sortAdapter.setSelctItem(-1)
        refresh()
    }

    private fun toggleFilter() {
        val panel = filterPanel ?: return
        val show = panel.visibility != View.VISIBLE
        panel.visibility = if (show) View.VISIBLE else View.GONE
        if (show) panel.requestFocus() else findViewById<View>(R.id.btnListBack).requestFocus()
    }

    override fun onBackPressed() {
        val panel = filterPanel
        if (panel?.visibility == View.VISIBLE) {
            panel.visibility = View.GONE
        } else {
            super.onBackPressed()
        }
    }
}
