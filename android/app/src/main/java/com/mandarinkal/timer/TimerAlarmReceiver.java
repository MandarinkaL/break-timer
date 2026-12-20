package com.mandarinkal.timer;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;

/** Показывает уведомление о конце перерыва, когда приложение свернуто. */
public class TimerAlarmReceiver extends BroadcastReceiver {
    private static final int NOTIFY_ID = 1001;

    @Override
    public void onReceive(Context ctx, Intent intent) {
        if (MainActivity.visible) return;

        SharedPreferences prefs = ctx.getSharedPreferences("timer_prefs", Context.MODE_PRIVATE);
        String st = prefs.getString("timer_state", "idle");
        long endAt = prefs.getLong("timer_end", 0);
        if (!"running".equals(st) || endAt <= 0 || endAt > System.currentTimeMillis() + 1500) {
            return; // таймер сброшен, на паузе или перезапущен
        }
        int minutes = prefs.getInt("minutes", 5);
        boolean sound = prefs.getBoolean("sound", true);

        NotificationManager nm = (NotificationManager) ctx.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null) return;

        String channelId = sound ? "break_timer" : "break_timer_silent";
        if (Build.VERSION.SDK_INT >= 26) {
            if (nm.getNotificationChannel(channelId) == null) {
                NotificationChannel ch = new NotificationChannel(
                        channelId,
                        sound ? "Таймер: перерыв" : "Таймер: без звука",
                        NotificationManager.IMPORTANCE_HIGH);
                nm.createNotificationChannel(ch);
            }
        }

        Intent open = new Intent(ctx, MainActivity.class);
        open.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= 23) flags |= PendingIntent.FLAG_IMMUTABLE;
        PendingIntent pi = PendingIntent.getActivity(ctx, 0, open, flags);

        Notification.Builder b;
        if (Build.VERSION.SDK_INT >= 26) {
            b = new Notification.Builder(ctx, channelId);
        } else {
            b = new Notification.Builder(ctx);
            b.setPriority(Notification.PRIORITY_HIGH);
        }
        b.setSmallIcon(R.drawable.ic_stat_timer)
                .setContentTitle("Пора сделать перерыв")
                .setContentText("Таймер на " + minutes + " мин закончился. Разомнись и дай глазам отдохнуть.")
                .setStyle(new Notification.BigTextStyle().bigText(
                        "Таймер на " + minutes + " мин закончился. Разомнись и дай глазам отдохнуть."))
                .setAutoCancel(true)
                .setContentIntent(pi)
                .setCategory(Notification.CATEGORY_ALARM);

        try {
            nm.notify(NOTIFY_ID, b.build());
        } catch (SecurityException ignored) {
            // нет разрешения POST_NOTIFICATIONS (Android 13+)
        }
    }
}
