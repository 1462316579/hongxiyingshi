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

object TvApi {
    fun banners(ctx: Context, limit: Int = 8): List<Banner> =
        ApiClient.get(ctx, "v1/banners", mapOf("limit" to limit))

    fun hot(ctx: Context, limit: Int = 20): List<Video> =
        ApiClient.get(ctx, "v1/hotvedios", mapOf("limit" to limit))

    fun topDay(ctx: Context, limit: Int = 50): List<Video> =
        ApiClient.get(ctx, "v1/top_day", mapOf("limit" to limit))

    fun top(ctx: Context, typeId: Int = 0, page: Int = 1, limit: Int = 30): Paged<Video> {
        val raw = ApiClient.getRaw(ctx, "v1/top", mapOf("type_id" to typeId, "page" to page, "limit" to limit))
        return ApiClient.parsePaged(raw, Video::class.java)
    }

    fun categories(ctx: Context): List<Category> =
        ApiClient.get(ctx, "v1/types", mapOf("type_mid" to 1))

    fun classify(ctx: Context, typeId: Int, page: Int, limit: Int = 18): Paged<Video> {
        val raw = ApiClient.getRaw(ctx, "v1/classify", mapOf("type_id" to typeId, "page" to page, "limit" to limit))
        return ApiClient.parsePaged(raw, Video::class.java)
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
        val raw = ApiClient.getRaw(ctx, "recommend/list", mapOf("limit" to limit))
        return ApiClient.parsePaged(raw, Video::class.java)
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
        val url = rawUrl.trim().replace("\\/", "/")
        val lower = url.lowercase()
        val needsParse = (source != null && source.type.equals("json", true) && source.url.isNotBlank()) ||
            lower.contains("player-code-") ||
            lower.startsWith("section:") ||
            lower.startsWith("cycani_section:")
        return resolvePlay(
            ctx = ctx,
            rawUrl = url,
            from = source?.let { it.source.ifBlank { it.player } }.orEmpty(),
            customParseUrl = source?.url.orEmpty(),
            needsParse = needsParse
        )
    }

    fun resolvePlay(
        ctx: Context,
        rawUrl: String,
        from: String = "",
        customParseUrl: String = "",
        needsParse: Boolean = false
    ): String {
        var url = rawUrl.trim().replace("\\/", "/")
        if (url.isEmpty()) return ""
        if (url.startsWith("//")) url = "https:$url"

        // 已经是可直接播放的媒体直链，无需解析。
        if (looksLikeMedia(url)) return url

        val isHttp = url.startsWith("http://", true) || url.startsWith("https://", true)
        val parseEnabled = hongxi.flutter.tv.util.Prefs.vodParseEnabled(ctx)

        // 解析关闭时：直连播放，不走解析接口。
        if (!parseEnabled) {
            return if (isHttp) url else ""
        }

        // PLAYER-CODE-xxx / section:xxx 等非 http(s) 值不能直接交给播放器。
        if (!isHttp) {
            backendParse(ctx, url, from)?.let { return it }
            customParse(ctx, url, customParseUrl)?.let { return it }
            return ""
        }

        // 网页/播放页地址：优先交给后端 /v1/parse 解析成真实媒体地址（与移动端一致）。
        backendParse(ctx, url, from)?.let { return it }

        // 后端解析失败时，对需要解析的源回退播放器自带解析接口（兼容移动端行为）。
        if (needsParse && customParseUrl.isNotBlank()) {
            customParse(ctx, url, customParseUrl)?.let { return it }
        }

        // 解析失败时回退原始 http(s) 地址（部分源可直放，移动端同样行为）。
        return url
    }

    private fun backendParse(ctx: Context, url: String, from: String): String? {
        return try {
            val query = mutableMapOf<String, Any?>("url" to url)
            if (from.isNotBlank()) query["from"] = from
            parseResponse(ApiClient.getRaw(ctx, "v1/parse", query))
        } catch (_: Exception) {
            null
        }
    }

    private fun customParse(ctx: Context, url: String, endpointRaw: String): String? {
        val endpoint = endpointRaw.trim()
        if (endpoint.isEmpty()) return null
        val encoded = Uri.encode(url)
        val requestUrl = when {
            endpoint.contains("{url}") -> endpoint.replace("{url}", encoded)
            endpoint.contains("?") && (endpoint.endsWith("=") || endpoint.endsWith("&")) -> endpoint + encoded
            endpoint.contains("?") -> "$endpoint&url=$encoded"
            else -> "$endpoint?url=$encoded"
        }
        return try {
            parseResponse(ApiClient.getRaw(ctx, requestUrl))
        } catch (_: Exception) {
            null
        }
    }

    private fun parseResponse(element: JsonElement): String? {
        if (element.isJsonPrimitive) {
            return element.asString.trim().ifEmpty { null }
        }
        if (!element.isJsonObject) return null
        val obj = element.asJsonObject
        val code = obj.get("code")?.takeIf { it.isJsonPrimitive }?.asInt ?: 0
        // 后端解析失败时返回 code=202，不能把空地址当成成功。
        if (obj.has("code") && code != 1 && code != 200) return null
        for (key in listOf("url", "play_url", "data", "content")) {
            val value = obj.get(key)
                ?.takeIf { !it.isJsonNull && it.isJsonPrimitive }
                ?.asString
                ?.trim()
                .orEmpty()
            if (value.isNotEmpty()) return value
        }
        return null
    }

    private fun looksLikeMedia(url: String): Boolean {
        if (!url.startsWith("http://", true) && !url.startsWith("https://", true)) return false
        val path = url.lowercase().substringBefore('?').substringBefore('#')
        if (path.contains("/play/") || path.endsWith(".html")) return false
        return listOf(
            ".m3u8", ".mp4", ".m4v", ".mov", ".mkv", ".webm", ".flv",
            ".f4v", ".ts", ".m2ts", ".mpd", ".avi", ".wmv", ".mpg", ".mpeg", ".3gp"
        ).any { path.endsWith(it) }
    }
}
