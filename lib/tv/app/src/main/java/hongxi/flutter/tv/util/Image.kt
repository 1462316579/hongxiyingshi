package hongxi.flutter.tv.util

import android.widget.ImageView
import com.bumptech.glide.Glide
import hongxi.flutter.tv.R

fun ImageView.loadUrl(url: String?) {
    if (url.isNullOrBlank()) {
        setImageResource(R.drawable.ic_placeholder)
        return
    }
    Glide.with(this).load(url).placeholder(R.drawable.ic_placeholder).error(R.drawable.ic_placeholder).centerCrop().into(this)
}
