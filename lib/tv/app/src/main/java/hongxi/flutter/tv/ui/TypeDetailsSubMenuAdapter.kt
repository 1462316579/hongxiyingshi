package hongxi.flutter.tv.ui

import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.ImageView
import android.widget.TextView
import hongxi.flutter.tv.R

/** 与 SMTVCESHI `TypeDetailsSubMenuAdapter` 一致的筛选列表适配器。 */
class TypeDetailsSubMenuAdapter(
    private val lists: List<String>
) : BaseAdapter() {
    private var selected = -1

    override fun getCount(): Int = lists.size
    override fun getItem(position: Int): Any = lists[position]
    override fun getItemId(position: Int): Long = position.toLong()

    override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
        val view = convertView ?: LayoutInflater.from(parent.context)
            .inflate(R.layout.mv_type_details_filter_item, parent, false)
        val name = view.findViewById<TextView>(R.id.filter_name)
        val gou = view.findViewById<ImageView>(R.id.filter_gou)
        if (selected == position) {
            gou.visibility = View.VISIBLE
            view.setBackgroundResource(R.drawable.tv_focus_bg)
        } else {
            gou.visibility = View.INVISIBLE
            view.setBackgroundResource(R.drawable.tv_focus_bg)
        }
        name.text = lists[position]
        return view
    }

    fun setSelctItem(position: Int) {
        selected = position
        notifyDataSetChanged()
    }
}
