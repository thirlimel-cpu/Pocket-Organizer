package de.tobi.sdfiler;

import java.io.File;
import java.io.IOException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;

/** Bruecke zwischen Oberflaeche und Dateiaktionen: Name plus JSON rein, JSON raus. */
final class Api {
    interface Host {
        void event(String type, String json);
        /** Speicher zu einer Kennung; Fehler, wenn er nicht mehr da ist. */
        Fs fs(String id) throws IOException;
        File cache();
        void working(boolean on);
        /** Dateien haben sich geaendert (fuer Galerie und Musik-Apps). */
        void changed(String id, List<String> paths);
        Object special(String method, Map<String, Object> args) throws Exception;
    }

    private final Host host;
    private final AtomicBoolean busy = new AtomicBoolean();
    private final AtomicInteger searching = new AtomicInteger();
    private volatile boolean cancel;

    Api(Host h) { host = h; }

    boolean isBusy() { return busy.get(); }

    /** Haelt neue Vorgaenge auf; false, wenn gerade einer laeuft. */
    boolean hold() { return busy.compareAndSet(false, true); }
    void free() { busy.set(false); }

    @SuppressWarnings("unchecked")
    static Map<String, Object> obj(Object o) { return o instanceof Map ? (Map<String, Object>) o : new HashMap<>(); }

    static String str(Map<String, Object> a, String k) { Object o = a.get(k); return o == null ? "" : o.toString(); }
    static boolean flag(Map<String, Object> a, String k) { return Boolean.TRUE.equals(a.get(k)); }

    static List<String> list(Map<String, Object> a, String k) throws IOException {
        List<String> l = new ArrayList<>();
        if (a.get(k) instanceof List) for (Object o : (List<?>) a.get(k)) { String s = String.valueOf(o); Engine.checkRel(s); l.add(s); }
        return l;
    }

    private static String path(Map<String, Object> a, String k) throws IOException { String s = str(a, k); Engine.checkRel(s); return s; }

    private final class Prog implements Engine.Ui {
        private long last;
        @Override public void status(String s, long n, long of) {
            long now = System.currentTimeMillis();
            if (now - last < 100) return;
            last = now;
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("t", s);
            m.put("n", n);
            m.put("of", of);
            host.event("status", Json.write(m));
        }
        @Override public boolean cancelled() { return cancel; }
    }

    String call(String method, String args) {
        Map<String, Object> out = new LinkedHashMap<>();
        try {
            out.put("ok", true);
            out.put("r", run(method, obj(Json.parse(args == null || args.isEmpty() ? "{}" : args))));
        } catch (Throwable e) {
            out.put("ok", false);
            out.put("cancelled", e instanceof Engine.Cancelled);
            out.put("e", e.getMessage() == null ? e.getClass().getSimpleName() : e.getMessage());
        }
        return Json.write(out);
    }

    private Object run(String m, Map<String, Object> a) throws Exception {
        switch (m) {
            case "cancel": cancel = true; return true;
            case "stopSearch": searching.incrementAndGet(); return true;
            case "list": {
                List<Object> l = new ArrayList<>();
                Fs f = host.fs(str(a, "p"));
                String d = path(a, "dir");
                if (f.stat(d) == null) throw new IOException("Diesen Ordner gibt es nicht mehr.");
                for (Fs.E e : f.list(d)) l.add(Engine.row(e, null));
                return l;
            }
            case "search": {
                int me = searching.incrementAndGet();
                List<Object> l = new ArrayList<>();
                Engine.search(host.fs(str(a, "p")), path(a, "dir"), str(a, "q"), flag(a, "hidden"), l, 3000, new Engine.Ui() {
                    @Override public void status(String s, long n, long of) { }
                    @Override public boolean cancelled() { return searching.get() != me; }
                });
                return l;
            }
            case "count": {
                int me = searching.incrementAndGet();
                Engine.Sum s = Engine.count(host.fs(str(a, "p")), list(a, "src"), new Engine.Ui() {
                    @Override public void status(String t, long n, long of) { }
                    @Override public boolean cancelled() { return searching.get() != me; }
                });
                Map<String, Object> r = new LinkedHashMap<>();
                r.put("files", s.files);
                r.put("dirs", s.dirs);
                r.put("bytes", s.bytes);
                return r;
            }
            case "conflicts": return Engine.conflicts(host.fs(str(a, "p")), list(a, "src"), host.fs(str(a, "q")), path(a, "dir"));
            default:
        }
        if (m.startsWith("host.")) return host.special(m.substring(5), a);
        if (!busy.compareAndSet(false, true)) throw new IOException("Es läuft noch ein anderer Vorgang.");
        cancel = false;
        host.working(true);
        Fs f = null, g = null;
        try {
            f = host.fs(str(a, "p"));
            g = a.containsKey("q") ? host.fs(str(a, "q")) : null;
            return locked(m, a, f, g, new Prog());
        } finally {
            try {
                if (f != null) f.sync();
                if (g != null && g != f) g.sync();
            } catch (IOException ignored) { }
            busy.set(false);
            host.working(false);
        }
    }

    private Object locked(String m, Map<String, Object> a, Fs f, Fs g, Engine.Ui ui) throws Exception {
        String p = str(a, "p"), q = str(a, "q"), mode = str(a, "mode").isEmpty() ? "both" : str(a, "mode");
        switch (m) {
            case "transfer": {
                List<String> src = list(a, "src");
                try { return Engine.transfer(f, src, g, path(a, "dir"), flag(a, "move"), mode, ui).json(); }
                finally { host.changed(q, Collections.singletonList(path(a, "dir"))); if (flag(a, "move")) host.changed(p, src); }
            }
            case "delete": {
                List<String> src = list(a, "src");
                try { return Engine.delete(f, src, flag(a, "trash"), ui).json(); } finally { host.changed(p, src); }
            }
            case "rename": Engine.rename(f, path(a, "path"), str(a, "name")); host.changed(p, Collections.singletonList(Engine.parent(path(a, "path")))); return true;
            case "mkdir": Engine.mkdir(f, path(a, "dir"), str(a, "name")); return true;
            case "zip": {
                String d = Engine.zip(f, list(a, "src"), path(a, "dir"), str(a, "name"), ui);
                host.changed(p, Collections.singletonList(d));
                return Engine.leaf(d);
            }
            case "zipInfo": return Engine.zipInfo(f, path(a, "path"), host.cache(), g, path(a, "dir"), ui);
            case "unzip":
                try { return Engine.unzip(f, path(a, "path"), host.cache(), g, path(a, "dir"), flag(a, "folder"), mode, ui).json(); }
                finally { host.changed(q, Collections.singletonList(path(a, "dir"))); }
            case "trash": return Engine.trash(f, ui);
            case "restore": return Engine.restore(f, str(a, "run"), ui).json();
            case "emptyTrash": Engine.emptyTrash(f, str(a, "run"), ui); return true;
            default: throw new IOException("unbekannt: " + m);
        }
    }
}
