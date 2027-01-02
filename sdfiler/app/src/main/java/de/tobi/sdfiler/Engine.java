package de.tobi.sdfiler;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Date;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.zip.CRC32;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;
import java.util.zip.ZipOutputStream;

/** Alle Dateiaktionen, unabhaengig davon, ob Handy, SD-Karte oder exFAT-Leser. Kennt kein Android. */
final class Engine {
    interface Ui {
        void status(String s, long n, long of);
        boolean cancelled();
    }

    static final class Cancelled extends IOException { Cancelled() { super("Abgebrochen."); } }

    /** Ergebnis einer Aktion. */
    static final class Res {
        int done, skipped;
        /** Beim Entpacken neu angelegter Ordner. */
        String folder;
        boolean cancelled;
        final List<String> errors = new ArrayList<>();
        Map<String, Object> json() {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("done", done);
            m.put("skipped", skipped);
            m.put("cancelled", cancelled);
            m.put("errors", errors.size() > 200 ? errors.subList(0, 200) : errors);
            m.put("failed", errors.size());
            m.put("folder", folder);
            return m;
        }
    }

    static final String TRASH = ".SDFileR-Papierkorb";
    private static final String PART = ".sdfiler-";
    private static int serial;

    // ------------------------------------------------------------ Pfade

    static String join(String d, String n) { return d.isEmpty() ? n : d + "/" + n; }
    static String leaf(String p) { return p.substring(p.lastIndexOf('/') + 1); }
    static String parent(String p) { int i = p.lastIndexOf('/'); return i < 0 ? "" : p.substring(0, i); }

    static void checkRel(String p) throws IOException {
        if (p.isEmpty()) return;
        if (p.indexOf('\0') >= 0) throw new IOException("Ungueltiger Pfad");
        for (String q : p.split("/", -1)) if (q.isEmpty() || q.equals(".") || q.equals("..")) throw new IOException("Ungültiger Pfad: " + p);
    }

    static String checkName(String n) throws IOException {
        n = n.trim();
        if (n.isEmpty() || n.equals(".") || n.equals("..")) throw new IOException("Bitte einen Namen eingeben.");
        if (n.matches(".*[\\\\/:*?\"<>|\\x00-\\x1f].*")) throw new IOException("Diese Zeichen sind im Namen nicht erlaubt: \\ / : * ? \" < > |");
        if (n.getBytes(StandardCharsets.UTF_8).length > 250) throw new IOException("Der Name ist zu lang.");
        return n;
    }

    private static boolean same(Fs a, String p, Fs b, String q) { return a == b && p.equalsIgnoreCase(q); }

    static String unique(Fs f, String p) throws IOException {
        if (f.stat(p) == null) return p;
        String d = parent(p), n = leaf(p);
        int dot = n.lastIndexOf('.');
        Fs.E e = f.stat(p);
        String a = dot > 0 && !e.dir ? n.substring(0, dot) : n, x = dot > 0 && !e.dir ? n.substring(dot) : "";
        for (int i = 2; ; i++) {
            String q = join(d, a + " (" + i + ")" + x);
            if (f.stat(q) == null) return q;
        }
    }

    // ------------------------------------------------------------ Zaehlen und Suchen

    static final class Sum { int files, dirs; long bytes; }

    private static void check(Ui ui) throws Cancelled { if (ui.cancelled()) throw new Cancelled(); }

    static void count(Fs f, String p, Fs.E e, Sum s, Ui ui) throws IOException {
        check(ui);
        if (!e.dir) { s.files++; s.bytes += e.size; return; }
        s.dirs++;
        for (Fs.E c : f.list(p)) count(f, join(p, c.name), c, s, ui);
    }

    static Sum count(Fs f, List<String> ps, Ui ui) throws IOException {
        Sum s = new Sum();
        for (String p : ps) {
            Fs.E e = f.stat(p);
            if (e != null) try { count(f, p, e, s, ui); } catch (Cancelled x) { throw x; } catch (IOException x) { if (f.stat("") == null) throw x; }
        }
        return s;
    }

    static void search(Fs f, String dir, String q, boolean hidden, List<Object> out, int max, Ui ui) throws IOException {
        List<String> todo = new ArrayList<>();
        todo.add(dir);
        String[] words = q.toLowerCase(Locale.ROOT).trim().split("\\s+");
        for (int i = 0; i < todo.size() && out.size() < max; i++) {
            check(ui);
            String d = todo.get(i);
            List<Fs.E> l;
            try { l = f.list(d); } catch (IOException e) { if (i == 0) throw e; continue; }
            for (Fs.E e : l) {
                if (!hidden && e.name.startsWith(".")) continue;
                if (d.isEmpty() && e.name.equals(TRASH)) continue;
                String p = join(d, e.name), n = e.name.toLowerCase(Locale.ROOT);
                boolean hit = true;
                for (String w : words) if (!n.contains(w)) { hit = false; break; }
                if (hit && out.size() < max) out.add(row(e, p));
                if (e.dir) todo.add(p);
            }
        }
    }

    static List<Object> row(Fs.E e, String path) {
        List<Object> r = new ArrayList<>(5);
        r.add(e.name);
        r.add(e.dir ? 1 : 0);
        r.add(e.size);
        r.add(e.time);
        if (path != null) r.add(path);
        return r;
    }

    // ------------------------------------------------------------ Schreiben

    private interface Source { InputStream open() throws IOException; }

    /**
     * Schreibt eine Datei und tauscht eine vorhandene erst aus, wenn die neue vollstaendig und geprueft ist.
     * crc = erwartete Pruefsumme oder -1.
     */
    private static void put(Source src, long size, long time, long crc, Fs b, String dst, Prog pr) throws IOException {
        boolean there = b.stat(dst) != null;
        // exFAT haengt neue Dateien ohnehin erst beim Schliessen ein
        boolean direct = !there && b.verify();
        String tmp = direct ? dst : join(parent(dst), PART + System.nanoTime() + "-" + ++serial + ".part");
        boolean ok = false;
        try {
            CRC32 c = new CRC32();
            long n = 0;
            byte[] buf = new byte[131072];
            try (InputStream in = src.open(); OutputStream os = b.out(tmp)) {
                int k;
                while ((k = in.read(buf)) > 0) {
                    check(pr.ui);
                    os.write(buf, 0, k);
                    c.update(buf, 0, k);
                    n += k;
                    pr.add(k);
                }
            }
            if (size >= 0 && n != size) throw new IOException("unvollständig gelesen");
            if (crc >= 0 && c.getValue() != crc) throw new IOException("Datei im ZIP ist beschädigt");
            Fs.E e = b.stat(tmp);
            if (e == null || e.size != n) throw new IOException("unvollständig geschrieben");
            if (b.verify()) {
                CRC32 d = new CRC32();
                try (InputStream in = b.in(tmp)) { int k; while ((k = in.read(buf)) > 0) d.update(buf, 0, k); }
                if (d.getValue() != c.getValue()) throw new IOException("Kontrolle nach dem Schreiben fehlgeschlagen");
            }
            try { b.touch(tmp, time); } catch (IOException ignored) { }
            if (!direct) swap(b, tmp, dst);
            ok = true;
        } finally {
            if (!ok) try { if (b.stat(tmp) != null) b.delete(tmp); } catch (IOException ignored) { }
        }
    }

    /** tmp an die Stelle von dst setzen; geht etwas schief, bleibt die alte Datei erhalten. */
    private static void swap(Fs b, String tmp, String dst) throws IOException {
        if (b.stat(dst) == null) { b.move(tmp, dst); return; }
        String old = join(parent(dst), PART + System.nanoTime() + "-" + ++serial + ".alt");
        b.move(dst, old);
        try { b.move(tmp, dst); } catch (IOException e) { b.move(old, dst); throw e; }
        b.delete(old);
    }

    private static final class Prog {
        final Ui ui;
        String what = "";
        long n, of;
        Prog(Ui ui) { this.ui = ui; }
        void add(long k) { n += k; ui.status(what, n, of); }
    }

    // ------------------------------------------------------------ Kopieren und Verschieben

    private static final class Job {
        Fs a, b;
        boolean move;
        String mode;
        Prog pr;
        Res r = new Res();
    }

    /** Wie Windows: Ordner werden still zusammengefuehrt, gezaehlt werden nur Dateien, die es am Ziel schon gibt. */
    static Map<String, Object> conflicts(Fs a, List<String> src, Fs b, String dir) throws IOException {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("n", 0);
        for (String p : src) {
            Fs.E e = a.stat(p);
            if (e != null) clash(a, p, e, b, join(dir, leaf(p)), m);
        }
        return m;
    }

    private static void clash(Fs a, String p, Fs.E e, Fs b, String d, Map<String, Object> m) throws IOException {
        if (same(a, p, b, d)) return;
        Fs.E x = b.stat(d);
        if (x == null || x.dir != e.dir) return;
        if (e.dir) { for (Fs.E c : a.list(p)) clash(a, join(p, c.name), c, b, join(d, c.name), m); return; }
        int n = (Integer) m.get("n");
        if (n == 0) { m.put("name", e.name); m.put("neu", row(e, null)); m.put("alt", row(x, null)); }
        m.put("n", n + 1);
    }

    /** mode: replace, skip oder both (beide behalten). */
    static Res transfer(Fs a, List<String> src, Fs b, String dir, boolean move, String mode, Ui ui) throws IOException {
        Job j = new Job();
        j.a = a;
        j.b = b;
        j.move = move;
        j.mode = mode;
        j.pr = new Prog(ui);
        Fs.E t = b.stat(dir);
        if (t == null || !t.dir) throw new IOException("Den Zielordner gibt es nicht mehr.");
        if (a != b || !move) {
            ui.status("Zähle Dateien …", 0, 0);
            Sum s = count(a, src, ui);
            j.pr.of = s.bytes;
            space(b, s.bytes);
        }
        try {
            for (String p : src) {
                Fs.E e = a.stat(p);
                if (e == null) { j.r.errors.add(leaf(p) + ": nicht mehr da"); continue; }
                one(j, p, e, join(dir, e.name), true);
            }
        } catch (Cancelled c) { j.r.cancelled = true; }
        return j.r;
    }

    private static void space(Fs b, long need) throws IOException {
        long free = b.space()[0];
        if (need > free) throw new IOException("Nicht genug Platz am Ziel: " + size(need) + " nötig, " + size(free) + " frei.");
    }

    private static void one(Job j, String p, Fs.E e, String dst, boolean top) throws IOException {
        check(j.pr.ui);
        j.pr.what = e.name;
        try {
            Fs a = j.a, b = j.b;
            if (same(a, p, b, dst)) {
                if (j.move) { j.r.skipped++; return; }
                dst = unique(b, dst);
            }
            if (e.dir && a == b && (dst + "/").toLowerCase(Locale.ROOT).startsWith(p.toLowerCase(Locale.ROOT) + "/")) throw new IOException("Ein Ordner passt nicht in sich selbst.");
            Fs.E x = b.stat(dst);
            if (x != null && top && j.mode.equals("both")) { dst = unique(b, dst); x = null; }
            if (x != null && x.dir != e.dir) throw new IOException("Am Ziel gibt es schon " + (x.dir ? "einen Ordner" : "eine Datei") + " mit diesem Namen.");
            if (x != null && !e.dir && j.mode.equals("skip")) { j.r.skipped++; return; }
            if (x == null && j.move && a == b) { j.pr.ui.status(e.name, 0, 0); a.move(p, dst); j.r.done++; return; }
            if (e.dir) {
                if (x == null) b.mkdirs(dst);
                for (Fs.E c : a.list(p)) one(j, join(p, c.name), c, join(dst, c.name), false);
                if (j.move && a.list(p).isEmpty()) a.delete(p);
                if (x == null) try { b.touch(dst, e.time); } catch (IOException ignored) { }
                return;
            }
            if (j.move && a == b) { swap(b, p, dst); j.r.done++; return; }
            final String from = p;
            put(() -> a.in(from), e.size, e.time, -1, b, dst, j.pr);
            if (j.move) a.delete(p);
            j.r.done++;
        } catch (Cancelled c) { throw c; } catch (IOException x) {
            alive(j.a);
            alive(j.b);
            if (j.b.space()[0] < 1 << 16) throw x;
            j.r.errors.add(e.name + ": " + x.getMessage());
        }
    }

    private static void alive(Fs f) throws IOException {
        Fs.E e = f.stat("");
        if (e == null) throw new IOException("Der Speicher wurde getrennt.");
    }

    static void rename(Fs f, String p, String name) throws IOException {
        name = checkName(name);
        String d = join(parent(p), name);
        if (d.equals(p)) return;
        if (d.equalsIgnoreCase(p)) {
            // nur Gross-/Kleinschreibung: Zwischenname noetig
            String t = join(parent(p), PART + System.nanoTime() + ".um");
            f.move(p, t);
            try { f.move(t, d); } catch (IOException e) { f.move(t, p); throw e; }
            return;
        }
        if (f.stat(d) != null) throw new IOException("„" + name + "“ gibt es hier schon.");
        f.move(p, d);
    }

    static void mkdir(Fs f, String dir, String name) throws IOException {
        String d = join(dir, checkName(name));
        if (f.stat(d) != null) throw new IOException("„" + leaf(d) + "“ gibt es hier schon.");
        f.mkdirs(d);
    }

    // ------------------------------------------------------------ Loeschen und Papierkorb

    private static boolean inTrash(String p) { return (p + "/").startsWith(TRASH + "/"); }

    static Res delete(Fs f, List<String> ps, boolean trash, Ui ui) throws IOException {
        Res r = new Res();
        String run = TRASH + "/" + new SimpleDateFormat("yyyy-MM-dd_HH-mm-ss", Locale.ROOT).format(new Date());
        if (trash) run = unique(f, run);
        List<Object> moved = new ArrayList<>();
        int i = 0;
        for (String p : ps) {
            if (ui.cancelled()) { r.cancelled = true; break; }
            ui.status(leaf(p), ++i, ps.size());
            try {
                if (p.isEmpty()) throw new IOException("nicht erlaubt");
                if (f.stat(p) == null) { r.skipped++; continue; }
                if (trash && !inTrash(p)) { f.move(p, run + "/" + p); moved.add(p); } else f.delete(p);
                r.done++;
            } catch (IOException e) { alive(f); r.errors.add(leaf(p) + ": " + e.getMessage()); }
        }
        if (!moved.isEmpty()) try (OutputStream os = f.out(run + "/" + PART + "liste.json")) { os.write(Json.write(moved).getBytes(StandardCharsets.UTF_8)); }
        return r;
    }

    private static List<String> trashed(Fs f, String run) throws IOException {
        List<String> l = new ArrayList<>();
        String lp = TRASH + "/" + run + "/" + PART + "liste.json";
        if (f.stat(lp) != null) try (InputStream in = f.in(lp)) {
            for (Object o : (List<?>) Json.parse(new String(bytes(in), StandardCharsets.UTF_8))) l.add((String) o);
        } catch (RuntimeException e) { l.clear(); }
        if (l.isEmpty()) for (Fs.E e : f.list(TRASH + "/" + run)) if (!e.name.startsWith(PART)) l.add(e.name);
        return l;
    }

    static List<Object> trash(Fs f, Ui ui) throws IOException {
        List<Fs.E> ds = new ArrayList<>(f.list(TRASH));
        ds.sort((a, b) -> b.name.compareTo(a.name));
        List<Object> out = new ArrayList<>();
        for (Fs.E d : ds) if (d.dir) {
            Map<String, Object> m = new LinkedHashMap<>();
            List<String> l = trashed(f, d.name);
            m.put("run", d.name);
            m.put("n", l.size());
            m.put("names", l.size() > 50 ? l.subList(0, 50) : l);
            m.put("bytes", count(f, Collections.singletonList(TRASH + "/" + d.name), ui).bytes);
            out.add(m);
        }
        return out;
    }

    static Res restore(Fs f, String run, Ui ui) throws IOException {
        checkName(run);
        Job j = new Job();
        j.a = j.b = f;
        j.move = true;
        j.mode = "both";
        j.pr = new Prog(ui);
        String base = TRASH + "/" + run;
        try {
            for (String p : trashed(f, run)) {
                checkRel(p);
                Fs.E e = f.stat(base + "/" + p);
                if (e == null) continue;
                f.mkdirs(parent(p));
                one(j, base + "/" + p, e, p, true);
            }
        } catch (Cancelled c) { j.r.cancelled = true; }
        if (!j.r.cancelled && j.r.errors.isEmpty()) f.delete(base);
        return j.r;
    }

    static void emptyTrash(Fs f, String run, Ui ui) throws IOException {
        if (run != null && !run.isEmpty()) { checkName(run); f.delete(TRASH + "/" + run); return; }
        List<Fs.E> l = f.list(TRASH);
        int i = 0;
        for (Fs.E e : l) { check(ui); ui.status(e.name, ++i, l.size()); f.delete(TRASH + "/" + e.name); }
        if (f.stat(TRASH) != null) f.delete(TRASH);
    }

    // ------------------------------------------------------------ ZIP

    private static final class Zip implements AutoCloseable {
        final ZipFile z;
        final File tmp;
        final Map<String, ZipEntry> files = new LinkedHashMap<>();
        final Set<String> dirs = new HashSet<>();
        long bytes;

        Zip(Fs f, String p, File cache, Prog pr) throws IOException {
            File src;
            if (f instanceof FileFs) { src = ((FileFs) f).file(p); tmp = null; }
            else {
                Fs.E e = f.stat(p);
                if (e == null) throw new IOException("nicht vorhanden: " + p);
                if (cache.getUsableSpace() < e.size + (64 << 20)) throw new IOException("Auf dem Handy ist zu wenig Platz, um das ZIP zwischenzuspeichern.");
                tmp = src = File.createTempFile("zip_", ".zip", cache);
                pr.what = "Lese " + leaf(p);
                pr.of = e.size;
                try (InputStream in = f.in(p); OutputStream os = new FileOutputStream(src)) {
                    byte[] b = new byte[131072];
                    int k;
                    while ((k = in.read(b)) > 0) { check(pr.ui); os.write(b, 0, k); pr.add(k); }
                } catch (IOException x) { src.delete(); throw x; }
                pr.n = pr.of = 0;
            }
            ZipFile zf = null;
            try {
                try { zf = open(src, StandardCharsets.UTF_8); }
                catch (IOException | IllegalArgumentException e) {
                    // aeltere ZIPs mit Umlauten in DOS-Kodierung
                    Charset dos = Charset.isSupported("IBM437") ? Charset.forName("IBM437") : StandardCharsets.ISO_8859_1;
                    try { zf = open(src, dos); } catch (IllegalArgumentException x) { throw new IOException(x); }
                }
                for (ZipEntry e : Collections.list(zf.entries())) {
                    String n = e.getName().replace('\\', '/').replaceAll("^(\\./|/)+", "").replaceAll("/+", "/");
                    boolean dir = e.isDirectory() || n.endsWith("/");
                    n = n.replaceAll("/$", "");
                    if (n.isEmpty() || n.startsWith("__MACOSX/") || n.equals("__MACOSX")) continue;
                    checkRel(n);
                    if (dir) dirs.add(n);
                    else { files.put(n, e); bytes += Math.max(0, e.getSize()); }
                }
            } catch (IOException e) {
                if (zf != null) zf.close();
                if (tmp != null) tmp.delete();
                if (e instanceof java.util.zip.ZipException || e.getCause() instanceof IllegalArgumentException) throw new IOException("Das ist kein lesbares ZIP: " + e.getMessage(), e);
                throw e;
            }
            z = zf;
        }

        private static ZipFile open(File f, Charset c) throws IOException {
            ZipFile z = new ZipFile(f, c);
            try { Collections.list(z.entries()); return z; } catch (RuntimeException e) { z.close(); throw e; }
        }

        @Override public void close() throws IOException { try { z.close(); } finally { if (tmp != null) tmp.delete(); } }
    }

    /** Inhalt eines ZIPs und wie viele Dateien davon es im Zielordner schon gibt. */
    static Map<String, Object> zipInfo(Fs a, String p, File cache, Fs b, String dir, Ui ui) throws IOException {
        try (Zip z = new Zip(a, p, cache, new Prog(ui))) {
            Map<String, Object> m = new LinkedHashMap<>();
            List<String> l = new ArrayList<>(z.files.keySet());
            int c = 0;
            String first = "";
            if (b != null) for (String n : l) if (b.stat(join(dir, n)) != null && c++ == 0) first = leaf(n);
            m.put("files", l.size());
            m.put("bytes", z.bytes);
            m.put("names", l.size() > 300 ? l.subList(0, 300) : l);
            m.put("conflicts", c);
            m.put("first", first);
            return m;
        }
    }

    static Res unzip(Fs a, String p, File cache, Fs b, String dir, boolean folder, String mode, Ui ui) throws IOException {
        Prog pr = new Prog(ui);
        Res r = new Res();
        try (Zip z = new Zip(a, p, cache, pr)) {
            space(b, z.bytes);
            pr.of = z.bytes;
            String root = dir;
            if (folder) {
                String n = leaf(p).replaceAll("(?i)\\.zip$", "").trim();
                root = unique(b, join(dir, n.isEmpty() ? "ZIP" : n));
                b.mkdirs(root);
                r.folder = root;
            }
            for (String d : z.dirs) b.mkdirs(join(root, d));
            for (Map.Entry<String, ZipEntry> e : z.files.entrySet()) {
                check(ui);
                ZipEntry ze = e.getValue();
                String dst = join(root, e.getKey());
                pr.what = leaf(dst);
                try {
                    Fs.E x = b.stat(dst);
                    if (x != null && mode.equals("skip")) { r.skipped++; continue; }
                    if (x != null && (x.dir || mode.equals("both"))) dst = unique(b, dst);
                    put(() -> {
                        InputStream in = z.z.getInputStream(ze);
                        if (in == null) throw new IOException("nicht lesbar");
                        return in;
                    }, ze.getSize(), ze.getTime(), ze.getCrc(), b, dst, pr);
                    r.done++;
                } catch (Cancelled c) { throw c; } catch (IOException x) {
                    alive(b);
                    if (b.space()[0] < 1 << 16) throw x;
                    String m = String.valueOf(x.getMessage());
                    r.errors.add(e.getKey() + ": " + (m.contains("encrypted") || m.contains("compression method") ? "verschlüsselt oder unbekanntes Format" : m));
                }
            }
        } catch (Cancelled c) { r.cancelled = true; }
        return r;
    }

    static String zip(Fs f, List<String> ps, String dir, String name, Ui ui) throws IOException {
        name = checkName(name);
        if (!name.toLowerCase(Locale.ROOT).endsWith(".zip")) name += ".zip";
        String dst = unique(f, join(dir, name)), tmp = join(dir, PART + System.nanoTime() + ".part");
        Prog pr = new Prog(ui);
        pr.of = count(f, ps, ui).bytes;
        boolean ok = false;
        try {
            try (ZipOutputStream z = new ZipOutputStream(f.out(tmp))) {
                Set<String> names = new HashSet<>();
                for (String p : ps) {
                    Fs.E e = f.stat(p);
                    if (e == null) continue;
                    String n = e.name;
                    for (int i = 2; !names.add(n.toLowerCase(Locale.ROOT)); i++) n = i + "_" + e.name;
                    pack(f, p, e, n, z, pr);
                }
            }
            f.move(tmp, dst);
            ok = true;
        } finally { if (!ok) try { if (f.stat(tmp) != null) f.delete(tmp); } catch (IOException ignored) { } }
        return dst;
    }

    private static void pack(Fs f, String p, Fs.E e, String n, ZipOutputStream z, Prog pr) throws IOException {
        check(pr.ui);
        ZipEntry ze = new ZipEntry(e.dir ? n + "/" : n);
        if (e.time > 0) ze.setTime(e.time);
        z.putNextEntry(ze);
        if (e.dir) {
            z.closeEntry();
            for (Fs.E c : f.list(p)) pack(f, join(p, c.name), c, n + "/" + c.name, z, pr);
            return;
        }
        pr.what = e.name;
        byte[] b = new byte[131072];
        try (InputStream in = f.in(p)) { int k; while ((k = in.read(b)) > 0) { check(pr.ui); z.write(b, 0, k); pr.add(k); } }
        z.closeEntry();
    }

    // ------------------------------------------------------------ Kleinkram

    static byte[] bytes(InputStream in) throws IOException {
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        byte[] b = new byte[65536];
        int k;
        while ((k = in.read(b)) > 0) o.write(b, 0, k);
        return o.toByteArray();
    }

    static String size(long b) {
        if (b >= 1L << 30) return String.format(Locale.GERMANY, "%.1f GB", b / 1073741824.0);
        if (b >= 1 << 20) return String.format(Locale.GERMANY, "%.1f MB", b / 1048576.0);
        return (b + 1023) / 1024 + " KB";
    }
}
