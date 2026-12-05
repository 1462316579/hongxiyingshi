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
        view.findViewById<TextView>(R.id.item_sub).text = item.vodRemarks.ifBlank { item.vodYear.ifBlank { item.typeName } }
        view.setOnClickListener { onClick(item) }
        return view
    }
}
