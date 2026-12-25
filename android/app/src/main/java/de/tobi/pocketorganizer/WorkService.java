package de.tobi.pocketorganizer;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.os.IBinder;

/** Haelt die App wach, solange auf die Karte geschrieben wird, auch wenn man kurz die App wechselt. */
public class WorkService extends Service {
    @Override public int onStartCommand(Intent i, int flags, int id) {
        NotificationManager nm = getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel("work", getString(R.string.working), NotificationManager.IMPORTANCE_LOW));
        PendingIntent pi = PendingIntent.getActivity(this, 0, new Intent(this, MainActivity.class), PendingIntent.FLAG_IMMUTABLE);
        Notification n = new Notification.Builder(this, "work").setSmallIcon(R.drawable.ic_stat).setContentTitle(getString(R.string.app_name))
            .setContentText(getString(R.string.working)).setContentIntent(pi).setOngoing(true).build();
        try { startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC); } catch (RuntimeException ignored) { }
        return START_NOT_STICKY;
    }

    @Override public IBinder onBind(Intent i) { return null; }
}
