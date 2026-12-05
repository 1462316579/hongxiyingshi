package com.yufeng.flutter_plugin

class AdEvent(
    private val adType: String, // 广告类型
    private val onAdMethod: String // 操作
) {
    /**
     * 转换为 Map 方面传输
     * @return 转换后的 Map 对象
     */
    fun toMap(): MutableMap<String, Any?> {
        val map = HashMap<String, Any?>()
        map["adType"] = adType
        map["onAdMethod"] = onAdMethod
        return map
    }
}