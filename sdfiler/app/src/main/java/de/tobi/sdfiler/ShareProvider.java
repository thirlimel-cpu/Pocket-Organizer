package de.tobi.sdfiler;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.ParcelFileDescriptor;
import android.os.ProxyFileDescriptorCallback;
import android.os.storage.StorageManager;
import android.provider.OpenableColumns;
import android.system.ErrnoException;
import android.system.OsConstants;
import android.webkit.MimeTypeMap;

import java.io.FileNotFoundException;
import java.io.IOException;
import java.util.List;
import java.util.Locale;

/** Gibt einzelne Dateien zum Ansehen oder Teilen an andere Apps, nur lesend und nur die freigegebenen. */
public class ShareProvider extends ContentProvider {
    static final String AUTH = "de.tobi.sdfiler.dateien";
    private static HandlerThread thread;

    static Uri uri(String place, String path) {
        return new Uri.Builder().scheme("content").authority(AUTH).appendPath(place).appendEncodedPath(Uri.encode(path, "/")).build();
    }

    static String mime(String name) {
        int i = name.lastIndexOf('.');
        String x = i < 0 ? "" : name.substring(i + 1).toLowerCase(Locale.ROOT);
        String m = MimeTypeMap.getSingleton().getMimeTypeFromExtension(x);
        if (m != null) return m;
        return ("md json log ini cfg yml yaml csv").contains(x) && !x.isEmpty() ? "text/plain" : "application/octet-stream";
    }

    private static String[] split(Uri u) throws IOException {
        List<String> s = u.getPathSegments();
        if (s.size() < 2) throw new IOException("?");
        String p = String.join("/", s.subList(1, s.size()));
        Engine.checkRel(p);
        return new String[]{s.get(0), p};
    }

    @Override public boolean onCreate() { return true; }
    @Override public String getType(Uri u) { return mime(String.valueOf(u.getLastPathSegment())); }

    @Override public Cursor query(Uri u, String[] cols, String s, String[] a, String o) {
        if (cols == null) cols = new String[]{OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE};
        MatrixCursor c = new MatrixCursor(cols);
        try {
            String[] p = split(u);
            Fs.E e = MainActivity.storage(getContext(), p[0]).stat(p[1]);
            if (e == null) return c;
            Object[] r = new Object[cols.length];
            for (int i = 0; i < cols.length; i++) r[i] = OpenableColumns.DISPLAY_NAME.equals(cols[i]) ? e.name : OpenableColumns.SIZE.equals(cols[i]) ? (Object) e.size : null;
            c.addRow(r);
        } catch (IOException ignored) { }
        return c;
    }

    @Override public ParcelFileDescriptor openFile(Uri u, String mode) throws FileNotFoundException {
        if (!mode.equals("r")) throw new FileNotFoundException("nur lesen");
        try {
            String[] p = split(u);
            Fs f = MainActivity.storage(getContext(), p[0]);
            if (f instanceof FileFs) return ParcelFileDescriptor.open(((FileFs) f).file(p[1]), ParcelFileDescriptor.MODE_READ_ONLY);
            ExFatFs.Reader r = ((ExFatFs) f).new Reader(p[1]);
            synchronized (ShareProvider.class) {
                if (thread == null) { thread = new HandlerThread("exfat-lesen"); thread.start(); }
            }
            StorageManager sm = (StorageManager) getContext().getSystemService(Context.STORAGE_SERVICE);
            return sm.openProxyFileDescriptor(ParcelFileDescriptor.MODE_READ_ONLY, new ProxyFileDescriptorCallback() {
                @Override public long onGetSize() { return r.size; }
                @Override public int onRead(long off, int n, byte[] b) throws ErrnoException {
                    try { return r.read(off, b, n); } catch (IOException e) { throw new ErrnoException("read", OsConstants.EIO); }
                }
                @Override public void onRelease() { }
            }, new Handler(thread.getLooper()));
        } catch (FileNotFoundException e) { throw e; } catch (IOException e) { throw new FileNotFoundException(e.getMessage()); }
    }

    @Override public Uri insert(Uri u, ContentValues v) { throw new UnsupportedOperationException(); }
    @Override public int delete(Uri u, String s, String[] a) { throw new UnsupportedOperationException(); }
    @Override public int update(Uri u, ContentValues v, String s, String[] a) { throw new UnsupportedOperationException(); }
}
