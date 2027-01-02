package de.tobi.pocketorganizer;

import java.io.Closeable;
import java.io.IOException;

/** Datentraeger mit festen Bloecken. */
interface BlockDev extends Closeable {
    int blockSize();
    long blocks();
    void read(long lba, byte[] b, int off, int count) throws IOException;
    void write(long lba, byte[] b, int off, int count) throws IOException;
    void flush() throws IOException;
    boolean alive();
    /** Fragt das Geraet, ob dieselbe Karte noch steckt. */
    boolean present();
}
