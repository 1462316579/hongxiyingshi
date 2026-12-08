package com.hx7386.video947.ui

import android.content.Context
import android.util.AttributeSet
import android.widget.VideoView

class CompatibleVideoView @JvmOverloads constructor(
    context: Context, attrs: AttributeSet? = null
) : VideoView(context, attrs) {
    var aspectMode: Int = ASPECT_FIT
        set(value) { field = value; requestLayout() }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val w = MeasureSpec.getSize(widthMeasureSpec)
        val h = MeasureSpec.getSize(heightMeasureSpec)
        when (aspectMode) {
            ASPECT_FILL, ASPECT_STRETCH, ASPECT_16_9, ASPECT_4_3 -> {
                setMeasuredDimension(w, h)
            }
            else -> super.onMeasure(widthMeasureSpec, heightMeasureSpec)
        }
    }

    companion object {
        const val ASPECT_FIT = 0
        const val ASPECT_FILL = 1
        const val ASPECT_STRETCH = 2
        const val ASPECT_16_9 = 3
        const val ASPECT_4_3 = 4
    }
}
