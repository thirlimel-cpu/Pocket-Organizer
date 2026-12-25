package de.tobi.pocketorganizer;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.List;

/** Direkter Dateizugriff ueber den Pfad. */
final class FileFs implements Fs {
    final File root;
    private final String label;

    FileFs(File root, String label) { this.root = root; this.label = label; }

    private File f(String rel) { return rel.isEmpty() ? root : new File(root, rel); }

    @Override public List<E> list(String rel) throws IOException {
        List<E> r = new ArrayList<>();
        File d = f(rel);
        File[] fs = d.listFiles();
        if (fs == null) {
            if (d.isDirectory() || !root.isDirectory()) throw new IOException("nicht lesbar: " + d);
            return r;
        }
        for (File x : fs) {
            boolean dir = x.isDirectory();
            r.add(new E(x.getName(), dir, dir ? 0 : x.length()));
        }
        return r;
    }

    @Override public E stat(String rel) {
        File x = f(rel);
        if (!x.exists()) return null;
        return new E(x.getName(), x.isDirectory(), x.isDirectory() ? 0 : x.length());
    }

    @Override public InputStream in(String rel) throws IOException { return new FileInputStream(f(rel)); }

    @Override public OutputStream out(String rel) throws IOException {
        File x = f(rel);
        mk(x.getParentFile());
        if (x.exists() && !x.canWrite()) x.setWritable(true);
        return new FileOutputStream(x) {
            private boolean closed;
            @Override public void close() throws IOException {
                if (closed) return;
                closed = true;
                try { flush(); getFD().sync(); } finally { super.close(); }
            }
        };
    }

    private void mk(File d) throws IOException {
        if (!d.isDirectory() && !d.mkdirs() && !d.isDirectory()) throw new IOException("Ordner nicht angelegt: " + d);
    }

    @Override public void mkdirs(String rel) throws IOException { mk(f(rel)); }

    @Override public void move(String src, String dst) throws IOException {
        File a = f(src), b = f(dst);
        if (b.exists()) throw new IOException("Ziel existiert schon: " + dst);
        mk(b.getParentFile());
        if (!a.renameTo(b)) throw new IOException("nicht verschoben: " + src);
    }

    @Override public void delete(String rel) throws IOException {
        if (rel.isEmpty()) throw new IOException("Wurzel wird nicht geloescht");
        del(f(rel));
    }

    private void del(File x) throws IOException {
        File[] fs = x.listFiles();
        if (fs != null) for (File c : fs) del(c);
        if (!x.delete() && x.exists()) throw new IOException("nicht geloescht: " + x);
    }

    @Override public String label() { return label; }
}
