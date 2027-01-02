package de.tobi.sdfiler;

import com.sun.net.httpserver.HttpServer;
import java.io.*;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.Executors;
import java.util.zip.*;

/** Test ohne Android:  Dev test <img>  |  Dev serve <port> <img> */
public class Dev {
    static int fails;
    static Path tmp;
    static final Map<String, Fs> fs = new LinkedHashMap<>();
    static final List<String> events = Collections.synchronizedList(new ArrayList<>());
    static volatile int slow, ses; static Fs parked;
    static Api api;

    static void ok(boolean b, String w) { System.out.println((b ? "ok    " : "FEHLER ") + w); if (!b) fails++; }
    static byte[] rnd(int n, int seed) { byte[] b = new byte[n]; new Random(seed).nextBytes(b); return b; }
    static void put(Fs f, String p, byte[] b) throws IOException { try (OutputStream o = f.out(p)) { o.write(b); } }
    static byte[] get(Fs f, String p) throws IOException { try (InputStream in = f.in(p)) { return Engine.bytes(in); } }
    static boolean ex(Fs f, String p) throws IOException { return f.stat(p) != null; }
    static boolean clean(Fs f, String d) throws IOException { for (Fs.E e : f.list(d)) if (e.name.startsWith(".sdfiler-") || (e.dir && !e.name.equals(Engine.TRASH) && !clean(f, Engine.join(d, e.name)))) return false; return true; }

    static void setup(String img) throws IOException {
        tmp = Files.createTempDirectory("filer");
        Files.createDirectories(tmp.resolve("phone")); Files.createDirectories(tmp.resolve("cache"));
        fs.put("int", new FileFs(tmp.resolve("phone").toFile(), "Handy"));
        fs.put("usb", ExFatFs.open(new ExTest.Img(img)));
        api = new Api(new Api.Host() {
            public void event(String t, String j) { events.add("{\"type\":\"" + t + "\",\"data\":" + j + "}"); }
            public Fs fs(String id) throws IOException { Fs f = fs.get(id); if (f == null) throw new IOException("Der Speicher ist nicht mehr da."); return f; }
            public File cache() { return tmp.resolve("cache").toFile(); }
            public void working(boolean on) { if (on && slow > 0) try { Thread.sleep(slow); } catch (InterruptedException e) { } }
            public void changed(String id, List<String> p) { }
            public Object special(String m, Map<String, Object> a) throws IOException {
                if (m.equals("places")) {
                    Map<String, Object> r = new LinkedHashMap<>(); List<Object> l = new ArrayList<>();
                    for (String k : fs.keySet()) { Map<String, Object> x = new LinkedHashMap<>(); long[] s = fs.get(k).space(); x.put("id", k); x.put("name", k.equals("int") ? "Handy" : fs.get(k).label()); x.put("kind", k.equals("int") ? "phone" : "usb"); x.put("ses", ses); x.put("key", 1); x.put("free", s[0]); x.put("total", s[1]); x.put("trash", fs.get(k).stat(Engine.TRASH) != null); l.add(x); }
                    r.put("places", l); r.put("all", true); r.put("reader", false); r.put("prefs", ""); return r;
                }
                events.add("{\"type\":\"special\",\"data\":" + Json.write(m + " " + Json.write(a)) + "}");
                return true;
            }
        });
    }

    static Map<String, Object> call(String m, Object... kv) {
        Map<String, Object> a = new LinkedHashMap<>();
        for (int i = 0; i < kv.length; i += 2) a.put((String) kv[i], kv[i + 1]);
        Map<String, Object> r = Api.obj(Json.parse(api.call(m, Json.write(a))));
        if (Boolean.TRUE.equals(r.get("ok")) && r.get("r") instanceof Map) return Api.obj(r.get("r"));
        return r;
    }
    static boolean n(Map<String, Object> r, String k, int v) { return r.get(k) instanceof Double && ((Double) r.get(k)).intValue() == v; }

    static void suite(String A, String B) throws Exception {
        Fs a = fs.get(A), b = fs.get(B);
        String t = A + "->" + B + " ";
        a.mkdirs("q/leer"); b.mkdirs("z");
        for (int i = 0; i < 40; i++) put(a, "q/Datei " + i + " äöü.bin", rnd(i * 5000, i));
        put(a, "q/tief/er/x.txt", rnd(300000, 77));
        a.touch("q/tief/er/x.txt", 1500000000000L);
        List<String> one = Collections.singletonList("q");
        Map<String, Object> r = call("transfer", "p", A, "src", one, "q", B, "dir", "z", "move", false, "mode", "both");
        ok(n(r, "done", 41) && n(r, "failed", 0), t + "kopiert " + r);
        ok(Arrays.equals(get(b, "z/q/tief/er/x.txt"), rnd(300000, 77)) && ex(b, "z/q/leer"), t + "Inhalt gleich, leerer Ordner dabei");
        ok(Math.abs(b.stat("z/q/tief/er/x.txt").time - 1500000000000L) < 2001, t + "Datum bleibt");
        ok(n(call("conflicts", "p", A, "src", one, "q", B, "dir", "z"), "n", 41), t + "41 gleiche Dateien erkannt");
        b.mkdirs("z2/q/tief"); ok(n(call("conflicts", "p", A, "src", one, "q", B, "dir", "z2"), "n", 0), t + "gleicher Ordner allein ist kein Konflikt");
        r = call("transfer", "p", A, "src", one, "q", B, "dir", "z2", "move", false, "mode", "skip"); ok(n(r, "done", 41) && b.list("z2").size() == 1, t + "Ordner zusammengefuehrt"); b.delete("z2");
        put(b, "z/q/Datei 3 äöü.bin", new byte[]{1});
        r = call("transfer", "p", A, "src", one, "q", B, "dir", "z", "move", false, "mode", "skip");
        ok(n(r, "skipped", 41) && get(b, "z/q/Datei 3 äöü.bin").length == 1, t + "Überspringen lässt alles");
        r = call("transfer", "p", A, "src", one, "q", B, "dir", "z", "move", false, "mode", "replace");
        ok(n(r, "done", 41) && Arrays.equals(get(b, "z/q/Datei 3 äöü.bin"), rnd(15000, 3)), t + "Ersetzen");
        r = call("transfer", "p", A, "src", Arrays.asList("q", "q/Datei 1 äöü.bin"), "q", B, "dir", "z", "move", false, "mode", "both");
        ok(ex(b, "z/q (2)/tief/er/x.txt") && ex(b, "z/Datei 1 äöü.bin"), t + "Beide behalten");
        r = call("transfer", "p", A, "src", one, "q", B, "dir", "z", "move", true, "mode", "replace");
        ok(n(r, "failed", 0) && !ex(a, "q") && Arrays.equals(get(b, "z/q/Datei 39 äöü.bin"), rnd(39 * 5000, 39)), t + "Verschieben über vorhandene " + r);
        ok(clean(a, "") && clean(b, ""), t + "keine Reste");
        call("delete", "p", B, "src", Arrays.asList("z"), "trash", false);
    }

    static void test() throws Exception {
        for (String[] c : new String[][]{{"int", "usb"}, {"usb", "int"}, {"int", "int"}, {"usb", "usb"}}) suite(c[0], c[1]);
        for (String P : fs.keySet()) {
            Fs f = fs.get(P); String t = P + " ";
            f.mkdirs("o/u"); put(f, "o/a.txt", rnd(100, 1)); put(f, "o/u/b.txt", rnd(200, 2)); put(f, "c.txt", rnd(300, 3));
            Map<String, Object> r = call("transfer", "p", P, "src", Arrays.asList("o"), "q", P, "dir", "o/u", "move", true, "mode", "both");
            ok(n(r, "failed", 1) && ex(f, "o/u/b.txt"), t + "Ordner nicht in sich selbst");
            r = call("transfer", "p", P, "src", Arrays.asList("c.txt"), "q", P, "dir", "", "move", false, "mode", "replace");
            ok(ex(f, "c (2).txt") && get(f, "c.txt").length == 300, t + "Kopie im selben Ordner");
            r = call("transfer", "p", P, "src", Arrays.asList("c.txt"), "q", P, "dir", "", "move", true, "mode", "replace");
            ok(n(r, "skipped", 1) && get(f, "c.txt").length == 300, t + "Verschieben auf sich selbst schadet nicht");
            call("rename", "p", P, "path", "c.txt", "name", "C.TXT");
            boolean up = false; for (Fs.E e : f.list("")) if (e.name.equals("C.TXT")) up = true;
            ok(up, t + "nur Großschreibung geändert");
            ok(call("rename", "p", P, "path", "C.TXT", "name", "o").get("ok").equals(false) && call("rename", "p", P, "path", "C.TXT", "name", "../x").get("ok").equals(false), t + "Umbenennen prüft Namen");
            ok(call("mkdir", "p", P, "dir", "", "name", "o").get("ok").equals(false), t + "Ordner doppelt abgelehnt");
            r = call("delete", "p", P, "src", Arrays.asList("o/a.txt", "o/u", "C.TXT"), "trash", true);
            ok(n(r, "done", 3) && !ex(f, "o/a.txt") && !ex(f, "o/u"), t + "in den Papierkorb");
            put(f, "o/a.txt", rnd(5, 9));
            List<?> tr = (List<?>) call("trash", "p", P).get("r");
            ok(tr.size() == 1 && n(Api.obj(tr.get(0)), "n", 3), t + "Papierkorb zeigt 3");
            r = call("restore", "p", P, "run", Api.obj(tr.get(0)).get("run"));
            ok(get(f, "o/a.txt").length == 5 && get(f, "o/a (2).txt").length == 100 && ex(f, "o/u/b.txt") && ex(f, "C.TXT") && f.list(Engine.TRASH).isEmpty(), t + "Wiederherstellen überschreibt nichts " + r);
            String zn = (String) call("zip", "p", P, "src", Arrays.asList("o", "C.TXT"), "dir", "", "name", "paket").get("r");
            ok("paket.zip".equals(zn), t + "ZIP erstellt");
            for (String Q : fs.keySet()) {
                Fs g = fs.get(Q); g.mkdirs("ent");
                r = call("unzip", "p", P, "path", "paket.zip", "q", Q, "dir", "ent", "folder", true);
                ok(n(r, "failed", 0) && Arrays.equals(get(g, "ent/paket/o/u/b.txt"), rnd(200, 2)), t + "entpackt nach " + Q);
                call("unzip", "p", P, "path", "paket.zip", "q", Q, "dir", "ent", "folder", false);
                put(g, "ent/C.TXT", new byte[1]);
                ok(n(call("zipInfo", "p", P, "path", "paket.zip", "q", Q, "dir", "ent"), "conflicts", 4), t + "ZIP-Konflikte gezählt");
                call("unzip", "p", P, "path", "paket.zip", "q", Q, "dir", "ent", "folder", false, "mode", "skip");
                boolean s1 = get(g, "ent/C.TXT").length == 1;
                call("unzip", "p", P, "path", "paket.zip", "q", Q, "dir", "ent", "folder", false, "mode", "replace");
                ok(s1 && get(g, "ent/C.TXT").length == 300, t + "ZIP überspringen/ersetzen " + Q);
                call("delete", "p", Q, "src", Arrays.asList("ent"), "trash", false);
            }
            ByteArrayOutputStream bo = new ByteArrayOutputStream();
            try (ZipOutputStream z = new ZipOutputStream(bo)) { z.putNextEntry(new ZipEntry("../../boese.txt")); z.write(1); z.closeEntry(); }
            put(f, "boese.zip", bo.toByteArray()); put(f, "kaputt.zip", rnd(5000, 5));
            ok(call("unzip", "p", P, "path", "boese.zip", "q", P, "dir", "o", "folder", true).get("ok").equals(false) && call("unzip", "p", P, "path", "kaputt.zip", "q", P, "dir", "o", "folder", true).get("ok").equals(false), t + "böses und kaputtes ZIP abgelehnt");
            bo.reset();
            try (ZipOutputStream z = new ZipOutputStream(bo, java.nio.charset.Charset.forName("IBM437"))) { z.putNextEntry(new ZipEntry("Grüße/Ä.txt")); z.write(1); z.closeEntry(); }
            put(f, "dos.zip", bo.toByteArray()); r = call("unzip", "p", P, "path", "dos.zip", "q", P, "dir", "", "folder", false);
            ok(ex(f, "Grüße/Ä.txt"), t + "alte Umlaute im ZIP " + r);
            byte[] z = get(f, "paket.zip"); String zs = new String(z, StandardCharsets.ISO_8859_1); int at = zs.indexOf(new String(Arrays.copyOfRange(rnd(200, 2), 50, 90), StandardCharsets.ISO_8859_1)); z[at] ^= 0x11; put(f, "flip.zip", z);
            r = call("unzip", "p", P, "path", "flip.zip", "q", P, "dir", "", "folder", true);
            ok(!n(r, "failed", 0), t + "beschädigter Inhalt gemeldet " + r.get("errors"));
            ok(((List<?>) call("search", "p", P, "dir", "", "q", "TXT b", "hidden", false).get("r")).size() >= 1, t + "Suche");
            ok(n(call("count", "p", P, "src", Arrays.asList("o")), "files", 3), t + "Zählen");
            ok(call("list", "p", P, "dir", "../..").get("ok").equals(false) && call("delete", "p", P, "src", Arrays.asList(""), "trash", false).get("errors") != null && ex(f, "o"), t + "keine Ausbrüche, Wurzel geschützt");
            call("delete", "p", P, "src", Arrays.asList("o"), "trash", true); call("emptyTrash", "p", P);
            ok(!ex(f, Engine.TRASH) && clean(f, ""), t + "Papierkorb geleert, keine Reste");
        }
        Fs u = fs.get("usb"), h = fs.get("int");
        byte[] big = rnd(9_000_000, 8); put(u, "gross.bin", big);
        ExFatFs.Reader rd = ((ExFatFs) u).new Reader("gross.bin"); Random q = new Random(4); boolean same = rd.size == big.length;
        for (int i = 0; i < 400; i++) { int p = q.nextInt(big.length), k = 1 + q.nextInt(300000); byte[] b = new byte[k]; int g = rd.read(p, b, k); if (g != Math.min(k, big.length - p) || !Arrays.equals(Arrays.copyOf(b, g), Arrays.copyOfRange(big, p, p + g))) same = false; }
        ok(same, "Lesen an beliebiger Stelle (Videos)");
        // Abbrechen mitten in einer Datei
        put(h, "alt/gross.bin", rnd(70, 1)); u.mkdirs("alt"); put(u, "alt/gross.bin", rnd(70, 1));
        int[] left = {20};
        for (Fs d : new Fs[]{h, u}) { left[0] = 20; Engine.Res r = Engine.transfer(u, Arrays.asList("gross.bin"), d, "alt", d != u, "replace", new Engine.Ui() { public void status(String s, long n, long of) { } public boolean cancelled() { return left[0]-- < 0; } });
            ok(r.cancelled && get(d, "alt/gross.bin").length == 70 && Arrays.equals(get(u, "gross.bin"), big) && clean(d, ""), "Abbruch: Quelle und altes Ziel unversehrt " + d.label()); }
        long free = u.space()[0]; put(u, "p", rnd(1_000_000, 1)); ok(free - u.space()[0] >= 1_000_000 && free - u.space()[0] < 1_300_000, "freier Platz stimmt"); u.delete("p"); ok(u.space()[0] == free, "Platz wieder frei");
        put(h, "riesig.bin", new byte[0]); try (RandomAccessFile f = new RandomAccessFile(((FileFs) h).file("riesig.bin"), "rw")) { f.setLength(3L << 30); }
        ok(String.valueOf(call("transfer", "p", "int", "src", Arrays.asList("riesig.bin"), "q", "usb", "dir", "", "move", true).get("e")).contains("Nicht genug Platz") && ex(h, "riesig.bin"), "zu wenig Platz wird vorher gemeldet");
        for (Fs.E e : u.list("")) u.delete(e.name);
        u.sync();
    }

    static byte[] pic(int i) throws IOException {
        java.awt.image.BufferedImage b = new java.awt.image.BufferedImage(1200, i % 2 == 0 ? 800 : 1600, 1); java.awt.Graphics2D g = b.createGraphics();
        g.setColor(java.awt.Color.getHSBColor(i / 9f, .6f, .8f)); g.fillRect(0, 0, 1200, 1600); g.setColor(java.awt.Color.WHITE); g.fillOval(100, 100, 300, 300); g.fillRect(700, 500, 200, 200);
        ByteArrayOutputStream o = new ByteArrayOutputStream(); javax.imageio.ImageIO.write(b, "jpg", o); return o.toByteArray();
    }

    static void demo() throws IOException {
        Fs h = fs.get("int"), u = fs.get("usb");
        for (String d : new String[]{"Download", "DCIM/Camera", "Pictures", "Movies", "Music", "Documents", "Android"}) h.mkdirs(d);
        for (int i = 1; i <= 3000; i++) put(h, "Download/Rechnung " + i + ".pdf", new byte[i % 90 + 1]);
        for (int i = 1; i < 30; i++) put(h, "DCIM/Camera/IMG_" + (20260000 + i) + ".jpg", pic(i));
        put(h, "Download/Lied.mp3", rnd(40000, 1)); put(h, "Download/App.apk", rnd(40000, 1)); h.mkdirs("Download/Ordner A"); put(h, "Download/.versteckt", new byte[1]);
        ByteArrayOutputStream bo = new ByteArrayOutputStream();
        try (ZipOutputStream z = new ZipOutputStream(bo)) { for (int i = 0; i < 25; i++) { z.putNextEntry(new ZipEntry("Cores/Test.Core/datei" + i + ".json")); z.write(rnd(3000, i)); z.closeEntry(); } }
        put(h, "Download/Ein Core 1.2.zip", bo.toByteArray());
        u.mkdirs("Assets/snes/common"); u.mkdirs("Cores"); for (int i = 0; i < 60; i++) put(u, "Assets/snes/common/Spiel " + i + ".sfc", rnd(9000, i));
    }

    public static void main(String[] a) throws Exception {
        setup(a[a.length - 1]);
        if (a[0].equals("serve")) {
            demo();
            Path as = Paths.get("app/src/main/assets");
            HttpServer s = HttpServer.create(new InetSocketAddress("127.0.0.1", Integer.parseInt(a[1])), 0);
            s.setExecutor(Executors.newCachedThreadPool());
            s.createContext("/", x -> {
                String p = x.getRequestURI().getPath(); byte[] o;
                if (p.startsWith("/api/")) o = api.call(p.substring(5), new String(Engine.bytes(x.getRequestBody()), StandardCharsets.UTF_8)).getBytes(StandardCharsets.UTF_8);
                else if (p.equals("/events")) { synchronized (events) { o = events.toString().getBytes(StandardCharsets.UTF_8); events.clear(); } }
                else if (p.equals("/raus")) { parked = fs.remove("usb"); events.add("{\"type\":\"places\",\"data\":true}"); o = new byte[]{49}; }
                else if (p.equals("/rein")) { ses++; fs.put("usb", parked); events.add("{\"type\":\"places\",\"data\":true}"); o = new byte[]{49}; }
                else if (p.equals("/")) { o = Files.readAllBytes(as.resolve("index.html")); x.getResponseHeaders().add("Content-Type", "text/html; charset=utf-8"); }
                else if (p.startsWith("/i/")) { String q = p.substring(3); int c = q.indexOf('/'); o = get(fs.get(q.substring(0, c)), q.substring(c + 1)); }
                else { x.sendResponseHeaders(204, -1); x.close(); return; }
                x.sendResponseHeaders(200, o.length); x.getResponseBody().write(o); x.close();
            });
            s.start(); return;
        }
        test();
        System.out.println(fails == 0 ? "ALLES OK" : fails + " FEHLER"); System.exit(fails == 0 ? 0 : 1);
    }
}
