package app.rf_uangku;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import androidx.core.app.NotificationCompat;
import java.util.regex.Pattern;
import android.content.SharedPreferences;
import android.os.Bundle;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;
import io.flutter.plugin.common.MethodChannel;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Membaca notifikasi dari aplikasi bank dan e-wallet yang dipantau (hanya bila fitur diaktifkan pengguna).
 * Isi notifikasi hanya disimpan di HP ini (antrean lokal) untuk diurai aplikasi; tidak dikirim ke mana pun.
 */
public class BankNotificationListener extends NotificationListenerService {
    static final String PREFS = "rf_notif";
    static final Object LOCK = new Object();
    private static final int MAX_QUEUE = 100;

    private static final String[] EXACT = {
        "id.dana", "ovo.id", "com.gojek.app", "com.shopee.id", "com.telkom.mwallet",
        "id.co.bri.brimo", "id.bmri.livin", "src.com.bni", "com.btpn.dc", "com.jago.digitalBanking",
        "id.co.bcadigital.blu", "com.bca", "com.bca.mybca.omni.android",
        "id.co.cimbniaga.mobile.android", "net.myinfosys.PermataMobileX", "com.bsm.activity2",
        "com.bnc.finance", "id.co.seabank.android", "com.seabank.seabank",
    };
    private static final String[] PREFIX = {"com.bca", "id.co.bri", "id.bmri", "com.mandiri", "src.com.bni", "com.jago", "id.co.bcadigital"};

    static final String REMINDER_CHANNEL = "rf_bank_reminder";
    static final int REMINDER_ID = 7101;
    private static final Pattern HAS_AMOUNT = Pattern.compile("(?i)(rp|idr)\\.?\\s*\\d");
    private static final Pattern SKIP = Pattern.compile("(?i)(otp|kode verifikasi|kode rahasia|top ?up|isi saldo|promo|cashback|diskon|voucher|login|masuk akun|kata sandi|password)");

    /** Mirip penyaringan di aplikasi: hanya notifikasi bernominal Rp dan bukan OTP/promo yang diingatkan. */
    static boolean looksLikeTransaction(String title, String text) {
        String all = (title == null ? "" : title) + " " + text;
        return HAS_AMOUNT.matcher(all).find() && !SKIP.matcher(all).find();
    }

    /** Pengingat di bilah notifikasi: jumlah transaksi bank yang menunggu dicatat. Ketuk untuk meninjau. */
    static void showReminder(Context context, int count) {
        NotificationManager manager = (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
        if (manager == null) return;
        if (count <= 0) {
            manager.cancel(REMINDER_ID);
            return;
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(new NotificationChannel(REMINDER_CHANNEL, "Pengingat transaksi bank", NotificationManager.IMPORTANCE_DEFAULT));
        }
        Intent open = new Intent(Intent.ACTION_VIEW, Uri.parse("rfuangku://review")).setPackage(context.getPackageName());
        PendingIntent pending = PendingIntent.getActivity(context, 7, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
        String title = count + " transaksi bank menunggu dicatat";
        String text = "Ketuk untuk meninjau dan mencatatnya di RF Uangku.";
        NotificationCompat.Builder builder = new NotificationCompat.Builder(context, REMINDER_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_rf)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(pending)
            .setOnlyAlertOnce(true)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(new NotificationCompat.Builder(context, REMINDER_CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_rf)
                .setContentTitle("RF Uangku")
                .setContentText("Ada transaksi bank menunggu dicatat.")
                .build())
            .setAutoCancel(true);
        manager.notify(REMINDER_ID, builder.build());
    }

    /** Saat Flutter aktif, kirim notifikasi langsung dan kosongkan antrean; bila gagal, antrean tetap untuk dibaca saat aplikasi dibuka. */
    private boolean deliverLive(String payload, int unreviewed) {
        MainActivity.linkChannel.invokeMethod("onBankNotification", payload, new MethodChannel.Result() {
            @Override public void success(Object result) {
                getSharedPreferences(PREFS, MODE_PRIVATE).edit()
                    .putString("queue", "[]").putInt("unreviewed", 0).apply();
                showReminder(getApplicationContext(), 0);
            }
            @Override public void error(String code, String message, Object details) {
                showReminder(getApplicationContext(), unreviewed);
            }
            @Override public void notImplemented() {
                showReminder(getApplicationContext(), unreviewed);
            }
        });
        return true;
    }

    static boolean watched(String pkg) {
        if (pkg == null) return false;
        for (String item : EXACT) if (item.equals(pkg)) return true;
        for (String item : PREFIX) if (pkg.startsWith(item)) return true;
        return false;
    }

    @Override
    public void onNotificationPosted(StatusBarNotification sbn) {
        try {
            SharedPreferences prefs = getSharedPreferences(PREFS, MODE_PRIVATE);
            if (!prefs.getBoolean("enabled", false)) return;
            String pkg = sbn.getPackageName();
            if (!watched(pkg)) return;
            Notification notification = sbn.getNotification();
            if ((notification.flags & Notification.FLAG_GROUP_SUMMARY) != 0) return;
            Bundle extras = notification.extras;
            CharSequence title = extras.getCharSequence(Notification.EXTRA_TITLE);
            CharSequence text = extras.getCharSequence(Notification.EXTRA_BIG_TEXT);
            if (text == null) text = extras.getCharSequence(Notification.EXTRA_TEXT);
            if (text == null) return;

            JSONObject item = new JSONObject();
            item.put("id", pkg + ":" + sbn.getPostTime() + ":" + sbn.getId());
            item.put("pkg", pkg);
            item.put("title", title == null ? "" : title.toString());
            item.put("text", text.toString());
            item.put("time", sbn.getPostTime());

            synchronized (LOCK) {
                JSONArray queue = new JSONArray(prefs.getString("queue", "[]"));
                String id = item.getString("id");
                for (int i = 0; i < queue.length(); i++) {
                    if (id.equals(queue.getJSONObject(i).optString("id"))) return;
                }
                queue.put(item);
                JSONArray trimmed = new JSONArray();
                for (int i = Math.max(0, queue.length() - MAX_QUEUE); i < queue.length(); i++) {
                    trimmed.put(queue.get(i));
                }
                int unreviewed = prefs.getInt("unreviewed", 0);
                boolean remind = looksLikeTransaction(title == null ? "" : title.toString(), text.toString());
                if (remind) unreviewed += 1;
                prefs.edit().putString("queue", trimmed.toString()).putInt("unreviewed", unreviewed).apply();
                if (MainActivity.linkChannel == null || !deliverLive(trimmed.toString(), unreviewed)) {
                    if (remind) showReminder(getApplicationContext(), unreviewed);
                }
            }
        } catch (Exception ignored) {
            // Notifikasi yang tidak bisa dibaca dilewati.
        }
    }
}
