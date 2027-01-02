package de.tobi.sdfiler;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.List;

/** Dateizugriff relativ zur Kartenwurzel, Trenner ist immer '/'. */
interface Fs {
    final class E {
        final String name; final boolean dir; final long size, time;
        E(String name, boolean dir, long size, long time) { this.name = name; this.dir = dir; this.size = size; this.time = time; }
    }

    /** Inhalt eines Ordners; leer, wenn es ihn nicht gibt. IOException, wenn die Karte weg ist. */
    List<E> list(String rel) throws IOException;
    /** null, wenn nicht vorhanden. */
    E stat(String rel) throws IOException;
    InputStream in(String rel) throws IOException;
    /** Legt fehlende Ordner an und ersetzt eine vorhandene Datei. */
    OutputStream out(String rel) throws IOException;
    void mkdirs(String rel) throws IOException;
    /** Verschiebt Datei oder Ordner; das Ziel darf noch nicht existieren, der Name bleibt gleich. */
    void move(String src, String dst) throws IOException;
    void delete(String rel) throws IOException;
    String label();
    /** {frei, gesamt} in Bytes. */
    long[] space() throws IOException;
    /** Aenderungsdatum setzen. */
    void touch(String rel, long ms) throws IOException;
    /** Alles auf die Karte schreiben und sie als sauber kennzeichnen. */
    default void sync() throws IOException { }
    /** Geschriebenes zur Kontrolle zuruecklesen? */
    default boolean verify() { return false; }
    /** Steckt die Karte noch? */
    default boolean present() { return true; }
}
