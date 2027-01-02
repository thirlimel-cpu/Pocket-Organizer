package de.tobi.sdfiler;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Calendar;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TimeZone;
import java.util.TreeSet;

/**
 * exFAT lesen und schreiben direkt auf einem Datentraeger, nach der offenen Spezifikation von Microsoft.
 * Reihenfolge beim Schreiben: erst Daten, dann FAT und Belegung, zuletzt der Verzeichniseintrag. Eine Datei wird
 * in neue Cluster geschrieben und erst beim Schliessen umgehaengt; bricht es vorher ab, bleibt die alte Fassung gueltig.
 */
final class ExFatFs implements Fs {
    private static final int EOF = 0xFFFFFFFF;

    private static final class Clusters {
        int[] a = new int[4];
        int n;
        void add(int c) { if (n == a.length) a = Arrays.copyOf(a, n * 2); a[n++] = c; }
        boolean contiguous() { for (int i = 1; i < n; i++) if (a[i] != a[i - 1] + 1) return false; return true; }
    }

    private static final class Node {
        String name;
        int attr, first, pos, count;
        long len, valid, time;
        boolean noFat;
        Dir sub;
        boolean dir() { return (attr & 0x10) != 0; }
    }

    private static final class Dir {
        Dir parent;
        Node self;
        Clusters cl;
        /** Verzeichnisinhalt bis zum Endezeichen, auf ganze Sektoren gerundet. */
        byte[] data;
        int end;
        final Map<String, Node> map = new LinkedHashMap<>();
    }

    private final BlockDev dev;
    private final long base;
    private final int secSize, cluSize, cluCount, blk;
    private final long fatPos, heapPos;
    private final Map<Integer, byte[]> fat = new HashMap<>();
    private final TreeSet<Integer> fatDirty = new TreeSet<>(), mapDirty = new TreeSet<>();
    private final char[] up = new char[65536];
    private byte[] bitmap;
    private Clusters bitmapCl;
    private final Dir root = new Dir();
    private int hint = 2;
    private boolean marked;
    final boolean wasDirty;
    /** Seriennummer des Laufwerks, um dieselbe Karte wiederzuerkennen. */
    final int serial;
    private String label = "";

    // ------------------------------------------------------------ Oeffnen

    /** Sucht das exFAT-Laufwerk: ohne Partitionstabelle, mit MBR oder mit GPT. null = kein exFAT. */
    static ExFatFs open(BlockDev d) throws IOException {
        int bs = d.blockSize();
        byte[] s = new byte[bs];
        d.read(0, s, 0, 1);
        if (isBoot(s)) return new ExFatFs(d, 0);
        if ((s[510] & 255) != 0x55 || (s[511] & 255) != 0xAA) return null;
        List<Long> starts = new ArrayList<>();
        for (int i = 0; i < 4; i++) {
            int p = 446 + i * 16, type = s[p + 4] & 255;
            long lba = u32(s, p + 8);
            if (type == 0xEE) {
                byte[] g = new byte[bs];
                d.read(1, g, 0, 1);
                if (!new String(g, 0, 8, StandardCharsets.US_ASCII).equals("EFI PART")) continue;
                long tab = i64(g, 72);
                int n = (int) Math.min(128, u32(g, 80)), sz = (int) u32(g, 84);
                if (sz < 128 || sz > bs) continue;
                for (int k = 0; k < n; k++) {
                    int per = bs / sz;
                    if (k % per == 0) d.read(tab + k / per, g, 0, 1);
                    long st = i64(g, k % per * sz + 32);
                    if (st > 0) starts.add(st);
                }
            } else if (type != 0 && lba > 0) starts.add(lba);
        }
        for (long st : starts) {
            if (st >= d.blocks()) continue;
            d.read(st, s, 0, 1);
            if (isBoot(s)) return new ExFatFs(d, st);
        }
        return null;
    }

    private static boolean isBoot(byte[] s) {
        return new String(s, 3, 8, StandardCharsets.US_ASCII).equals("EXFAT   ") && (s[510] & 255) == 0x55 && (s[511] & 255) == 0xAA;
    }

    private ExFatFs(BlockDev dev, long startLba) throws IOException {
        this.dev = dev;
        blk = dev.blockSize();
        base = startLba * blk;
        byte[] b = new byte[blk];
        dev.read(startLba, b, 0, 1);
        int ss = b[108], cs = b[109];
        if (ss < 9 || ss > 12 || cs < 0 || ss + cs > 25 || (1 << ss) < blk) throw new IOException("exFAT: unbekannter Aufbau");
        if (b[110] != 1) throw new IOException("exFAT: Karten mit zwei FATs werden nicht unterstuetzt");
        secSize = 1 << ss;
        cluSize = 1 << (ss + cs);
        // Pruefsumme der Startsektoren
        byte[] all = new byte[secSize * 12];
        rd(0, all, 0, all.length);
        int sum = 0;
        for (int i = 0; i < secSize * 11; i++) if (i != 106 && i != 107 && i != 112) sum = (sum >>> 1 | sum << 31) + (all[i] & 255);
        if (sum != (int) u32(all, secSize * 11)) throw new IOException("exFAT: Startbereich beschaedigt, bitte am PC pruefen");
        fatPos = u32(b, 80) * secSize;
        heapPos = u32(b, 88) * secSize;
        long cc = u32(b, 92);
        if (cc < 1 || cc > 0x7FFFFFF0L || base + heapPos + cc * cluSize > dev.blocks() * blk || u32(b, 84) * secSize < (cc + 2) * 4) throw new IOException("exFAT: Groesse passt nicht");
        cluCount = (int) cc;
        wasDirty = (u16(b, 106) & 2) != 0;
        serial = i32(b, 100);
        root.cl = chain((int) u32(b, 96));
        load(root);
        if (bitmap == null || up['a'] != 'A') throw new IOException("exFAT: Verwaltungsdaten fehlen");
    }

    boolean hasLabel() { return !label.isEmpty(); }

    // ------------------------------------------------------------ Bytes

    private static int u16(byte[] b, int p) { return (b[p] & 255) | (b[p + 1] & 255) << 8; }
    private static int i32(byte[] b, int p) { return u16(b, p) | u16(b, p + 2) << 16; }
    private static long u32(byte[] b, int p) { return i32(b, p) & 0xFFFFFFFFL; }
    private static long i64(byte[] b, int p) { return u32(b, p) | u32(b, p + 4) << 32; }
    private static void p16(byte[] b, int p, int v) { b[p] = (byte) v; b[p + 1] = (byte) (v >> 8); }
    private static void p32(byte[] b, int p, int v) { p16(b, p, v); p16(b, p + 2, v >>> 16); }
    private static void p64(byte[] b, int p, long v) { p32(b, p, (int) v); p32(b, p + 4, (int) (v >>> 32)); }

    private void rd(long pos, byte[] b, int off, int len) throws IOException { dev.read((base + pos) / blk, b, off, len / blk); }

    private void wr(long pos, byte[] b, int off, int len) throws IOException {
        if (pos < 0 || (pos % blk) != 0 || (len % blk) != 0) throw new IOException("exFAT: interner Fehler");
        dev.write((base + pos) / blk, b, off, len / blk);
    }

    private long cluPos(int c) throws IOException {
        if (c < 2 || c - 2 >= cluCount) throw new IOException("exFAT: Verweis ausserhalb der Karte (" + c + ")");
        return heapPos + (long) (c - 2) * cluSize;
    }

    // ------------------------------------------------------------ FAT und Belegung

    private byte[] fatSec(int c) throws IOException {
        int s = c / (secSize / 4);
        byte[] b = fat.get(s);
        if (b == null) { b = new byte[secSize]; rd(fatPos + (long) s * secSize, b, 0, secSize); fat.put(s, b); }
        return b;
    }

    private void setFat(int c, int v) throws IOException {
        cluPos(c);
        p32(fatSec(c), c % (secSize / 4) * 4, v);
        fatDirty.add(c / (secSize / 4));
    }

    private Clusters chain(int first) throws IOException {
        Clusters l = new Clusters();
        for (int c = first; c != EOF; c = i32(fatSec(c), c % (secSize / 4) * 4)) {
            cluPos(c);
            if (l.n > cluCount) throw new IOException("exFAT: Kreis in der FAT, bitte am PC pruefen");
            l.add(c);
        }
        return l;
    }

    private Clusters clusters(int first, long len, boolean noFat) throws IOException {
        Clusters l = new Clusters();
        if (first == 0 || len == 0) return l;
        long n = (len + cluSize - 1) / cluSize;
        if (n > cluCount) throw new IOException("exFAT: Dateigroesse passt nicht");
        if (!noFat) {
            l = chain(first);
            if (l.n < n) throw new IOException("exFAT: Datei unvollstaendig, bitte am PC pruefen");
            return l;
        }
        cluPos(first + (int) n - 1);
        for (int i = 0; i < n; i++) l.add(first + i);
        return l;
    }

    private boolean used(int c) { return (bitmap[(c - 2) >> 3] >> ((c - 2) & 7) & 1) != 0; }

    private void mark(int c, boolean on) {
        int i = (c - 2) >> 3, m = 1 << ((c - 2) & 7);
        if (on) bitmap[i] |= m; else bitmap[i] &= ~m;
        mapDirty.add(i / secSize);
    }

    private int alloc(int after) throws IOException {
        int c = after + 1;
        if (after < 2 || c - 2 >= cluCount || used(c)) {
            c = 0;
            for (int i = 0, k = hint; i < cluCount; i++, k++) {
                if (k - 2 >= cluCount) k = 2;
                if (!used(k)) { c = k; break; }
            }
            if (c == 0) throw new IOException("Die SD-Karte ist voll.");
        }
        mark(c, true);
        hint = c;
        return c;
    }

    private void free(Clusters l) {
        for (int i = 0; i < l.n; i++) { mark(l.a[i], false); hint = Math.min(hint, l.a[i]); }
    }

    private void flushMeta() throws IOException {
        for (int s : fatDirty) wr(fatPos + (long) s * secSize, fat.get(s), 0, secSize);
        fatDirty.clear();
        for (int s : mapDirty) {
            long off = (long) s * secSize;
            wr(cluPos(bitmapCl.a[(int) (off / cluSize)]) + off % cluSize, bitmap, (int) off, secSize);
        }
        mapDirty.clear();
    }

    private void linkFat(Clusters l) throws IOException {
        for (int i = 0; i < l.n; i++) setFat(l.a[i], i + 1 < l.n ? l.a[i + 1] : EOF);
    }

    // ------------------------------------------------------------ "In Arbeit"-Zeichen der Karte

    private void begin() throws IOException {
        if (!dev.alive()) throw new IOException("Karte getrennt");
        if (marked) return;
        volFlag(true);
        marked = true;
    }

    private void volFlag(boolean on) throws IOException {
        if (wasDirty) return;
        byte[] b = new byte[secSize];
        rd(0, b, 0, secSize);
        if (!isBoot(b)) throw new IOException("exFAT: Startsektor nicht lesbar");
        p16(b, 106, on ? u16(b, 106) | 2 : u16(b, 106) & ~2);
        wr(0, b, 0, secSize);
        dev.flush();
    }

    @Override public synchronized void sync() throws IOException {
        if (!marked) return;
        dev.flush();
        volFlag(false);
        marked = false;
    }

    // ------------------------------------------------------------ Verzeichnisse lesen

    private void load(Dir d) throws IOException {
        int cap = (int) Math.min((long) d.cl.n * cluSize, 256L << 20), have = 0, step = Math.min(cluSize, 32768);
        byte[] b = new byte[Math.min(cap, step)];
        int p = 0;
        boolean found = false;
        while (have < cap && !found) {
            if (have + step > b.length) b = Arrays.copyOf(b, Math.min(cap, Math.max(b.length * 2, have + step)));
            int n = Math.min(step, cap - have);
            rd(cluPos(d.cl.a[have / cluSize]) + have % cluSize, b, have, n);
            have += n;
            for (; p < have; p += 32) if (b[p] == 0) { found = true; break; }
        }
        d.end = p;
        d.data = Arrays.copyOf(b, have);
        Arrays.fill(d.data, p, have, (byte) 0);
        for (int i = 0; i < d.end; ) {
            int t = d.data[i] & 255, cnt = 1;
            if (d == root && t == 0x81 && (d.data[i + 1] & 1) == 0) {
                long len = i64(d.data, i + 24);
                if (len < (cluCount + 7) / 8) throw new IOException("exFAT: Belegungstabelle zu klein");
                bitmapCl = chain((int) u32(d.data, i + 20));
                bitmap = whole(bitmapCl, len);
            } else if (d == root && t == 0x82) upcase(d.data, i);
            else if (d == root && t == 0x83) label = new String(d.data, i + 2, Math.min(11, d.data[i + 1] & 255) * 2, StandardCharsets.UTF_16LE);
            else if (t == 0x85) {
                cnt = 1 + (d.data[i + 1] & 255);
                if (cnt >= 3 && i + cnt * 32 <= d.end && (d.data[i + 32] & 255) == 0xC0) {
                    Node n = new Node();
                    int s = i + 32, nl = d.data[s + 3] & 255;
                    n.attr = u16(d.data, i + 4);
                    n.noFat = (d.data[s + 1] & 2) != 0;
                    n.valid = i64(d.data, s + 8);
                    n.first = i32(d.data, s + 20);
                    n.time = time(d.data, i);
                    n.len = i64(d.data, s + 24);
                    n.pos = i;
                    n.count = cnt;
                    StringBuilder sb = new StringBuilder();
                    for (int k = 2; k < cnt && sb.length() < nl; k++) {
                        int q = i + k * 32;
                        if ((d.data[q] & 255) != 0xC1) break;
                        for (int j = 0; j < 15 && sb.length() < nl; j++) sb.append((char) u16(d.data, q + 2 + j * 2));
                    }
                    n.name = sb.toString();
                    if (sb.length() == nl && nl > 0 && n.len >= 0 && n.valid >= 0) d.map.put(key(n.name), n);
                } else cnt = 1;
            }
            i += cnt * 32;
        }
    }

    private byte[] whole(Clusters l, long len) throws IOException {
        int n = (int) ((len + secSize - 1) / secSize) * secSize;
        if ((long) l.n * cluSize < n) throw new IOException("exFAT: Verwaltungsdaten unvollstaendig");
        byte[] b = new byte[n];
        for (int o = 0; o < n; ) {
            int k = Math.min(cluSize - o % cluSize, n - o);
            rd(cluPos(l.a[o / cluSize]) + o % cluSize, b, o, k);
            o += k;
        }
        return b;
    }

    private void upcase(byte[] d, int i) throws IOException {
        long len = i64(d, i + 24);
        if (len < 2 || len > 131072) throw new IOException("exFAT: Namenstabelle ungueltig");
        byte[] t = whole(chain((int) u32(d, i + 20)), len);
        int sum = 0;
        for (int k = 0; k < len; k++) sum = (sum >>> 1 | sum << 31) + (t[k] & 255);
        if (sum != i32(d, i + 4)) throw new IOException("exFAT: Namenstabelle beschaedigt");
        for (int k = 0; k < 65536; k++) up[k] = (char) k;
        int c = 0;
        for (int k = 0; k + 1 < len && c < 65536; k += 2) {
            int v = u16(t, k);
            if (v == 0xFFFF && k + 3 < len) { c += u16(t, k + 2); k += 2; } else up[c++] = (char) v;
        }
    }

    private String key(String n) {
        char[] c = n.toCharArray();
        for (int i = 0; i < c.length; i++) c[i] = up[c[i]];
        return new String(c);
    }

    private Dir sub(Dir parent, Node n) throws IOException {
        if (n.sub == null) {
            Dir d = new Dir();
            d.parent = parent;
            d.self = n;
            d.cl = clusters(n.first, n.len, n.noFat);
            load(d);
            n.sub = d;
        }
        return n.sub;
    }

    private Dir dir(String rel) throws IOException {
        Dir d = root;
        if (rel.isEmpty()) return d;
        for (String q : rel.split("/")) {
            Node n = d.map.get(key(q));
            if (n == null || !n.dir()) return null;
            d = sub(d, n);
        }
        return d;
    }

    private static String parentOf(String rel) { int i = rel.lastIndexOf('/'); return i < 0 ? "" : rel.substring(0, i); }
    private static String leaf(String rel) { return rel.substring(rel.lastIndexOf('/') + 1); }

    private Node node(String rel) throws IOException {
        Dir d = dir(parentOf(rel));
        return d == null ? null : d.map.get(key(leaf(rel)));
    }

    private void alive() throws IOException { if (!dev.alive()) throw new IOException("Karte getrennt"); }

    @Override public synchronized List<E> list(String rel) throws IOException {
        alive();
        List<E> l = new ArrayList<>();
        Dir d = dir(rel);
        if (d != null) for (Node n : d.map.values()) l.add(e(n));
        return l;
    }

    private static E e(Node n) { return new E(n.name, n.dir(), n.dir() ? 0 : n.len, n.time); }

    @Override public synchronized E stat(String rel) throws IOException {
        alive();
        if (rel.isEmpty()) return new E("", true, 0, 0);
        Node n = node(rel);
        return n == null ? null : e(n);
    }

    // ------------------------------------------------------------ Verzeichnisse aendern

    private void writeDir(Dir d, int from, int to) throws IOException {
        to = Math.min(to, d.data.length);
        for (int o = from / secSize * secSize; o < to; o += secSize)
            wr(cluPos(d.cl.a[o / cluSize]) + o % cluSize, d.data, o, secSize);
    }

    private static void checksum(byte[] s, int p, int cnt) {
        int c = 0;
        for (int i = 0; i < cnt * 32; i++) if (i != 2 && i != 3) c = ((c << 15 | c >>> 1) & 0xFFFF) + (s[p + i] & 255) & 0xFFFF;
        p16(s, p + 2, c);
    }

    private static long time(byte[] s, int p) {
        int t = i32(s, p + 12), z = s[p + 23];
        if (t == 0) return 0;
        TimeZone tz = TimeZone.getDefault();
        if ((z & 0x80) != 0) tz = new java.util.SimpleTimeZone(((z & 0x7F) << 25 >> 25) * 900000, "x");
        Calendar c = Calendar.getInstance(tz);
        c.clear();
        c.set((t >>> 25) + 1980, (t >> 21 & 15) - 1, t >> 16 & 31, t >> 11 & 31, t >> 5 & 63, (t & 31) * 2);
        return c.getTimeInMillis() + Math.min(199, s[p + 21] & 255) * 10L;
    }

    private static void stamp(byte[] s, int p, boolean create) { stamp(s, p, create, System.currentTimeMillis()); }

    private static void stamp(byte[] s, int p, boolean create, long ms) {
        Calendar c = Calendar.getInstance();
        c.setTimeInMillis(ms);
        int t = (Math.max(1980, c.get(Calendar.YEAR)) - 1980) << 25 | (c.get(Calendar.MONTH) + 1) << 21 | c.get(Calendar.DAY_OF_MONTH) << 16
            | c.get(Calendar.HOUR_OF_DAY) << 11 | c.get(Calendar.MINUTE) << 5 | c.get(Calendar.SECOND) / 2;
        byte tz = (byte) (0x80 | (TimeZone.getDefault().getOffset(c.getTimeInMillis()) / 900000 & 0x7F));
        if (create) { p32(s, p + 8, t); s[p + 20] = 0; s[p + 22] = tz; }
        p32(s, p + 12, t);
        p32(s, p + 16, t);
        s[p + 21] = 0;
        s[p + 23] = tz;
        s[p + 24] = tz;
    }

    private void putStream(byte[] s, int p, Node n) {
        s[p + 33] = (byte) (1 | (n.noFat ? 2 : 0));
        p64(s, p + 40, n.valid);
        p32(s, p + 52, n.first);
        p64(s, p + 56, n.len);
    }

    /** Baut den Eintragssatz; alt = vorhandener Haupteintrag mit Zeiten, sonst null. */
    private byte[] build(Node n, byte[] old) throws IOException {
        int nl = n.name.length();
        if (nl == 0 || nl > 255) throw new IOException("Name zu lang: " + n.name);
        for (int i = 0; i < nl; i++) if (n.name.charAt(i) < 32 || "\"*/:<>?\\|".indexOf(n.name.charAt(i)) >= 0) throw new IOException("Name auf exFAT nicht erlaubt: " + n.name);
        n.count = 2 + (nl + 14) / 15;
        byte[] s = new byte[n.count * 32];
        if (old != null) System.arraycopy(old, 0, s, 0, 32); else stamp(s, 0, true);
        s[0] = (byte) 0x85;
        s[1] = (byte) (n.count - 1);
        p16(s, 4, n.attr);
        s[32] = (byte) 0xC0;
        s[35] = (byte) nl;
        int h = 0;
        for (int i = 0; i < nl; i++) {
            char c = up[n.name.charAt(i)];
            h = ((h << 15 | h >>> 1) & 0xFFFF) + (c & 255) & 0xFFFF;
            h = ((h << 15 | h >>> 1) & 0xFFFF) + (c >> 8) & 0xFFFF;
        }
        p16(s, 36, h);
        putStream(s, 0, n);
        for (int k = 2; k < n.count; k++) s[k * 32] = (byte) 0xC1;
        for (int i = 0; i < nl; i++) p16(s, (2 + i / 15) * 32 + 2 + i % 15 * 2, n.name.charAt(i));
        checksum(s, 0, n.count);
        return s;
    }

    private void insert(Dir d, Node n, byte[] set) throws IOException {
        int need = set.length, pos = -1;
        for (int i = 0, run = 0; i < d.end; i += 32) {
            run = d.data[i] < 0 ? 0 : run + 32;
            if (run == need) { pos = i + 32 - need; break; }
        }
        boolean tail = pos < 0;
        if (tail) {
            pos = d.end;
            while ((long) d.cl.n * cluSize < pos + need) extend(d);
            long want = Math.min((long) d.cl.n * cluSize, pos + need + 32L);
            if (want > d.data.length) d.data = Arrays.copyOf(d.data, (int) ((want + secSize - 1) / secSize * secSize));
            d.end = pos + need;
        }
        System.arraycopy(set, 0, d.data, pos, need);
        // Am Ende das Endezeichen dahinter gleich mitschreiben
        writeDir(d, pos, pos + need + (tail ? 32 : 0));
        n.pos = pos;
        n.time = time(d.data, pos);
        d.map.put(key(n.name), n);
    }

    private void extend(Dir d) throws IOException {
        if ((long) (d.cl.n + 1) * cluSize > 256L << 20) throw new IOException("Ordner voll");
        int last = d.cl.n == 0 ? 0 : d.cl.a[d.cl.n - 1], c = alloc(last);
        zero(c);
        Clusters l = d.cl;
        l.add(c);
        if (d == root || !d.self.noFat) {
            if (last != 0) setFat(last, c);
            setFat(c, EOF);
        } else if (c != last + 1) { linkFat(l); d.self.noFat = false; }
        flushMeta();
        if (d != root) {
            d.self.first = l.a[0];
            d.self.len = d.self.valid = (long) l.n * cluSize;
            update(d.parent, d.self, false);
        }
    }

    private void zero(int c) throws IOException {
        byte[] z = new byte[Math.min(cluSize, 65536)];
        for (int o = 0; o < cluSize; o += z.length) wr(cluPos(c) + o, z, 0, z.length);
    }

    private void update(Dir d, Node n, boolean touch) throws IOException {
        putStream(d.data, n.pos, n);
        if (touch) { stamp(d.data, n.pos, false); n.time = time(d.data, n.pos); }
        checksum(d.data, n.pos, n.count);
        writeDir(d, n.pos, n.pos + n.count * 32);
    }

    private void unlink(Dir d, Node n) throws IOException {
        for (int i = 0; i < n.count; i++) d.data[n.pos + i * 32] &= 0x7F;
        writeDir(d, n.pos, n.pos + n.count * 32);
        d.map.remove(key(n.name));
    }

    @Override public synchronized void mkdirs(String rel) throws IOException {
        if (rel.isEmpty()) return;
        Dir d = root;
        for (String q : rel.split("/")) {
            Node n = d.map.get(key(q));
            if (n != null && !n.dir()) throw new IOException("kein Ordner: " + rel);
            if (n == null) {
                begin();
                n = new Node();
                n.name = q;
                n.attr = 0x10;
                n.noFat = true;
                n.len = n.valid = cluSize;
                byte[] probe = build(n, null);
                n.first = alloc(0);
                zero(n.first);
                flushMeta();
                putStream(probe, 0, n);
                checksum(probe, 0, n.count);
                insert(d, n, probe);
            }
            d = sub(d, n);
        }
    }

    @Override public synchronized void move(String src, String dst) throws IOException {
        alive();
        Node n = node(src);
        if (n == null) throw new IOException("nicht vorhanden: " + src);
        if (node(dst) != null) throw new IOException("Ziel existiert schon: " + dst);
        if (key(dst + "/").startsWith(key(src + "/"))) throw new IOException("Ziel liegt im Ordner selbst: " + dst);
        begin();
        mkdirs(parentOf(dst));
        Dir a = dir(parentOf(src)), b = dir(parentOf(dst));
        Node m = new Node();
        m.name = leaf(dst);
        m.attr = n.attr;
        m.first = n.first;
        m.len = n.len;
        m.valid = n.valid;
        m.noFat = n.noFat;
        m.sub = n.sub;
        byte[] old = Arrays.copyOfRange(a.data, n.pos, n.pos + n.count * 32), set;
        if (m.name.equals(n.name)) { set = old; m.count = n.count; } else set = build(m, old);
        insert(b, m, set);
        unlink(a, n);
        if (m.sub != null) { m.sub.parent = b; m.sub.self = m; }
    }

    @Override public synchronized void delete(String rel) throws IOException {
        alive();
        if (rel.isEmpty()) throw new IOException("Wurzel wird nicht geloescht");
        Node n = node(rel);
        if (n == null) return;
        Dir d = dir(parentOf(rel));
        List<Clusters> l = new ArrayList<>();
        collect(d, n, l);
        begin();
        unlink(d, n);
        for (Clusters c : l) free(c);
        flushMeta();
    }

    private void collect(Dir d, Node n, List<Clusters> l) throws IOException {
        if (n.dir()) {
            Dir s = sub(d, n);
            for (Node c : s.map.values()) collect(s, c, l);
            l.add(s.cl);
        } else l.add(clusters(n.first, n.len, n.noFat));
    }

    // ------------------------------------------------------------ Dateien

    @Override public synchronized InputStream in(String rel) throws IOException {
        alive();
        Node n = node(rel);
        if (n == null || n.dir()) throw new IOException("nicht vorhanden: " + rel);
        return new In(clusters(n.first, n.len, n.noFat), n.len, Math.min(n.valid, n.len));
    }

    private final class In extends InputStream {
        private final Clusters cl;
        private final long len, valid;
        private long pos;
        private byte[] buf = new byte[0];
        private int bp, bn;

        In(Clusters cl, long len, long valid) { this.cl = cl; this.len = len; this.valid = valid; }

        private boolean fill() throws IOException {
            if (bp < bn) return true;
            if (pos >= len) return false;
            // pos ist hier immer auf Sektorgrenze oder am Ende des gueltigen Teils
            int want = (int) Math.min(len - pos, 131072);
            if (buf.length < want) buf = new byte[(want + secSize - 1) / secSize * secSize];
            if (pos >= valid) { Arrays.fill(buf, (byte) 0); bn = want; }
            else {
                long lim = Math.min(valid - pos, want);
                int ci = (int) (pos / cluSize), co = (int) (pos % cluSize), run = cluSize - co;
                while (run < lim && cl.a[ci + 1] == cl.a[ci] + 1) { ci++; run += cluSize; }
                bn = (int) Math.min(lim, run);
                synchronized (ExFatFs.this) { rd(cluPos(cl.a[(int) (pos / cluSize)]) + co, buf, 0, (bn + secSize - 1) / secSize * secSize); }
            }
            pos += bn;
            bp = 0;
            return true;
        }

        @Override public int read() throws IOException { return fill() ? buf[bp++] & 255 : -1; }

        @Override public int read(byte[] b, int o, int n) throws IOException {
            if (n == 0) return 0;
            if (!fill()) return -1;
            int k = Math.min(n, bn - bp);
            System.arraycopy(buf, bp, b, o, k);
            bp += k;
            return k;
        }
    }

    @Override public synchronized OutputStream out(String rel) throws IOException {
        alive();
        Node n = node(rel);
        if (n != null && n.dir()) throw new IOException("ist ein Ordner: " + rel);
        if (n == null) {
            Node t = new Node();
            t.name = leaf(rel);
            build(t, null);
        }
        begin();
        mkdirs(parentOf(rel));
        return new Out(rel);
    }

    private final class Out extends OutputStream {
        private final String rel;
        private final Clusters cl = new Clusters();
        private final byte[] buf = new byte[Math.max(secSize, Math.min(cluSize, 65536))];
        private int n;
        private long len;
        private boolean closed, bad;

        Out(String rel) { this.rel = rel; }

        private void drain() throws IOException {
            if (n == 0) return;
            synchronized (ExFatFs.this) {
                try {
                    begin();
                    int co = (int) (len % cluSize);
                    if (co == 0) cl.add(alloc(cl.n == 0 ? 0 : cl.a[cl.n - 1]));
                    int full = (n + secSize - 1) / secSize * secSize;
                    Arrays.fill(buf, n, full, (byte) 0);
                    wr(cluPos(cl.a[cl.n - 1]) + co, buf, 0, full);
                    len += n;
                    n = 0;
                } catch (IOException e) { bad = true; throw e; }
            }
        }

        @Override public void write(int b) throws IOException { write(new byte[]{(byte) b}, 0, 1); }

        @Override public void write(byte[] b, int o, int k) throws IOException {
            if (closed || bad) throw new IOException("Datei geschlossen");
            while (k > 0) {
                int c = Math.min(k, buf.length - n);
                System.arraycopy(b, o, buf, n, c);
                n += c;
                o += c;
                k -= c;
                if (n == buf.length) drain();
            }
        }

        @Override public void close() throws IOException {
            if (closed) return;
            closed = true;
            synchronized (ExFatFs.this) {
                try {
                    if (bad) return;
                    drain();
                    begin();
                    Clusters old = null;
                    boolean cont = cl.contiguous();
                    if (!cont) linkFat(cl);
                    flushMeta();
                    Dir d = dir(parentOf(rel));
                    if (d == null) throw new IOException("Ordner fehlt: " + rel);
                    Node x = d.map.get(key(leaf(rel)));
                    boolean isNew = x == null;
                    if (isNew) { x = new Node(); x.name = leaf(rel); x.attr = 0x20; }
                    else old = clusters(x.first, x.len, x.noFat);
                    x.first = cl.n == 0 ? 0 : cl.a[0];
                    x.len = x.valid = len;
                    x.noFat = cl.n > 0 && cont;
                    if (isNew) insert(d, x, build(x, null)); else update(d, x, true);
                    if (old != null) { free(old); flushMeta(); }
                } catch (IOException e) { bad = true; throw e; }
                finally { if (bad) free(cl); }
            }
        }
    }

    @Override public synchronized long[] space() {
        long f = 0;
        for (int c = 2; c < cluCount + 2; c++) {
            if ((c - 2 & 7) == 0 && c + 8 <= cluCount + 2) { f += 8 - Integer.bitCount(bitmap[(c - 2) >> 3] & 255); c += 7; }
            else if (!used(c)) f++;
        }
        return new long[]{f * cluSize, (long) cluCount * cluSize};
    }

    @Override public synchronized void touch(String rel, long ms) throws IOException {
        Node n = node(rel);
        if (n == null || ms <= 0) return;
        begin();
        Dir d = dir(parentOf(rel));
        stamp(d.data, n.pos, false, ms);
        n.time = time(d.data, n.pos);
        checksum(d.data, n.pos, n.count);
        writeDir(d, n.pos, n.pos + n.count * 32);
    }

    /** Lesen an beliebiger Stelle, zum Abspielen und Anzeigen direkt von der Karte. */
    final class Reader {
        final long size;
        private final Clusters cl;
        private final long valid;
        private final byte[] buf = new byte[131072];
        private long at = -1;
        private int have;

        Reader(String rel) throws IOException {
            synchronized (ExFatFs.this) {
                alive();
                Node n = node(rel);
                if (n == null || n.dir()) throw new IOException("nicht vorhanden: " + rel);
                size = n.len;
                valid = Math.min(n.valid, n.len);
                cl = clusters(n.first, n.len, n.noFat);
            }
        }

        synchronized int read(long pos, byte[] b, int len) throws IOException {
            len = (int) Math.min(len, size - pos);
            for (int done = 0; done < len; ) {
                long p = pos + done;
                if (p >= valid) { Arrays.fill(b, done, len, (byte) 0); break; }
                if (at < 0 || p < at || p >= at + have) {
                    long s = p / secSize * secSize;
                    int ci = (int) (s / cluSize), co = (int) (s % cluSize), run = cluSize - co, max = (int) Math.min(buf.length, (valid - s + secSize - 1) / secSize * secSize);
                    for (int k = ci; run < max && cl.a[k + 1] == cl.a[k] + 1; k++) run += cluSize;
                    at = -1;
                    have = Math.min(run, max);
                    synchronized (ExFatFs.this) { alive(); rd(cluPos(cl.a[ci]) + co, buf, 0, have); }
                    at = s;
                }
                int o = (int) (p - at), k = (int) Math.min(Math.min(have - o, len - done), valid - p);
                System.arraycopy(buf, o, b, done, k);
                done += k;
            }
            return Math.max(len, 0);
        }
    }

    @Override public boolean present() { return dev.present(); }

    @Override public boolean verify() { return true; }

    @Override public String label() { return label.isEmpty() ? "SD (exFAT)" : label + " (exFAT)"; }

    BlockDev device() { return dev; }
}
