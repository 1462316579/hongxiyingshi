package com.shijieyulian.tv.data

import com.google.gson.annotations.SerializedName

data class ApiEnvelope<T>(
    val code: Int = 0,
    val msg: String? = null,
    val data: T? = null,
    val list: List<T>? = null,
    val total: Int? = null,
    val page: Int? = null,
    val limit: Int? = null,
    val pages: Int? = null
)

data class Paged<T>(
    val list: List<T> = emptyList(),
    val total: Int = 0,
    val page: Int = 1,
    val limit: Int = 20,
    val pages: Int = 0
)

data class Banner(
    @SerializedName("banner_id") val bannerId: Int = 0,
    @SerializedName("banner_pic") val bannerPic: String = "",
    @SerializedName("banner_link") val bannerLink: String = "",
    @SerializedName("banner_name") val bannerName: String = "",
    @SerializedName("vod_id") val vodId: Int = 0
)

data class Category(
    @SerializedName("type_id") val typeId: Int = 0,
    @SerializedName("type_name") val typeName: String = "",
    @SerializedName("type_pid") val typePid: Int = 0
)

data class Video(
    @SerializedName("vod_id") val vodId: Int = 0,
    @SerializedName("vod_name") val vodName: String = "",
    @SerializedName("vod_pic") val vodPic: String = "",
    @SerializedName("vod_remarks") val vodRemarks: String = "",
    @SerializedName("vod_score") val vodScore: String = "",
    @SerializedName("vod_year") val vodYear: String = "",
    @SerializedName("vod_area") val vodArea: String = "",
    @SerializedName("vod_actor") val vodActor: String = "",
    @SerializedName("vod_director") val vodDirector: String = "",
    @SerializedName("vod_blurb") val vodBlurb: String = "",
    @SerializedName("vod_content") val vodContent: String = "",
    @SerializedName("type_name") val typeName: String = "",
    @SerializedName("vod_play_from") val vodPlayFrom: String = "",
    @SerializedName("vod_play_url") val vodPlayUrl: String = "",
    @SerializedName("vod_play_server") val vodPlayServer: String = "",
    @SerializedName("vod_play_note") val vodPlayNote: String = "",
    val play_list: List<PlaySource>? = null,
    @Transient val historyItem: HistoryItem? = null,
    @Transient val favoriteId: Int = 0
)

data class PlaySource(
    val source: String = "",
    val player: String = "",
    val show: String = "",
    val type: String = "",
    val url: String = "",
    val referer: String = "",
    val ps: Int = 0,
    val episodes: List<PlayEpisode> = emptyList(),
    val qualities: List<PlayQuality> = emptyList()
) {
    // 仅按后端解析状态/解析类型判定：开启才走解析/嗅探接口。
    val needsParse: Boolean
        get() = ps == 1 || ((type.equals("json", true) || type.equals("sniff", true)) && url.isNotBlank())
}

data class PlayQuality(
    val name: String = "默认",
    val url: String = ""
)

data class PlayEpisode(
    val name: String = "",
    val url: String = ""
)

data class VideoDetailResponse(
    val detail: Video? = null,
    @SerializedName("vod_id") val vodId: Int = 0,
    @SerializedName("vod_name") val vodName: String = "",
    @SerializedName("vod_pic") val vodPic: String = "",
    @SerializedName("vod_remarks") val vodRemarks: String = "",
    @SerializedName("vod_score") val vodScore: String = "",
    @SerializedName("vod_year") val vodYear: String = "",
    @SerializedName("vod_area") val vodArea: String = "",
    @SerializedName("vod_actor") val vodActor: String = "",
    @SerializedName("vod_director") val vodDirector: String = "",
    @SerializedName("vod_blurb") val vodBlurb: String = "",
    @SerializedName("vod_content") val vodContent: String = "",
    @SerializedName("type_name") val typeName: String = "",
    val play_list: List<PlaySource>? = null
) {
    fun toVideo(): Video = detail ?: Video(
        vodId = vodId, vodName = vodName, vodPic = vodPic, vodRemarks = vodRemarks,
        vodScore = vodScore, vodYear = vodYear, vodArea = vodArea, vodActor = vodActor,
        vodDirector = vodDirector, vodBlurb = vodBlurb, vodContent = vodContent,
        typeName = typeName, play_list = play_list
    )
}

data class LoginData(
    @SerializedName("user_id") val userId: Int = 0,
    val token: String = "",
    @SerializedName("user_name") val userName: String = "",
    @SerializedName("user_nick_name") val userNickName: String = "",
    @SerializedName("user_portrait") val userPortrait: String = "",
    @SerializedName("user_qq") val userQq: String = ""
)

data class UserInfo(
    @SerializedName("user_id") val userId: Int = 0,
    @SerializedName("user_name") val userName: String = "",
    @SerializedName("user_nick_name") val userNickName: String = "",
    @SerializedName("user_portrait") val userPortrait: String = "",
    @SerializedName("user_points") val userPoints: Int = 0,
    @SerializedName("user_email") val userEmail: String = ""
)

data class FavoriteItem(
    @SerializedName("favorite_id") val favoriteId: Int = 0,
    @SerializedName("vod_id") val vodId: Int = 0,
    @SerializedName("vod_name") val vodName: String = "",
    @SerializedName("vod_pic") val vodPic: String = "",
    @SerializedName("vod_remarks") val vodRemarks: String = "",
    @SerializedName("add_time") val addTime: Long = 0
)

data class HistoryItem(
    @SerializedName("history_id") val historyId: Int = 0,
    @SerializedName("ulog_id") val ulogId: Int = 0,
    @SerializedName("vod_id") val vodId: Int = 0,
    @SerializedName("vod_name") val vodName: String = "",
    @SerializedName("vod_pic") val vodPic: String = "",
    @SerializedName("vod_remarks") val vodRemarks: String = "",
    @SerializedName("episode_index") val episodeIndex: Int = 0,
    @SerializedName("play_progress") val playProgress: Long = 0,
    @SerializedName("play_duration") val playDuration: Long = 0,
    @SerializedName("play_source") val playSource: String = "",
    @SerializedName("update_time") val updateTime: Long = 0
) {
    val recordId: Int get() = historyId.takeIf { it > 0 } ?: ulogId
}

data class CommentItem(
    @SerializedName("comment_id") val commentId: Int = 0,
    @SerializedName("comment_content") val commentContent: String = "",
    @SerializedName("comment_name") val commentName: String = "",
    @SerializedName("comment_time") val commentTime: Long = 0,
    @SerializedName("comment_up") val commentUp: Int = 0,
    @SerializedName("user_portrait") val userPortrait: String = ""
)

data class Notice(
    val id: Int = 0,
    val title: String = "",
    val intro: String = "",
    val content: String = "",
    @SerializedName("create_time") val createTime: Long = 0,
    @SerializedName("is_top") val isTop: Int = 0
)

data class ParseData(val url: String = "")
