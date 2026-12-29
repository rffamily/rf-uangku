package app.rf_uangku;

import android.Manifest;
import android.app.NotificationManager;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import androidx.core.content.ContextCompat;
import io.flutter.embedding.android.FlutterFragmentActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.util.Iterator;
import org.json.JSONArray;
import org.json.JSONObject;

/** Jembatan native Flutter: data widget, antrean notifikasi bank, izin notifikasi, dan deep link. */
public class MainActivity extends FlutterFragmentActivity {
    private static final String NATIVE_CHANNEL = "app.rf_uangku/native";
    private static final String LINK_CHANNEL = "app.rf_uangku/link";
    private static final int PERM_NOTIF = 7102;
    private static final String[] WIDGET_KEYS = {
        "balance", "income", "expense", "budget", "updated", "accounts", "dues", "insights"
    };

    static MethodChannel linkChannel;
    private String initialAuthLink;
    private String initialDeepLink;

    @Override
    public void configureFlutterEngine(FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        linkChannel = new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), LINK_CHANNEL);
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), NATIVE_CHANNEL)
            .setMethodCallHandler(this::handleNativeCall);
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), LINK_CHANNEL)
            .setMethodCallHandler(this::handleLinkCall);
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        handleDeepLink(getIntent());
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        handleDeepLink(intent);
    }

    private void handleDeepLink(Intent intent) {
        if (intent == null || intent.getData() == null) return;
        Uri uri = intent.getData();
        if (!"rfuangku".equals(uri.getScheme())) return;
        String host = uri.getHost();
        if ("auth".equals(host)) {
            initialAuthLink = uri.toString();
            invokeLink("onAuthLink", initialAuthLink);
        } else if (host != null) {
            initialDeepLink = host;
            invokeLink("onDeepLink", host);
        }
    }

    static void invokeLink(String method, String argument) {
        MethodChannel channel = linkChannel;
        if (channel == null) return;
        try {
            channel.invokeMethod(method, argument);
        } catch (Exception ignored) {
            // Flutter belum siap; deep link tetap tersimpan untuk dibaca saat init.
        }
    }

    private void handleLinkCall(MethodCall call, MethodChannel.Result result) {
        switch (call.method) {
            case "getInitialAuthLink":
                result.success(initialAuthLink);
                return;
            case "getInitialDeepLink":
                result.success(initialDeepLink);
                return;
            default:
                result.notImplemented();
        }
    }

    private void handleNativeCall(MethodCall call, MethodChannel.Result result) {
        switch (call.method) {
            case "updateWidgetData":
                updateWidget((String) call.argument("data"));
                result.success(null);
                return;
            case "getPendingBankNotifications":
                result.success(pendingBankNotifications());
                return;
            case "requestNotificationPermission":
                result.success(requestNotificationPermission());
                return;
            case "getWidgetHidden":
                result.success(WidgetStore.hidden(this));
                return;
            case "setWidgetHidden":
                Boolean hidden = call.argument("hidden");
                WidgetStore.prefs(this).edit()
                    .putBoolean(WidgetStore.HIDDEN, Boolean.TRUE.equals(hidden)).apply();
                WidgetStore.refreshAll(this);
                result.success(null);
                return;
            default:
                result.notImplemented();
        }
    }

    private void updateWidget(String raw) {
        if (raw == null || raw.isEmpty()) return;
        try {
            JSONObject data = new JSONObject(raw);
            SharedPreferences.Editor editor = WidgetStore.prefs(this).edit();
            for (String key : WIDGET_KEYS) {
                if (data.has(key)) editor.putString(key, data.optString(key, ""));
            }
            if (data.has("budgetPct")) editor.putInt("budget_pct", data.optInt("budgetPct", 0));
            JSONObject summaries = data.optJSONObject("summaries");
            if (summaries != null) {
                for (Iterator<String> it = summaries.keys(); it.hasNext(); ) {
                    String key = it.next();
                    editor.putString("sum_" + key, summaries.optString(key, ""));
                }
            }
            JSONObject charts = data.optJSONObject("charts");
            if (charts != null) {
                for (Iterator<String> it = charts.keys(); it.hasNext(); ) {
                    String key = it.next();
                    editor.putString("chart_" + key, charts.optString(key, ""));
                }
            }
            editor.apply();
            WidgetStore.refreshAll(this);
        } catch (Exception ignored) {
            // Data widget yang rusak diabaikan sampai pembaruan berikutnya.
        }
    }

    private String pendingBankNotifications() {
        SharedPreferences prefs = getSharedPreferences(BankNotificationListener.PREFS, Context.MODE_PRIVATE);
        synchronized (BankNotificationListener.LOCK) {
            String queue = prefs.getString("queue", "[]");
            prefs.edit().putString("queue", "[]").putInt("unreviewed", 0).apply();
            BankNotificationListener.showReminder(this, 0);
            return queue;
        }
    }

    private boolean requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true;
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
            == PackageManager.PERMISSION_GRANTED) return true;
        requestPermissions(new String[] {Manifest.permission.POST_NOTIFICATIONS}, PERM_NOTIF);
        return false;
    }
}
