package PACKAGE_NAME

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** SmartHealth AI home-screen widget: today's mission, last reading and streak. */
class SmartHealthWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        appWidgetIds.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.smarthealth_widget).apply {
                setTextViewText(R.id.widget_mission, widgetData.getString("mission", "SmartHealth AI"))
                setTextViewText(R.id.widget_last, widgetData.getString("last", ""))
                setTextViewText(R.id.widget_streak, widgetData.getString("streak", ""))
                setOnClickPendingIntent(R.id.widget_root, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java))
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
