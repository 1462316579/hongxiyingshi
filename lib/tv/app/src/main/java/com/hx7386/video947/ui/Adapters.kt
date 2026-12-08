package com.hx7386.video947.ui

import android.content.Context
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.ImageView
import android.widget.TextView
import androidx.recyclerview.widget.RecyclerView
import com.hx7386.video947.R
import com.hx7386.video947.api.ApiClient
import com.hx7386.video947.data.Video
import com.hx7386.video947.util.loadUrl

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


class VideoPosterAdapter(
    private val context: Context,
    private val items: MutableList<Video>,
    private val onClick: (Video) -> Unit = {},
    private val onFocused: (Video) -> Unit = {}
) : RecyclerView.Adapter<VideoPosterAdapter.VH>() {

    class VH(view: View) : RecyclerView.ViewHolder(view) {
        val image: ImageView = view.findViewById(R.id.item_image)
        val title: TextView = view.findViewById(R.id.item_title)
        val sub: TextView = view.findViewById(R.id.item_sub)
        val badge: TextView = view.findViewById(R.id.item_badge)
    }

    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): VH {
        val view = LayoutInflater.from(context).inflate(R.layout.item_video_poster, parent, false)
        return VH(view)
    }

    override fun getItemCount(): Int = items.size

    override fun onBindViewHolder(holder: VH, position: Int) {
        val item = items[position]
        holder.image.loadUrl(ApiClient.imageUrl(context, item.vodPic))
        holder.title.text = item.vodName
        val sub = item.vodRemarks.ifBlank { item.vodYear.ifBlank { item.typeName } }
        holder.sub.text = sub.ifBlank { " " }
        val badgeText = when {
            item.vodScore.isNotBlank() && item.vodScore != "0" && item.vodScore != "0.0" -> item.vodScore
            item.vodYear.isNotBlank() -> item.vodYear
            else -> ""
        }
        if (badgeText.isNotBlank()) {
            holder.badge.text = badgeText
            holder.badge.visibility = View.VISIBLE
        } else {
            holder.badge.visibility = View.GONE
        }
        holder.itemView.setOnClickListener { onClick(item) }
        holder.itemView.onFocusChangeListener = View.OnFocusChangeListener { v, hasFocus ->
            val scale = if (hasFocus) 1.08f else 1.0f
            v.animate().scaleX(scale).scaleY(scale).setDuration(120).start()
            v.elevation = if (hasFocus) 18f else 0f
            if (hasFocus) onFocused(item)
        }
    }

    fun replaceAll(list: List<Video>) {
        items.clear()
        items.addAll(list)
        notifyDataSetChanged()
    }
}
