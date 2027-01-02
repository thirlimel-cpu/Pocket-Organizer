package de.tobi.pocketorganizer;

import java.io.IOException;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicBoolean;

/** Bruecke zwischen Oberflaeche und Logik: Name plus JSON rein, JSON raus. */
final class Api {
    interface Host {
        void event(String type, String json);
        /** Sucht die Karte neu und setzt core.fs. */
        void findCard();
        /** Ziel fuer Backups auf dem Handy. */
        Fs phone();
        String phoneDir();
        /** Zugriff auf alle Dateien schon erlaubt? */
        boolean allFiles();
        /** Direkter Kartenleser: none, there, open. */
        String usb();
        /** Welche Karte steckt, und wie oft sie neu eingelegt wurde. */
        String cardId();
        int session();
        void working(boolean on, String title);
        Object special(String method, Map<String, Object> args) throws Exception;
    }

    private final Core core;
    private final Host host;
    private final AtomicBoolean busy = new AtomicBoolean();
    private volatile boolean cancel;

    Api(Core core, Host host) { this.core = core; this.host = host; }

    boolean isBusy() { return busy.get(); }

    /** Haelt neue Vorgaenge auf; false, wenn gerade einer laeuft. */
    boolean hold() { return busy.compareAndSet(false, true); }
    void free() { busy.set(false); }

    private final class Prog implements Core.Ui {
        private long last;
        @Override public void log(String s) { host.event("log", Json.write(s)); }
        @Override public void status(String s, int n, int of) {
            long now = System.currentTimeMillis();
            if (now - last < 80) return;
            last = now;
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("t", s);
            m.put("n", n);
            m.put("of", of);
            host.event("status", Json.write(m));
        }
        @Override public boolean cancelled() { return cancel; }
    }

    /** Antwort: {"ok":true,"r":...} oder {"ok":false,"e":"..."} */
    String call(String method, String args) {
        Map<String, Object> out = new LinkedHashMap<>();
        try {
            out.put("ok", true);
            out.put("r", run(method, Core.obj(Json.parse(args == null || args.isEmpty() ? "{}" : args))));
        } catch (Core.Cancelled e) {
            out.put("ok", false);
            out.put("cancelled", true);
            out.put("e", core.t("cancelled"));
        } catch (Throwable e) {
            out.put("ok", false);
            out.put("e", e.getMessage() == null ? e.getClass().getSimpleName() : e.getMessage());
        }
        return Json.write(out);
    }

    private Object run(String m, Map<String, Object> a) throws Exception {
        switch (m) {
            case "init": host.findCard(); return state();
            case "state": return state();
            case "cancel": cancel = true; return true;
            case "lang": core.lang = Math.max(0, Math.min(2, num(a, "i"))); core.clearHints(); host.special("saveLang", a); return true;
            case "hint": return core.gamesHint(str(a, "id"));
            case "rows": return rows();
            case "plan": return core.plan(str(a, "name"), new HashSet<>(Core.strings(a.get("removed"))), opts(a));
            case "platNames": return new LinkedHashMap<>(core.platNames);
            default:
        }
        if (m.startsWith("host.")) return host.special(m.substring(5), a);
        if (!busy.compareAndSet(false, true)) throw new IOException(core.t("busyM"));
        cancel = false;
        host.working(true, m);
        try {
            Object r;
            try { r = locked(m, a, new Prog()); } catch (Exception e) {
                try { if (core.fs != null) core.fs.sync(); } catch (IOException ignored) { }
                throw e;
            }
            if (core.fs != null) core.fs.sync();
            return r;
        } finally { busy.set(false); host.working(false, m); }
    }

    private Object locked(String m, Map<String, Object> a, Core.Ui ui) throws Exception {
        if (m.equals("library")) return core.refreshLibrary(ui);
        if (m.equals("updates")) {
            if (core.inventory == null || flag(a, "reload")) core.loadInventory(ui);
            return core.updates();
        }
        if (core.fs == null || !core.fs.present() || !Core.isCard(core.fs)) {
            String old = host.cardId();
            host.findCard();
            host.event("card", "true");
            if (core.fs == null || !old.equals(host.cardId())) throw new IOException(core.t("cardGone"));
        }
        switch (m) {
            case "scan": core.scan(ui); return rows();
            case "cleanup": {
                List<String> sel = Core.strings(a.get("names"));
                boolean dry = flag(a, "dry");
                if (core.inventory == null) {
                    // Fuer die Dateilisten der Releases; ohne Internet geht es ohne sie weiter
                    try { core.loadInventory(ui); } catch (IOException | RuntimeException e) { ui.log(core.t("noNetList")); }
                }
                Core.Counts c = core.cleanup(sel, dry, opts(a), ui);
                Map<String, Object> r = new LinkedHashMap<>();
                r.put("core", c.core);
                r.put("warn", c.warn);
                return r;
            }
            case "mainPlatform": core.onlyMainPlatform(str(a, "name"), ui); return true;
            case "runs": return core.runs();
            case "restoreRun": core.restoreRun(str(a, "name"), ui); return true;
            case "deleteRun": core.deleteRun(str(a, "name"), ui); return true;
            case "saves": {
                Map<String, Object> r = new LinkedHashMap<>();
                r.put("saves", core.saves());
                List<Object> b = new ArrayList<>();
                if (host.phone() != null) b.addAll(core.backups(host.phone(), host.phoneDir(), "phone"));
                b.addAll(core.backups(core.fs, Core.BACKUPS, "card"));
                r.put("backups", b);
                return r;
            }
            case "backup": {
                boolean ph = str(a, "where").equals("phone");
                return core.backup(Core.strings(a.get("rels")), ph ? host.phone() : core.fs, ph ? host.phoneDir() : Core.BACKUPS, ui);
            }
            case "restoreBackup": {
                boolean ph = str(a, "where").equals("phone");
                if (!Core.safeName(str(a, "name"))) throw new IOException(str(a, "name"));
                core.restoreBackup(ph ? host.phone() : core.fs, (ph ? host.phoneDir() : Core.BACKUPS) + "/" + str(a, "name"), flag(a, "over"), ui);
                return true;
            }
            case "install": return core.install(str(a, "id"), flag(a, "tools"), ui);
            default: throw new IOException("unbekannt: " + m);
        }
    }

    private Map<String, Object> state() {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("card", core.fs == null ? null : core.fs.label());
        m.put("lang", core.lang);
        m.put("busy", busy.get());
        m.put("all", host.allFiles());
        m.put("usb", host.usb());
        m.put("cid", host.cardId());
        m.put("ses", host.session());
        return m;
    }

    private List<Object> rows() {
        List<Object> l = new ArrayList<>();
        for (Core.Row r : core.rows) {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("n", r.name);
            m.put("cat", r.cat);
            m.put("own", r.own);
            m.put("p", r.primary);
            m.put("pn", r.primary.isEmpty() ? "" : core.platName(r.primary));
            m.put("b", r.bytes);
            m.put("g", r.games);
            m.put("v", r.ver);
            m.put("d", core.desc(r.name));
            m.put("h", core.hint(r));
            m.put("gh", Core.github(r, false));
            m.put("gp", Core.github(r, true));
            m.put("multi", r.platCount >= 2);
            String[] i = core.info.get(r.name);
            m.put("img", i == null ? "" : i[1]);
            l.add(m);
        }
        return l;
    }

    private static Core.Opts opts(Map<String, Object> a) {
        Core.Opts o = new Core.Opts();
        Map<String, Object> x = Core.obj(a.get("opts"));
        if (x.containsKey("assets")) o.assets = flag(x, "assets");
        if (x.containsKey("plat")) o.plat = flag(x, "plat");
        if (x.containsKey("data")) o.data = flag(x, "data");
        if (x.containsKey("saves")) o.saves = flag(x, "saves");
        return o;
    }

    private static String str(Map<String, Object> a, String k) { Object o = a.get(k); return o == null ? "" : o.toString(); }
    private static boolean flag(Map<String, Object> a, String k) { return Boolean.TRUE.equals(a.get(k)); }
    private static int num(Map<String, Object> a, String k) { Object o = a.get(k); return o instanceof Double ? ((Double) o).intValue() : 0; }
}
