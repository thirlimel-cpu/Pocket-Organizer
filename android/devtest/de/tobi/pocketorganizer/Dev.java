package de.tobi.pocketorganizer;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.*;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.zip.*;

/** Test ohne Android:  java Dev test | live | serve <port> */
public class Dev {
    static Path tmp, card, phone;
    static Core core;
    static Api api;
    static final List<String> events = Collections.synchronizedList(new ArrayList<>());
    static int fails = 0;
    static Map<String, byte[]> web = new HashMap<>();
    static boolean breakZip = false;

    static void ok(boolean b, String what) { System.out.println((b ? "ok    " : "FEHLER ") + what); if (!b) fails++; }
    static void put(Path root, String rel, String s) throws IOException { put(root, rel, s.getBytes(StandardCharsets.UTF_8)); }
    static void put(Path root, String rel, byte[] b) throws IOException { Path p = root.resolve(rel); Files.createDirectories(p.getParent()); Files.write(p, b); }
    static boolean ex(String rel) { return Files.exists(card.resolve(rel)); }

    static void coreOn(String id, String ver, String date, String... plats) throws IOException {
        StringBuilder p = new StringBuilder();
        for (String x : plats) p.append(p.length() > 0 ? ", " : "").append('"').append(x).append('"');
        put(card, "Cores/" + id + "/core.json", "{\"core\":{\"magic\":\"APF_VER_1\",\"metadata\":{\"platform_ids\":[" + p + "],\"shortname\":\"x\",\"author\":\"" + id.split("\\.")[0]
            + "\",\"url\":\"https://github.com/" + id.split("\\.")[0] + "/x\",\"version\":\"" + ver + "\",\"date_release\":\"" + date + "\"},\"framework\":{\"version_required\":\"1.1\"}}}");
        put(card, "Cores/" + id + "/data.json", "{\"data\":{\"data_slots\":[{\"id\":1,\"name\":\"Rom\",\"extensions\":[\"rom\"]},{\"id\":10,\"name\":\"Save\",\"nonvolatile\":true}]}}");
        put(card, "Cores/" + id + "/bitstream.rbf_r", new byte[300000]);
        for (String x : plats) { if (!x.equals("common")) { put(card, "Platforms/" + x + ".json", "{}"); put(card, "Platforms/_images/" + x + ".bin", new byte[10]); } }
    }

    static byte[] zip(Object... kv) throws IOException {
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        try (ZipOutputStream z = new ZipOutputStream(o)) {
            for (int i = 0; i < kv.length; i += 2) { z.putNextEntry(new ZipEntry((String) kv[i])); z.write(kv[i + 1] instanceof byte[] ? (byte[]) kv[i + 1] : ((String) kv[i + 1]).getBytes(StandardCharsets.UTF_8)); z.closeEntry(); }
        }
        return o.toByteArray();
    }

    static String rel(String url, String ver, String date, String plats) {
        return "{\"download_url\":\"" + url + "\",\"requires_license\":false,\"core\":{\"metadata\":{\"version\":\"" + ver + "\",\"date_release\":\"" + date + "\",\"platform_ids\":[" + plats + "]}}}";
    }

    static void makeCard() throws IOException {
        coreOn("Guard.NDS", "0.5.5", "2026-12-01", "nds");
        put(card, "Assets/nds/Guard.NDS/nds_boot.bin", new byte[12288]);
        put(card, "Assets/nds/common/Game (USA).nds", new byte[5000]);
        put(card, "Assets/nds/common/bios7.bin", new byte[16384]);
        put(card, "Saves/nds/common/Game (USA).sav", new byte[512]);
        coreOn("agg23.SNES", "1.0.0", "2025-01-01", "snes");
        coreOn("tim.SNES", "1.0.0", "2025-01-01", "snes");
        put(card, "Assets/snes/common/Mario.sfc", new byte[9000]);
        put(card, "Saves/snes/agg23.SNES/Mario.sav", new byte[8192]);
        put(card, "Memories/Save States/agg23.SNES/a.sta", new byte[100]);
        coreOn("empty.Pong", "1.0", "2024-01-01", "pong");
        put(card, "Assets/pong/common/.keep", "");
        put(card, "Settings/empty.Pong/x.json", "{}");
        coreOn("lone.Tool", "1.0", "2024-01-01", "tool");
        coreOn("bios.Only", "1.0", "2024-01-01", "biosplat");
        put(card, "Assets/biosplat/common/bios.bin", new byte[100]);
        coreOn("arc.Good", "1.0", "2024-01-01", "arcgood");
        put(card, "Assets/arcgood/common/a.rom", new byte[100]);
        put(card, "Assets/arcgood/arc.Good/A Game.json", "{\"instance\":{\"magic\":\"APF_VER_1\",\"data_path\":\"\",\"data_slots\":[{\"id\":1,\"filename\":\"a.rom\"},{\"id\":10,\"filename\":\"a.sav\"}]}}");
        put(card, "Assets/arcgood/arc.Good/B Game.json", "{\"instance\":{\"data_path\":\"sub/\",\"data_slots\":[{\"id\":1,\"filename\":\"b.rom\"}]}}");
        coreOn("arc.Bad", "1.0", "2024-01-01", "arcbad");
        put(card, "Assets/arcbad/common/other.xyz", new byte[5]);
        put(card, "Assets/arcbad/arc.Bad/A.json", "{\"instance\":{\"data_path\":\"\",\"data_slots\":[{\"id\":1,\"filename\":\"missing.rom\"}]}}");
        coreOn("multi.N64", "1.0", "2024-01-01", "n64", "gb", "analogizer");
        put(card, "Assets/n64/common/z.z64", new byte[50]);
        put(card, "Assets/gb/common/t.gb", new byte[50]);
        coreOn("none.Analog", "1.0", "2024-01-01", "analogizer");
    }

    static void makeWeb(int port) throws IOException {
        String b = "http://127.0.0.1:" + port + "/";
        Core.inventoryBase = b + "inv/"; Core.rawBase = b + "raw/"; Core.libraryZip = b + "lib.zip";
        web.put("/nds.zip", zip("Cores/Guard.NDS/core.json", "{\"core\":{\"metadata\":{\"platform_ids\":[\"nds\"],\"version\":\"0.5.6\",\"date_release\":\"2026-12-17\"}}}",
            "Cores/Guard.NDS/bitstream.rbf_r", new byte[400000], "Assets/nds/Guard.NDS/nds_boot.bin", new byte[16384], "Assets/nds/common/PLACE.txt", "hier",
            "Platforms/nds.json", "{\"neu\":1}", "Platforms/_images/nds.bin", new byte[20], "README.md", "nicht auf die Karte", "Tools/build_rom.py", "x"));
        web.put("/new.zip", zip("release/Cores/new.Core/core.json", "{\"version\":\"2.0\",\"date_release\":\"2026-12-20\"}", "release/Assets/newp/common/free.rom", rnd(300000)));
        web.put("/evil.zip", zip("Cores/evil.Core/core.json", "{}", "Assets/../../evil.txt", "boese"));
        web.put("/lib.zip", zip("x-main/_data/cores/new.Core.yml", "a:\n  metadata:\n    foo: 1\n    description: 'Ein ''neuer'' Core'\n    x: 1\n", "x-main/_data/platforms/newp.yml", "category: Console\nname: Neue Plattform\n"));
        StringBuilder inv = new StringBuilder("{\"data\":[");
        inv.append("{\"id\":\"Guard.NDS\",\"repository\":{\"owner\":\"Guard\",\"name\":\"nds\"},\"releases\":[").append(rel(b + "redir/nds.zip", "0.5.6", "2026-12-17", "\"nds\"")).append(',').append(rel(b + "old.zip", "0.5.5", "2026-12-01", "\"nds\"")).append("]},");
        inv.append("{\"id\":\"new.Core\",\"repository\":{\"owner\":\"new\",\"name\":\"core\"},\"releases\":[").append(rel(b + "new.zip", "2.0", "2026-12-20", "\"newp\"")).append("]},");
        inv.append("{\"id\":\"evil.Core\",\"repository\":{\"owner\":\"evil\",\"name\":\"core\"},\"releases\":[").append(rel(b + "evil.zip", "1", "2026-12-20", "\"evil\"")).append("]},");
        inv.append("{\"id\":\"agg23.SNES\",\"repository\":{\"owner\":\"agg23\",\"name\":\"snes\"},\"releases\":[").append(rel(b + "snes.zip", "v1.0.0", "2025-01-01", "\"snes\"")).append("]}]}");
        web.put("/inv/cores.json", inv.toString().getBytes(StandardCharsets.UTF_8));
        web.put("/inv/platforms.json", "{\"data\":[{\"id\":\"nds\",\"category\":\"Handheld\",\"name\":\"Nintendo DS\"},{\"id\":\"newp\",\"category\":\"Console\",\"name\":\"NewP\"},{\"id\":\"snes\",\"category\":\"Console\",\"name\":\"SNES\"}]}".getBytes());
        web.put("/raw/Guard/nds/HEAD/README.md", "# NDS\nNo BIOS, firmware or game is included.".getBytes());
        web.put("/raw/new/core/HEAD/README.md", "Homebrew freeware game".getBytes());
    }
    static byte[] rnd(int n) { byte[] b = new byte[n]; new Random(1).nextBytes(b); return b; }

    static void web(HttpExchange x) throws IOException {
        String p = x.getRequestURI().getPath();
        if (p.startsWith("/redir/")) { x.getResponseHeaders().add("Location", p.substring(6)); x.sendResponseHeaders(302, -1); x.close(); return; }
        byte[] b = web.get(p);
        if (b == null) { x.sendResponseHeaders(404, -1); x.close(); return; }
        String r = x.getRequestHeaders().getFirst("Range");
        if (r != null) {
            String[] q = r.substring(6).split("-");
            int a = Integer.parseInt(q[0]), e = Math.min(b.length - 1, Integer.parseInt(q[1]));
            x.getResponseHeaders().add("Content-Range", "bytes " + a + "-" + e + "/" + b.length);
            x.sendResponseHeaders(206, e - a + 1);
            x.getResponseBody().write(b, a, e - a + 1);
        } else if (breakZip && p.endsWith(".zip")) {
            byte[] k = b.clone(); k[k.length - 700 > 0 ? 700 : 40] ^= 0x55;
            x.sendResponseHeaders(200, k.length); x.getResponseBody().write(k);
        } else { x.sendResponseHeaders(200, b.length); x.getResponseBody().write(b); }
        x.close();
    }

    static void setup(Path assets) throws IOException {
        tmp = Files.createTempDirectory("pocket");
        card = tmp.resolve("card"); phone = tmp.resolve("phone");
        Files.createDirectories(card.resolve("Cores")); Files.createDirectories(card.resolve("Assets")); Files.createDirectories(phone);
        core = new Core(tmp.resolve("data").toFile(), tmp.resolve("cache").toFile());
        core.loadTexts(new String(Files.readAllBytes(assets.resolve("texts.json")), StandardCharsets.UTF_8));
        core.loadCoreData(new String(Files.readAllBytes(assets.resolve("coredata.txt")), StandardCharsets.UTF_8));
        Fs ph = new FileFs(phone.toFile(), "Handy");
        api = new Api(core, new Api.Host() {
            public void event(String t, String j) { events.add("{\"type\":\"" + t + "\",\"data\":" + j + "}"); }
            public void findCard() { Fs f = new FileFs(card.toFile(), "POCKET"); core.fs = Core.isCard(f) ? f : null; }
            public Fs phone() { return ph; }
            public String phoneDir() { return "Download/Pocket-Backups"; }
            public boolean allFiles() { return false; }
            public String usb() { return "none"; }
            public String cardId() { return "x"; }
            public int session() { return 0; }
            public void working(boolean on, String t) { }
            public Object special(String m, Map<String, Object> a) { return true; }
        });
    }

    static Object call(String m, String a) {
        Map<String, Object> r = Core.obj(Json.parse(api.call(m, a)));
        if (!Boolean.TRUE.equals(r.get("ok"))) return "E:" + r.get("e");
        return r.get("r");
    }
    static Map<String, Object> find(Object l, String k, String v) { for (Object o : (List<?>) l) if (v.equals(Core.obj(o).get(k))) return Core.obj(o); return new HashMap<>(); }
    static Map<String, String> snap() throws IOException {
        Map<String, String> m = new TreeMap<>();
        try (java.util.stream.Stream<Path> s = Files.walk(card)) { for (Path p : (Iterable<Path>) s::iterator) if (Files.isRegularFile(p)) m.put(card.relativize(p).toString(), Files.size(p) + ":" + Arrays.hashCode(Files.readAllBytes(p))); }
        return m;
    }

    static void test() throws Exception {
        makeCard();
        call("init", "{}");
        Object rows = call("scan", "{}");
        String[][] want = {{"Guard.NDS", "D"}, {"agg23.SNES", "D"}, {"empty.Pong", "A"}, {"lone.Tool", "B"}, {"bios.Only", "C"}, {"arc.Good", "D"}, {"arc.Bad", "F"}, {"multi.N64", "D"}, {"none.Analog", "E"}};
        for (String[] w : want) ok(w[1].equals(find(rows, "n", w[0]).get("cat")), "Kategorie " + w[0] + " = " + w[1]);
        ok(String.valueOf(find(rows, "n", "arc.Good").get("h")).contains("1 von 2"), "1 von 2 Startdateien erkannt");
        Map<String, String> before = snap();

        String all = "{\"names\":[\"Guard.NDS\",\"empty.Pong\",\"arc.Bad\",\"agg23.SNES\",\"bios.Only\"],\"dry\":%s,\"opts\":{\"saves\":%s}}";
        events.clear();
        call("cleanup", String.format(all, "true", "true"));
        ok(before.equals(snap()), "Vorschau veraendert nichts");
        String dryRes = events.stream().filter(e -> e.contains("Ergebnis")).findFirst().orElse("-");
        events.clear();
        Object r = call("cleanup", String.format(all, "false", "true"));
        String res = events.stream().filter(e -> e.contains("Ergebnis")).findFirst().orElse("-");
        ok(dryRes.replace("würde verschieben", "verschoben").equals(res), "Vorschau zaehlt wie Ausfuehrung: " + dryRes + " / " + res);
        ok(!ex("Cores/Guard.NDS") && !ex("Cores/empty.Pong"), "Cores entfernt " + r);
        ok(ex("Assets/nds/common/Game (USA).nds") && ex("Assets/nds/common/bios7.bin"), "NDS common bleibt");
        ok(!ex("Assets/nds/Guard.NDS"), "NDS Core-Ordner unter Assets weg");
        ok(!ex("Assets/pong") && !ex("Platforms/pong.json") && !ex("Settings/empty.Pong"), "leere Plattform ganz weg");
        ok(ex("Assets/snes/common/Mario.sfc") && ex("Platforms/snes.json"), "SNES bleibt, weil tim.SNES es nutzt");
        ok(!ex("Saves/snes/agg23.SNES") && ex("Saves/nds/common/Game (USA).sav"), "Saves nur vom entfernten Core");
        ok(ex("Assets/arcbad/common/other.xyz") && !ex("Assets/arcbad/arc.Bad"), "F: nur Startdateien weg");

        Object runs = call("runs", "{}");
        String run = (String) Core.obj(((List<?>) runs).get(0)).get("name");
        ok(ex("_to_delete/" + run + "/protokoll.csv"), "Protokoll geschrieben");
        call("restoreRun", "{\"name\":\"" + run + "\"}");
        Map<String, String> after = snap();
        Map<String, String> miss = new TreeMap<>(before); miss.entrySet().removeAll(after.entrySet());
        ok(before.equals(after), "Zurueckholen stellt alles 1:1 her " + miss.keySet());
        ok(!ex("_to_delete/" + run), "leerer Durchlauf entfernt");
        ok(String.valueOf(call("deleteRun", "{\"name\":\"../Cores\"}")).startsWith("E:") && ex("Cores"), "deleteRun laesst sich nicht austricksen");

        Object u = call("updates", "{}");
        ok("upd".equals(find(u, "id", "Guard.NDS").get("st")), "Update erkannt");
        ok("ok".equals(find(u, "id", "agg23.SNES").get("st")), "v1.0.0 = 1.0.0");
        ok("new".equals(find(u, "id", "new.Core").get("st")), "neuer Core erkannt");
        ok("no".equals(Core.obj(call("hint", "{\"id\":\"Guard.NDS\"}")).get("k")), "Hinweis NDS: nein");
        ok("yes".equals(Core.obj(call("hint", "{\"id\":\"new.Core\"}")).get("k")), "Hinweis new: ja (ZIP-Verzeichnis per Teilabruf)");
        breakZip = true;
        Map<String, String> b4 = snap();
        ok(String.valueOf(call("install", "{\"id\":\"Guard.NDS\"}")).startsWith("E:") && b4.equals(snap()), "kaputter Download beruehrt die Karte nicht");
        breakZip = false;
        ok(String.valueOf(call("install", "{\"id\":\"evil.Core\"}")).startsWith("E:") && b4.equals(snap()), "boeser Pfad abgelehnt");
        Object in = call("install", "{\"id\":\"Guard.NDS\"}");
        ok(Files.size(card.resolve("Assets/nds/Guard.NDS/nds_boot.bin")) == 16384, "nds_boot.bin ersetzt " + in);
        ok(new String(Files.readAllBytes(card.resolve("Platforms/nds.json"))).contains("neu"), "Platforms ersetzt");
        ok(ex("Assets/nds/common/PLACE.txt") && ex("Assets/nds/common/Game (USA).nds") && !ex("README.md") && !ex("Tools"), "common ergaenzt, Fremdes nicht kopiert");
        call("install", "{\"id\":\"new.Core\"}");
        ok(ex("Cores/new.Core/core.json") && ex("Assets/newp/common/free.rom"), "ZIP mit Oberordner installiert");
        ok("ok".equals(find(call("updates", "{}"), "id", "Guard.NDS").get("st")), "danach aktuell");

        Object sv = call("saves", "{}");
        ok(((List<?>) Core.obj(sv).get("saves")).size() == 4, "4 Save-Ordner gefunden");
        byte[] orig = Files.readAllBytes(card.resolve("Saves/snes/agg23.SNES/Mario.sav"));
        call("backup", "{\"where\":\"phone\",\"rels\":[\"Saves/snes\",\"Saves/nds\",\"Memories/Save States/agg23.SNES\",\"Cores/tim.SNES\"]}");
        Object bk = Core.obj(call("saves", "{}")).get("backups");
        String zn = (String) Core.obj(((List<?>) bk).get(0)).get("name");
        put(card, "Saves/snes/agg23.SNES/Mario.sav", "kaputt");
        Files.delete(card.resolve("Saves/nds/common/Game (USA).sav"));
        call("restoreBackup", "{\"where\":\"phone\",\"name\":\"" + zn + "\",\"over\":false}");
        ok(ex("Saves/nds/common/Game (USA).sav") && Files.size(card.resolve("Saves/snes/agg23.SNES/Mario.sav")) == 6, "Restore ohne Ueberschreiben");
        call("restoreBackup", "{\"where\":\"phone\",\"name\":\"" + zn + "\",\"over\":true}");
        ok(Arrays.equals(orig, Files.readAllBytes(card.resolve("Saves/snes/agg23.SNES/Mario.sav"))), "Restore mit Ueberschreiben");

        call("mainPlatform", "{\"name\":\"multi.N64\"}");
        String cj = new String(Files.readAllBytes(card.resolve("Cores/multi.N64/core.json")));
        ok(cj.contains("[ \"n64\" ]") && ex("Cores/multi.N64/core.json.orig"), "Nur Hauptplattform");
        Json.parse(cj);
        ok(Integer.valueOf(1).doubleValue() == (Double) call("library", "{}") && "Neue Plattform".equals(core.platName("newp")) && core.desc("new.Core").equals("Ein 'neuer' Core"), "Library geladen");
        ok(Core.cardPath("__MACOSX/Cores/a/._x") == null && Core.cardPath("x/cores/A.b/c").equals("Cores/A.b/c"), "Pfad-Regeln");
        Files.move(card.resolve("Cores"), card.resolve("CoresX"));
        ok(String.valueOf(call("scan", "{}")).contains("nicht erreichbar"), "Karte weg wird gemeldet");
    }

    /** Laeuft auf GitHub gegen das echte Verzeichnis. */
    static void live() throws Exception {
        coreOn("GuardianSoul.NintendoDS", "0.0.1", "2020-01-01", "nds");
        put(card, "Assets/nds/GuardianSoul.NintendoDS/nds_boot.bin", new byte[12288]);
        call("init", "{}");
        Object u = call("updates", "{}");
        ok(u instanceof List && ((List<?>) u).size() > 200, "echte Liste: " + (u instanceof List ? ((List<?>) u).size() + " Cores" : u));
        Map<String, Object> n = find(u, "id", "GuardianSoul.NintendoDS");
        ok("upd".equals(n.get("st")), "NDS " + n.get("ver") + " vom " + n.get("date") + " " + n.get("cats"));
        Set<Object> cats = new TreeSet<>(); for (Object o : (List<?>) u) cats.addAll((List<?>) Core.obj(o).get("cats"));
        System.out.println("Kategorien: " + cats);
        for (String id : new String[]{"GuardianSoul.NintendoDS", "tortuga.Dreamcast", "jakesjews.GameCom", "agg23.SNES", "silverspork.PowderToy", "obsidian.PocketTyrian", "GuardianSoul.PlayStation"}) System.out.println("Hinweis " + id + ": " + call("hint", "{\"id\":\"" + id + "\"}"));
        Core.Rel r = core.inventory.get("GuardianSoul.NintendoDS");
        System.out.println(call("install", "{\"id\":\"GuardianSoul.NintendoDS\"}"));
        Path z = tmp.resolve("ref.zip");
        try (InputStream in = new java.net.URL(r.url).openStream()) { Files.copy(in, z); }
        int same = 0, bad = 0;
        try (ZipFile zf = new ZipFile(z.toFile())) {
            for (ZipEntry e : Collections.list(zf.entries())) {
                String p = Core.cardPath(e.getName());
                if (p == null || p.startsWith("Tools/")) continue;
                if (ex(p) && Arrays.equals(Files.readAllBytes(card.resolve(p)), Core.bytes(zf.getInputStream(e)))) same++; else { bad++; System.out.println("ungleich: " + p); }
            }
        }
        ok(bad == 0 && same > 5, "Release liegt Byte fuer Byte auf der Karte: " + same + " Dateien");
        ok("ok".equals(find(call("updates", "{}"), "id", "GuardianSoul.NintendoDS").get("st")), "danach aktuell");
        Object lib = call("library", "{}");
        ok(lib instanceof Double, "Library: " + lib);
    }

    static void serve(int port, Path assets) throws Exception {
        HttpServer s = HttpServer.create(new InetSocketAddress("127.0.0.1", port), 0);
        s.setExecutor(Executors.newCachedThreadPool());
        s.createContext("/", x -> {
            String p = x.getRequestURI().getPath();
            byte[] out;
            if (p.startsWith("/api/")) out = api.call(p.substring(5), new String(Core.bytes(x.getRequestBody()), StandardCharsets.UTF_8)).getBytes(StandardCharsets.UTF_8);
            else if (p.equals("/events")) { synchronized (events) { out = events.toString().getBytes(StandardCharsets.UTF_8); events.clear(); } }
            else { Path f = assets.resolve(p.equals("/") ? "index.html" : p.substring(1)); if (!Files.isRegularFile(f)) { x.sendResponseHeaders(404, -1); x.close(); return; } out = Files.readAllBytes(f); }
            if (p.equals("/") ) x.getResponseHeaders().add("Content-Type", "text/html; charset=utf-8");
            x.sendResponseHeaders(200, out.length == 0 ? -1 : out.length); x.getResponseBody().write(out); x.close();
        });
        s.start();
    }

    public static void main(String[] a) throws Exception {
        Path assets = Paths.get("app/src/main/assets");
        setup(assets);
        if (a[0].equals("live")) live();
        else {
            HttpServer w = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
            w.setExecutor(Executors.newCachedThreadPool());
            makeWeb(w.getAddress().getPort());
            w.createContext("/", Dev::web);
            w.start();
            if (a[0].equals("serve")) { DemoCard.fill(); serve(Integer.parseInt(a[1]), assets); return; }
            test();
        }
        System.out.println(fails == 0 ? "ALLES OK" : fails + " FEHLER");
        System.exit(fails == 0 ? 0 : 1);
    }
}
