package hongxi.flutter.tv.ui

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognizerIntent
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import android.widget.GridView
import android.widget.ImageView
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import hongxi.flutter.tv.R
import hongxi.flutter.tv.api.ApiClient
import hongxi.flutter.tv.api.TvApi
import hongxi.flutter.tv.data.Video
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.URLEncoder

class SearchActivity : FragmentActivity() {
    private lateinit var adapter: VideoGridAdapter
    private lateinit var progress: ProgressBar
    private lateinit var et: EditText
    private lateinit var resultsGrid: GridView
    private lateinit var emptyView: TextView
    private val items = mutableListOf<Video>()
    private val handler = Handler(Looper.getMainLooper())
    private var qrDialog: AlertDialog? = null
    private var qrPollRunnable: Runnable? = null
    private var qrSessionId: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_search)
        et = findViewById(R.id.search_keybord_input)
        progress = findViewById(R.id.progress)
        resultsGrid = findViewById(R.id.search_result)
        emptyView = findViewById(R.id.search_empty_text)
        adapter = VideoGridAdapter(this, items) { openVideo(it) }
        resultsGrid.adapter = adapter
        resultsGrid.setOnItemClickListener { _, _, position, _ -> items.getOrNull(position)?.let { openVideo(it) } }
        bindKeyboardClicks()
        updateEmptyState(true)
        et.setOnEditorActionListener { _, actionId, _ -> if (actionId == EditorInfo.IME_ACTION_SEARCH) { doSearch(); true } else false }
        loadHotWords()
    }

    private fun bindKeyboardClicks() { bindClickableRecursive(findViewById(android.R.id.content)) }

    private fun bindClickableRecursive(view: View) {
        if (view.id == R.id.search_keybord_full_voice) { view.setOnClickListener { startVoiceSearch() }; return }
        if (view.id == R.id.search_keybord_sj2) { view.setOnClickListener { showQrSearchDialog() }; return }
        val known = setOf(R.id.search_keybord_full_clear, R.id.search_keybord_full_del, R.id.search_keybord_sp, R.id.search_keybord_sj)
        if (view.id in known || (view is TextView && !view.tag?.toString().isNullOrBlank() && view.id != R.id.search_keybord_input)) {
            view.setOnClickListener { doClick(it) }
        }
        if (view is ViewGroup) for (i in 0 until view.childCount) bindClickableRecursive(view.getChildAt(i))
    }

    fun doClick(target: View) {
        when (target.id) {
            R.id.search_keybord_full_clear -> clearSearch()
            R.id.search_keybord_full_del -> {
                val value = et.text.toString()
                if (value.isEmpty()) return
                et.setText(value.dropLast(1)); et.setSelection(et.text.length)
                if (et.text.toString().trim().isEmpty()) clearSearch() else doSearch()
            }
            R.id.search_keybord_sp -> doSearch()
            R.id.search_keybord_sj -> appendKey(" ")
            R.id.search_keybord_sj2 -> showQrSearchDialog()
            R.id.search_keybord_full_voice -> startVoiceSearch()
            else -> appendKey(target.tag?.toString().orEmpty())
        }
    }

    private fun appendKey(key: String) {
        if (key.isEmpty() || key == "qr") return
        et.append(key); et.setSelection(et.text.length); doSearch()
    }

    private fun clearSearch() { et.setText(""); items.clear(); adapter.notifyDataSetChanged(); updateEmptyState(true) }
    private fun updateEmptyState(isEmpty: Boolean) { resultsGrid.visibility = if (isEmpty) View.GONE else View.VISIBLE; emptyView.visibility = if (isEmpty) View.VISIBLE else View.GONE }

    private fun doSearch() {
        val kw = et.text.toString().trim()
        if (kw.isEmpty()) { clearSearch(); return }
        progress.visibility = View.VISIBLE
        lifecycleScope.launch {
            try {
                val list = withContext(Dispatchers.IO) { TvApi.search(this@SearchActivity, kw).list }
                items.clear(); items.addAll(list); adapter.notifyDataSetChanged(); updateEmptyState(list.isEmpty())
            } catch (_: Exception) {
            } finally { progress.visibility = View.GONE }
        }
    }

    private fun loadHotWords() {
        lifecycleScope.launch {
            val words = withContext(Dispatchers.IO) {
                runCatching {
                    val base = ApiClient.getBaseUrl(this@SearchActivity).trimEnd('/')
                    val conn = java.net.URL("$base/v1/search_hot").openConnection() as java.net.HttpURLConnection
                    conn.connectTimeout = 8000; conn.readTimeout = 8000; conn.requestMethod = "GET"
                    conn.setRequestProperty("Accept", "application/json")
                    val text = conn.inputStream.bufferedReader().use { it.readText() }
                    val arr = JSONObject(text).optJSONArray("data")
                    val list = mutableListOf<String>()
                    if (arr != null) for (i in 0 until arr.length()) { val w = arr.optString(i).trim(); if (w.isNotEmpty()) list.add(w) }
                    list
                }.getOrDefault(emptyList())
            }
            renderHotWords(words)
        }
    }

    private fun renderHotWords(words: List<String>) {
        val container = findViewById<android.widget.LinearLayout>(R.id.search_hot_words) ?: return
        container.removeAllViews()
        if (words.isEmpty()) return
        val title = TextView(this).apply { text = "热门："; setTextColor(Color.parseColor("#9AA7BD")); textSize = 16f; setPadding(0, 0, dp(8), 0) }
        container.addView(title)
        words.take(12).forEach { word ->
            val tv = TextView(this).apply {
                text = word; setTextColor(Color.WHITE); textSize = 16f; setPadding(dp(14), dp(8), dp(14), dp(8))
                setBackgroundResource(R.drawable.tv_focus_bg); isFocusable = true; isFocusableInTouchMode = true; isClickable = true
                setOnClickListener { et.setText(word); et.setSelection(et.text.length); doSearch() }
            }
            val lp = android.widget.LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)
            lp.marginEnd = dp(10); tv.layoutParams = lp; container.addView(tv)
        }
    }

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    private fun startVoiceSearch() {
        try {
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, "zh-CN")
                putExtra(RecognizerIntent.EXTRA_PROMPT, "请说出要搜索的影片名称")
            }
            @Suppress("DEPRECATION") startActivityForResult(intent, REQ_VOICE)
        } catch (_: Exception) { Toast.makeText(this, "当前设备不支持语音搜索", Toast.LENGTH_SHORT).show() }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_VOICE && resultCode == Activity.RESULT_OK) {
            val text = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()?.trim().orEmpty()
            if (text.isNotEmpty()) { et.setText(text); et.setSelection(et.text.length); doSearch() }
        }
    }

    private fun showQrSearchDialog() {
        if (qrDialog?.isShowing == true) return
        progress.visibility = View.VISIBLE
        lifecycleScope.launch {
            try {
                val obj = withContext(Dispatchers.IO) { createQrSearchSession() }
                val data = obj.optJSONObject("data")
                val id = data?.optString("id").orEmpty()
                val url = data?.optString("url").orEmpty()
                if (id.isBlank() || url.isBlank()) { Toast.makeText(this@SearchActivity, "二维码搜索创建失败", Toast.LENGTH_SHORT).show(); return@launch }
                qrSessionId = id
                showQrDialog(url)
                startQrPolling(id)
            } catch (e: Exception) { Toast.makeText(this@SearchActivity, "二维码搜索不可用: ${e.message}", Toast.LENGTH_SHORT).show() }
            finally { progress.visibility = View.GONE }
        }
    }

    private fun createQrSearchSession(): JSONObject {
        val base = ApiClient.getBaseUrl(this).trimEnd('/')
        val conn = java.net.URL("$base/v1/tv/qrsearch/create").openConnection() as java.net.HttpURLConnection
        conn.connectTimeout = 10000; conn.readTimeout = 10000; conn.requestMethod = "GET"; conn.setRequestProperty("Accept", "application/json")
        conn.inputStream.bufferedReader().use { return JSONObject(it.readText()) }
    }
    private fun pollQrSearchSession(id: String): JSONObject {
        val base = ApiClient.getBaseUrl(this).trimEnd('/')
        val conn = java.net.URL("$base/v1/tv/qrsearch/poll?id=" + URLEncoder.encode(id, "UTF-8")).openConnection() as java.net.HttpURLConnection
        conn.connectTimeout = 10000; conn.readTimeout = 10000; conn.requestMethod = "GET"; conn.setRequestProperty("Accept", "application/json")
        conn.inputStream.bufferedReader().use { return JSONObject(it.readText()) }
    }

    private fun showQrDialog(url: String) {
        val image = ImageView(this)
        val size = (resources.displayMetrics.density * 280).toInt()
        image.setImageBitmap(createQrBitmap(url, size)); image.setPadding(24, 24, 24, 24); image.setBackgroundColor(Color.WHITE)
        val container = android.widget.LinearLayout(this).apply {
            orientation = android.widget.LinearLayout.VERTICAL; gravity = android.view.Gravity.CENTER_HORIZONTAL; setPadding(32, 32, 32, 16)
            addView(image, ViewGroup.LayoutParams(size, size))
            addView(TextView(this@SearchActivity).apply { text = "手机扫码输入搜索内容"; setTextColor(Color.WHITE); textSize = 18f; gravity = android.view.Gravity.CENTER; setPadding(0, 20, 0, 0) })
        }
        qrDialog = AlertDialog.Builder(this).setTitle("扫码搜索").setView(container).setNegativeButton("关闭") { d, _ -> d.dismiss() }.setOnDismissListener { stopQrPolling() }.create()
        qrDialog?.show()
    }

    private fun startQrPolling(id: String) {
        stopQrPolling(clearSession = false)
        qrSessionId = id
        val r = object : Runnable {
            override fun run() {
                val session = qrSessionId ?: return
                lifecycleScope.launch {
                    val obj = withContext(Dispatchers.IO) { runCatching { pollQrSearchSession(session) }.getOrNull() } ?: return@launch
                    val data = obj.optJSONObject("data") ?: return@launch
                    val status = data.optString("status")
                    if (status == "done") {
                        val kw = data.optString("keyword").trim()
                        if (kw.isNotEmpty()) {
                            et.setText(kw); et.setSelection(et.text.length); qrDialog?.dismiss(); doSearch()
                        } else { stopQrPolling() }
                    } else if (status == "expired") {
                        stopQrPolling(); Toast.makeText(this@SearchActivity, "二维码已过期，请重新打开", Toast.LENGTH_SHORT).show()
                    } else {
                        val next = qrPollRunnable ?: return@launch
                        handler.postDelayed(next, 2000)
                    }
                }
            }
        }
        qrPollRunnable = r
        handler.postDelayed(r, 2000)
    }

    private fun stopQrPolling(clearSession: Boolean = true) { qrPollRunnable?.let { handler.removeCallbacks(it) }; qrPollRunnable = null; if (clearSession) qrSessionId = null }
    private fun createQrBitmap(content: String, size: Int): Bitmap {
        val matrix = QRCodeWriter().encode(content, BarcodeFormat.QR_CODE, size, size)
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        for (x in 0 until size) for (y in 0 until size) bmp.setPixel(x, y, if (matrix[x, y]) Color.BLACK else Color.WHITE)
        return bmp
    }
    private fun openVideo(video: Video) { startActivity(Intent(this, DetailActivity::class.java).putExtra("vod_id", video.vodId)) }
    override fun onDestroy() { stopQrPolling(); qrDialog?.dismiss(); super.onDestroy() }
    companion object { private const val REQ_VOICE = 1001 }
}
