package com.hx7386.video947.ui

import android.content.Context
import android.text.TextUtils
import android.util.AttributeSet
import android.widget.TextView

class AlwaysMarqueeTextView @JvmOverloads constructor(
    context: Context, attrs: AttributeSet? = null
) : TextView(context, attrs) {
    init {
        ellipsize = TextUtils.TruncateAt.MARQUEE
        marqueeRepeatLimit = -1
        isSingleLine = true
        isSelected = true
        isFocusable = true
        isFocusableInTouchMode = true
    }
    override fun isFocused(): Boolean = true
    fun startFor0() { isSelected = true }
}
