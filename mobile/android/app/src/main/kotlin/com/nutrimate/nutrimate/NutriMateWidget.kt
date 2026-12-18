package com.nutrimate.nutrimate

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Home-screen widget: today's water and the fasting status, written by the app (lib/features/widget). */
class NutriMateWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.nutrimate_widget).apply {
                setTextViewText(R.id.widget_water, widgetData.getString("water_line", null) ?: context.getString(R.string.widget_open_app))
                setTextViewText(R.id.widget_fast, widgetData.getString("fast_line", null) ?: "")
                setOnClickPendingIntent(R.id.widget_root, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java))
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
