package de.tobi.sdfiler;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.net.Uri;
import android.os.Bundle;

/**
 * Pocket Organizer und SD FileR teilen sich den Kartenleser. Wer ihn braucht, bittet die andere App hier um Freigabe:
 * Sie schreibt zu Ende, schliesst die Karte und antwortet released, free oder busy. Ohne diese Absprache wuerden beide
 * mit eigenem, veraltetem Wissen ueber die Karte schreiben.
 */
public class CardGate extends ContentProvider {
    interface Owner { String release(); }

    static final String OTHER = "de.tobi.pocketorganizer";
    static volatile Owner owner;

    static String ask(Context c) {
        try {
            Bundle b = c.getContentResolver().call(Uri.parse("content://" + OTHER + ".karte"), "release", null, null);
            return b == null ? "free" : b.getString("r", "free");
        } catch (RuntimeException e) { return "free"; }
    }

    @Override public Bundle call(String method, String arg, Bundle x) {
        Bundle b = new Bundle();
        Owner o = owner;
        b.putString("r", o != null && "release".equals(method) && OTHER.equals(getCallingPackage()) ? o.release() : "free");
        return b;
    }

    @Override public boolean onCreate() { return true; }
    @Override public Cursor query(Uri u, String[] p, String s, String[] a, String o) { return null; }
    @Override public String getType(Uri u) { return null; }
    @Override public Uri insert(Uri u, ContentValues v) { return null; }
    @Override public int delete(Uri u, String s, String[] a) { return 0; }
    @Override public int update(Uri u, ContentValues v, String s, String[] a) { return 0; }
}
