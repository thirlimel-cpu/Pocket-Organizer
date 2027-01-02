package de.tobi.pocketorganizer;

import java.io.*;
import java.nio.file.*;
import java.util.*;

/** exFAT gegen echte Abbilder:  rand <img> <spiegelordner> <seed> <n>  |  dump <img> <ordner>  |  crash <img> <n> */
public class ExTest {
    static final class Img implements BlockDev {
        final RandomAccessFile f; int left = Integer.MAX_VALUE; long writes;
        Img(String p) throws IOException { f = new RandomAccessFile(p, "rw"); }
        public int blockSize() { return 512; }
        public long blocks() { try { return f.length() / 512; } catch (IOException e) { return 0; } }
        public void read(long l, byte[] b, int o, int n) throws IOException { f.seek(l * 512); f.readFully(b, o, n * 512); }
        public void write(long l, byte[] b, int o, int n) throws IOException { writes++; if (left-- <= 0) throw new IOException("Stecker gezogen"); f.seek(l * 512); f.write(b, o, n * 512); }
        public void flush() { }
        public boolean alive() { return true; }
        public boolean present() { return true; }
        public void close() throws IOException { f.close(); }
    }

    static String snap(Fs f, String rel, Map<String, String> m) throws IOException {
        for (Fs.E e : f.list(rel)) {
            String p = rel.isEmpty() ? e.name : rel + "/" + e.name;
            if (e.dir) { m.put(p, "dir"); snap(f, p, m); }
            else { byte[] b; try (InputStream in = f.in(p)) { b = Core.bytes(in); } if (b.length != e.size) throw new IOException("Laenge " + p); m.put(p, b.length + ":" + Arrays.hashCode(b)); }
        }
        return "";
    }

    static void same(Fs a, Fs b, String w) throws IOException {
        Map<String, String> x = new TreeMap<>(), y = new TreeMap<>();
        snap(a, "", x); snap(b, "", y);
        if (!x.equals(y)) {
            Map<String, String> d = new TreeMap<>(x); d.entrySet().removeAll(y.entrySet());
            Map<String, String> g = new TreeMap<>(y); g.entrySet().removeAll(x.entrySet());
            System.out.println("UNGLEICH " + w + " " + d.size() + "/" + g.size() + "\n karte " + cut(d) + "\n soll  " + cut(g)); System.exit(1);
        }
        System.out.println("ok   gleich (" + w + "): " + x.size() + " Eintraege");
    }

    static String cut(Object o) { String s = o.toString(); return s.length() > 600 ? s.substring(0, 600) : s; }

    static String name(Random r) {
        String c = "abcXYZ 0123-_()!'&.äöüßéポケ";
        StringBuilder b = new StringBuilder("f" + r.nextInt(100000));
        int n = r.nextInt(6) == 0 ? 60 + r.nextInt(50) : r.nextInt(25);
        for (int i = 0; i < n; i++) b.append(c.charAt(r.nextInt(c.length())));
        return b + "x";
    }

    static void ops(Fs[] fs, Random r, int n) throws IOException {
        List<String> dirs = new ArrayList<>(Arrays.asList("")), files = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            int k = r.nextInt(100);
            String d = dirs.get(r.nextInt(dirs.size())), pre = d.isEmpty() ? "" : d + "/";
            if (k < 45 || files.isEmpty()) {
                String p = k < 12 && !files.isEmpty() ? files.get(r.nextInt(files.size())) : pre + name(r);
                int s = r.nextInt(10) == 0 ? r.nextInt(900000) : r.nextInt(3) == 0 ? 0 : r.nextInt(30000);
                byte[] b = new byte[s]; r.nextBytes(b);
                int cut = 1 + r.nextInt(70000);
                for (Fs f : fs) try (OutputStream o = f.out(p)) { for (int q = 0; q < s; q += cut) o.write(b, q, Math.min(cut, s - q)); }
                if (!files.contains(p)) files.add(p);
            } else if (k < 58) { String p = pre + name(r) + "/" + name(r); for (Fs f : fs) f.mkdirs(p); dirs.add(p); dirs.add(p.substring(0, p.lastIndexOf('/'))); }
            else if (k < 75) { String p = files.remove(r.nextInt(files.size())), q = pre + (r.nextBoolean() ? name(r) : p.substring(p.lastIndexOf('/') + 1)); if (fs[1].stat(q) == null) { for (Fs f : fs) f.move(p, q); files.add(q); } else files.add(p); }
            else if (k < 92) { String p = files.remove(r.nextInt(files.size())); for (Fs f : fs) f.delete(p); }
            else if (dirs.size() > 3) {
                String p = dirs.get(1 + r.nextInt(dirs.size() - 1)), np = r.nextInt(3) == 0 ? null : "m" + i;
                for (Fs f : fs) if (np == null) f.delete(p); else f.move(p, np);
                for (List<String> l : Arrays.asList(dirs, files)) for (ListIterator<String> it = l.listIterator(); it.hasNext(); ) { String x = it.next(); if (x.equals(p) || x.startsWith(p + "/")) { if (np == null) it.remove(); else it.set(np + x.substring(p.length())); } }
            }
        }
    }

    public static void main(String[] a) throws Exception {
        Img img = new Img(a[1]);
        ExFatFs ex = ExFatFs.open(img);
        if (ex == null) { System.out.println("kein exFAT"); System.exit(1); }
        if (a[0].equals("dump")) { same(ex, new FileFs(new File(a[2]), "soll"), "Karte vom Kernel beschrieben"); return; }
        if (a[0].equals("crash")) {
            // Strom weg nach n Schreibzugriffen; danach muss alles frueher Fertige noch lesbar sein
            Map<String, String> b = new TreeMap<>(); snap(ex, "", b);
            img.left = Integer.parseInt(a[2]);
            byte[] neu = new byte[200000]; Arrays.fill(neu, (byte) 7);
            boolean cut = false;
            try {
                for (String p : new ArrayList<>(b.keySet())) if (!b.get(p).equals("dir")) try (OutputStream o = ex.out(p)) { o.write(neu); }
            } catch (IOException e) { cut = true; }
            img.left = Integer.MAX_VALUE;
            Map<String, String> c = new TreeMap<>(); snap(ExFatFs.open(img), "", c);
            String nh = neu.length + ":" + Arrays.hashCode(neu);
            for (String p : b.keySet()) if (!b.get(p).equals(c.get(p)) && !nh.equals(c.get(p))) { System.out.println("KAPUTT nach Abbruch: " + p + " " + b.get(p) + " -> " + c.get(p)); System.exit(1); }
            System.out.println("ok   Abbruch nach " + a[2] + " Schreibzugriffen (" + cut + "): jede Datei alt oder neu, " + b.size());
            return;
        }
        Fs mir = new FileFs(new File(a[2]), "soll");
        Random r = new Random(Long.parseLong(a[3]));
        for (Fs.E e : ex.list("")) ex.delete(e.name);
        ops(new Fs[]{ex, mir}, r, Integer.parseInt(a[4]));
        ex.sync();
        same(ex, mir, "im Speicher");
        same(ExFatFs.open(img), mir, "neu geoeffnet, Schreibzugriffe " + img.writes);
    }
}
