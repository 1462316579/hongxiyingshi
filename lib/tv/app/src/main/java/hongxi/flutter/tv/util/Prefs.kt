package hongxi.flutter.tv.util

import android.content.Context
import hongxi.flutter.tv.BuildConfig

object Prefs {
    private const val NAME = "idsfun_tv"
    private const val KEY_API = "api_base"

    fun apiBase(ctx: Context): String =
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE)
            .getString(KEY_API, BuildConfig.DEFAULT_API_BASE) ?: BuildConfig.DEFAULT_API_BASE

    fun setApiBase(ctx: Context, value: String) {
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit()
            .putString(KEY_API, value.trim().trimEnd('/')).apply()
    }
}
