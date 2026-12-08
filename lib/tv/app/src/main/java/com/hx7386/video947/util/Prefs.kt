package com.hx7386.video947.util

import android.content.Context
import com.hx7386.video947.BuildConfig

object Prefs {
    private const val NAME = "idsfun_tv"
    private const val KEY_API = "api_base"
    private const val KEY_VPN_CHECK = "vpn_check_enabled"
    private const val KEY_VOD_PARSE = "vod_parse_enabled"
    private const val KEY_DRAMA_PARSE = "drama_parse_enabled"
    private const val KEY_NOVEL_PARSE = "novel_parse_enabled"
    private const val KEY_MANGA_PARSE = "manga_parse_enabled"

    fun apiBase(ctx: Context): String {
        val raw = ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE)
            .getString(KEY_API, BuildConfig.DEFAULT_API_BASE) ?: BuildConfig.DEFAULT_API_BASE
        val normalized = com.hx7386.video947.api.ApiClient.normalizeBaseUrl(raw)
        if (normalized != raw.trim().trimEnd('/')) {
            ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit().putString(KEY_API, normalized).apply()
        }
        return normalized
    }

    fun setApiBase(ctx: Context, value: String) {
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit()
            .putString(KEY_API, com.hx7386.video947.api.ApiClient.normalizeBaseUrl(value)).apply()
    }

    fun vpnCheckEnabled(ctx: Context): Boolean =
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).getBoolean(KEY_VPN_CHECK, false)

    fun setVpnCheckEnabled(ctx: Context, enabled: Boolean) {
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit()
            .putBoolean(KEY_VPN_CHECK, enabled).apply()
    }

    fun vodParseEnabled(ctx: Context): Boolean =
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).getBoolean(KEY_VOD_PARSE, false)

    fun dramaParseEnabled(ctx: Context): Boolean =
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).getBoolean(KEY_DRAMA_PARSE, false)

    fun novelParseEnabled(ctx: Context): Boolean =
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).getBoolean(KEY_NOVEL_PARSE, false)

    fun mangaParseEnabled(ctx: Context): Boolean =
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).getBoolean(KEY_MANGA_PARSE, false)

    fun setParseEnabled(ctx: Context, vod: Boolean, drama: Boolean, novel: Boolean, manga: Boolean) {
        ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE).edit()
            .putBoolean(KEY_VOD_PARSE, vod)
            .putBoolean(KEY_DRAMA_PARSE, drama)
            .putBoolean(KEY_NOVEL_PARSE, novel)
            .putBoolean(KEY_MANGA_PARSE, manga)
            .apply()
    }
}
