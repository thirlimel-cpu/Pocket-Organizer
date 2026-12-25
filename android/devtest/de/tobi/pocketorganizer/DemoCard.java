package de.tobi.pocketorganizer;

import java.nio.charset.StandardCharsets;
import java.util.*;

/** Fuellt Karte und Update-Liste mit vielen Cores, um die Oberflaeche anzusehen. */
final class DemoCard {
    static void fill() throws Exception {
        Dev.makeCard();
        StringBuilder inv = new StringBuilder(new String(Dev.web.get("/inv/cores.json"), StandardCharsets.UTF_8).replaceAll("\\]\\}$", ""));
        String[] pl = {"snes", "gb", "gbc", "gba", "nes", "genesis", "playstation", "c64", "jtcps1", "galaga"};
        String[] ca = {"Console", "Handheld", "Handheld", "Handheld", "Console", "Console", "Console", "Computer", "Arcade Multi", "Arcade"};
        int i = 0;
        for (String id : new TreeSet<>(Dev.core.info.keySet())) {
            String p = pl[i % 10];
            if (i % 3 != 0) Dev.coreOn(id, "1." + i % 5, "2026-0" + (1 + i % 9) + "-11", p);
            if (i % 30 == 0) Dev.put(Dev.card, "Assets/" + p + "/common/Spiel " + i + "." + p, new byte[100]);
            inv.append(",{\"id\":\"").append(id).append("\",\"repository\":{\"owner\":\"o").append(i).append("\",\"name\":\"r\"},\"releases\":[")
               .append(Dev.rel(Core.libraryZip.replace("lib.zip", "new.zip"), "1." + i % 7, i % 9 == 0 ? "2026-12-2" + i % 5 : "2026-0" + (1 + i % 9) + "-11", "\"" + p + "\"")).append("]}");
            Dev.web.put("/raw/o" + i + "/r/HEAD/README.md", (i % 4 == 0 ? "ROMs are not included." : i % 4 == 1 ? "Use the ROM builder" : i % 4 == 2 ? "nothing" : "A public domain game is included. ROMs are not included").getBytes());
            i++;
        }
        Dev.web.put("/inv/cores.json", inv.append("]}").toString().getBytes(StandardCharsets.UTF_8));
        StringBuilder b = new StringBuilder("{\"data\":[{\"id\":\"nds\",\"category\":\"Handheld\",\"name\":\"Nintendo DS\"}");
        for (int k = 0; k < 10; k++) b.append(",{\"id\":\"").append(pl[k]).append("\",\"category\":\"").append(ca[k]).append("\",\"name\":\"").append(pl[k]).append("\"}");
        Dev.web.put("/inv/platforms.json", b.append("]}").toString().getBytes());
        Dev.put(Dev.card, "_to_delete/2026-12-20_18-40-29/Cores/old.Core/core.json", "{}");
    }
}
