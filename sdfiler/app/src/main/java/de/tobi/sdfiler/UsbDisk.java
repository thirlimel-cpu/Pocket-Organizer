package de.tobi.sdfiler;

import android.hardware.usb.UsbConstants;
import android.hardware.usb.UsbDevice;
import android.hardware.usb.UsbDeviceConnection;
import android.hardware.usb.UsbEndpoint;
import android.hardware.usb.UsbInterface;
import android.hardware.usb.UsbManager;

import java.io.IOException;

/** Kartenleser direkt per USB ansprechen (Mass Storage, Bulk-Only, SCSI). */
final class UsbDisk implements BlockDev {
    private static final int CHUNK = 65536;
    private final UsbDeviceConnection con;
    private final UsbInterface itf;
    private final UsbEndpoint in, out;
    private int lun, block, tag;
    private long blocks;
    private volatile boolean dead, closed;
    final String deviceName;

    static UsbInterface storage(UsbDevice d) {
        for (int i = 0; i < d.getInterfaceCount(); i++) {
            UsbInterface f = d.getInterface(i);
            if (f.getInterfaceClass() == UsbConstants.USB_CLASS_MASS_STORAGE && f.getInterfaceSubclass() == 6 && f.getInterfaceProtocol() == 0x50) return f;
        }
        return null;
    }

    UsbDisk(UsbManager m, UsbDevice d) throws IOException {
        itf = storage(d);
        if (itf == null) throw new IOException("USB: kein Kartenleser");
        deviceName = d.getDeviceName();
        UsbEndpoint a = null, b = null;
        for (int i = 0; i < itf.getEndpointCount(); i++) {
            UsbEndpoint e = itf.getEndpoint(i);
            if (e.getType() != UsbConstants.USB_ENDPOINT_XFER_BULK) continue;
            if (e.getDirection() == UsbConstants.USB_DIR_IN) a = e; else b = e;
        }
        in = a;
        out = b;
        con = m.openDevice(d);
        if (con == null || in == null || out == null) throw new IOException("USB: Kartenleser nicht geoeffnet");
        boolean ok = false;
        try {
            if (!con.claimInterface(itf, true)) throw new IOException("Eine andere App benutzt den Kartenleser gerade. Dort die Karte auswerfen oder die App schließen, dann noch einmal versuchen.");
            if (itf.getAlternateSetting() != 0) con.setInterface(itf);
            byte[] ml = new byte[1];
            int luns = con.controlTransfer(0xA1, 0xFE, 0, itf.getId(), ml, 1, 1000) == 1 ? (ml[0] & 15) + 1 : 1;
            IOException last = new NoCard();
            for (int l = 0; l < luns && !ok; l++) {
                lun = l;
                try { start(); ok = true; } catch (IOException e) { last = e; }
            }
            if (!ok) throw last;
        } finally { if (!ok) { con.releaseInterface(itf); con.close(); } }
    }

    private void start() throws IOException {
        cmd(new byte[]{0x12, 0, 0, 0, 36, 0}, new byte[36], 0, 36, true);
        IOException e = null;
        for (int i = 0; i < 12; i++) {
            try { cmd(new byte[6], null, 0, 0, true); e = null; break; } catch (Sense s) {
                e = s;
                if (s.key == 2 && s.asc == 0x3A) throw new NoCard();
            }
            try { Thread.sleep(200); } catch (InterruptedException x) { throw new IOException(x); }
        }
        if (e != null) throw e;
        byte[] c = new byte[8];
        cmd(new byte[]{0x25, 0, 0, 0, 0, 0, 0, 0, 0, 0}, c, 0, 8, true);
        blocks = be(c, 0) + 1;
        block = (int) be(c, 4);
        if (blocks == 0x100000000L || block < 512 || block > 4096 || Integer.bitCount(block) != 1) throw new IOException("USB: Kartengroesse nicht unterstuetzt");
    }

    private static long be(byte[] b, int p) { return (b[p] & 255L) << 24 | (b[p + 1] & 255) << 16 | (b[p + 2] & 255) << 8 | (b[p + 3] & 255); }

    static final class NoCard extends IOException { NoCard() { super("Im Kartenleser steckt keine SD-Karte."); } }

    private static final class Sense extends IOException {
        final int key, asc;
        Sense(int key, int asc) {
            super(key == 7 ? "Die SD-Karte ist schreibgeschuetzt." : String.format("USB: Kartenfehler %x/%02x", key, asc));
            this.key = key;
            this.asc = asc;
        }
    }

    private int bulk(UsbEndpoint e, byte[] b, int off, int len, int ms) { return con.bulkTransfer(e, b, off, len, ms); }

    private void clearHalt(UsbEndpoint e) { con.controlTransfer(0x02, 1, 0, e.getAddress(), null, 0, 1000); }

    private void reset() {
        con.controlTransfer(0x21, 0xFF, 0, itf.getId(), null, 0, 2000);
        clearHalt(in);
        clearHalt(out);
    }

    private synchronized void cmd(byte[] cdb, byte[] data, int off, int len, boolean read) throws IOException {
        if (dead) throw new IOException("Karte getrennt");
        byte[] w = new byte[31];
        w[0] = 'U'; w[1] = 'S'; w[2] = 'B'; w[3] = 'C';
        int t = ++tag;
        for (int i = 0; i < 4; i++) { w[4 + i] = (byte) (t >> 8 * i); w[8 + i] = (byte) (len >> 8 * i); }
        w[12] = (byte) (read ? 0x80 : 0);
        w[13] = (byte) lun;
        w[14] = (byte) cdb.length;
        System.arraycopy(cdb, 0, w, 15, cdb.length);
        if (bulk(out, w, 0, 31, 5000) != 31) { reset(); throw new IOException("USB: Leser antwortet nicht"); }
        int done = 0;
        UsbEndpoint e = read ? in : out;
        while (done < len) {
            int k = bulk(e, data, off + done, Math.min(16384, len - done), 20000);
            if (k < 0) { clearHalt(e); break; }
            done += k;
            if (k == 0 || (read && k % in.getMaxPacketSize() != 0)) break;
        }
        byte[] s = new byte[13];
        int k = bulk(in, s, 0, 13, 20000);
        if (k == 0) k = bulk(in, s, 0, 13, 20000);
        if (k < 0) { clearHalt(in); k = bulk(in, s, 0, 13, 20000); }
        if (k != 13 || s[0] != 'U' || s[1] != 'S' || s[2] != 'B' || s[3] != 'S' || (s[4] & 255 | (s[5] & 255) << 8 | (s[6] & 255) << 16 | (s[7] & 255) << 24) != t || s[12] > 1) {
            reset();
            throw new IOException("USB: Uebertragung gestoert");
        }
        if (s[12] == 1) {
            if (cdb[0] == 3) throw new Sense(0, 0);
            byte[] q = new byte[18];
            cmd(new byte[]{3, 0, 0, 0, 18, 0}, q, 0, 18, true);
            throw new Sense(q[2] & 15, q[12] & 255);
        }
        int residue = s[8] & 255 | (s[9] & 255) << 8 | (s[10] & 255) << 16 | (s[11] & 255) << 24;
        if ((cdb[0] == 0x28 || cdb[0] == 0x2A) && (done != len || residue != 0)) throw new IOException("USB: Uebertragung unvollstaendig");
    }

    private void rw(int op, long lba, byte[] b, int off, int count) throws IOException {
        if (lba < 0 || lba + count > blocks) throw new IOException("USB: Zugriff ausserhalb der Karte");
        while (count > 0) {
            int n = Math.min(count, CHUNK / block);
            byte[] c = {(byte) op, 0, (byte) (lba >> 24), (byte) (lba >> 16), (byte) (lba >> 8), (byte) lba, 0, (byte) (n >> 8), (byte) n, 0};
            for (int i = 0; ; i++) {
                try { cmd(c, b, off, n * block, op == 0x28); break; } catch (IOException e) {
                    // Karte gewechselt (Unit Attention) darf nie einfach weiterschreiben
                    int key = e instanceof Sense ? ((Sense) e).key : -1;
                    if (key == 6 || (key == 2 && ((Sense) e).asc == 0x3A)) { dead = true; throw new IOException("Die SD-Karte wurde herausgezogen.", e); }
                    if (dead || key == 7) throw e;
                    if (i == 2) {
                        // Antwortet der Leser gar nicht mehr, ist das gemerkte Wissen ueber die Karte nicht mehr sicher
                        if (key < 0) dead = true;
                        throw e;
                    }
                }
            }
            lba += n;
            off += n * block;
            count -= n;
        }
    }

    @Override public int blockSize() { return block; }
    @Override public long blocks() { return blocks; }
    @Override public void read(long lba, byte[] b, int off, int count) throws IOException { rw(0x28, lba, b, off, count); }
    @Override public void write(long lba, byte[] b, int off, int count) throws IOException { rw(0x2A, lba, b, off, count); }

    @Override public void flush() throws IOException {
        try { cmd(new byte[]{0x35, 0, 0, 0, 0, 0, 0, 0, 0, 0}, null, 0, 0, false); } catch (Sense ignored) { /* viele Leser kennen den Befehl nicht */ }
    }

    @Override public boolean alive() { return !dead; }

    @Override public boolean present() {
        for (int i = 0; i < 2 && !dead; i++) {
            try { cmd(new byte[6], null, 0, 0, true); return true; } catch (Sense s) {
                if (s.key == 6 || (s.key == 2 && s.asc == 0x3A)) dead = true; else return true;
            } catch (IOException e) { if (i == 1) dead = true; }
        }
        return false;
    }

    @Override public void close() {
        if (dead && closed) return;
        dead = true;
        synchronized (this) {
            if (closed) return;
            closed = true;
            con.releaseInterface(itf);
            con.close();
        }
    }
}
