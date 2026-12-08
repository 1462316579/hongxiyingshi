package hongxi.flutter.tv.api

import android.content.Context
import android.net.Uri
import com.google.gson.JsonElement
import com.google.gson.JsonObject
import hongxi.flutter.tv.data.Banner
import hongxi.flutter.tv.data.Category
import hongxi.flutter.tv.data.CommentItem
import hongxi.flutter.tv.data.FavoriteItem
import hongxi.flutter.tv.data.HistoryItem
import hongxi.flutter.tv.data.LoginData
import hongxi.flutter.tv.data.Notice
import hongxi.flutter.tv.data.Paged
import hongxi.flutter.tv.data.PlaySource
import hongxi.flutter.tv.data.UserInfo
import hongxi.flutter.tv.data.Video
import hongxi.flutter.tv.data.VideoDetailResponse

data class ResolvedPlay(
    val url: String = "",
    val sniff: Boolean = false,
    val sniffUrl: String = "",
    val conditions: Map<String, String> = emptyMap(),
    val exclude: String = "",
    val headers: Map<String, String> = emptyMap(),
    val userAgent: String = "",
    val referer: String = ""
)

object TvApi {
    @Volatile var lastParseDebug: String = ""
    private val cache = mutableMapOf<String, Any>()
    @Synchronized private fun <T> getCache(key: String): T? = cache[key] as? T
    @Synchronized private fun putCache(key: String, value: Any) { cache[key] = value }

    fun banners(ctx: Context, limit: Int = 8): List<Banner> {
        val key = "banners_$limit"
        getCache<List<Banner>>(key)?.let { return it }
        val res: List<Banner> = ApiClient.get(ctx, "v1/banners", mapOf("limit" to limit))
        putCache(key, res)
        return res
    }

    fun hot(ctx: Context, limit: Int = 20): List<Video> {
        val key = "hot_$limit"
        getCache<List<Video>>(key)?.let { return it }
        val res: List<Video> = ApiClient.get(ctx, "v1/hotvedios", mapOf("limit" to limit))
        putCache(key, res)
        return res
    }

    fun topDay(ctx: Context, limit: Int = 50): List<Video> {
        val key = "topday_$limit"
        getCache<List<Video>>(key)?.let { return it }
        val res: List<Video> = ApiClient.get(ctx, "v1/top_day", mapOf("limit" to limit))
        putCache(key, res)
        return res
    }

    fun top(ctx: Context, typeId: Int = 0, page: Int = 1, limit: Int = 30): Paged<Video> {
        val raw = ApiClient.getRaw(ctx, "v1/top", mapOf("type_id" to typeId, "page" to page, "limit" to limit))
        return ApiClient.parsePaged(raw, Video::class.java)
    }

    fun categories(ctx: Context): List<Category> {
        val key = "categories"
        getCache<List<Category>>(key)?.let { return it }
        val res: List<Category> = ApiClient.get(ctx, "v1/types", mapOf("type_mid" to 1))
        putCache(key, res)
        return res
    }

    fun classify(ctx: Context, typeId: Int, page: Int, limit: Int = 18): Paged<Video> {
        val key = "classify_${typeId}_${page}_$limit"
        if (page == 1) getCache<Paged<Video>>(key)?.let { return it }
        val raw = ApiClient.getRaw(ctx, "v1/classify", mapOf("type_id" to typeId, "page" to page, "limit" to limit))
        val res = ApiClient.parsePaged(raw, Video::class.java)
        if (page == 1 && res.list.isNotEmpty()) putCache(key, res)
        return res
    }

    fun classifyFiltered(
        ctx: Context, typeId: Int, page: Int, limit: Int = 18,
        area: String = "", year: String = "", lang: String = "",
        className: String = "", sort: String = ""
    ): Paged<Video> {
        val query = mutableMapOf<String, Any?>("type_id" to typeId, "page" to page, "limit" to limit)
        if (area.isNotBlank()) query["area"] = area
        if (year.isNotBlank()) query["year"] = year
        if (lang.isNotBlank()) query["lang"] = lang
        if (className.isNotBlank()) query["class"] = className
        if (sort.isNotBlank()) query["sort"] = sort
        return ApiClient.parsePaged(ApiClient.getRaw(ctx, "v1/vod_extend_list", query), Video::class.java)
    }

    fun recommended(ctx: Context, limit: Int = 6): Paged<Video> {
        val key = "recommended_$limit"
        getCache<Paged<Video>>(key)?.let { return it }
        val raw = ApiClient.getRaw(ctx, "recommend/list", mapOf("limit" to limit))
        val res = ApiClient.parsePaged(raw, Video::class.java)
        if (res.list.isNotEmpty()) putCache(key, res)
        return res
    }

    fun search(ctx: Context, keyword: String, page: Int = 1, limit: Int = 18): Paged<Video> {
        val raw = ApiClient.getRaw(ctx, "v1/search", mapOf("keyword" to keyword, "page" to page, "limit" to limit))
        return ApiClient.parsePaged(raw, Video::class.java)
    }

    fun detail(ctx: Context, vodId: Int): Video {
        val raw = ApiClient.getRaw(ctx, "v1/videos/$vodId")
        val root = raw.asJsonObject
        val data = root.get("data") ?: root
        val video = ApiClient.gson.fromJson(data, VideoDetailResponse::class.java).toVideo()
        // If play_list absent but legacy fields exist, build a single source.
        if (video.play_list.isNullOrEmpty() && video.vodPlayUrl.isNotBlank()) {
            val episodes = video.vodPlayUrl.split("#").mapNotNull {
                val p = it.split("$", limit = 2)
                val name = p.getOrNull(0)?.trim().orEmpty()
                val url = p.getOrNull(1)?.trim()?.ifEmpty { name } ?: return@mapNotNull null
                hongxi.flutter.tv.data.PlayEpisode(name.ifBlank { "播放" }, url)
            }
            return video.copy(play_list = listOf(PlaySource(source = video.vodPlayFrom.ifBlank { "default" }, show = video.vodPlayFrom.ifBlank { "默认" }, episodes = episodes)))
        }
        return video
    }

    fun notices(ctx: Context): Paged<Notice> {
        val raw = ApiClient.getRaw(ctx, "v1/notice/list", mapOf("page" to 1, "limit" to 20))
        return ApiClient.parsePaged(raw, Notice::class.java)
    }

    // ---- user ----
    fun login(ctx: Context, username: String, password: String): LoginData =
        ApiClient.post(ctx, "v1/user/login", mapOf("username" to username, "password" to password))

    fun register(ctx: Context, username: String, password: String): Boolean {
        val raw = ApiClient.postRaw(ctx, "v1/user/register", mapOf("username" to username, "password" to password, "password2" to password))
        val obj = raw.asJsonObject
        val code = obj.get("code")?.asInt ?: 0
        val msg = obj.get("msg")?.asString ?: ""
        val ok = code == 1 || code == 200 || (code == 0 && (msg.equals("success", true) || msg.equals("ok", true)))
        if (!ok) throw ApiException(code, msg.ifBlank { "注册失败" })
        return true
    }

    fun userInfo(ctx: Context): UserInfo =
        ApiClient.get(ctx, "v1/user/info")

    fun createLoginTicket(ctx: Context, deviceName: String): JsonObject =
        ApiClient.post(ctx, "v1/tv/ticket/create", mapOf("device_name" to deviceName), JsonObject::class.java)

    fun pollLoginTicket(ctx: Context, ticket: String, secret: String): JsonObject =
        ApiClient.post(ctx, "v1/tv/ticket/status", mapOf("ticket" to ticket, "secret" to secret), JsonObject::class.java)

    fun favorites(ctx: Context, page: Int = 1, limit: Int = 30): Paged<FavoriteItem> {
        val raw = ApiClient.getRaw(ctx, "v1/user/favorites", mapOf("mid" to 1, "page" to page, "limit" to limit))
        return ApiClient.parsePaged(raw, FavoriteItem::class.java)
    }

    private fun favoriteStatus(ctx: Context, vodId: Int): JsonObject =
        ApiClient.get(ctx, "v1/user/isfavorite", mapOf("vod_id" to vodId, "mid" to 1), JsonObject::class.java)

    fun isFavorite(ctx: Context, vodId: Int): Boolean =
        favoriteStatus(ctx, vodId).get("favorites")?.asBoolean == true

    private fun favoriteId(ctx: Context, vodId: Int): Int {
        val data = favoriteStatus(ctx, vodId)
        data.get("favorite_id")?.let { return it.asInt }
        if (data.get("favorites")?.asBoolean != true) return 0
        var page = 1
        while (true) {
            val result = favorites(ctx, page, 50)
            result.list.firstOrNull { it.vodId == vodId }?.let { return it.favoriteId }
            if (result.list.isEmpty() || page * result.limit >= result.total) return 0
            page++
        }
    }

    fun toggleFavorite(ctx: Context, vodId: Int, favorite: Boolean) {
        if (favorite) {
            ApiClient.post(ctx, "v1/user/favorites", mapOf("vod_id" to vodId, "mid" to 1), JsonObject::class.java)
        } else {
            val id = favoriteId(ctx, vodId)
            if (id > 0) ApiClient.unwrap<JsonObject>(ApiClient.deleteRaw(ctx, "v1/user/favorites/$id"), JsonObject::class.java)
        }
    }

    fun removeFavorite(ctx: Context, favoriteId: Int) {
        ApiClient.unwrap<JsonObject>(
            ApiClient.deleteRaw(ctx, "v1/user/favorites/$favoriteId"),
            JsonObject::class.java
        )
    }

    fun history(ctx: Context, page: Int = 1, limit: Int = 30): Paged<HistoryItem> {
        val raw = ApiClient.getRaw(ctx, "v1/user/history", mapOf("mid" to 1, "page" to page, "limit" to limit))
        return ApiClient.parsePaged(raw, HistoryItem::class.java)
    }

    fun addHistory(ctx: Context, vodId: Int, episodeIndex: Int, progress: Long, duration: Long, source: String) {
        ApiClient.post(ctx, "v1/user/history", mapOf(
            "vod_id" to vodId, "mid" to 1, "episode_index" to episodeIndex,
            "play_progress" to progress, "play_duration" to duration, "play_source" to source
        ), JsonObject::class.java)
    }

    fun deleteHistory(ctx: Context, historyId: Int) {
        ApiClient.unwrap<JsonObject>(
            ApiClient.deleteRaw(ctx, "v1/user/history/$historyId"),
            JsonObject::class.java
        )
    }

    fun clearHistory(ctx: Context) {
        ApiClient.unwrap<JsonObject>(ApiClient.deleteRaw(ctx, "v1/user/history/all?mid=1"), JsonObject::class.java)
    }

    fun comments(ctx: Context, vodId: Int, page: Int = 1, limit: Int = 20): Paged<CommentItem> {
        val raw = ApiClient.getRaw(ctx, "v1/comment/getComments", mapOf("vod_id" to vodId, "mid" to 1, "page" to page, "limit" to limit))
        return ApiClient.parsePaged(raw, CommentItem::class.java)
    }

    fun addComment(ctx: Context, vodId: Int, content: String) {
        ApiClient.postRaw(ctx, "v1/comment/addComment", mapOf("vod_id" to vodId, "mid" to 1, "content" to content))
    }

    /**
     * 解析某个播放源下的一集原始地址。
     *
     * 与移动端 resolvePlayUrl 行为保持一致：
     * 1. 直链媒体地址直接返回；
     * 2. PLAYER-CODE-xxx / section:xxx / 加密串等交给后端 `/v1/parse`；
     * 3. 网页播放地址优先走后端解析，失败后回退播放源自带的解析接口。
     */
    fun resolvePlay(ctx: Context, source: PlaySource?, rawUrl: String): String {
        return resolvePlayResult(ctx, source, rawUrl).url
    }

    fun resolvePlayResult(ctx: Context, source: PlaySource?, rawUrl: String): ResolvedPlay {
        val url = rawUrl.trim().replace("\\/", "/")
        // 按后端播放器/源解析状态对接：开启用解析接口，关闭直连。
        val needsParse = source?.needsParse == true
        return resolvePlayResult(
            ctx = ctx,
            rawUrl = url,
            from = source?.let { it.source.ifBlank { it.player } }.orEmpty(),
            customParseUrl = source?.url.orEmpty(),
            needsParse = needsParse
        )
    }

    fun resolvePlayResult(
        ctx: Context,
        rawUrl: String,
        from: String = "",
        customParseUrl: String = "",
        needsParse: Boolean = false
    ): ResolvedPlay {
        val url = rawUrl.trim().replace("\\/", "/")
        if (url.isEmpty()) return ResolvedPlay()

        // 与移动端一致：直链直接返回。
        if (looksLikeMedia(url)) return ResolvedPlay(url = url)

        val isHttp = url.startsWith("http://", true) || url.startsWith("https://", true)
        // 解析状态关闭时：直连播放，不走解析接口。
        if (!needsParse) {
            if (!isHttp) return ResolvedPlay()
            // 兜底：如果“直连地址”本身不像媒体地址且明显是解析接口URL，尝试请求该接口并提取真实直链
            if (!looksLikeMedia(url) && looksLikeParseApiUrl(url)) {
                parseApiUrlDirectlyResult(url)?.let { return it }
                val embedded = extractEmbeddedTarget(url)
                if (embedded.isNotBlank()) {
                    if (from.isNotBlank()) backendParseResult(ctx, embedded, from)?.let { return it }
                    if (customParseUrl.isNotBlank()) customParseResult(ctx, embedded, customParseUrl)?.let { return it }
                }
                if (from.isNotBlank()) backendParseResult(ctx, url, from)?.let { return it }
            }
            return ResolvedPlay(url = url)
        }

        // 非 http(s)（加密串/section 等）：先后端解析，再播放器解析接口。
        if (!isHttp) {
            backendParseResult(ctx, url, from)?.let { return it }
            customParseResult(ctx, url, customParseUrl)?.let { return it }
            return ResolvedPlay()
        }

        // 优先走后端解析接口。
        backendParseResult(ctx, url, from)?.let { return it }

        // 后端解析失败时，对需要解析的源回退播放器自带解析接口（兼容移动端行为）。
        if (customParseUrl.isNotBlank()) {
            customParseResult(ctx, url, customParseUrl)?.let { return it }
        }

        // 解析失败时回退原始 http(s) 地址（部分源可直放）
        if (!looksLikeMedia(url) && looksLikeParseApiUrl(url)) {
            parseApiUrlDirectlyResult(url)?.let { return it }
        }
        return ResolvedPlay(url = url)
    }

    private fun backendParse(ctx: Context, url: String, from: String): String? = backendParseResult(ctx, url, from)?.url?.takeIf { it.isNotBlank() }
    private fun customParse(ctx: Context, url: String, endpointRaw: String): String? = customParseResult(ctx, url, endpointRaw)?.url?.takeIf { it.isNotBlank() }
    private fun parseApiUrlDirectly(requestUrl: String): String? = parseApiUrlDirectlyResult(requestUrl)?.url?.takeIf { it.isNotBlank() }

    private fun backendParseResult(ctx: Context, url: String, from: String): ResolvedPlay? {
        return try {
            val query = mutableMapOf<String, Any?>("url" to url)
            if (from.isNotBlank()) query["from"] = from
            val raw = ApiClient.getRaw(ctx, "v1/parse", query)
            lastParseDebug = "backend_parse=$raw".take(500)
            parseResponseResult(raw)
        } catch (e: Exception) {
            lastParseDebug = "backend_parse_err=${e.message}"
            null
        }
    }

    private fun customParseResult(ctx: Context, url: String, endpointRaw: String): ResolvedPlay? {
        val endpoint = endpointRaw.trim()
        if (endpoint.isEmpty()) return null
        val encoded = java.net.URLEncoder.encode(url, "UTF-8").replace("+", "%20")
        val requestUrl = when {
            endpoint.contains("{url}") || endpoint.contains("__URL__") -> endpoint.replace("{url}", encoded).replace("__URL__", encoded)
            endpoint.endsWith("=") || endpoint.endsWith("&") || endpoint.endsWith("?") -> endpoint + url
            endpoint.contains("?") -> endpoint + "&url=" + encoded
            else -> endpoint + "?url=" + encoded
        }
        return try {
            val raw = ApiClient.getRaw(ctx, requestUrl)
            lastParseDebug = "custom_parse=$raw".take(500)
            val parsed = parseResponseResult(raw)
            if (parsed != null) return parsed
            // 解析接口返回失败但接口可用时，回退到WebView嗅探该解析页（兼容NBY等“接口失败但页面可嗅探”场景）
            if (requestUrl.startsWith("http://", true) || requestUrl.startsWith("https://", true)) {
                lastParseDebug = "custom_parse_fallback_sniff=${raw.toString().take(260)}"
                return ResolvedPlay(url = requestUrl, sniff = true, sniffUrl = requestUrl)
            }
            null
        } catch (e: Exception) {
            lastParseDebug = "custom_parse_err=${e.message}"
            // 请求异常时也可尝试嗅探解析页
            if (requestUrl.startsWith("http://", true) || requestUrl.startsWith("https://", true)) {
                return ResolvedPlay(url = requestUrl, sniff = true, sniffUrl = requestUrl)
            }
            null
        }
    }

    private fun parseApiUrlDirectlyResult(requestUrl: String): ResolvedPlay? {
        return try {
            val conn = (java.net.URL(requestUrl).openConnection() as java.net.HttpURLConnection).apply {
                connectTimeout = 12000
                readTimeout = 15000
                requestMethod = "GET"
                setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 13; Android TV) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36")
                setRequestProperty("Accept", "application/json, */*")
            }
            val body = conn.inputStream.bufferedReader().readText()
            lastParseDebug = "direct_parse=${body.take(300)}"
            val el = com.google.gson.JsonParser.parseString(body)
            parseResponseResult(el)
        } catch (e: Exception) {
            lastParseDebug = "direct_parse_err=${e.message}"
            null
        }
    }

    private fun parseResponseResult(element: JsonElement): ResolvedPlay? {
        if (element.isJsonPrimitive) {
            val s = element.asString.trim()
            return if (s.isEmpty()) null else ResolvedPlay(url = s)
        }
        if (!element.isJsonObject) return null
        val obj = element.asJsonObject
        fun jint(el: JsonElement?): Int = try { when { el==null || el.isJsonNull -> 0; el.isJsonPrimitive -> { val p=el.asJsonPrimitive; if (p.isNumber) p.asInt else p.asString.trim().toIntOrNull() ?: 0 }; else -> 0 } } catch (_: Exception) { 0 }
        val code = jint(obj.get("code"))
        val dataObj = obj.get("data")?.takeIf { it.isJsonObject }?.asJsonObject
        val typeVal = listOf(obj.get("Type"), obj.get("type"), dataObj?.get("Type"), dataObj?.get("type")).firstNotNullOfOrNull { el -> try { if (el!=null && el.isJsonPrimitive){ val p=el.asJsonPrimitive; if(p.isNumber) p.asInt else p.asString.trim().toIntOrNull() } else null } catch (_: Exception) { null } } ?: 0

        fun pickStr(o: JsonObject?, vararg keys: String): String {
            if (o == null) return ""
            for (k in keys) {
                val v = o.get(k)?.takeIf { !it.isJsonNull && it.isJsonPrimitive }?.asString?.trim().orEmpty()
                if (v.isNotEmpty()) return v
            }
            return ""
        }
        val urlVal = pickStr(obj, "url", "play_url").ifBlank { pickStr(dataObj, "url", "play_url") }
        val sniffUrl = urlVal
        val conditions = mutableMapOf<String, String>()
        val condObj = obj.get("Conditions")?.takeIf { it.isJsonObject }?.asJsonObject
            ?: dataObj?.get("Conditions")?.takeIf { it.isJsonObject }?.asJsonObject
        condObj?.entrySet()?.forEach { (k, v) -> if (v.isJsonPrimitive) conditions[k] = v.asString }
        val exclude = pickStr(obj, "Exclude_content").ifBlank { pickStr(dataObj, "Exclude_content") }
        val headers = mutableMapOf<String, String>()
        val headerObj = obj.get("header")?.takeIf { it.isJsonObject }?.asJsonObject
            ?: dataObj?.get("header")?.takeIf { it.isJsonObject }?.asJsonObject
        headerObj?.entrySet()?.forEach { (k, v) -> if (v.isJsonPrimitive) headers[k] = v.asString }
        val ua = headers["User-Agent"] ?: headers["user-agent"] ?: headers["UA"] ?: ""
        val referer = headers["Referer"] ?: headers["referer"] ?: ""

        // 酷秒嗅探模式：Type==1 返回嗅探地址和规则
        if (typeVal == 1 && sniffUrl.isNotBlank()) {
            return ResolvedPlay(url = sniffUrl, sniff = true, sniffUrl = sniffUrl, conditions = conditions, exclude = exclude, headers = headers, userAgent = ua, referer = referer)
        }

        // 后端解析失败时返回 code=202
        if (obj.has("code") && code != 1 && code != 200) return null

        if (urlVal.isNotEmpty()) return ResolvedPlay(url = urlVal, headers = headers, userAgent = ua, referer = referer)
        // nested data string
        val dataStr = obj.get("data")?.takeIf { it.isJsonPrimitive }?.asString?.trim().orEmpty()
        if (dataStr.startsWith("http")) return ResolvedPlay(url = dataStr)
        return null
    }

    private fun looksLikeMedia(url: String): Boolean {
        return try {
            val uri = Uri.parse(url)
            val scheme = uri.scheme?.lowercase()
            if (scheme != "http" && scheme != "https") return false
            val path = (uri.path ?: "").lowercase()
            val extensions = listOf(
                ".m3u8", ".mp4", ".m4v", ".mov", ".mkv", ".webm", ".flv",
                ".f4v", ".ts", ".m2ts", ".mpd", ".avi", ".wmv", ".mpg", ".mpeg", ".3gp"
            )
            extensions.any { path.endsWith(it) }
        } catch (_: Exception) {
            false
        }
    }

    private fun looksLikeParseApiUrl(url: String): Boolean {
        val lower = url.lowercase()
        val hasQueryToken = lower.contains("url=") || lower.contains("jx=") || lower.contains("id=")
        val isApiLike = lower.contains("/api") || lower.contains("jiexi") || lower.contains("parse") || lower.contains("key=")
        return hasQueryToken && isApiLike
    }

    private fun extractEmbeddedTarget(url: String): String {
        return try {
            val uri = Uri.parse(url)
            uri.getQueryParameter("url")
                ?: uri.getQueryParameter("jx")
                ?: uri.getQueryParameter("u")
                ?: ""
        } catch (_: Exception) {
            ""
        }
    }
}
