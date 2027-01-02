package de.tobi.sdfiler;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.PendingIntent;
import android.content.ActivityNotFoundException;
import android.content.BroadcastReceiver;
import android.content.ClipData;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.content.pm.PackageInfo;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.ImageDecoder;
import android.graphics.drawable.Drawable;
import android.hardware.usb.UsbDevice;
import android.hardware.usb.UsbManager;
import android.media.MediaScannerConnection;
import android.media.ThumbnailUtils;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.PowerManager;
import android.os.storage.StorageManager;
import android.os.storage.StorageVolume;
import android.provider.OpenableColumns;
import android.provider.Settings;
import android.util.Base64;
import android.util.Size;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import java.io.ByteArrayOutputStream;
import java.io.ByteArrayInputStream;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public class MainActivity extends Activity {
    private static final String ACT_USB = "de.tobi.sdfiler.USB";
    private static final ExecutorService pool = Executors.newCachedThreadPool();
    private static final ExecutorService thumbs = Executors.newFixedThreadPool(3);
    private static final Map<String, FileFs> files = new ConcurrentHashMap<>();
    private static volatile ExFatFs usbFs;
    private static volatile boolean ejected;
    /** taken: an die andere App abgegeben; watch: Karte war schon offen, also auf sie warten; again: nur neu eingelesen. */
    private static volatile boolean taken, watch, again;
    private static volatile String claimed;
    private static volatile int session, serial;
    private static java.util.concurrent.ScheduledExecutorService clock;
    private volatile boolean visible;
    private static Api api;
    private static volatile MainActivity current;
    private static PowerManager.WakeLock wake;
    private static Context app;

    private WebView web;
    private boolean loaded;
    private volatile String zipPath;
    private volatile CompletableFuture<Boolean> asking;
    private BroadcastReceiver usbEvents;
    private StorageManager.StorageVolumeCallback volumes;

    @SuppressLint("SetJavaScriptEnabled")
    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        current = this;
        if (api == null) {
            app = getApplicationContext();
            File[] old = getCacheDir().listFiles((d, n) -> n.startsWith("zip_"));
            if (old != null) for (File f : old) f.delete();
            wake = getSystemService(PowerManager.class).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "SDFileR:work");
            wake.setReferenceCounted(false);
            api = new Api(new Host());
            CardGate.owner = MainActivity::release;
            clock = Executors.newSingleThreadScheduledExecutor();
            clock.scheduleWithFixedDelay(MainActivity::tick, 1500, 1500, java.util.concurrent.TimeUnit.MILLISECONDS);
        }
        web = new WebView(this);
        web.setBackgroundColor(0);
        web.getSettings().setJavaScriptEnabled(true);
        web.setHapticFeedbackEnabled(false);
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return true; }
            @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) { return image(r.getUrl()); }
        });
        web.addJavascriptInterface(new Bridge(), "Android");
        setContentView(web);
        volumes = new StorageManager.StorageVolumeCallback() {
            @Override public void onStateChanged(StorageVolume v) { event("places", "true"); }
        };
        getSystemService(StorageManager.class).registerStorageVolumeCallback(getMainExecutor(), volumes);
        usbEvents = new BroadcastReceiver() {
            @Override public void onReceive(Context c, Intent i) {
                UsbDevice d = i.getParcelableExtra(UsbManager.EXTRA_DEVICE);
                if (ACT_USB.equals(i.getAction())) {
                    CompletableFuture<Boolean> a = asking;
                    if (a != null) a.complete(i.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false));
                    return;
                }
                ejected = false;
                ExFatFs f = usbFs;
                boolean gone = UsbManager.ACTION_USB_DEVICE_DETACHED.equals(i.getAction());
                pool.execute(() -> {
                    if (gone && f != null && d != null && ((UsbDisk) f.device()).deviceName.equals(d.getDeviceName())) closeUsb(f);
                    event("places", "true");
                });
            }
        };
        IntentFilter f = new IntentFilter(ACT_USB);
        f.addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED);
        f.addAction(UsbManager.ACTION_USB_DEVICE_DETACHED);
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(usbEvents, f, RECEIVER_NOT_EXPORTED); else registerReceiver(usbEvents, f);
        incoming(b == null ? getIntent() : null);
        web.loadUrl("file:///android_asset/index.html");
    }

    @Override protected void onDestroy() {
        getSystemService(StorageManager.class).unregisterStorageVolumeCallback(volumes);
        unregisterReceiver(usbEvents);
        if (asking != null) asking.complete(false);
        if (current == this) current = null;
        web.destroy();
        super.onDestroy();
    }

    private final class Bridge {
        @JavascriptInterface public void call(String id, String method, String args) {
            (method.equals("host.thumb") ? thumbs : pool).execute(() -> {
                String r = api.call(method, args);
                js("__cb(" + Json.write(id) + "," + Json.write(r) + ")");
            });
        }
    }

    private void js(String s) { runOnUiThread(() -> { if (!isDestroyed()) web.evaluateJavascript(s, null); }); }
    private void event(String type, String json) { js("window.__ev&&__ev(" + Json.write(type) + "," + Json.write(json) + ")"); }
    private SharedPreferences prefs() { return getSharedPreferences("app", MODE_PRIVATE); }

    // ------------------------------------------------------------ Speicher

    private static List<StorageVolume> removable(Context c) {
        List<StorageVolume> l = new ArrayList<>();
        for (StorageVolume v : c.getSystemService(StorageManager.class).getStorageVolumes())
            if (!v.isPrimary() && v.getUuid() != null && Environment.MEDIA_MOUNTED.equals(v.getState())) l.add(v);
        return l;
    }

    private static File folder(StorageVolume v) {
        List<File> l = new ArrayList<>();
        if (v.getDirectory() != null) l.add(v.getDirectory());
        l.add(new File("/storage/" + v.getUuid()));
        l.add(new File("/mnt/media_rw/" + v.getUuid()));
        for (File f : l) if (f.isDirectory() && f.list() != null) return f;
        return null;
    }

    /** Speicher zu einer Kennung: int, usb oder die UUID einer Karte. */
    static Fs storage(Context c, String id) throws IOException {
        if (id.equals("usb")) {
            ExFatFs f = usbFs;
            if (f != null && !f.present()) { closeUsb(f); f = null; }
            MainActivity a = current;
            if (f == null && a != null) {
                // gerade wieder eingesteckt: gleich weitermachen, aber nur mit derselben Karte
                int old = serial;
                UsbDevice d = a.reader();
                if (watch && !ejected && !taken && d != null && a.getSystemService(UsbManager.class).hasPermission(d)) try { a.openUsb(d); } catch (Exception ignored) { }
                f = usbFs;
                a.event("places", "true");
                if (f != null && f.serial != old) throw new IOException("Jetzt steckt eine andere SD-Karte im Leser.");
            }
            if (f == null) throw new IOException(taken ? "Der Pocket Organizer benutzt gerade die SD-Karte." : "Im Kartenleser steckt keine SD-Karte.");
            return f;
        }
        if (!Environment.isExternalStorageManager()) throw new IOException("Bitte zuerst auf der Startseite den Dateizugriff erlauben.");
        if (id.equals("int")) return files.computeIfAbsent(id, k -> new FileFs(Environment.getExternalStorageDirectory(), "Handy"));
        for (StorageVolume v : removable(c)) if (id.equals(v.getUuid())) {
            File d = folder(v);
            FileFs f = files.get(id);
            if (d != null && f != null && f.root.equals(d)) return f;
            if (d != null) { f = new FileFs(d, v.getDescription(c)); files.put(id, f); return f; }
        }
        throw new IOException("Der Speicher ist nicht mehr verbunden.");
    }

    private static final class Host implements Api.Host {
        @Override public void event(String t, String j) { MainActivity a = current; if (a != null) a.event(t, j); }
        @Override public Fs fs(String id) throws IOException { return storage(app, id); }
        @Override public File cache() { return app.getCacheDir(); }

        @SuppressLint("WakelockTimeout")
        @Override public void working(boolean on) {
            Intent i = new Intent(app, WorkService.class);
            if (on) {
                wake.acquire();
                try { app.startService(i); } catch (RuntimeException ignored) { }
            } else {
                app.stopService(i);
                if (wake.isHeld()) wake.release();
            }
            MainActivity a = current;
            if (a != null) a.runOnUiThread(() -> {
                if (on) a.getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                else a.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            });
        }

        /** Galerie und Musik-Apps erfahren so von neuen, verschobenen und geloeschten Dateien. */
        @Override public void changed(String id, List<String> paths) {
            if (id.equals("usb")) return;
            pool.execute(() -> {
                try {
                    FileFs f = (FileFs) storage(app, id);
                    List<String> l = new ArrayList<>();
                    for (String p : paths) add(f.file(p), l, 0);
                    for (int i = 0; i < l.size(); i += 500) MediaScannerConnection.scanFile(app, l.subList(i, Math.min(l.size(), i + 500)).toArray(new String[0]), null, null);
                } catch (IOException ignored) { }
            });
        }

        private void add(File f, List<String> l, int depth) {
            if (l.size() >= 20000 || (depth > 0 && f.getName().startsWith("."))) return;
            l.add(f.getPath());
            File[] c = depth < 8 ? f.listFiles() : null;
            if (c != null) for (File x : c) add(x, l, depth + 1);
        }

        @Override public Object special(String m, Map<String, Object> a) throws Exception {
            MainActivity c = current;
            if (c == null) throw new IOException("App geschlossen");
            return c.special(m, a);
        }
    }

    private Object places() {
        List<Object> l = new ArrayList<>();
        boolean all = Environment.isExternalStorageManager();
        if (all) {
            place(l, "int", "Handy-Speicher", "phone");
            for (StorageVolume v : removable(this)) place(l, v.getUuid(), v.getDescription(this), "card");
        }
        UsbDevice d = reader();
        if (usbFs == null && d != null && !ejected && !taken && getSystemService(UsbManager.class).hasPermission(d)) {
            try { openUsb(d); } catch (Exception e) { android.util.Log.w("SDFileR", "USB", e); }
        }
        ExFatFs u = usbFs;
        if (u != null && !u.device().alive()) { closeUsb(u); u = null; }
        if (u != null) place(l, "usb", u.hasLabel() ? u.label() : "SD-Karte (exFAT)", "usb");
        Map<String, Object> r = new LinkedHashMap<>();
        r.put("places", l);
        r.put("all", all);
        r.put("reader", u == null && d != null && removable(this).isEmpty());
        r.put("prefs", prefs().getString("ui", ""));
        r.put("zip", all ? zipPath : null);
        if (all) zipPath = null;
        return r;
    }

    private void place(List<Object> l, String id, String name, String kind) {
        try {
            Fs f = storage(this, id);
            long[] s = f.space();
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("id", id);
            m.put("name", name);
            m.put("kind", kind);
            m.put("ses", id.equals("usb") ? session : 0);
            m.put("key", id.equals("usb") ? serial : 0);
            m.put("free", s[0]);
            m.put("total", s[1]);
            m.put("trash", f.stat(Engine.TRASH) != null);
            l.add(m);
        } catch (IOException e) { android.util.Log.w("SDFileR", id, e); }
    }

    // ------------------------------------------------------------ Kartenleser direkt (exFAT)

    private UsbDevice reader() {
        for (UsbDevice d : getSystemService(UsbManager.class).getDeviceList().values()) if (UsbDisk.storage(d) != null) return d;
        return null;
    }

    private static void closeUsb(ExFatFs f) {
        if (usbFs == f) usbFs = null;
        try { f.device().close(); } catch (IOException ignored) { }
    }

    /** Android hat Vorrang: erst wenn es die Karte nicht selbst einbinden kann, wird der Leser uebernommen. */
    private boolean androidMounted() throws InterruptedException {
        for (int i = 0; i < 24; i++) {
            if (!removable(this).isEmpty()) return true;
            for (StorageVolume v : getSystemService(StorageManager.class).getStorageVolumes())
                if (!v.isPrimary() && Environment.MEDIA_UNMOUNTABLE.equals(v.getState())) return false;
            Thread.sleep(250);
        }
        return false;
    }

    /** Fuer die andere App: zu Ende schreiben und den Leser freigeben. */
    private static String release() {
        if (!api.hold()) return "busy";
        try {
            ExFatFs f = usbFs;
            if (f == null) return "free";
            try { f.sync(); } catch (IOException ignored) { }
            taken = true;
            closeUsb(f);
        } finally { api.free(); }
        MainActivity a = current;
        if (a != null) a.event("places", "true");
        return "released";
    }

    /** Merkt alle anderthalb Sekunden, ob die Karte herausgezogen oder wieder eingesteckt wurde. */
    private static void tick() {
        try {
            MainActivity a = current;
            if (a == null || !a.visible || api.isBusy()) return;
            ExFatFs f = usbFs;
            if (f != null) {
                if (!f.present()) { closeUsb(f); a.event("places", "true"); }
                return;
            }
            if (!watch || ejected || taken) return;
            UsbDevice d = a.reader();
            if (d == null || !a.getSystemService(UsbManager.class).hasPermission(d)) return;
            try { a.openUsb(d); a.event("places", "true"); } catch (UsbDisk.NoCard e) { /* weiter warten */ } catch (IOException e) { if (!"busy".equals(e.getMessage())) watch = false; }
        } catch (Exception e) { android.util.Log.w("Karte", e); }
    }

    /** Zurueck in der App: Inzwischen kann die Karte am PC oder in der anderen App gewesen sein, also frisch einlesen. */
    private static void fresh() {
        taken = false;
        ExFatFs f = usbFs;
        if (f == null || !api.hold()) return;
        try { boolean same = f.present(); closeUsb(f); again = same; } finally { api.free(); }
    }

    private void openUsb(UsbDevice d) throws Exception {
        if (usbFs != null && usbFs.device().alive()) return;
        String r = CardGate.ask(this);
        if (r.equals("busy")) throw new IOException("busy");
        synchronized (MainActivity.class) {
            if (usbFs != null && usbFs.device().alive()) return;
            // Den Leser einmal uebernommen, bindet Android ihn bis zum Abziehen nicht mehr selbst ein
            if (!r.equals("released") && !d.getDeviceName().equals(claimed) && androidMounted()) throw new IOException("Android hat die Karte selbst geöffnet. Sie erscheint als eigener Speicher auf der Startseite.");
            claimed = d.getDeviceName();
            UsbDisk disk = new UsbDisk(getSystemService(UsbManager.class), d);
            boolean ok = false;
            try {
                ExFatFs f = ExFatFs.open(disk);
                if (f == null) throw new IOException("Auf dieser Karte ist kein exFAT-Laufwerk.");
                if (!again || f.serial != serial) session++;
                again = false;
                serial = f.serial;
                usbFs = f;
                watch = true;
                ok = true;
            } finally { if (!ok) disk.close(); }
        }
    }

    private Object askUsb() throws Exception {
        UsbDevice d = reader();
        if (d == null) throw new IOException("Kein Kartenleser gefunden. Steckt er richtig im Handy?");
        UsbManager m = getSystemService(UsbManager.class);
        if (!m.hasPermission(d)) {
            CompletableFuture<Boolean> a = new CompletableFuture<>();
            if (asking != null) asking.complete(false);
            asking = a;
            int fl = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 31 ? PendingIntent.FLAG_MUTABLE : 0);
            m.requestPermission(d, PendingIntent.getBroadcast(this, 0, new Intent(ACT_USB).setPackage(getPackageName()), fl));
            if (!a.get()) throw new IOException("Ohne die USB-Erlaubnis kann die App die Karte nicht lesen.");
        }
        ejected = false;
        taken = false;
        watch = true;
        try { openUsb(d); } catch (IOException e) { throw "busy".equals(e.getMessage()) ? new IOException("Der Pocket Organizer arbeitet gerade auf der Karte. Warte, bis er fertig ist, und versuche es dann noch einmal.") : e; }
        return "ok";
    }

    private Object eject(String id) throws IOException {
        if (api.isBusy()) throw new IOException("Es läuft noch ein anderer Vorgang.");
        if (!id.equals("usb")) return "settings";
        ExFatFs f = usbFs;
        if (f != null) { f.sync(); ejected = true; closeUsb(f); }
        return "ok";
    }

    // ------------------------------------------------------------ Oeffnen, Teilen, Vorschaubilder

    private Object special(String m, Map<String, Object> a) throws Exception {
        String p = Api.str(a, "p"), path = Api.str(a, "path");
        Engine.checkRel(path);
        switch (m) {
            case "places": return places();
            case "savePrefs": prefs().edit().putString("ui", Api.str(a, "v")).apply(); return true;
            case "usb": return askUsb();
            case "eject": return eject(Api.str(a, "id"));
            case "storage": startActivity(new Intent(Settings.ACTION_INTERNAL_STORAGE_SETTINGS)); return true;
            case "allFiles": startActivity(new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:" + getPackageName()))); return true;
            case "thumb": return thumb(p, path);
            case "open": {
                String n = Engine.leaf(path);
                Intent i = new Intent(Intent.ACTION_VIEW).setDataAndType(ShareProvider.uri(p, path), Api.flag(a, "ask") ? any(ShareProvider.mime(n)) : ShareProvider.mime(n)).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                try { startActivity(Api.flag(a, "ask") ? Intent.createChooser(i, n) : i); }
                catch (ActivityNotFoundException e) { throw new IOException("Für diese Datei ist keine passende App installiert."); }
                return true;
            }
            case "share": {
                ArrayList<Uri> l = new ArrayList<>();
                String type = null;
                for (String x : Api.list(a, "paths")) {
                    l.add(ShareProvider.uri(p, x));
                    String t = ShareProvider.mime(Engine.leaf(x));
                    type = type == null || type.equals(t) ? t : type.split("/")[0].equals(t.split("/")[0]) ? t.split("/")[0] + "/*" : "*/*";
                }
                if (l.isEmpty()) return false;
                if (l.size() > 500) throw new IOException("Bitte höchstens 500 Dateien auf einmal teilen. Tipp: vorher als ZIP packen.");
                Intent i = new Intent(l.size() == 1 ? Intent.ACTION_SEND : Intent.ACTION_SEND_MULTIPLE).setType(type).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                if (l.size() == 1) i.putExtra(Intent.EXTRA_STREAM, l.get(0)); else i.putParcelableArrayListExtra(Intent.EXTRA_STREAM, l);
                ClipData c = ClipData.newRawUri("", l.get(0));
                for (int k = 1; k < l.size(); k++) c.addItem(new ClipData.Item(l.get(k)));
                i.setClipData(c);
                startActivity(Intent.createChooser(i, null));
                return true;
            }
            default: throw new IOException("unbekannt: " + m);
        }
    }

    private static String any(String mime) { return mime.equals("application/octet-stream") ? "*/*" : mime; }

    private static String data(Bitmap b) {
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        boolean png = b.hasAlpha();
        b.compress(png ? Bitmap.CompressFormat.PNG : Bitmap.CompressFormat.JPEG, 78, o);
        return "data:image/" + (png ? "png" : "jpeg") + ";base64," + Base64.encodeToString(o.toByteArray(), Base64.NO_WRAP);
    }

    private static Bitmap decode(byte[] b, int max) throws IOException {
        return ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(b)), (d, i, s) -> {
            int w = i.getSize().getWidth(), h = i.getSize().getHeight();
            float k = Math.min(1f, (float) max / Math.max(w, h));
            d.setTargetSize(Math.max(1, Math.round(w * k)), Math.max(1, Math.round(h * k)));
            d.setAllocator(ImageDecoder.ALLOCATOR_SOFTWARE);
        });
    }

    /** Bilder fuer die Grossansicht: https://sdfiler.local/i/Speicher/Pfad. Alles andere bleibt gesperrt. */
    private WebResourceResponse image(Uri u) {
        if (!"sdfiler.local".equals(u.getHost())) return null;
        try {
            List<String> s = u.getPathSegments();
            if (s.size() < 3 || !s.get(0).equals("i")) throw new IOException("?");
            String path = String.join("/", s.subList(2, s.size())), m = ShareProvider.mime(path);
            Engine.checkRel(path);
            if (!m.startsWith("image/")) throw new IOException("kein Bild");
            Fs f = storage(this, s.get(1));
            Fs.E e = f.stat(path);
            if (e == null || e.dir || e.size > 200L << 20) throw new IOException("nicht lesbar");
            if (!m.matches("image/(jpe?g|png|gif|webp|bmp|x-ms-bmp|avif)")) {
                // HEIC und andere Formate kann die Webansicht nicht, Android schon
                try (InputStream in = f.in(path)) {
                    ByteArrayOutputStream o = new ByteArrayOutputStream();
                    decode(Engine.bytes(in), 4096).compress(Bitmap.CompressFormat.JPEG, 92, o);
                    return new WebResourceResponse("image/jpeg", null, new ByteArrayInputStream(o.toByteArray()));
                }
            }
            return new WebResourceResponse(m, null, new java.io.BufferedInputStream(f.in(path), 131072));
        } catch (IOException | RuntimeException e) {
            return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found", new java.util.HashMap<>(), new ByteArrayInputStream(new byte[0]));
        }
    }

    private String thumb(String p, String path) {
        try {
            Fs f = storage(this, p);
            if (!(f instanceof FileFs)) {
                // von der exFAT-Karte nur Bilder, und nicht waehrend dort gearbeitet wird
                Fs.E e = f.stat(path);
                if (e == null || api.isBusy() || e.size > 24 << 20 || !ShareProvider.mime(e.name).startsWith("image/")) return "";
                try (InputStream in = f.in(path)) { return data(decode(Engine.bytes(in), 256)); }
            }
            File x = ((FileFs) f).file(path);
            String m = ShareProvider.mime(x.getName());
            Bitmap b;
            if (x.getName().toLowerCase().endsWith(".apk")) {
                PackageInfo i = getPackageManager().getPackageArchiveInfo(x.getPath(), 0);
                if (i == null || i.applicationInfo == null) return "";
                i.applicationInfo.sourceDir = i.applicationInfo.publicSourceDir = x.getPath();
                Drawable d = i.applicationInfo.loadIcon(getPackageManager());
                b = Bitmap.createBitmap(160, 160, Bitmap.Config.ARGB_8888);
                d.setBounds(0, 0, 160, 160);
                d.draw(new Canvas(b));
            } else if (m.startsWith("video/")) b = ThumbnailUtils.createVideoThumbnail(x, new Size(256, 256), null);
            else b = ThumbnailUtils.createImageThumbnail(x, new Size(256, 256), null);
            return data(b);
        } catch (IOException | RuntimeException e) { return ""; }
    }

    // ------------------------------------------------------------ ZIP von aussen und Lebenszyklus

    /** "Oeffnen mit SD FileR": das ZIP finden oder nach Download legen und anzeigen. */
    private void incoming(Intent i) {
        if (i == null || !Intent.ACTION_VIEW.equals(i.getAction()) || i.getData() == null) return;
        Uri u = i.getData();
        pool.execute(() -> {
            try {
                Fs f = storage(this, "int");
                String name = "Archiv.zip";
                long size = -1;
                try (android.database.Cursor c = getContentResolver().query(u, new String[]{OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE}, null, null, null)) {
                    if (c != null && c.moveToFirst()) { if (c.getString(0) != null) name = c.getString(0); if (!c.isNull(1)) size = c.getLong(1); }
                }
                name = name.replaceAll("[\\\\/:*?\"<>|\\x00-\\x1f]", "_");
                if (!name.toLowerCase().endsWith(".zip")) name += ".zip";
                String p = "Download/" + name;
                Fs.E e = f.stat(p);
                if (e == null || size < 0 || e.size != size) {
                    p = Engine.unique(f, p);
                    try (InputStream in = getContentResolver().openInputStream(u); OutputStream o = f.out(p)) {
                        byte[] b = new byte[131072];
                        int k;
                        while ((k = in.read(b)) > 0) o.write(b, 0, k);
                    }
                }
                zipPath = p;
                if (loaded) { zipPath = null; js("__zip(" + Json.write(p) + ")"); }
            } catch (IOException | RuntimeException e) { android.util.Log.w("SDFileR", "ZIP", e); }
        });
    }

    @Override protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        loaded = true;
        if (UsbManager.ACTION_USB_DEVICE_ATTACHED.equals(i.getAction())) { ejected = false; event("places", "true"); }
        incoming(i);
    }

    @Override protected void onStart() { super.onStart(); visible = true; }

    @Override protected void onStop() { visible = false; super.onStop(); }

    @Override protected void onRestart() {
        super.onRestart();
        loaded = true;
        pool.execute(() -> { fresh(); event("places", "true"); js("window.__resume&&__resume()"); });
    }

    @Override public void onBackPressed() {
        web.evaluateJavascript("window.__back&&__back()", r -> { if (!"true".equals(r)) super.onBackPressed(); });
    }
}
