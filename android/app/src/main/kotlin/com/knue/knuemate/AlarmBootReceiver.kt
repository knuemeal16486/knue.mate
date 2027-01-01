package com.knue.knuemate

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver
import java.time.LocalDateTime
import java.time.ZoneId
import org.json.JSONArray

/**
 * 재부팅·앱 업데이트 뒤 예약 알림을 되살린다.
 *
 * 플러그인은 적어 둔 예약을 시각이 지났어도 그대로 다시 걸어, 지난 알림이 한꺼번에 뜬다.
 * 1.7.0 전까지는 알림을 띄우는 수신기가 등록돼 있지 않아 지난 예약이 기기에 쌓여 있다 —
 * 그대로 두면 업데이트하는 순간 전부 울린다. 그래서 지난 것을 먼저 지운다.
 * 식단 알림은 앱과 백그라운드 작업이 다시 짜므로 지워도 된다.
 */
class AlarmBootReceiver : ScheduledNotificationBootReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            // 이름은 플러그인의 FlutterLocalNotificationsPlugin.SCHEDULED_NOTIFICATIONS와 같아야 한다.
            val prefs = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
            prefs.getString(STORE, null)?.let {
                prefs.edit().putString(STORE, dropPast(it, System.currentTimeMillis())).commit()
            }
        } catch (_: Exception) {
            // 못 읽으면 되살리지 않는다. 다음에 앱을 열면 식단 알림은 다시 예약된다.
            return
        }
        super.onReceive(context, intent)
        refreshActiveWidgets(context)
    }

    private fun refreshActiveWidgets(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val providers = arrayOf(
            MealWidgetProvider::class.java,
            BusWidgetProvider::class.java,
            BusNextWidgetProvider::class.java,
            NoticeWidgetProvider::class.java,
        )
        for (provider in providers) {
            val ids = manager.getAppWidgetIds(ComponentName(context, provider))
            if (ids.isEmpty()) continue
            context.sendBroadcast(
                Intent(context, provider)
                    .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids),
            )
        }
    }

    private fun dropPast(json: String, now: Long): String {
        val all = JSONArray(json)
        val keep = JSONArray()
        for (i in 0 until all.length()) {
            val n = all.getJSONObject(i)
            val at = LocalDateTime.parse(n.getString("scheduledDateTime"))
                .atZone(ZoneId.of(n.getString("timeZoneName"))).toInstant().toEpochMilli()
            if (at > now) keep.put(n)
        }
        return keep.toString()
    }

    private companion object {
        const val STORE = "scheduled_notifications"
    }
}
