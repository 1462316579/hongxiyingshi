package hongxi.flutter.tv.ui

import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.TextView
import androidx.recyclerview.widget.RecyclerView
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.data.Category
import hongxi.flutter.tv.data.PlayEpisode
import hongxi.flutter.tv.data.Video
import hongxi.flutter.tv.util.loadUrl

class PosterAdapter(
    private val onClick: (Video) -> Unit
) : RecyclerView.Adapter<PosterAdapter.VH>() {
    private val items = mutableListOf<Video>()
    var onLongClick: ((Video) -> Boolean)? = null

    fun submit(list: List<Video>) {
        items.clear(); items.addAll(list); notifyDataSetChanged()
    }

    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): VH {
        val v = LayoutInflater.from(parent.context).inflate(R.layout.item_poster, parent, false)
        return VH(v)
    }

    override fun getItemCount() = items.size

    override fun onBindViewHolder(holder: VH, position: Int) =
        holder.bind(items[position], onClick, onLongClick)

    class VH(v: View) : RecyclerView.ViewHolder(v) {
        private val img: ImageView = v.findViewById(R.id.imgPoster)
        private val name: TextView = v.findViewById(R.id.tvName)
        private val remark: TextView = v.findViewById(R.id.tvRemark)
        private val badge: TextView = v.findViewById(R.id.tvBadge)
        fun bind(item: Video, onClick: (Video) -> Unit, onLongClick: ((Video) -> Boolean)?) {
            val ctx = itemView.context
            img.loadUrl(ApiClient.imageUrl(ctx, item.vodPic))
            name.text = item.vodName
            remark.text = item.vodRemarks.ifBlank { item.typeName }
            badge.text = item.vodScore
            badge.visibility = if (item.vodScore.isBlank()) View.GONE else View.VISIBLE
            itemView.setOnClickListener { onClick(item) }
            itemView.setOnLongClickListener { onLongClick?.invoke(item) ?: false }
        }
    }
}

class CategoryTabAdapter(
    private val itemLayout: Int = R.layout.item_category_tab,
    private val onClick: (Category, Int) -> Unit
) : RecyclerView.Adapter<CategoryTabAdapter.VH>() {
    private val items = mutableListOf<Category>()
    var selected = 0
        set(value) { field = value; notifyDataSetChanged() }

    fun submit(list: List<Category>) { items.clear(); items.addAll(list); notifyDataSetChanged() }
    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): VH {
        val v = LayoutInflater.from(parent.context).inflate(itemLayout, parent, false)
        return VH(v)
    }
    override fun getItemCount() = items.size
    override fun onBindViewHolder(holder: VH, position: Int) {
        val item = items[position]
        holder.tv.text = item.typeName
        holder.tv.isSelected = position == selected
        holder.tv.setOnClickListener { selected = position; onClick(item, position) }
        holder.tv.onFocusChangeListener = View.OnFocusChangeListener { _, hasFocus ->
            if (hasFocus) { selected = holder.bindingAdapterPosition; onClick(item, holder.bindingAdapterPosition) }
        }
    }
    class VH(v: View) : RecyclerView.ViewHolder(v) { val tv: TextView = v.findViewById(R.id.tvTab) }
}

class EpisodeAdapter(
    private val onClick: (PlayEpisode, Int) -> Unit
) : RecyclerView.Adapter<EpisodeAdapter.VH>() {
    private val items = mutableListOf<PlayEpisode>()
    var selected = 0
        set(value) { field = value; notifyDataSetChanged() }
    fun submit(list: List<PlayEpisode>, selectedIndex: Int = 0) { items.clear(); items.addAll(list); selected = selectedIndex; notifyDataSetChanged() }
    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): VH {
        val v = LayoutInflater.from(parent.context).inflate(R.layout.item_episode, parent, false)
        return VH(v)
    }
    override fun getItemCount() = items.size
    override fun onBindViewHolder(holder: VH, position: Int) {
        val item = items[position]
        holder.tv.text = item.name
        holder.tv.isSelected = position == selected
        holder.tv.alpha = if (position == selected) 1f else 0.75f
        holder.tv.setOnClickListener { selected = position; onClick(item, position) }
        holder.tv.onFocusChangeListener = View.OnFocusChangeListener { _, hasFocus ->
            if (hasFocus) holder.tv.alpha = 1f else holder.tv.alpha = if (holder.bindingAdapterPosition == selected) 1f else 0.75f
        }
    }
    class VH(v: View) : RecyclerView.ViewHolder(v) { val tv: TextView = v.findViewById(R.id.tvEpisode) }
}

class SourceAdapter(
    private val onClick: (Int) -> Unit
) : RecyclerView.Adapter<SourceAdapter.VH>() {
    private val items = mutableListOf<String>()
    var selected = 0
        set(value) { field = value; notifyDataSetChanged() }
    fun submit(list: List<String>, selectedIndex: Int = 0) { items.clear(); items.addAll(list); selected = selectedIndex; notifyDataSetChanged() }
    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): VH {
        val v = LayoutInflater.from(parent.context).inflate(R.layout.item_episode, parent, false)
        return VH(v)
    }
    override fun getItemCount() = items.size
    override fun onBindViewHolder(holder: VH, position: Int) {
        holder.tv.text = items[position]
        holder.tv.isSelected = position == selected
        holder.tv.alpha = if (position == selected) 1f else 0.75f
        holder.tv.setOnClickListener { val p = holder.bindingAdapterPosition; if (p != RecyclerView.NO_POSITION) { selected = p; onClick(p) } }
    }
    class VH(v: View) : RecyclerView.ViewHolder(v) { val tv: TextView = v.findViewById(R.id.tvEpisode) }
}
