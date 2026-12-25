package de.tobi.pocketorganizer;

import android.content.ContentResolver;
import android.database.Cursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import android.provider.DocumentsContract;
import android.provider.DocumentsContract.Document;

import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/** Zugriff ueber den vom Nutzer im Systemdialog freigegebenen Ordner. */
final class SafFs implements Fs {
    private static final String[] COLS = {Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE, Document.COLUMN_SIZE};
    private final ContentResolver cr;
    private final Uri tree;
    private final String rootId, label;
    private final Set<String> known = Collections.synchronizedSet(new HashSet<>());

    SafFs(ContentResolver cr, Uri tree, String label) {
        this.cr = cr;
        this.tree = tree;
        this.label = label;
        this.rootId = DocumentsContract.getTreeDocumentId(tree);
    }

    private String id(String rel) {
        if (rel.isEmpty()) return rootId;
        return rootId.endsWith(":") || rootId.endsWith("/") ? rootId + rel : rootId + "/" + rel;
    }

    private Uri uri(String rel) { return DocumentsContract.buildDocumentUriUsingTree(tree, id(rel)); }

    private static String parent(String rel) { int i = rel.lastIndexOf('/'); return i < 0 ? "" : rel.substring(0, i); }

    private static String leaf(String rel) { return rel.substring(rel.lastIndexOf('/') + 1); }

    private static E entry(Cursor c) {
        boolean dir = Document.MIME_TYPE_DIR.equals(c.getString(1));
        return new E(c.getString(0), dir, dir || c.isNull(2) ? 0 : c.getLong(2));
    }

    private E query(String rel) {
        try (Cursor c = cr.query(uri(rel), COLS, null, null, null)) {
            return c != null && c.moveToFirst() ? entry(c) : null;
        } catch (RuntimeException e) { return null; }
    }

    /** Unterscheidet "gibt es nicht" von "Karte weg". */
    private void alive() throws IOException {
        if (query("") == null) throw new IOException("SD: " + label + " ?");
    }

    @Override public E stat(String rel) throws IOException {
        E e = query(rel);
        if (e == null) alive();
        return e;
    }

    @Override public List<E> list(String rel) throws IOException {
        List<E> l = new ArrayList<>();
        Uri u = DocumentsContract.buildChildDocumentsUriUsingTree(tree, id(rel));
        try (Cursor c = cr.query(u, COLS, null, null, null)) {
            if (c != null) {
                while (c.moveToNext()) l.add(entry(c));
                if (!l.isEmpty()) return l;
            }
        } catch (RuntimeException e) {
            alive();
            if (query(rel) != null) throw new IOException(rel + ": " + e.getMessage(), e);
            return l;
        }
        alive();
        return l;
    }

    @Override public InputStream in(String rel) throws IOException {
        try {
            InputStream in = cr.openInputStream(uri(rel));
            if (in == null) throw new IOException(rel);
            return in;
        } catch (RuntimeException e) { throw new IOException(rel + ": " + e.getMessage(), e); }
    }

    @Override public OutputStream out(String rel) throws IOException {
        try {
            if (stat(rel) == null) {
                mkdirs(parent(rel));
                create(rel, "application/octet-stream");
            }
            final ParcelFileDescriptor fd = cr.openFileDescriptor(uri(rel), "rwt");
            if (fd == null) throw new IOException(rel);
            return new FileOutputStream(fd.getFileDescriptor()) {
                private boolean closed;
                @Override public void close() throws IOException {
                    if (closed) return;
                    closed = true;
                    try { flush(); getFD().sync(); } finally { try { super.close(); } finally { fd.close(); } }
                }
            };
        } catch (RuntimeException e) { throw new IOException(rel + ": " + e.getMessage(), e); }
    }

    private void create(String rel, String mime) throws IOException {
        Uri n = DocumentsContract.createDocument(cr, uri(parent(rel)), mime, leaf(rel));
        if (n == null) throw new IOException("nicht angelegt: " + rel);
        if (!DocumentsContract.getDocumentId(n).equalsIgnoreCase(id(rel))) {
            DocumentsContract.deleteDocument(cr, n);
            throw new IOException("Name nicht moeglich: " + rel);
        }
    }

    @Override public void mkdirs(String rel) throws IOException {
        String key = rel.toLowerCase(Locale.ROOT);
        if (rel.isEmpty() || known.contains(key)) return;
        E e = stat(rel);
        if (e != null && !e.dir) throw new IOException("kein Ordner: " + rel);
        if (e == null) {
            mkdirs(parent(rel));
            try { create(rel, Document.MIME_TYPE_DIR); } catch (RuntimeException x) { throw new IOException(rel + ": " + x.getMessage(), x); }
        }
        known.add(key);
    }

    @Override public void move(String src, String dst) throws IOException {
        if (stat(dst) != null) throw new IOException("Ziel existiert schon: " + dst);
        mkdirs(parent(dst));
        try {
            Uri n = DocumentsContract.moveDocument(cr, uri(src), uri(parent(src)), uri(parent(dst)));
            if (n == null || query(dst) == null) throw new IOException("nicht verschoben: " + src);
        } catch (RuntimeException e) { throw new IOException(src + ": " + e.getMessage(), e); }
        finally { known.clear(); }
    }

    @Override public void delete(String rel) throws IOException {
        if (rel.isEmpty()) throw new IOException("Wurzel wird nicht geloescht");
        try { DocumentsContract.deleteDocument(cr, uri(rel)); }
        catch (RuntimeException e) { throw new IOException(rel + ": " + e.getMessage(), e); }
        finally { known.clear(); }
        if (stat(rel) != null) throw new IOException("nicht geloescht: " + rel);
    }

    @Override public String label() { return label; }
}
