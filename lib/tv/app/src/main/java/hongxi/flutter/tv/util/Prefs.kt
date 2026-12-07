package hongxi.flutter.tv.util

import android.content.Context
import hongxi.flutter.tv.BuildConfig

object Prefs {
    private const val NAME = "idsfun_tv"
    private const val KEY_API = "api_base"
    private const val KEY_VPN_CHECK = "vpn_check_enabled"

    fun apiBase(ctx: Context): String {
        val raw = ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE)
            .getString(KEY_API, BuildConfig.DEFAULT_API_BASE) ?: BuildConfig.DEFAULT_API_BASE
        val normalized = hongxi.flutter.tv.api.ApiClient.normalizeBaseUrl(raw)
        if (normalized != raw.trim().trimEnd('/')) {
            ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit().putString(KEY_API, normalized).apply()
        }
        return normalized
    }

    fun setApiBase(ctx: Context, value: String) {
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit()
            .putString(KEY_API, hongxi.flutter.tv.api.ApiClient.normalizeBaseUrl(value)).apply()
    }

    fun vpnCheckEnabled(ctx: Context): Boolean =
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).getBoolean(KEY_VPN_CHECK, false)

    fun setVpnCheckEnabled(ctx: Context, enabled: Boolean) {
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit()
            .putBoolean(KEY_VPN_CHECK, enabled).apply()
    }
}
