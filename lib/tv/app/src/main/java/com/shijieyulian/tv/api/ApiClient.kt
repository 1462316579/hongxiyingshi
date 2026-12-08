package com.shijieyulian.tv.api

import android.content.Context
import com.google.gson.Gson
import com.google.gson.JsonElement
import com.google.gson.reflect.TypeToken
import com.shijieyulian.tv.BuildConfig
import com.shijieyulian.tv.data.ApiEnvelope
import com.shijieyulian.tv.data.Paged
import okhttp3.HttpUrl
import okhttp3.MediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody
import java.util.concurrent.TimeUnit

class ApiException(val code: Int, override val message: String) : RuntimeException(message)

object ApiClient {
    private const val PREF = "idsfun_tv"
    private const val KEY_BASE = "api_base"
    private const val KEY_TOKEN = "token"
    private val JSON = MediaType.parse("application/json; charset=utf-8")

    private val http = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .writeTimeout(20, TimeUnit.SECONDS)
        .build()
    val gson = Gson()

    fun normalizeBaseUrl(raw: String): String {
        var v = raw.trim().trimEnd('/')
        if (v.isEmpty()) return BuildConfig.DEFAULT_API_BASE
        if (!v.startsWith("http://") && !v.startsWith("https://")) v = "http://$v"
        // Accept root domain (tvcat666.cc) or /api form; backend API is under /api/v1.
        val uri = runCatching { java.net.URI(v) }.getOrNull()
        val path = (uri?.path ?: "").trimEnd('/')
        if (path.isEmpty() || path == "/") {
            v = v.trimEnd('/') + "/api"
        }
        return v.trimEnd('/')
    }

    fun getBaseUrl(ctx: Context): String {
        val raw = ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE)
            .getString(KEY_BASE, BuildConfig.DEFAULT_API_BASE)
            ?: BuildConfig.DEFAULT_API_BASE
        val normalized = normalizeBaseUrl(raw)
        if (normalized != raw.trim().trimEnd('/')) {
            ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE).edit()
                .putString(KEY_BASE, normalized).apply()
        }
        return normalized
    }

    fun setBaseUrl(ctx: Context, url: String) {
        ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE).edit()
            .putString(KEY_BASE, normalizeBaseUrl(url)).apply()
    }

    fun getToken(ctx: Context): String =
        ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE).getString(KEY_TOKEN, "") ?: ""

    fun setToken(ctx: Context, token: String?) {
        ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE).edit().putString(KEY_TOKEN, token ?: "").commit()
    }

    fun resolveMediaUrl(ctx: Context, raw: String?): String {
        var v = raw?.trim()?.replace("\\/", "/").orEmpty()
        if (v.isEmpty()) return ""
        if (v.startsWith("data:") || v.startsWith("blob:")) return v
        if (v.startsWith("//")) v = "https:$v"
        val parsed = HttpUrl.parse(v)
        val base = HttpUrl.parse(getBaseUrl(ctx))
        val origin = HttpUrl.parse(getBaseUrl(ctx).substringBefore("/api").ifBlank { getBaseUrl(ctx) })
        val absolute = when {
            parsed != null -> parsed
            base != null && v.startsWith("/") -> (origin ?: base).resolve(v)
            base != null -> (origin ?: base).resolve("/$v")
            else -> null
        } ?: return v
        return absolute.toString()
    }

    fun imageUrl(ctx: Context, raw: String?): String {
        val v0 = raw?.trim()?.replace("\\/", "/").orEmpty()
        if (v0.isEmpty()) return ""
        if (v0.startsWith("data:")) return v0
        var v = v0
        if (v.startsWith("//")) v = "https:$v"
        val parsed = HttpUrl.parse(v)
        val base = HttpUrl.parse(getBaseUrl(ctx))
        val origin = HttpUrl.parse(getBaseUrl(ctx).substringBefore("/api").ifBlank { getBaseUrl(ctx) })
        val absolute = when {
            parsed != null -> parsed
            base != null && v.startsWith("/") -> (origin ?: base).resolve(v)
            base != null -> (origin ?: base).resolve("/$v")
            else -> null
        } ?: return v
        val originHost = (origin ?: base)?.host()
        if (originHost != null && absolute.host() != originHost) {
            return base!!.newBuilder().addPathSegments("v1/image").setQueryParameter("url", absolute.toString()).build().toString()
        }
        return absolute.toString()
    }

    private fun requestBuilder(ctx: Context, path: String): Request.Builder {
        val base = getBaseUrl(ctx).trimEnd('/')
        val url = if (path.startsWith("http")) path else "$base/${path.trimStart('/')}"
        val b = Request.Builder().url(url).header("Accept", "application/json")
        if (com.shijieyulian.tv.util.Prefs.vpnCheckEnabled(ctx) && com.shijieyulian.tv.VpnDetector.isVpnActive(ctx)) {
            b.header("X-Network-Vpn", "1")
        }
        val token = getToken(ctx)
        if (token.isNotBlank()) {
            b.header("Authorization", "Bearer $token")
            b.header("X-User-Token", token)
        }
        return b
    }

    fun getRaw(ctx: Context, path: String, query: Map<String, Any?> = emptyMap()): JsonElement {
        val base = getBaseUrl(ctx).trimEnd('/')
        val full = if (path.startsWith("http")) path else "$base/${path.trimStart('/')}"
        val urlBuilder = HttpUrl.parse(full)?.newBuilder() ?: throw ApiException(-1, "无效地址: $full")
        query.forEach { (k, v) -> if (v != null) urlBuilder.addQueryParameter(k, v.toString()) }
        val req = requestBuilder(ctx, urlBuilder.build().toString()).get().build()
        http.newCall(req).execute().use { resp ->
            val body = resp.body()?.string().orEmpty()
            if (!resp.isSuccessful) throw ApiException(resp.code(), body.ifBlank { "HTTP ${resp.code()}" })
            return gson.fromJson(body, JsonElement::class.java)
        }
    }

    fun postRaw(ctx: Context, path: String, data: Any?): JsonElement {
        val body = RequestBody.create(JSON, gson.toJson(data ?: emptyMap<String, Any>()))
        val req = requestBuilder(ctx, path).post(body).build()
        http.newCall(req).execute().use { resp ->
            val text = resp.body()?.string().orEmpty()
            if (!resp.isSuccessful) throw ApiException(resp.code(), text.ifBlank { "HTTP ${resp.code()}" })
            return gson.fromJson(text, JsonElement::class.java)
        }
    }

    fun deleteRaw(ctx: Context, path: String): JsonElement {
        val base = getBaseUrl(ctx).trimEnd('/')
        val url = if (path.startsWith("http")) path else "$base/${path.trimStart('/')}"
        val req = requestBuilder(ctx, url).delete().build()
        http.newCall(req).execute().use { resp ->
            val text = resp.body()?.string().orEmpty()
            if (!resp.isSuccessful) throw ApiException(resp.code(), text.ifBlank { "HTTP ${resp.code()}" })
            return if (text.isBlank()) com.google.gson.JsonObject() else gson.fromJson(text, JsonElement::class.java)
        }
    }

    fun <T> unwrap(element: JsonElement, type: java.lang.reflect.Type): T {
        if (!element.isJsonObject) {
            return gson.fromJson(element, type)
        }
        val obj = element.asJsonObject
        val code = obj.get("code")?.asInt ?: 0
        val msg = obj.get("msg")?.asString ?: ""
        val ok = code == 1 || code == 200 || (code == 0 && (msg.equals("success", true) || msg.equals("ok", true)))
        if (!ok) throw ApiException(code, msg.ifBlank { "请求失败($code)" })

        val hasList = obj.has("list")
        val hasPaging = obj.has("total") || obj.has("page") || obj.has("limit") || obj.has("pages")
        if (hasList && hasPaging) {
            return gson.fromJson(obj, type)
        }
        if (hasList) {
            val listEl = obj.get("list")
            if (listEl != null && !listEl.isJsonNull) return gson.fromJson(listEl, type)
        }
        val data = obj.get("data")
        return if (data != null && !data.isJsonNull) gson.fromJson(data, type) else gson.fromJson(obj, type)
    }

    inline fun <reified T> get(ctx: Context, path: String, query: Map<String, Any?> = emptyMap()): T {
        return unwrap(getRaw(ctx, path, query), object : TypeToken<T>() {}.type)
    }

    inline fun <reified T> post(ctx: Context, path: String, data: Any?): T {
        return unwrap(postRaw(ctx, path, data), object : TypeToken<T>() {}.type)
    }

    fun <T> parsePaged(element: JsonElement, itemClass: Class<T>): Paged<T> {
        val obj = element.asJsonObject
        val code = obj.get("code")?.asInt ?: 0
        val msg = obj.get("msg")?.asString ?: ""
        val ok = code == 1 || code == 200 || (code == 0 && (msg.equals("success", true) || msg.equals("ok", true)))
        if (!ok) throw ApiException(code, msg.ifBlank { "请求失败($code)" })
        val listEl = obj.get("list") ?: obj.get("data")
        val list = mutableListOf<T>()
        if (listEl != null && listEl.isJsonArray) {
            listEl.asJsonArray.forEach { list.add(gson.fromJson(it, itemClass)) }
        } else if (listEl != null && listEl.isJsonObject) {
            val inner = listEl.asJsonObject.get("list")
            if (inner != null && inner.isJsonArray) inner.asJsonArray.forEach { list.add(gson.fromJson(it, itemClass)) }
        }
        return Paged(
            list = list,
            total = obj.get("total")?.asInt ?: list.size,
            page = obj.get("page")?.asInt ?: 1,
            limit = obj.get("limit")?.asInt ?: list.size,
            pages = obj.get("pages")?.asInt ?: 0
        )
    }

    fun <T> get(ctx: Context, path: String, query: Map<String, Any?> = emptyMap(), clazz: Class<T>): T =
        unwrap(getRaw(ctx, path, query), clazz)

    fun <T> post(ctx: Context, path: String, data: Any?, clazz: Class<T>): T =
        unwrap(postRaw(ctx, path, data), clazz)
}
