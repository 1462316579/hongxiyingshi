package hongxi.flutter.tv.ui

import android.content.Context
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.ImageView
import android.widget.TextView
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.data.Video
import hongxi.flutter.tv.util.loadUrl

class VideoGridAdapter(
    private val context: Context,
    private val items: List<Video>,
    private val onClick: (Video) -> Unit = {}
) : BaseAdapter() {
    override fun getCount(): Int = items.size
    override fun getItem(position: Int): Video = items[position]
    override fun getItemId(position: Int): Long = items[position].vodId.toLong()
    override fun getView(position: Int, convertView: View?, parent: ViewGroup?): View {
        val view = convertView ?: LayoutInflater.from(context).inflate(R.layout.item_video_card, parent, false)
        val item = items[position]
        view.findViewById<ImageView>(R.id.item_image).loadUrl(ApiClient.imageUrl(context, item.vodPic))
        view.findViewById<TextView>(R.id.item_title).text = item.vodName
        val sub = item.vodRemarks.ifBlank { item.vodYear.ifBlank { item.typeName } }
        view.findViewById<TextView>(R.id.item_sub).text = sub.ifBlank { " " }
        val badge = view.findViewById<TextView>(R.id.item_badge)
        val badgeText = when {
            item.vodScore.isNotBlank() && item.vodScore != "0" && item.vodScore != "0.0" -> item.vodScore
            item.vodYear.isNotBlank() -> item.vodYear
            else -> ""
        }
        if (badgeText.isNotBlank()) {
            badge.text = badgeText
            badge.visibility = View.VISIBLE
        } else {
            badge.visibility = View.GONE
        }
        view.setOnClickListener { onClick(item) }
        view.onFocusChangeListener = View.OnFocusChangeListener { v, hasFocus ->
            val scale = if (hasFocus) 1.06f else 1.0f
            v.animate().scaleX(scale).scaleY(scale).setDuration(120).start()
            v.elevation = if (hasFocus) 18f else 0f
            v.translationZ = if (hasFocus) 8f else 0f
        }
        return view
    }
}
