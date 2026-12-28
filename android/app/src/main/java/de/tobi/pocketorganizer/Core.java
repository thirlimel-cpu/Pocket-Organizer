package de.tobi.pocketorganizer;

import java.io.BufferedInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collection;
import java.util.Collections;
import java.util.Comparator;
import java.util.Date;
import java.util.Enumeration;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;
import java.util.zip.ZipOutputStream;

/** Logik des Pocket Organizers, uebertragen aus Tobis_Pocket_Organizer.bat. Kennt kein Android. */
final class Core {
    interface Ui {
        void log(String s);
        void status(String s, int n, int of);
        boolean cancelled();
    }

    static final class Cancelled extends IOException {
        Cancelled() { super("cancelled"); }
    }

    static final class Row {
        String name, cat = "A", url = "", author = "", ex = "", others = "", primary = "", ver = "", date = "";
        List<String> plats = new ArrayList<>(), own = new ArrayList<>();
        long bytes;
        int games, launch, launchOk, platCount;
    }

    static final class Rel {
        String id, url = "", ver = "", date = "", owner = "", repo = "";
        List<String> plats = new ArrayList<>();
    }

    private static final class PInfo {
        String state = "none", ext = "";
        int count, total;
        final Set<String> set = new HashSet<>();
    }

    private static final class ZE {
        final String name; final long size;
        ZE(String n, long s) { name = n; size = s; }
    }

    static final Set<String> PROTECTED = new HashSet<>(Arrays.asList("_none", "common", "jtpatreon", "coinopkey", "analogizer"));
    static final Set<String> ALLOWED = new HashSet<>(Arrays.asList(".json", ".txt", ".md", ".placeholder", ".ps1", ".py", ".md5", ".keep", ".gitkeep", ".db", ".ds_store"));
    private static final String AUX = "sav|cfg|srm|nv|eeprom|mcr|sta|ovr|pal|png|bmp|jpg|txt|cht|ini";
    private static final Pattern P_ID = Pattern.compile("[A-Za-z0-9_\\-]+");
    static final String DEL = "_to_delete";
    static final String BACKUPS = "Pocket-Backups";

    static String inventoryBase = "https://openfpga-cores-inventory.github.io/analogue-pocket/api/v3/";
    static String rawBase = "https://raw.githubusercontent.com/";
    static String libraryZip = "https://github.com/openfpga-library/analogue-pocket/archive/refs/heads/main.zip";

    final File dataDir, tmpDir;
    volatile Fs fs;
    volatile int lang;
    private final Map<String, String[]> tr = new HashMap<>();
    final Map<String, String[]> info = new ConcurrentHashMap<>();
    final Map<String, String> platNames = new ConcurrentHashMap<>();
    final Map<String, String> platCat = new ConcurrentHashMap<>();
    volatile List<Row> rows = new ArrayList<>();
    volatile Map<String, Row> byName = new HashMap<>();
    volatile Map<String, List<String>> users = new HashMap<>();
    volatile Map<String, Rel> inventory;
    private final Map<String, Map<String, Object>> hintCache = new ConcurrentHashMap<>();

    Core(File dataDir, File tmpDir) {
        this.dataDir = dataDir;
        this.tmpDir = tmpDir;
        dataDir.mkdirs();
        tmpDir.mkdirs();
        File[] old = tmpDir.listFiles((d, n) -> n.startsWith("pocket_"));
        if (old != null) for (File f : old) f.delete();
    }

    // ------------------------------------------------------------ Texte und eingebaute Daten

    void loadTexts(String json) {
        for (Map.Entry<String, Object> e : obj(Json.parse(json)).entrySet()) {
            List<?> l = (List<?>) e.getValue();
            tr.put(e.getKey(), new String[]{(String) l.get(0), (String) l.get(1), (String) l.get(2)});
        }
    }

    String t(String k, Object... a) {
        String[] v = tr.get(k);
        String s = v == null ? k : v[lang];
        for (int i = 0; i < a.length; i++) s = s.replace("{" + i + "}", String.valueOf(a[i]));
        return s;
    }

    void loadCoreData(String embedded) {
        readCoreLines(embedded);
        File c = new File(dataDir, "coredata.txt");
        if (c.isFile()) {
            try (InputStream in = new FileInputStream(c)) { readCoreLines(utf8(in)); } catch (IOException ignored) { }
        }
    }

    private void readCoreLines(String raw) {
        for (String line : raw.split("\n")) {
            String l = line.endsWith("\r") ? line.substring(0, line.length() - 1) : line;
            String[] p = l.split("\\|", -1);
            if (l.length() < 3 || p.length < 3) continue;
            if (p[0].equals("@P")) platNames.put(p[1], p[2]);
            else info.put(p[0], new String[]{p[1], p[2]});
        }
    }

    String platName(String id) {
        String n = platNames.get(id);
        return n == null ? id : n;
    }

    String desc(String core) {
        String[] i = info.get(core);
        return i == null ? "" : i[0].replaceAll("^['\"]+", "");
    }

    // ------------------------------------------------------------ Karte einlesen

    static boolean isCard(Fs f) {
        try {
            E2 c = new E2(f.stat("Cores")), a = new E2(f.stat("Assets"));
            return c.dir && a.dir;
        } catch (Exception e) { return false; }
    }

    private static final class E2 {
        final boolean dir;
        E2(Fs.E e) { dir = e != null && e.dir; }
    }

    private void walk(String base, String rel, List<Fs.E> out) throws IOException {
        for (Fs.E e : fs.list(rel.isEmpty() ? base : base + "/" + rel)) {
            String r = rel.isEmpty() ? e.name : rel + "/" + e.name;
            if (e.dir) walk(base, r, out);
            else out.add(new Fs.E(r, false, e.size));
        }
    }

    private List<Fs.E> files(String base) throws IOException {
        List<Fs.E> l = new ArrayList<>();
        walk(base, "", l);
        return l;
    }

    private long folderBytes(String rel) throws IOException {
        long s = 0;
        for (Fs.E e : files(rel)) s += e.size;
        return s;
    }

    private String text(String rel) throws IOException {
        try (InputStream in = fs.in(rel)) { return utf8(in); }
    }

    private List<Fs.E> dirs(String rel) throws IOException {
        List<Fs.E> l = new ArrayList<>();
        for (Fs.E e : fs.list(rel)) if (e.dir) l.add(e);
        l.sort((a, b) -> a.name.compareToIgnoreCase(b.name));
        return l;
    }

    private static String ext(String n) {
        String b = n.substring(n.lastIndexOf('/') + 1);
        int d = b.lastIndexOf('.');
        return d < 0 ? "" : b.substring(d).toLowerCase(Locale.ROOT);
    }

    private static String leaf(String n) { return n.substring(n.lastIndexOf('/') + 1); }

    private PInfo platformInfo(String p) throws IOException {
        PInfo r = new PInfo();
        Fs.E d = fs.stat("Assets/" + p);
        if (d == null || !d.dir) return r;
        Map<String, Integer> exts = new TreeMap<>();
        boolean notBin = false;
        for (Fs.E f : files("Assets/" + p)) {
            r.total++;
            r.set.add(f.name.toLowerCase(Locale.ROOT));
            String x = ext(f.name), n = leaf(f.name).toUpperCase(Locale.ROOT);
            if (ALLOWED.contains(x) || n.startsWith("LICENSE") || n.startsWith("README")) continue;
            r.count++;
            exts.merge(x, 1, Integer::sum);
            if (!x.equals(".bin")) notBin = true;
        }
        if (r.count == 0) { r.state = "empty"; return r; }
        StringBuilder b = new StringBuilder();
        for (Map.Entry<String, Integer> e : exts.entrySet()) b.append(b.length() > 0 ? " " : "").append(e.getKey()).append(" x").append(e.getValue());
        r.ext = b.toString();
        r.state = (!notBin && r.count <= 12) ? "bin" : "games";
        return r;
    }

    private static final Pattern OBJ = Pattern.compile("\\{[^{}]*\\}");
    private static final Pattern OBJ_ID = Pattern.compile("\"id\"\\s*:\\s*\"?(\\w+)");
    private static final Pattern OBJ_FN = Pattern.compile("\\{[^{}]*\"filename\"\\s*:\\s*\"([^\"]+)\"[^{}]*\\}");
    private static final Pattern DATA_PATH = Pattern.compile("\"data_path\"\\s*:\\s*\"([^\"]*)\"");

    private static String unesc(String s) { return s.replace("\\/", "/").replace("\\\\", "\\").replace('\\', '/'); }

    private static String trimSlash(String s) { return s.replaceAll("^/+|/+$", ""); }

    private void launcherStats(Row c, Map<String, PInfo> pinfo) throws IOException {
        Set<String> nv = new HashSet<>();
        String dj = "";
        try { dj = text("Cores/" + c.name + "/data.json"); } catch (IOException ignored) { }
        Matcher m = OBJ.matcher(dj);
        while (m.find()) {
            if (Pattern.compile("\"nonvolatile\"\\s*:\\s*true").matcher(m.group()).find()) {
                Matcher im = OBJ_ID.matcher(m.group());
                if (im.find()) nv.add(im.group(1));
            }
        }
        String coreLow = c.name.toLowerCase(Locale.ROOT);
        for (String p : c.own) {
            String cdir = "Assets/" + p + "/" + c.name;
            Fs.E cd = fs.stat(cdir);
            if (cd == null || !cd.dir) continue;
            Set<String> set = pinfo.get(p).set;
            for (Fs.E jf : files(cdir)) {
                if (!ext(jf.name).equals(".json") || jf.size > 2_000_000) continue;
                String txt;
                try { txt = text(cdir + "/" + jf.name); } catch (IOException e) { continue; }
                if (!txt.contains("\"instance\"") || !txt.contains("\"data_slots\"")) continue;
                Matcher dm = DATA_PATH.matcher(txt);
                String dp = dm.find() ? trimSlash(unesc(dm.group(1))) : "";
                c.launch++;
                boolean all = true;
                Matcher fm = OBJ_FN.matcher(txt);
                while (fm.find()) {
                    Matcher im = OBJ_ID.matcher(fm.group());
                    if (im.find() && nv.contains(im.group(1))) continue;
                    String fn = unesc(fm.group(1));
                    if (fn.toLowerCase(Locale.ROOT).matches(".*\\.(" + AUX + ")")) continue;
                    String rel = trimSlash(dp + "/" + fn).toLowerCase(Locale.ROOT);
                    if (!set.contains("common/" + rel) && !set.contains(coreLow + "/" + rel)) { all = false; break; }
                }
                if (all) c.launchOk++;
            }
        }
        if (c.launch == 0 || c.launchOk > 0) return;
        // Cores mit Dateiauswahl im Pocket: ROMs mit passender Endung lassen sich direkt waehlen
        Set<String> exts = new HashSet<>();
        Matcher em = Pattern.compile("\"extensions\"\\s*:\\s*\\[([^\\]]*)\\]").matcher(dj);
        while (em.find()) {
            Matcher xm = Pattern.compile("\"([^\"]+)\"").matcher(em.group(1));
            while (xm.find()) {
                String x = xm.group(1).toLowerCase(Locale.ROOT).replaceAll("^\\.+", "");
                if (!x.matches("json|" + AUX)) exts.add("." + x);
            }
        }
        for (String p : c.own) for (String f : pinfo.get(p).set) {
            if (!f.startsWith("common/") && !f.startsWith(coreLow + "/")) continue;
            if (exts.contains(ext(f)) && !f.endsWith("/vectrex.bin") && !f.endsWith("bios.bin")) { c.launchOk = 1; return; }
        }
    }

    private static String rx(String txt, String re) {
        Matcher m = Pattern.compile(re, Pattern.DOTALL).matcher(txt);
        return m.find() ? m.group(1).trim() : "";
    }

    private static List<String> quoted(String s) {
        List<String> l = new ArrayList<>();
        Matcher m = Pattern.compile("\"([^\"]+)\"").matcher(s);
        while (m.find()) l.add(m.group(1));
        return l;
    }

    void scan(Ui ui) throws IOException {
        List<Fs.E> ds = dirs("Cores");
        List<Row> cs = new ArrayList<>();
        Map<String, List<String>> us = new HashMap<>();
        int i = 0;
        for (Fs.E d : ds) {
            check(ui);
            i++;
            if (i % 5 == 0) ui.status(t("readCores", i, ds.size()), i, ds.size() * 4);
            if (fs.stat("Cores/" + d.name + "/core.json") == null) continue;
            Row r = new Row();
            r.name = d.name;
            try {
                String txt = text("Cores/" + d.name + "/core.json");
                r.url = rx(txt, "\"url\"\\s*:\\s*\"([^\"]*)\"").replace("\\/", "/");
                r.author = rx(txt, "\"author\"\\s*:\\s*\"([^\"]*)\"");
                r.ver = rx(txt, "\"version\"\\s*:\\s*\"([^\"]*)\"");
                r.date = rx(txt, "\"date_release\"\\s*:\\s*\"([^\"]*)\"");
                r.plats = quoted(rx(txt, "\"platform_ids\"\\s*:\\s*\\[(.*?)\\]"));
            } catch (IOException ignored) { }
            for (String p : r.plats) {
                if (!PROTECTED.contains(p)) r.own.add(p);
                us.computeIfAbsent(p, k -> new ArrayList<>()).add(r.name);
            }
            cs.add(r);
        }
        Set<String> all = new TreeSet<>();
        for (Row r : cs) all.addAll(r.own);
        Map<String, PInfo> pi = new HashMap<>();
        i = 0;
        for (String p : all) {
            check(ui);
            i++;
            ui.status(t("readAssets", i, all.size(), p), all.size() + i * 2, all.size() * 4);
            pi.put(p, P_ID.matcher(p).matches() ? platformInfo(p) : new PInfo());
        }
        i = 0;
        for (Row c : cs) {
            check(ui);
            i++;
            boolean games = false, bin = false, any = false;
            StringBuilder ex = new StringBuilder();
            for (String p : c.own) {
                PInfo x = pi.get(p);
                if (x.state.equals("games")) { games = true; c.games += x.count; }
                if (x.state.equals("bin")) bin = true;
                if (!x.state.equals("none")) any = true;
                if (!x.ext.isEmpty()) ex.append(ex.length() > 0 ? " | " : "").append(x.ext);
            }
            c.cat = c.own.isEmpty() ? "E" : games ? "D" : bin ? "C" : any ? "A" : "B";
            if (games || bin) c.ex = ex.length() > 70 ? ex.substring(0, 68) + ".." : ex.toString();
            if (games) {
                ui.status(t("scanLaunch", i, cs.size(), c.name), cs.size() * 3 + i, cs.size() * 4);
                launcherStats(c, pi);
                if (c.launch > 0 && c.launchOk == 0) c.cat = "F";
            }
            Set<String> o = new TreeSet<>();
            for (String p : c.own) o.addAll(us.get(p));
            o.remove(c.name);
            List<String> ol = new ArrayList<>(o);
            c.others = String.join(", ", ol.subList(0, Math.min(4, ol.size()))) + (ol.size() > 4 ? " ..." : "");
            if (!c.own.isEmpty()) { c.primary = c.own.get(0); c.platCount = us.get(c.primary).size(); }
            c.bytes = folderBytes("Cores/" + c.name);
        }
        Map<String, Row> bn = new HashMap<>();
        for (Row r : cs) bn.put(r.name, r);
        rows = cs;
        byName = bn;
        users = us;
    }

    private static void check(Ui ui) throws Cancelled { if (ui.cancelled()) throw new Cancelled(); }

    String hint(Row r) {
        List<String> h = new ArrayList<>();
        switch (r.cat) {
            case "D":
                h.add(t("hGames", r.games, r.ex));
                if (r.launch > 0 && r.launchOk < r.launch) h.add(t("hLaunchPart", r.launchOk, r.launch));
                break;
            case "F": h.add(t("hLaunch", r.launch)); break;
            case "E": h.add(t("hNoPlat")); break;
            case "B": h.add(t("hNoAssets")); break;
            case "C": h.add(t("hBin", r.ex)); break;
            default: h.add(t("hEmpty"));
        }
        if (r.name.startsWith("bazset.")) h.add(t("hBaz"));
        if (!info.isEmpty() && !info.containsKey(r.name)) h.add(t("hNotLib"));
        if (r.own.size() > 1) h.add(t("hAlso", String.join(", ", r.own.subList(1, r.own.size()))));
        if (!r.others.isEmpty()) h.add(t("hShares", r.others));
        return String.join("\n", h);
    }

    static String github(Row r, boolean profile) {
        Matcher m = Pattern.compile("^https?://(?:www\\.)?github\\.com/([^/\\s]+)", Pattern.CASE_INSENSITIVE).matcher(r.url);
        boolean au = r.author.matches("[A-Za-z0-9][A-Za-z0-9-]*");
        if (profile) return m.find() ? "https://github.com/" + m.group(1) : au ? "https://github.com/" + r.author : "";
        if (r.url.matches("https?://.*")) return r.url;
        return au ? "https://github.com/" + r.author : "";
    }

    // ------------------------------------------------------------ Entfernen

    static final class Opts { boolean assets = true, plat = true, data = true, saves = false; }

    static final class Counts { int core, assets, plat, data, warn; }

    private boolean moveOne(String src, String dst, boolean dry) throws IOException {
        if (fs.stat(src) == null) return false;
        if (!dry) fs.move(src, dst);
        return true;
    }

    private static String stamp() { return new SimpleDateFormat("yyyy-MM-dd_HH-mm-ss", Locale.ROOT).format(new Date()); }

    private List<String> othersOf(String p, Set<String> sel) {
        List<String> o = new ArrayList<>();
        for (String u : users.getOrDefault(p, Collections.emptyList())) if (!sel.contains(u)) o.add(u);
        return o;
    }

    Counts cleanup(List<String> selected, boolean dry, Opts o, Ui ui) throws IOException {
        String base = DEL + "/" + stamp(), verb = t(dry ? "vWould" : "vMoved");
        StringBuilder csv = new StringBuilder("\uFEFF\"Was\";\"Name\";\"Status\"\r\n");
        Counts c = new Counts();
        Set<String> sel = new HashSet<>(selected);
        List<String> done = new ArrayList<>();
        ui.log(dry ? t("dryHead") : t("execHead", base));
        try {
            int i = 0;
            for (String name : selected) {
                ui.status(name, ++i, selected.size() * 2);
                if (!safeName(name)) { ui.log(t("skipName", name)); c.warn++; continue; }
                if (fs.stat("Cores/" + name + "/core.json") == null) { ui.log(t("skipJson", name)); c.warn++; continue; }
                if (moveOne("Cores/" + name, base + "/Cores/" + name, dry)) {
                    c.core++;
                    done.add(name);
                    ui.log("  Core  " + name + "  " + verb);
                    csv(csv, "Core", name, verb);
                }
            }
            // Plattformen: Assets und Platforms-Dateien
            Set<String> plats = new TreeSet<>();
            for (String n : done) if (byName.containsKey(n)) plats.addAll(byName.get(n).own);
            List<String> free = new ArrayList<>();
            for (String p : plats) {
                if (!P_ID.matcher(p).matches() || PROTECTED.contains(p)) continue;
                List<String> others = othersOf(p, sel);
                if (!others.isEmpty()) { ui.log(t("warnUsed", p, String.join(", ", others))); c.warn++; continue; }
                PInfo inf = platformInfo(p);
                List<String> owners = new ArrayList<>();
                boolean onlyF = true, isD = false;
                for (String n : done) {
                    Row r = byName.get(n);
                    if (r == null || !r.own.contains(p)) continue;
                    owners.add(n);
                    if (!r.cat.equals("F")) onlyF = false;
                    if (r.cat.equals("D")) isD = true;
                }
                boolean games = inf.state.equals("games");
                if (o.assets) {
                    if (games) {
                        // Spiele in common bleiben immer liegen, nur der eigene Ordner des Cores geht mit
                        for (String n : owners) if ((onlyF || isD) && moveOne("Assets/" + p + "/" + n, base + "/Assets/" + p + "/" + n, dry)) {
                            c.assets++;
                            ui.log("  Assets  " + p + "/" + n + "  " + verb);
                            csv(csv, "Assets", p + "/" + n, verb);
                        }
                    } else if (moveOne("Assets/" + p, base + "/Assets/" + p, dry)) {
                        c.assets++;
                        ui.log("  Assets  " + p + "  " + verb);
                        csv(csv, "Assets", p, verb);
                    }
                }
                if (games && !onlyF) {
                    if (isD) ui.log(t("infoStay", p, inf.count));
                    else { ui.log(t("warnGames", p, inf.count)); c.warn++; }
                    continue;
                }
                if (games) ui.log(t("infoCommon", p, inf.total));
                free.add(p);
                if (o.plat) for (String f : new String[]{p + ".json", "_images/" + p + ".bin"}) {
                    if (moveOne("Platforms/" + f, base + "/Platforms/" + f, dry)) {
                        c.plat++;
                        ui.log("  Platforms  " + f + "  " + verb);
                        csv(csv, "Platforms", f, verb);
                    }
                }
            }
            // Genau die Dateien, die der Release des Cores mitgebracht hat (nie common)
            i = 0;
            if (o.assets || o.plat) for (String name : done) {
                ui.status(name, selected.size() + ++i, selected.size() * 2);
                List<String> fl = coreFiles(name);
                if (fl == null) { ui.log(t("noFileList", name)); continue; }
                int nf = 0;
                for (String rel : fl) {
                    String[] q = rel.split("/");
                    if (q.length < 2 || !safeRel(rel)) continue;
                    String p;
                    if (q[0].equals("Assets")) {
                        if (!o.assets || q.length < 3 || q[2].equalsIgnoreCase("common")) continue;
                        p = q[1];
                    } else if (q[0].equals("Platforms")) {
                        if (!o.plat) continue;
                        p = leaf(rel).replaceAll("\\.[^.]*$", "");
                    } else continue;
                    if (!P_ID.matcher(p).matches() || PROTECTED.contains(p) || !othersOf(p, sel).isEmpty()) continue;
                    if (dry && movedInDry(rel, csv)) continue;
                    Fs.E e = fs.stat(rel);
                    if (e == null || e.dir) continue;
                    if (moveOne(rel, base + "/" + rel, dry)) { nf++; csv(csv, q[0], rel, verb); }
                }
                if (nf > 0) { c.assets += nf; ui.log(t("fileListDone", name, nf)); }
            }
            if (!dry) for (String p : plats) if (P_ID.matcher(p).matches() && !PROTECTED.contains(p)) pruneEmpty("Assets/" + p);
            // Einstellungen, Presets, Save States, Spielstaende
            if (o.data || o.saves) for (String name : done) {
                List<String[]> cand = new ArrayList<>();
                cand.add(new String[]{"Settings/" + name, ""});
                cand.add(new String[]{"Presets/" + name, ""});
                cand.add(new String[]{"Memories/Save States/" + name, "S"});
                if (byName.containsKey(name)) for (String p : byName.get(name).own)
                    if (P_ID.matcher(p).matches() && !PROTECTED.contains(p)) cand.add(new String[]{"Saves/" + p + "/" + name, "S"});
                for (String[] k : cand) {
                    if (k[1].equals("S")) {
                        if (!o.saves && !files(k[0]).isEmpty()) { ui.log(t("stays", k[0])); continue; }
                    } else if (!o.data) continue;
                    if (moveOne(k[0], base + "/Daten/" + k[0], dry)) {
                        c.data++;
                        ui.log("  " + k[0] + "  " + verb);
                        csv(csv, "Daten", k[0], verb);
                    }
                }
            }
            if (!dry && o.data) for (String p : free) {
                Fs.E s = fs.stat("Saves/" + p);
                if (s != null && s.dir && fs.list("Saves/" + p).isEmpty()) moveOne("Saves/" + p, base + "/Daten/Saves/" + p, false);
            }
        } finally {
            if (!dry && c.core > 0) {
                try (OutputStream os = fs.out(base + "/protokoll.csv")) { os.write(csv.toString().getBytes(StandardCharsets.UTF_8)); } catch (IOException ignored) { }
            }
        }
        ui.log(t("result", c.core, c.assets, c.plat, c.data, verb, c.warn));
        if (!dry && c.core > 0) ui.log(t("allIn", base));
        return c;
    }

    /** In der Vorschau liegt noch alles am alten Platz, deshalb hier nicht doppelt zaehlen. */
    private static boolean movedInDry(String rel, StringBuilder csv) {
        String s = csv.toString();
        String[] q = rel.split("/");
        if (q[0].equals("Platforms")) return s.contains("\"Platforms\";\"" + rel.substring(10) + "\"") || s.contains(";\"" + rel + "\"");
        return s.contains("\"Assets\";\"" + q[1] + "\"") || s.contains("\"Assets\";\"" + q[1] + "/" + q[2] + "\"") || s.contains(";\"" + rel + "\"");
    }

    private static void csv(StringBuilder b, String a, String n, String s) {
        b.append('"').append(a).append("\";\"").append(n.replace("\"", "\"\"")).append("\";\"").append(s).append("\"\r\n");
    }

    private boolean pruneEmpty(String rel) throws IOException {
        Fs.E s = fs.stat(rel);
        if (s == null || !s.dir) return false;
        boolean empty = true;
        for (Fs.E e : fs.list(rel)) if (!e.dir || !pruneEmpty(rel + "/" + e.name)) empty = false;
        if (empty) fs.delete(rel);
        return empty;
    }

    static boolean safeName(String n) { return !n.isEmpty() && !n.contains("..") && !n.matches(".*[\\\\/:*?\"<>|].*"); }

    static boolean safeRel(String rel) {
        if (rel.isEmpty() || rel.startsWith("/") || rel.indexOf('\\') >= 0 || rel.indexOf('\0') >= 0) return false;
        for (String q : rel.split("/", -1)) if (q.isEmpty() || q.equals(".") || q.equals("..")) return false;
        return true;
    }

    /** Was mit einem Core verschoben wuerde (Kurzfassung fuer die Detailansicht). */
    List<String> plan(String name, Set<String> removed, Opts o) {
        Row r = byName.get(name);
        List<String> l = new ArrayList<>();
        if (r == null) return l;
        Set<String> s = new HashSet<>(removed);
        s.add(name);
        l.add(t("planCore", name));
        for (String p : r.own) {
            List<String> others = othersOf(p, s);
            if (!others.isEmpty()) { l.add(t("planStay", p, String.join(", ", others.subList(0, Math.min(2, others.size()))))); continue; }
            boolean g = r.cat.equals("D") || r.cat.equals("F");
            if (o.assets) l.add(g ? t("planAssetsCore", p, name) : t("planAssetsAll", p));
            if (o.plat) l.add(t("planPlat", p));
        }
        if (o.data) l.add(t("planData"));
        l.add(t(o.saves ? "planSaves" : "planSavesStay"));
        return l;
    }

    /** Core nur noch unter seiner ersten Plattform zeigen. */
    void onlyMainPlatform(String name, Ui ui) throws IOException {
        if (!safeName(name)) throw new IOException(name);
        String cj = "Cores/" + name + "/core.json";
        String txt = text(cj);
        Matcher m = Pattern.compile("(\"platform_ids\"\\s*:\\s*)\\[(.*?)\\]", Pattern.DOTALL).matcher(txt);
        List<String> ids = m.find() ? quoted(m.group(2)) : new ArrayList<>();
        if (ids.size() < 2) { ui.log(t("platSkip", name)); return; }
        if (fs.stat(cj + ".orig") == null) write(cj + ".orig", txt);
        write(cj, txt.substring(0, m.start()) + m.group(1) + "[ \"" + ids.get(0) + "\" ]" + txt.substring(m.end()));
        ui.log(t("platDone", name, String.join(", ", ids), ids.get(0)));
    }

    private void write(String rel, String txt) throws IOException {
        try (OutputStream os = fs.out(rel)) { os.write(txt.getBytes(StandardCharsets.UTF_8)); }
    }

    // ------------------------------------------------------------ Rueckgaengig

    List<Map<String, Object>> runs() throws IOException {
        List<Map<String, Object>> l = new ArrayList<>();
        List<Fs.E> ds = dirs(DEL);
        Collections.reverse(ds);
        for (Fs.E d : ds) {
            List<Object> cores = new ArrayList<>();
            for (Fs.E e : dirs(DEL + "/" + d.name + "/Cores")) cores.add(e.name);
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("name", d.name);
            m.put("cores", cores);
            m.put("bytes", folderBytes(DEL + "/" + d.name));
            l.add(m);
        }
        return l;
    }

    private String runPath(String run) throws IOException {
        if (!safeName(run) || fs.stat(DEL + "/" + run) == null) throw new IOException(run);
        return DEL + "/" + run;
    }

    void restoreRun(String run, Ui ui) throws IOException {
        String base = runPath(run);
        ui.log(t("restoring", run));
        for (String s : new String[]{"Cores", "Assets", "Platforms", "Daten/Settings", "Daten/Presets", "Daten/Memories", "Daten/Saves"}) {
            if (fs.stat(base + "/" + s) == null) continue;
            ui.status(t("rBack", s).trim(), 0, 0);
            ui.log(t("rBack", s));
            merge(base + "/" + s, s.replace("Daten/", ""));
        }
        int left = 0;
        for (Fs.E f : files(base)) if (!f.name.equals("protokoll.csv")) left++;
        if (left == 0) { fs.delete(base); ui.log(t("rDone")); } else ui.log(t("rLeft", left));
    }

    private void merge(String src, String dst) throws IOException {
        if (fs.stat(dst) == null) { fs.move(src, dst); return; }
        for (Fs.E e : fs.list(src)) {
            Fs.E x = fs.stat(dst + "/" + e.name);
            if (x == null) fs.move(src + "/" + e.name, dst + "/" + e.name);
            else if (e.dir && x.dir) merge(src + "/" + e.name, dst + "/" + e.name);
        }
        if (fs.list(src).isEmpty()) fs.delete(src);
    }

    void deleteRun(String run, Ui ui) throws IOException {
        fs.delete(runPath(run));
        ui.log(t("deleted", run));
    }

    // ------------------------------------------------------------ Saves

    private static final String[][] SAVE_DEFS = {{"Saves", "Saves"}, {"States", "Memories/Save States"}, {"Settings", "Settings"}, {"Presets", "Presets"}};

    List<Map<String, Object>> saves() throws IOException {
        List<Map<String, Object>> l = new ArrayList<>();
        for (String[] d : SAVE_DEFS) for (Fs.E s : dirs(d[1])) {
            int n = 0;
            long b = 0;
            for (Fs.E f : files(d[1] + "/" + s.name)) { n++; b += f.size; }
            if (n == 0) continue;
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("group", d[0]);
            m.put("rel", d[1] + "/" + s.name);
            m.put("name", d[0].equals("Saves") ? platName(s.name) : s.name);
            m.put("files", n);
            m.put("bytes", b);
            l.add(m);
        }
        return l;
    }

    Map<String, Object> backup(List<String> entries, Fs dest, String destDir, Ui ui) throws IOException {
        String rel = destDir + "/Pocket_Backup_" + stamp() + ".zip";
        ui.log(t("sCreating", dest.label() + "/" + rel));
        int n = 0, i = 0;
        List<String> failed = new ArrayList<>();
        byte[] buf = new byte[65536];
        boolean ok = false;
        try {
            try (ZipOutputStream z = new ZipOutputStream(dest.out(rel))) {
                for (String e : entries) {
                    boolean allowed = false;
                    for (String[] d : SAVE_DEFS) if (e.startsWith(d[1] + "/")) allowed = true;
                    if (!allowed || !safeRel(e)) continue;
                    ui.status(e, i++, entries.size());
                    for (Fs.E f : files(e)) {
                        check(ui);
                        String p = e + "/" + f.name;
                        // erst ganz lesen, damit eine unlesbare Datei keinen halben Eintrag hinterlaesst
                        byte[] data;
                        try (InputStream in = fs.in(p)) {
                            ByteArrayOutputStream bo = new ByteArrayOutputStream((int) Math.min(f.size + 16, 1 << 24));
                            int k;
                            while ((k = in.read(buf)) > 0) bo.write(buf, 0, k);
                            data = bo.toByteArray();
                        } catch (IOException x) {
                            failed.add(p);
                            ui.log(t("sFailFile", p, x.getMessage()));
                            continue;
                        }
                        z.putNextEntry(new ZipEntry(p));
                        z.write(data);
                        z.closeEntry();
                        n++;
                    }
                    ui.log(t("sDoneFolder", e));
                }
            }
            ok = true;
        } finally {
            if (!ok) try { dest.delete(rel); } catch (IOException ignored) { }
        }
        // Gegenprobe: ZIP noch einmal lesen, jede Pruefsumme wird dabei kontrolliert
        int cnt = 0;
        try (java.util.zip.ZipInputStream z = new java.util.zip.ZipInputStream(new BufferedInputStream(dest.in(rel)))) {
            while (z.getNextEntry() != null) { while (z.read(buf) > 0) { } cnt++; }
        }
        Fs.E st = dest.stat(rel);
        ui.log(t("sDoneLog", n, cnt, failed.size(), size(st == null ? 0 : st.size)));
        if (cnt != n) throw new IOException("ZIP: " + cnt + " / " + n);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("count", n);
        m.put("fail", failed.size());
        m.put("path", dest.label() + "/" + rel);
        return m;
    }

    List<Map<String, Object>> backups(Fs f, String dir, String where) {
        List<Map<String, Object>> l = new ArrayList<>();
        try {
            for (Fs.E e : f.list(dir)) if (!e.dir && ext(e.name).equals(".zip")) {
                Map<String, Object> m = new LinkedHashMap<>();
                m.put("where", where);
                m.put("name", e.name);
                m.put("bytes", e.size);
                l.add(m);
            }
        } catch (IOException ignored) { }
        l.sort(Comparator.comparing((Map<String, Object> m) -> (String) m.get("name")).reversed());
        return l;
    }

    void restoreBackup(Fs src, String rel, boolean over, Ui ui) throws IOException {
        Set<String> allowed = new HashSet<>(Arrays.asList("Saves", "Memories", "Settings", "Presets"));
        ui.log(t("sRestLog", rel));
        File tmp = File.createTempFile("pocket_", ".zip", tmpDir);
        try {
            try (InputStream in = src.in(rel); OutputStream os = new FileOutputStream(tmp)) { copy(in, os); }
            int n = 0, ex = 0, ot = 0, i = 0;
            try (ZipFile z = new ZipFile(tmp)) {
                int all = z.size();
                byte[] buf = new byte[65536];
                for (Enumeration<? extends ZipEntry> en = z.entries(); en.hasMoreElements(); ) crc(z, en.nextElement(), buf);
                for (Enumeration<? extends ZipEntry> en = z.entries(); en.hasMoreElements(); ) {
                    ZipEntry e = en.nextElement();
                    check(ui);
                    if (++i % 10 == 0) ui.status(t("sRestProg", n), i, all);
                    if (e.isDirectory()) continue;
                    String p = e.getName().replace('\\', '/');
                    if (!safeRel(p) || !allowed.contains(p.split("/")[0])) { ot++; continue; }
                    if (!over && fs.stat(p) != null) { ex++; continue; }
                    writeEntry(z, e, p);
                    n++;
                }
            }
            ui.log(t("sRestRes", n, ex, ot));
        } finally { tmp.delete(); }
    }

    /** ZipFile prueft die Pruefsumme beim Lesen nicht selbst. */
    private static void crc(ZipFile z, ZipEntry e, byte[] buf) throws IOException {
        java.util.zip.CRC32 c = new java.util.zip.CRC32();
        try (InputStream in = z.getInputStream(e)) { int k; while ((k = in.read(buf)) > 0) c.update(buf, 0, k); }
        if (e.getCrc() != -1 && c.getValue() != e.getCrc()) throw new IOException("ZIP beschaedigt: " + e.getName());
    }

    private void writeEntry(ZipFile z, ZipEntry e, String rel) throws IOException {
        long n;
        try (InputStream in = z.getInputStream(e); OutputStream os = fs.out(rel)) { n = copy(in, os); }
        Fs.E st = fs.stat(rel);
        if (st == null || st.size != n) throw new IOException("unvollstaendig: " + rel);
        if (fs.verify() && e.getCrc() != -1) {
            java.util.zip.CRC32 c = new java.util.zip.CRC32();
            byte[] b = new byte[65536];
            try (InputStream in = fs.in(rel)) { int k; while ((k = in.read(b)) > 0) c.update(b, 0, k); }
            if (c.getValue() != e.getCrc()) throw new IOException("Kontrolle fehlgeschlagen: " + rel);
        }
    }

    // ------------------------------------------------------------ Core-Updates

    private static HttpURLConnection open(String url, String range) throws IOException {
        for (int hop = 0; hop < 6; hop++) {
            HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
            c.setInstanceFollowRedirects(false);
            c.setConnectTimeout(20000);
            c.setReadTimeout(30000);
            c.setRequestProperty("User-Agent", "PocketOrganizer");
            if (range != null) { c.setRequestProperty("Range", range); c.setRequestProperty("Accept-Encoding", "identity"); }
            int s = c.getResponseCode();
            if (s >= 300 && s < 400 && c.getHeaderField("Location") != null) {
                url = new URL(new URL(url), c.getHeaderField("Location")).toString();
                c.disconnect();
                continue;
            }
            if (s >= 400) { c.disconnect(); throw new IOException("HTTP " + s + " (" + new URL(url).getHost() + ")"); }
            return c;
        }
        throw new IOException("zu viele Weiterleitungen");
    }

    static String getText(String url) throws IOException {
        HttpURLConnection c = open(url, null);
        try (InputStream in = c.getInputStream()) { return utf8(in); } finally { c.disconnect(); }
    }

    private static File download(String url, File dir, Ui ui, String what) throws IOException {
        File tmp = File.createTempFile("pocket_", ".zip", dir);
        boolean ok = false;
        try {
            HttpURLConnection c = open(url, null);
            long want = c.getContentLengthLong(), n = 0;
            try (InputStream in = c.getInputStream(); OutputStream os = new FileOutputStream(tmp)) {
                byte[] b = new byte[65536];
                int k;
                while ((k = in.read(b)) > 0) {
                    check(ui);
                    os.write(b, 0, k);
                    n += k;
                    ui.status(what + "  " + size(n), want > 0 ? (int) (n * 1000 / want) : 0, want > 0 ? 1000 : 0);
                }
            } finally { c.disconnect(); }
            if (want > 0 && n != want) throw new IOException("Download unvollstaendig: " + n + " / " + want);
            ok = true;
            return tmp;
        } finally { if (!ok) tmp.delete(); }
    }

    @SuppressWarnings("unchecked")
    static Map<String, Object> obj(Object o) { return o instanceof Map ? (Map<String, Object>) o : new HashMap<>(); }

    private static List<?> arr(Object o) { return o instanceof List ? (List<?>) o : Collections.emptyList(); }

    private static String s(Object o) { return o == null ? "" : o instanceof Double ? Json.write(o) : o.toString(); }

    void loadInventory(Ui ui) throws IOException {
        ui.status(t("uLoading"), 0, 0);
        Map<String, Rel> inv = new TreeMap<>(String.CASE_INSENSITIVE_ORDER);
        for (Object o : arr(obj(Json.parse(getText(inventoryBase + "cores.json"))).get("data"))) {
            Map<String, Object> c = obj(o);
            String id = s(c.get("id"));
            if (!safeName(id)) continue;
            Map<String, Object> best = null;
            String bd = "";
            for (Object ro : arr(c.get("releases"))) {
                String d = s(meta(obj(ro)).get("date_release"));
                if (best == null || d.compareTo(bd) > 0) { best = obj(ro); bd = d; }
            }
            if (best == null || s(best.get("download_url")).isEmpty()) continue;
            Rel r = new Rel();
            r.id = id;
            r.url = s(best.get("download_url"));
            r.date = bd;
            r.ver = s(meta(best).get("version"));
            for (Object p : arr(meta(best).get("platform_ids"))) r.plats.add(s(p));
            r.owner = s(obj(c.get("repository")).get("owner"));
            r.repo = s(obj(c.get("repository")).get("name"));
            inv.put(id, r);
        }
        if (inv.isEmpty()) throw new IOException("leere Liste");
        try {
            for (Object o : arr(obj(Json.parse(getText(inventoryBase + "platforms.json"))).get("data"))) {
                Map<String, Object> p = obj(o);
                String id = s(p.get("id"));
                platCat.put(id, s(p.get("category")));
                platNames.putIfAbsent(id, s(p.get("name")));
            }
        } catch (IOException | RuntimeException e) { ui.log(t("noCats", e.getMessage())); }
        inventory = inv;
    }

    private static Map<String, Object> meta(Map<String, Object> rel) { return obj(obj(rel.get("core")).get("metadata")); }

    static String updStatus(String instVer, String instDate, Rel inv) {
        if (instVer == null) return "new";
        String a = instVer.trim().replaceAll("^[vV]+", "").toLowerCase(Locale.ROOT), b = inv.ver.trim().replaceAll("^[vV]+", "").toLowerCase(Locale.ROOT);
        if (a.equals(b)) return "ok";
        if (!instDate.isEmpty() && !inv.date.isEmpty() && inv.date.compareTo(instDate) < 0) return "ok";
        return "upd";
    }

    List<Map<String, Object>> updates() throws IOException {
        Set<String> have = new HashSet<>();
        if (fs != null) for (Fs.E d : dirs("Cores")) have.add(d.name);
        List<Map<String, Object>> l = new ArrayList<>();
        for (Rel r : inventory.values()) {
            String iv = null, id = "";
            if (have.contains(r.id) && fs.stat("Cores/" + r.id + "/core.json") != null) {
                iv = "";
                try {
                    String txt = text("Cores/" + r.id + "/core.json");
                    iv = rx(txt, "\"version\"\\s*:\\s*\"([^\"]*)\"");
                    id = rx(txt, "\"date_release\"\\s*:\\s*\"([^\"]*)\"");
                } catch (IOException ignored) { }
            }
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("id", r.id);
            m.put("ver", r.ver);
            m.put("date", r.date);
            m.put("inst", iv == null ? "" : iv);
            m.put("st", updStatus(iv, id, r));
            m.put("plats", r.plats);
            Set<String> cats = new LinkedHashSet<>();
            for (String p : r.plats) if (platCat.containsKey(p)) cats.add(platCat.get(p));
            m.put("cats", cats);
            m.put("gh", r.owner.isEmpty() || r.repo.isEmpty() ? "" : "https://github.com/" + r.owner + "/" + r.repo);
            m.put("desc", desc(r.id));
            m.put("img", info.containsKey(r.id) ? info.get(r.id)[1] : "");
            l.add(m);
        }
        return l;
    }

    private static final Pattern REL_PATH = Pattern.compile("^(?:[^/]+/)??(Cores|Assets|Platforms|Tools)/(.+)$", Pattern.CASE_INSENSITIVE);

    /** Pfad auf der Karte zu einem ZIP-Eintrag, null = gehoert nicht auf die Karte. */
    static String cardPath(String entry) {
        String n = entry.replace('\\', '/');
        Matcher m = REL_PATH.matcher(n);
        if (n.endsWith("/") || n.startsWith("__MACOSX/") || !m.matches()) return null;
        String c = m.group(1);
        return c.substring(0, 1).toUpperCase(Locale.ROOT) + c.substring(1).toLowerCase(Locale.ROOT) + "/" + m.group(2);
    }

    private File manifest(String id) { return new File(new File(dataDir, "manifests"), id + ".txt"); }

    Map<String, Object> install(String id, boolean tools, Ui ui) throws IOException {
        Rel r = inventory == null ? null : inventory.get(id);
        if (r == null) throw new IOException(id);
        File zip = download(r.url, tmpDir, ui, id);
        int written = 0;
        List<String> failed = new ArrayList<>();
        try (ZipFile z = new ZipFile(zip)) {
            // Erst komplett pruefen (Pruefsummen, Pfade), dann schreiben: ein kaputter Download beruehrt die Karte nicht
            Map<String, ZipEntry> todo = new LinkedHashMap<>();
            byte[] buf = new byte[65536];
            for (Enumeration<? extends ZipEntry> en = z.entries(); en.hasMoreElements(); ) {
                ZipEntry e = en.nextElement();
                String rel = e.isDirectory() ? null : cardPath(e.getName());
                if (rel == null || (!tools && rel.startsWith("Tools/"))) continue;
                if (!safeRel(rel)) throw new IOException("unerlaubter Pfad: " + rel);
                crc(z, e, buf);
                todo.put(rel, e);
            }
            if (todo.isEmpty()) throw new IOException(t("emptyZip"));
            int i = 0;
            IOException last = null;
            for (Map.Entry<String, ZipEntry> e : todo.entrySet()) {
                ui.status(id + "  " + leaf(e.getKey()), ++i, todo.size());
                try { writeEntry(z, e.getValue(), e.getKey()); written++; }
                catch (IOException x) {
                    failed.add(e.getKey());
                    last = x;
                    ui.log("  ! " + e.getKey() + ": " + x.getMessage());
                    if (!isCard(fs)) throw new IOException(t("cardGone"), x);
                }
            }
            if (written == 0) throw last;
            StringBuilder b = new StringBuilder();
            for (String k : todo.keySet()) if (!k.startsWith("Tools/")) b.append(k).append('\n');
            File mf = manifest(id);
            mf.getParentFile().mkdirs();
            try (OutputStream os = new FileOutputStream(mf)) { os.write(b.toString().getBytes(StandardCharsets.UTF_8)); } catch (IOException ignored) { }
        } finally { zip.delete(); }
        ui.log(t("uOneM", id, r.ver, written, failed.size()));
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("written", written);
        m.put("failed", failed);
        return m;
    }

    private List<String> coreFiles(String id) {
        try {
            File mf = manifest(id);
            List<String> l = new ArrayList<>();
            if (mf.isFile()) {
                try (InputStream in = new FileInputStream(mf)) { for (String s : utf8(in).split("\n")) if (!s.isEmpty()) l.add(s); }
                if (!l.isEmpty()) return l;
            }
            Rel r = inventory == null ? null : inventory.get(id);
            if (r == null) return null;
            for (ZE e : zipDir(r.url)) { String p = cardPath(e.name); if (p != null) l.add(p); }
            return l;
        } catch (IOException | RuntimeException e) { return null; }
    }

    // ------------------------------------------------------------ Spiele dabei?

    private static byte[] range(String url, long a, long b, long[] total) throws IOException {
        HttpURLConnection c = open(url, "bytes=" + a + "-" + b);
        try {
            if (c.getResponseCode() != 206) throw new IOException("kein Teilabruf");
            Matcher m = Pattern.compile("/(\\d+)\\s*$").matcher(String.valueOf(c.getHeaderField("Content-Range")));
            if (m.find()) total[0] = Long.parseLong(m.group(1));
            try (InputStream in = c.getInputStream()) { return bytes(in); }
        } finally { c.disconnect(); }
    }

    private static int u16(byte[] b, int p) { return (b[p] & 255) | (b[p + 1] & 255) << 8; }
    private static long u32(byte[] b, int p) { return u16(b, p) | (long) u16(b, p + 2) << 16; }

    /** Liest nur das Inhaltsverzeichnis eines ZIPs im Netz, nicht die ganze Datei. */
    private static List<ZE> zipDir(String url) throws IOException {
        long[] tot = {0};
        range(url, 0, 0, tot);
        if (tot[0] < 22) throw new IOException("Groesse unbekannt");
        long start = Math.max(0, tot[0] - 65557);
        byte[] b = range(url, start, tot[0] - 1, tot);
        int e = -1;
        for (int i = b.length - 22; i >= 0; i--) if (u32(b, i) == 0x06054b50L) { e = i; break; }
        if (e < 0) throw new IOException("kein ZIP");
        long len = u32(b, e + 12), off = u32(b, e + 16);
        if (off == 0xffffffffL || len > 30_000_000) throw new IOException("ZIP64");
        byte[] d = off >= start ? Arrays.copyOfRange(b, (int) (off - start), (int) (off - start + len)) : range(url, off, off + len - 1, tot);
        List<ZE> l = new ArrayList<>();
        for (int p = 0; p + 46 <= d.length && u32(d, p) == 0x02014b50L; ) {
            int nl = u16(d, p + 28);
            l.add(new ZE(new String(d, p + 46, nl, StandardCharsets.UTF_8), u32(d, p + 24)));
            p += 46 + nl + u16(d, p + 30) + u16(d, p + 32);
        }
        return l;
    }

    private static final int CI = Pattern.CASE_INSENSITIVE;
    private static final Pattern[] NEG = pats(
        "(roms?|games?|game files?|game data|assets?|carts?|cartridges?|images?|bios|dumps?|discs?|isos?|firmware)\\W+(?:\\w+\\W+){0,4}?(is|are)?\\s*(not|n.t)\\s+(included|provided|supplied|bundled|distributed|shipped)",
        "\\b(it|they|these|those|both)\\s+(is|are)?\\s*(not|n.t)\\s+(included|provided|supplied|bundled)",
        "(is|are)\\s+not\\s+(included|provided|supplied|bundled|covered by this license)",
        "(not|n.t|no)\\s+(include|provide|supply|bundle|distribute|ship)\\w*\\W+(?:\\w+\\W+){0,4}?(roms?|games?|game files?)",
        "bring your own|\\bbyo\\b|\\bbyor\\b",
        "(you|users?)\\s+(must|need to|have to|will need to|should)\\s+(provide|supply|obtain|dump|bring|source|acquire|get)\\w*\\W+(?:\\w+\\W+){0,6}?(roms?|games?|game files?|data|bios)",
        "(your own|legally)\\s+(obtained\\s+|acquired\\s+|dumped\\s+)?(roms?|dumps?|copies|game files?)",
        "\\bno\\s+(?:\\w+,?\\s+){0,4}?(roms?|games?|game)\\s+(is\\s+|are\\s+)?(included|provided)",
        "roms?\\s+(must|need to|have to|has to)\\s+be\\s+(provided|supplied|obtained|added|placed|copied)");
    private static final Pattern[] POS = pats(
        "(?:\\w+\\W+){0,3}(roms?|games?|game files?)\\W+(?:\\w+\\W+){0,4}?(included|bundled|provided|shipped)",
        "(?:\\w+\\W+){0,3}includes?\\W+(?:\\w+\\W+){0,4}?(roms?|games?|game files?)",
        "homebrew|freeware|public domain|open[- ]source game|free games?");
    private static final Pattern BUILD = Pattern.compile("(rom|game)[ _-]?builder|rombuilder|build (the |your )?(roms?|games?)|(scripts?|tools?) (to|for) (build|create|generate|convert|extract|dump)\\w* (the |your )?\\w*\\s?(roms?|games?|assets?)|extract(ing)? (the )?(roms?|games?|assets?) from|convert(ing)? (your )?(roms?|games?|isos?|discs?|cdi|gdi)|make_?rom", CI);
    private static final Pattern NOT = Pattern.compile("\\bnot\\b|n.t\\b|\\bno\\b|never|without", CI);

    private static Pattern[] pats(String... p) {
        Pattern[] r = new Pattern[p.length];
        for (int i = 0; i < p.length; i++) r[i] = Pattern.compile(p[i], CI);
        return r;
    }

    /** {no|yes|mixed|none, Textstelle, Builder?} */
    static String[] readmeVerdict(String txt) {
        boolean neg = false, pos = false;
        String snip = "";
        for (Pattern p : NEG) { Matcher m = p.matcher(txt); if (m.find()) { neg = true; if (snip.isEmpty()) snip = m.group(); } }
        for (Pattern p : POS) {
            Matcher m = p.matcher(txt);
            while (m.find()) {
                if (NOT.matcher(m.group()).find()) continue;
                pos = true;
                if (snip.isEmpty()) snip = m.group();
                break;
            }
        }
        snip = snip.replaceAll("\\s+", " ").trim();
        if (snip.length() > 90) snip = snip.substring(0, 88) + "..";
        return new String[]{neg ? (pos ? "mixed" : "no") : (pos ? "yes" : "none"), snip, BUILD.matcher(txt).find() ? "1" : ""};
    }

    /** Ampel: yes, no, maybe plus Text. */
    Map<String, Object> gamesHint(String id) {
        Map<String, Object> c = hintCache.get(id);
        if (c != null) return c;
        Rel r = inventory == null ? null : inventory.get(id);
        Map<String, Object> m = new LinkedHashMap<>();
        if (r == null) { m.put("k", "maybe"); m.put("t", t("vUnclear")); return m; }
        String[] h = null;
        boolean net = false;
        if (!r.owner.isEmpty() && !r.repo.isEmpty()) for (String fn : new String[]{"README.md", "readme.md", "Readme.md", "README.txt", "README"}) {
            try {
                String x = getText(rawBase + r.owner + "/" + r.repo + "/HEAD/" + fn);
                h = readmeVerdict(x.length() > 200000 ? x.substring(0, 200000) : x);
                break;
            } catch (IOException e) { if (!String.valueOf(e.getMessage()).startsWith("HTTP 404")) { net = true; break; } }
        }
        String zk = "";
        int files = 0;
        long bytes = 0;
        boolean bld = h != null && !h[2].isEmpty();
        if (h == null || bld || !h[0].equals("no")) {
            try {
                boolean assets = false;
                for (ZE e : zipDir(r.url)) {
                    String p = cardPath(e.name);
                    if (p == null) continue;
                    if (p.startsWith("Tools/") && p.toLowerCase(Locale.ROOT).matches(".*(build|conver|rom|dump|extract|make).*")) bld = true;
                    if (!p.startsWith("Assets/")) continue;
                    assets = true;
                    if (!ALLOWED.contains(ext(p))) { files++; bytes += e.size; }
                }
                zk = files > 0 && bytes >= 262144 ? "games" : assets ? "launcher" : "none";
            } catch (IOException | RuntimeException e) { net = true; }
        }
        String hk = h == null ? "" : h[0], sn = h == null || h[1].isEmpty() ? "" : " \u201E" + h[1] + "\u201C";
        if (zk.equals("games")) put(m, "yes", t("vZipGames", files, size(bytes)));
        else if (bld) put(m, "no", t("vBuilder"));
        else if (hk.equals("no")) put(m, "no", t("vNo") + sn);
        else if (zk.equals("launcher")) put(m, "no", t("vZipLaunch"));
        else if (zk.equals("none")) put(m, "no", t("vZipNone"));
        else if (hk.equals("yes")) put(m, "yes", t("vYes") + sn);
        else if (hk.equals("mixed")) put(m, "maybe", t("vMixed") + sn);
        else put(m, "maybe", t("vUnclear"));
        if (!net) hintCache.put(id, m);
        return m;
    }

    void clearHints() { hintCache.clear(); }

    private static void put(Map<String, Object> m, String k, String t) { m.put("k", k); m.put("t", t); }

    // ------------------------------------------------------------ Library (Bilder, Beschreibungen)

    int refreshLibrary(Ui ui) throws IOException {
        ui.log(t("libDl"));
        File zip = download(libraryZip, tmpDir, ui, t("libDl"));
        Map<String, String> ds = new HashMap<>(), ps = new HashMap<>();
        try (ZipFile z = new ZipFile(zip)) {
            Pattern pc = Pattern.compile("^[^/]+/_data/cores/([^|]+)\\.yml$"), pi = Pattern.compile("^[^/]+/assets/images/authors/([^|]+)\\.png$"), pp = Pattern.compile("^[^/]+/_data/platforms/([^|]+)\\.yml$");
            int i = 0;
            for (Enumeration<? extends ZipEntry> en = z.entries(); en.hasMoreElements(); ) {
                ZipEntry e = en.nextElement();
                if (++i % 200 == 0) { check(ui); ui.status(t("libRead"), i, z.size()); }
                Matcher m = pc.matcher(e.getName());
                if (m.matches()) {
                    String d = yml(rx(zipText(z, e), "metadata:.*?\\r?\\n\\s+description: ([^\\r\\n]*)\\r?\\n"));
                    ds.put(m.group(1), d.length() > 90 ? d.substring(0, 88) + ".." : d);
                    continue;
                }
                m = pi.matcher(e.getName());
                if (m.matches() && e.getSize() <= 200000) {
                    try (InputStream in = z.getInputStream(e)) { ps.put(m.group(1), java.util.Base64.getEncoder().encodeToString(bytes(in))); }
                    continue;
                }
                m = pp.matcher(e.getName());
                if (m.matches()) {
                    String n = yml(rx("\n" + zipText(z, e), "\\nname: ([^\\r\\n]*)"));
                    if (!n.isEmpty()) platNames.put(m.group(1), n);
                }
            }
        } finally { zip.delete(); }
        int added = 0;
        Set<String> ids = new TreeSet<>(ds.keySet());
        ids.addAll(ps.keySet());
        for (String id : ids) {
            String[] old = info.get(id);
            String d = ds.getOrDefault(id, ""), p = ps.getOrDefault(id, "");
            if (d.isEmpty() && p.isEmpty()) continue;
            if (old == null) added++;
            else { if (d.isEmpty()) d = old[0]; if (p.isEmpty()) p = old[1]; }
            info.put(id, new String[]{d, p});
        }
        StringBuilder b = new StringBuilder();
        for (Map.Entry<String, String[]> e : info.entrySet()) b.append(e.getKey()).append('|').append(e.getValue()[0]).append('|').append(e.getValue()[1]).append('\n');
        for (Map.Entry<String, String> e : platNames.entrySet()) b.append("@P|").append(e.getKey()).append('|').append(e.getValue()).append('\n');
        try (OutputStream os = new FileOutputStream(new File(dataDir, "coredata.txt"))) { os.write(b.toString().getBytes(StandardCharsets.UTF_8)); }
        ui.log(t("libDone", info.size(), added));
        return added;
    }

    private static String yml(String d) {
        if (d.length() > 1 && (d.charAt(0) == '\'' || d.charAt(0) == '"') && d.charAt(d.length() - 1) == d.charAt(0)) d = d.substring(1, d.length() - 1);
        return d.replace('|', '/').replace("''", "'");
    }

    private static String zipText(ZipFile z, ZipEntry e) throws IOException { try (InputStream in = z.getInputStream(e)) { return utf8(in); } }

    // ------------------------------------------------------------ Kleinkram

    static long copy(InputStream in, OutputStream os) throws IOException {
        byte[] b = new byte[65536];
        long n = 0;
        int k;
        while ((k = in.read(b)) > 0) { os.write(b, 0, k); n += k; }
        return n;
    }

    static byte[] bytes(InputStream in) throws IOException {
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        copy(in, o);
        return o.toByteArray();
    }

    static String utf8(InputStream in) throws IOException { return new String(bytes(in), StandardCharsets.UTF_8); }

    static String size(long b) {
        if (b >= 1L << 30) return String.format(Locale.GERMANY, "%.1f GB", b / 1073741824.0);
        if (b >= 1 << 20) return String.format(Locale.GERMANY, "%.1f MB", b / 1048576.0);
        return Math.max(b > 0 ? 1 : 0, Math.round(b / 1024.0)) + " KB";
    }

    static List<String> strings(Object o) {
        List<String> l = new ArrayList<>();
        if (o instanceof Collection) for (Object x : (Collection<?>) o) l.add(String.valueOf(x));
        return l;
    }
}
