package de.tobi.pocketorganizer;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.PowerManager;
import android.os.storage.StorageManager;
import android.os.storage.StorageVolume;
import android.provider.DocumentsContract;
import android.provider.Settings;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceRequest;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public class MainActivity extends Activity implements Api.Host {
    private static final int PICK = 7;
    private static Core core;
    private static Api api;
    private static MainActivity current;
    private static PowerManager.WakeLock wake;
    private static final ExecutorService pool = Executors.newCachedThreadPool();

    private WebView web;
    private CompletableFuture<Uri> picking;
    private StorageManager.StorageVolumeCallback volumes;

    @SuppressLint("SetJavaScriptEnabled")
    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        current = this;
        if (core == null) {
            core = new Core(getFilesDir(), getCacheDir());
            try {
                core.loadTexts(asset("texts.json"));
                core.loadCoreData(asset("coredata.txt"));
            } catch (IOException e) { throw new IllegalStateException(e); }
            String l = Locale.getDefault().getLanguage();
            core.lang = prefs().getInt("lang", l.equals("de") ? 0 : l.equals("es") ? 2 : 1);
            wake = getSystemService(PowerManager.class).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PocketOrganizer:work");
            wake.setReferenceCounted(false);
            api = new Api(core, new Relay());
        }
        web = new WebView(this);
        web.setBackgroundColor(0);
        web.getSettings().setJavaScriptEnabled(true);
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return true; }
        });
        web.addJavascriptInterface(new Bridge(), "Android");
        setContentView(web);
        web.loadUrl("file:///android_asset/index.html");
        volumes = new StorageManager.StorageVolumeCallback() {
            @Override public void onStateChanged(StorageVolume v) { event("card", "true"); }
        };
        getSystemService(StorageManager.class).registerStorageVolumeCallback(getMainExecutor(), volumes);
    }

    @Override protected void onDestroy() {
        getSystemService(StorageManager.class).unregisterStorageVolumeCallback(volumes);
        if (picking != null) picking.complete(null);
        if (current == this) current = null;
        web.destroy();
        super.onDestroy();
    }

    /** Die Logik ueberlebt ein Neuerstellen der Oberflaeche und spricht immer mit der aktuellen. */
    private static final class Relay implements Api.Host {
        private static MainActivity a() {
            MainActivity a = current;
            if (a == null) throw new IllegalStateException("App geschlossen");
            return a;
        }
        @Override public void event(String t, String j) { MainActivity a = current; if (a != null) a.event(t, j); }
        @Override public void findCard() { a().findCard(); }
        @Override public Fs phone() { return new FileFs(Environment.getExternalStorageDirectory(), "Handy"); }
        @Override public String phoneDir() { return Environment.DIRECTORY_DOWNLOADS + "/" + Core.BACKUPS; }
        @Override public boolean allFiles() { return Environment.isExternalStorageManager(); }
        @Override public void working(boolean on, String t) { MainActivity a = current; if (a != null) a.working(on, t); else if (!on) wake.release(); }
        @Override public Object special(String m, Map<String, Object> x) throws Exception { return a().special(m, x); }
    }

    private final class Bridge {
        @JavascriptInterface public void call(String id, String method, String args) {
            pool.execute(() -> {
                String r = api.call(method, args);
                js("__cb(" + Json.write(id) + "," + Json.write(r) + ")");
            });
        }
    }

    private void js(String s) { runOnUiThread(() -> { if (!isDestroyed()) web.evaluateJavascript(s, null); }); }

    private SharedPreferences prefs() { return getSharedPreferences("app", MODE_PRIVATE); }

    private String asset(String n) throws IOException { try (InputStream in = getAssets().open(n)) { return Core.utf8(in); } }

    @Override public void event(String type, String json) { js("window.__ev&&__ev(" + Json.write(type) + "," + Json.write(json) + ")"); }

    @Override public Fs phone() { return null; }
    @Override public String phoneDir() { return ""; }
    @Override public boolean allFiles() { return Environment.isExternalStorageManager(); }

    @SuppressLint("WakelockTimeout")
    @Override public void working(boolean on, String title) {
        Intent i = new Intent(getApplicationContext(), WorkService.class);
        if (on) {
            wake.acquire();
            try { getApplicationContext().startService(i); } catch (RuntimeException ignored) { }
        } else {
            getApplicationContext().stopService(i);
            if (wake.isHeld()) wake.release();
        }
        runOnUiThread(() -> {
            if (on) getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            else getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        });
    }

    // ------------------------------------------------------------ Karte finden

    private List<StorageVolume> removable() {
        List<StorageVolume> l = new ArrayList<>();
        for (StorageVolume v : getSystemService(StorageManager.class).getStorageVolumes())
            if (!v.isPrimary() && v.getUuid() != null && Environment.MEDIA_MOUNTED.equals(v.getState())) l.add(v);
        return l;
    }

    private String label(String uuid) {
        for (StorageVolume v : removable()) if (v.getUuid().equalsIgnoreCase(uuid)) return v.getDescription(this);
        return "SD";
    }

    @Override public synchronized void findCard() {
        if (Environment.isExternalStorageManager()) {
            for (StorageVolume v : removable()) {
                List<File> c = new ArrayList<>();
                if (v.getDirectory() != null) c.add(v.getDirectory());
                c.add(new File("/storage/" + v.getUuid()));
                c.add(new File("/mnt/media_rw/" + v.getUuid()));
                for (File f : c) {
                    Fs fs = new FileFs(f, v.getDescription(this));
                    if (Core.isCard(fs) && writable(f)) { core.fs = fs; return; }
                }
            }
        }
        String t = prefs().getString("tree", null);
        if (t != null) {
            Fs fs = saf(Uri.parse(t));
            if (Core.isCard(fs)) { core.fs = fs; return; }
        }
        for (android.content.UriPermission p : getContentResolver().getPersistedUriPermissions()) {
            if (!p.isWritePermission()) continue;
            Fs fs = saf(p.getUri());
            if (Core.isCard(fs)) { core.fs = fs; return; }
        }
        core.fs = null;
    }

    private Fs saf(Uri tree) {
        String id = DocumentsContract.getTreeDocumentId(tree);
        return new SafFs(getContentResolver(), tree, label(id.split(":")[0]));
    }

    private static boolean writable(File root) {
        File t = new File(root, ".pocket_organizer_test");
        try { return (t.createNewFile() || t.exists()) && t.delete(); } catch (IOException e) { return false; }
    }

    @Override public Object special(String m, Map<String, Object> a) throws Exception {
        switch (m) {
            case "saveLang": prefs().edit().putInt("lang", core.lang).apply(); return true;
            case "pick": return pick();
            case "open": {
                String u = String.valueOf(a.get("url"));
                if (!u.startsWith("https://") && !u.startsWith("http://")) throw new IOException("Link?");
                startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(u)));
                return true;
            }
            case "storage": startActivity(new Intent(Settings.ACTION_INTERNAL_STORAGE_SETTINGS)); return true;
            case "allFiles":
                startActivity(new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:" + getPackageName())));
                return true;
            default: throw new IOException("unbekannt: " + m);
        }
    }

    private String pick() throws Exception {
        List<StorageVolume> v = removable();
        Intent i = v.isEmpty() ? new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE) : v.get(0).createOpenDocumentTreeIntent();
        String at = getIntent().getStringExtra("pickAt");
        if (at != null) i.putExtra(DocumentsContract.EXTRA_INITIAL_URI, DocumentsContract.buildDocumentUri("com.android.externalstorage.documents", at));
        CompletableFuture<Uri> f = new CompletableFuture<>();
        runOnUiThread(() -> {
            if (picking != null) picking.complete(null);
            picking = f;
            try { startActivityForResult(i, PICK); } catch (RuntimeException e) { f.completeExceptionally(e); }
        });
        Uri u = f.get();
        if (u == null) return "none";
        int fl = Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION;
        getContentResolver().takePersistableUriPermission(u, fl);
        if (!Core.isCard(saf(u))) { getContentResolver().releasePersistableUriPermission(u, fl); return "wrong"; }
        prefs().edit().putString("tree", u.toString()).apply();
        return "ok";
    }

    @Override protected void onActivityResult(int req, int res, Intent d) {
        super.onActivityResult(req, res, d);
        if (req == PICK && picking != null) { picking.complete(res == RESULT_OK && d != null ? d.getData() : null); picking = null; }
    }

    @Override protected void onRestart() {
        super.onRestart();
        if (picking == null) event("card", "true");
    }

    @Override public void onBackPressed() {
        web.evaluateJavascript("window.__back&&__back()", r -> { if (!"true".equals(r)) super.onBackPressed(); });
    }
}
