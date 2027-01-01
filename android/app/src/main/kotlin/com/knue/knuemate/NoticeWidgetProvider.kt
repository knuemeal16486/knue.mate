package com.knue.knuemate

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.time.Instant
import java.util.Date
import java.util.Locale
import kotlin.concurrent.thread

/**
 * 공지 위젯 — 즐겨찾기 게시판마다 최신 글, 남는 자리는 다음 글(최대 10줄).
 *
 * 앱이 넣은 캐시로 즉시 그린 뒤, 정적 피드(notice_feed_base)가 설정돼 있고 마지막
 * 조회로부터 15분이 지났으면 iOS NoticeWidget과 똑같이 index.json 및 변경된 게시판
 * JSON만 받아 갱신한다.
 */
class NoticeWidgetProvider : HomeWidgetProvider() {

    companion object {
        private const val TAG = "NoticeWidgetProvider"
        private const val MAX_ROWS = 10
        private const val FEED_CACHE_KEY = "notice_widget_feed_cache"
        private const val FEED_LAST_FETCH_KEY = "notice_widget_last_fetch_ms"
        private const val FEED_MIN_INTERVAL_MS = 15L * 60L * 1000L
        private const val STALE_AFTER_MS = 3L * 3600L * 1000L

        // 레이아웃(notice_widget_layout.xml) 치수(dp, 글꼴 배율 1 기준).
        private const val PADDING_DP = 14f * 2
        private const val HEADER_COMPACT_DP = 30f
        private const val HEADER_LARGE_DP = 52f
        private const val ROW_DP = 22f

        // Dart kNoticeWidgetMaxRows(10)와 같은 개수.
        private val ROW_IDS = intArrayOf(
            R.id.notice_row_0, R.id.notice_row_1, R.id.notice_row_2, R.id.notice_row_3,
            R.id.notice_row_4, R.id.notice_row_5, R.id.notice_row_6, R.id.notice_row_7,
            R.id.notice_row_8, R.id.notice_row_9,
        )
        private val TITLE_IDS = intArrayOf(
            R.id.notice_title_0, R.id.notice_title_1, R.id.notice_title_2, R.id.notice_title_3,
            R.id.notice_title_4, R.id.notice_title_5, R.id.notice_title_6, R.id.notice_title_7,
            R.id.notice_title_8, R.id.notice_title_9,
        )
        private val BAR_IDS = intArrayOf(
            R.id.notice_bar_0, R.id.notice_bar_1, R.id.notice_bar_2, R.id.notice_bar_3,
            R.id.notice_bar_4, R.id.notice_bar_5, R.id.notice_bar_6, R.id.notice_bar_7,
            R.id.notice_bar_8, R.id.notice_bar_9,
        )
        private val BOARD_IDS = intArrayOf(
            R.id.notice_board_0, R.id.notice_board_1, R.id.notice_board_2, R.id.notice_board_3,
            R.id.notice_board_4, R.id.notice_board_5, R.id.notice_board_6, R.id.notice_board_7,
            R.id.notice_board_8, R.id.notice_board_9,
        )
        private val DATE_IDS = intArrayOf(
            R.id.notice_date_0, R.id.notice_date_1, R.id.notice_date_2, R.id.notice_date_3,
            R.id.notice_date_4, R.id.notice_date_5, R.id.notice_date_6, R.id.notice_date_7,
            R.id.notice_date_8, R.id.notice_date_9,
        )

        /**
         * 게시판 색 (라이트, 다크) — 막대와 게시판 이름. 버스 노선 막대도 여기서 고른다. iOS NoticeWidget.swift의 kNoticeBoardColors와
         * 같은 순서·값이어야 한다(test/native_id_consistency_test.dart가 확인).
         */
        val BOARD_COLORS = arrayOf(
            0x1A73E8 to 0x8AB4F8, // 파랑
            0x188038 to 0x81C995, // 초록
            0xE8710A to 0xFCAD70, // 주황
            0x9334E6 to 0xC58AF9, // 보라
            0xD93025 to 0xF28B82, // 빨강
            0x00897B to 0x4DB6AC, // 청록
            0xC2185B to 0xF48FB1, // 분홍
            0x8D6E63 to 0xBCAAA4, // 갈색
        )

        /** Dart noticeBoardColorIndex와 같은 규칙: 대상 게시판 순서, 없으면 UTF-16 코드 합. */
        fun boardColorIndex(board: String, boards: List<String>): Int {
            val i = boards.indexOf(board)
            if (i >= 0) return i % BOARD_COLORS.size
            return board.sumOf { it.code } % BOARD_COLORS.size
        }

        fun boardColor(board: String, boards: List<String>, isDark: Boolean): Int {
            val (light, dark) = BOARD_COLORS[boardColorIndex(board, boards)]
            return (if (isDark) dark else light) or 0xFF000000.toInt()
        }

        fun parseBoards(json: String?): List<String> {
            if (json.isNullOrEmpty()) return emptyList()
            return try {
                val arr = JSONArray(json)
                (0 until arr.length()).map { arr.getString(it) }
            } catch (e: Exception) {
                emptyList()
            }
        }

        data class Row(val board: String, val title: String, val date: String, val link: String)

        fun parseRows(json: String?): List<Row>? {
            if (json.isNullOrEmpty()) return null
            return try {
                val arr = JSONArray(json)
                (0 until arr.length()).map { i ->
                    val o = arr.getJSONObject(i)
                    Row(o.optString("b"), o.optString("t"), o.optString("d"), o.optString("l"))
                }
            } catch (e: Exception) {
                Log.e(TAG, "공지 줄 읽기 실패", e)
                null
            }
        }

        /** Dart noticeWidgetRows · iOS pickNoticeRows와 같은 규칙. */
        fun pickNoticeRows(all: List<Row>, boards: List<String>, max: Int = MAX_ROWS): List<Row> {
            val seen = HashSet<String>()
            val posts = ArrayList<Row>()
            for (r in all) {
                if (r.board !in boards) continue
                if (seen.add("${r.board}|${r.link}|${r.title}")) posts.add(r)
            }
            val sorted = posts.withIndex().sortedWith { x, y ->
                val a = x.value
                val b = y.value
                val dc = b.date.compareTo(a.date)
                if (dc != 0) dc else {
                    val ia = boards.indexOf(a.board)
                    val ib = boards.indexOf(b.board)
                    if (ia != ib) ia.compareTo(ib) else x.index.compareTo(y.index)
                }
            }.map { it.value }
            val used = HashSet<String>()
            val firsts = ArrayList<Row>()
            val rest = ArrayList<Row>()
            for (r in sorted) {
                if (used.add(r.board)) firsts.add(r) else rest.add(r)
            }
            return (firsts + rest).take(max)
        }

        /** Dart widgetLinkAllowed와 같은 규칙: https이면서 knue.ac.kr 계열. */
        fun linkAllowed(link: String): Boolean {
            val uri = try { Uri.parse(link) } catch (e: Exception) { return false }
            if (uri.scheme != "https") return false
            val host = uri.host?.lowercase() ?: return false
            return host == "knue.ac.kr" || host.endsWith(".knue.ac.kr")
        }

        /** "2026-11-20" → "11/20" */
        fun shortDate(d: String): String {
            val p = d.split("-")
            return if (p.size == 3) "${p[1]}/${p[2]}" else d
        }

        /** 위젯 높이에 들어가는 줄 수(1~10). */
        fun rowCapacity(heightDp: Float, fontScale: Float, tall: Boolean = false): Int {
            val header = if (tall) HEADER_LARGE_DP else HEADER_COMPACT_DP
            val room = heightDp - PADDING_DP - header * fontScale
            return (room / (ROW_DP * fontScale)).toInt().coerceIn(1, ROW_IDS.size)
        }

        private fun parseIsoMillis(raw: String?): Long? {
            if (raw.isNullOrBlank()) return null
            return try {
                Instant.parse(raw).toEpochMilli()
            } catch (_: Exception) {
                null
            }
        }

        private fun httpGetText(urlStr: String, timeoutMs: Int = 8000): String? {
            val conn = (URL(urlStr).openConnection() as? HttpURLConnection) ?: return null
            return try {
                conn.connectTimeout = timeoutMs
                conn.readTimeout = timeoutMs
                conn.useCaches = false
                conn.requestMethod = "GET"
                if (conn.responseCode in 200..299) {
                    conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                } else {
                    null
                }
            } catch (e: Exception) {
                Log.w(TAG, "피드 요청 실패: $urlStr", e)
                null
            } finally {
                conn.disconnect()
            }
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        renderAll(context, appWidgetManager, intArrayOf(appWidgetId), HomeWidgetPlugin.getData(context))
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        renderAll(context, appWidgetManager, appWidgetIds, widgetData)
        maybeFetchFeed(context, appWidgetManager, appWidgetIds, widgetData)
    }

    private fun renderAll(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val rows = parseRows(widgetData.getString("notice_rows_json", null))
        val boards = parseBoards(widgetData.getString("notice_boards_json", null))
        val collectedAtMs = parseIsoMillis(widgetData.getString("notice_collected_at", null))
        val colors = WidgetColors.read(context, widgetData)
        val fontScale = context.resources.configuration.fontScale
        val nowMs = System.currentTimeMillis()
        val timeFmt = SimpleDateFormat("M/d HH:mm", Locale.KOREA)

        appWidgetIds.forEach { widgetId ->
            try {
                val views = RemoteViews(context.packageName, R.layout.notice_widget_layout)
                colors.applyBackground(views, R.id.notice_bg)

                val heightDp = appWidgetManager.getAppWidgetOptions(widgetId)
                    .getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
                    .takeIf { it > 0 }?.toFloat() ?: 150f
                val tall = heightDp >= 210f

                views.setViewVisibility(R.id.notice_top_large, if (tall) View.VISIBLE else View.GONE)
                views.setViewVisibility(R.id.notice_top_compact, if (tall) View.GONE else View.VISIBLE)
                views.setTextColor(R.id.notice_header, colors.title)
                views.setTextColor(R.id.notice_header_large, colors.title)

                val stale = collectedAtMs != null && (nowMs - collectedAtMs) > STALE_AFTER_MS
                val statusText = when {
                    stale -> "갱신이 늦어지고 있어요"
                    collectedAtMs != null -> {
                        val stamp = "${timeFmt.format(Date(collectedAtMs))} 기준"
                        if (tall) "즐겨찾기 게시판 · $stamp" else stamp
                    }
                    tall -> "즐겨찾기 게시판"
                    else -> ""
                }
                val statusColor = if (stale) colors.highlight else colors.muted
                val statusId = if (tall) R.id.notice_status_large else R.id.notice_status_compact
                views.setTextViewText(statusId, statusText)
                views.setTextColor(statusId, statusColor)

                val openNotice = HomeWidgetLaunchIntent.getActivity(
                    context, MainActivity::class.java, Uri.parse("knuemate://notice"),
                )
                views.setOnClickPendingIntent(R.id.notice_root, openNotice)

                val capacity = rowCapacity(heightDp, fontScale, tall)

                if (rows == null || rows.isEmpty()) {
                    views.setViewVisibility(R.id.notice_empty, View.VISIBLE)
                    views.setTextViewText(
                        R.id.notice_empty,
                        if (rows == null) "앱을 한 번 열면\n공지를 불러옵니다." else "즐겨찾기 게시판의 글이 아직 없어요.",
                    )
                    views.setTextColor(R.id.notice_empty, colors.body)
                    ROW_IDS.forEach { views.setViewVisibility(it, View.GONE) }
                } else {
                    views.setViewVisibility(R.id.notice_empty, View.GONE)
                    for (i in ROW_IDS.indices) {
                        val row = rows.getOrNull(i)
                        if (row == null || i >= capacity) {
                            // 글이 적으면 빈 줄이 자리를 지켜 위에서부터 같은 높이로 놓인다.
                            views.setViewVisibility(ROW_IDS[i], if (i < capacity) View.INVISIBLE else View.GONE)
                            continue
                        }
                        views.setViewVisibility(ROW_IDS[i], View.VISIBLE)
                        // 게시판 색 막대 + 굵은 제목, 오른쪽에 게시판 이름(그 색)·날짜.
                        val boardColor = boardColor(row.board, boards, colors.isDark)
                        colors.applyBar(views, BAR_IDS[i], boardColor)
                        views.setTextViewText(TITLE_IDS[i], row.title)
                        views.setTextColor(TITLE_IDS[i], colors.title)
                        views.setTextViewText(BOARD_IDS[i], row.board)
                        views.setTextColor(BOARD_IDS[i], boardColor)
                        views.setTextViewText(DATE_IDS[i], shortDate(row.date))
                        views.setTextColor(DATE_IDS[i], colors.muted)
                        // 학교 링크만 브라우저로 연다. 아니면 앱 공지로.
                        val click = if (linkAllowed(row.link)) {
                            PendingIntent.getActivity(
                                context,
                                widgetId * 10 + i,
                                Intent(Intent.ACTION_VIEW, Uri.parse(row.link)),
                                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                            )
                        } else {
                            openNotice
                        }
                        views.setOnClickPendingIntent(ROW_IDS[i], click)
                    }
                }
                appWidgetManager.updateAppWidget(widgetId, views)
            } catch (e: Exception) {
                Log.e(TAG, "Update Failed", e)
            }
        }
    }

    private fun maybeFetchFeed(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val direct = widgetData.getBoolean("notice_feed_direct", false)
        val base = widgetData.getString("notice_feed_base", null) ?: return
        val boards = parseBoards(widgetData.getString("notice_boards_json", null))
        if (direct || !base.startsWith("https://") || boards.isEmpty()) return

        val now = System.currentTimeMillis()
        val last = widgetData.getLong(FEED_LAST_FETCH_KEY, 0L)
        if (now - last < FEED_MIN_INTERVAL_MS) return

        val pending = goAsync()
        val appContext = context.applicationContext
        val boardSet = boards.toSet()
        thread(name = "notice-widget-feed") {
            try {
                val indexRaw = httpGetText("$base/index.json") ?: return@thread
                val indexBoards = JSONObject(indexRaw).optJSONArray("boards") ?: return@thread
                val oldCache = try {
                    JSONObject(widgetData.getString(FEED_CACHE_KEY, "{}") ?: "{}")
                } catch (_: Exception) {
                    JSONObject()
                }
                val newCache = JSONObject()
                val collected = ArrayList<Row>()
                var oldestFetchedMs: Long? = null

                for (i in 0 until indexBoards.length()) {
                    val b = indexBoards.getJSONObject(i)
                    val category = b.optString("category")
                    if (category !in boardSet) continue
                    val file = b.optString("file")
                    if (file.isBlank()) continue
                    val hash = b.optString("hash")
                    val fetchedAt = b.optString("fetchedAt")
                    parseIsoMillis(fetchedAt)?.let { ms ->
                        if (oldestFetchedMs == null || ms < oldestFetchedMs!!) oldestFetchedMs = ms
                    }

                    val cachedEntry = oldCache.optJSONObject(file)
                    val rowsArray: JSONArray? = if (cachedEntry != null && hash.isNotEmpty() && cachedEntry.optString("hash") == hash) {
                        cachedEntry.optJSONArray("top")
                    } else {
                        val boardRaw = httpGetText("$base/$file")
                        val items = boardRaw?.let { JSONObject(it).optJSONArray("items") }
                        if (items != null) {
                            val fetchedRows = (0 until items.length()).map { idx ->
                                val item = items.getJSONObject(idx)
                                Row(category, item.optString("t"), item.optString("d"), item.optString("l"))
                            }.withIndex().sortedWith { x, y ->
                                val dc = y.value.date.compareTo(x.value.date)
                                if (dc != 0) dc else x.index.compareTo(y.index)
                            }.take(MAX_ROWS).map { it.value }
                            JSONArray().apply {
                                for (r in fetchedRows) {
                                    put(JSONObject().apply {
                                        put("b", r.board)
                                        put("t", r.title)
                                        put("d", r.date)
                                        put("l", r.link)
                                    })
                                }
                            }
                        } else {
                            cachedEntry?.optJSONArray("top")
                        }
                    }

                    if (rowsArray != null) {
                        newCache.put(file, JSONObject().apply {
                            put("category", category)
                            put("hash", hash)
                            put("fetchedAt", fetchedAt)
                            put("top", rowsArray)
                        })
                        for (j in 0 until rowsArray.length()) {
                            val o = rowsArray.getJSONObject(j)
                            collected.add(Row(o.optString("b"), o.optString("t"), o.optString("d"), o.optString("l")))
                        }
                    }
                }

                val merged = ArrayList<Row>()
                parseRows(widgetData.getString("notice_rows_json", null))?.let { merged.addAll(it) }
                merged.addAll(collected)
                val picked = pickNoticeRows(merged, boards, MAX_ROWS)

                val outRows = JSONArray().apply {
                    for (r in picked) {
                        put(JSONObject().apply {
                            put("b", r.board)
                            put("t", r.title)
                            put("d", r.date)
                            put("l", r.link)
                        })
                    }
                }
                val editor = widgetData.edit()
                    .putString(FEED_CACHE_KEY, newCache.toString())
                    .putLong(FEED_LAST_FETCH_KEY, System.currentTimeMillis())
                if (picked.isNotEmpty()) {
                    editor.putString("notice_rows_json", outRows.toString())
                }
                oldestFetchedMs?.let {
                    editor.putString("notice_collected_at", Instant.ofEpochMilli(it).toString())
                }
                editor.apply()

                renderAll(appContext, appWidgetManager, appWidgetIds, widgetData)
            } catch (e: Exception) {
                Log.w(TAG, "공지 위젯 피드 갱신 실패", e)
            } finally {
                pending.finish()
            }
        }
    }
}
