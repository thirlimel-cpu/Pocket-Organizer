package de.tobi.pocketorganizer;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** Kleiner JSON-Leser und -Schreiber ohne Abhaengigkeiten. */
final class Json {
    private final String s;
    private int i;

    private Json(String s) { this.s = s; }

    static Object parse(String s) {
        Json j = new Json(s);
        j.ws();
        if (j.i < s.length() && s.charAt(j.i) == '\uFEFF') j.i++;
        Object o = j.val(0);
        j.ws();
        if (j.i != s.length()) throw new IllegalArgumentException("JSON: Rest bei " + j.i);
        return o;
    }

    private void ws() { while (i < s.length() && s.charAt(i) <= ' ') i++; }

    private char cur() {
        if (i >= s.length()) throw new IllegalArgumentException("JSON: Ende");
        return s.charAt(i);
    }

    private Object val(int depth) {
        if (depth > 200) throw new IllegalArgumentException("JSON: zu tief");
        ws();
        char c = cur();
        if (c == '{') {
            Map<String, Object> m = new LinkedHashMap<>();
            i++; ws();
            if (cur() == '}') { i++; return m; }
            while (true) {
                ws();
                String k = str();
                ws();
                if (cur() != ':') throw new IllegalArgumentException("JSON: ':' bei " + i);
                i++;
                m.put(k, val(depth + 1));
                ws();
                char d = cur(); i++;
                if (d == '}') return m;
                if (d != ',') throw new IllegalArgumentException("JSON: ',' bei " + i);
            }
        }
        if (c == '[') {
            List<Object> l = new ArrayList<>();
            i++; ws();
            if (cur() == ']') { i++; return l; }
            while (true) {
                l.add(val(depth + 1));
                ws();
                char d = cur(); i++;
                if (d == ']') return l;
                if (d != ',') throw new IllegalArgumentException("JSON: ',' bei " + i);
            }
        }
        if (c == '"') return str();
        int a = i;
        while (i < s.length() && ",]} \r\n\t".indexOf(s.charAt(i)) < 0) i++;
        String t = s.substring(a, i);
        switch (t) {
            case "true": return Boolean.TRUE;
            case "false": return Boolean.FALSE;
            case "null": return null;
            default: return Double.valueOf(t);
        }
    }

    private String str() {
        if (cur() != '"') throw new IllegalArgumentException("JSON: '\"' bei " + i);
        i++;
        StringBuilder b = new StringBuilder();
        while (true) {
            char c = cur(); i++;
            if (c == '"') return b.toString();
            if (c != '\\') { b.append(c); continue; }
            char e = cur(); i++;
            switch (e) {
                case 'n': b.append('\n'); break;
                case 't': b.append('\t'); break;
                case 'r': b.append('\r'); break;
                case 'b': b.append('\b'); break;
                case 'f': b.append('\f'); break;
                case 'u': b.append((char) Integer.parseInt(s.substring(i, i + 4), 16)); i += 4; break;
                default: b.append(e);
            }
        }
    }

    static String write(Object o) {
        StringBuilder b = new StringBuilder();
        w(b, o);
        return b.toString();
    }

    private static void w(StringBuilder b, Object o) {
        if (o == null) b.append("null");
        else if (o instanceof Map) {
            b.append('{');
            boolean f = true;
            for (Map.Entry<?, ?> e : ((Map<?, ?>) o).entrySet()) {
                if (!f) b.append(',');
                f = false;
                q(b, String.valueOf(e.getKey())); b.append(':'); w(b, e.getValue());
            }
            b.append('}');
        } else if (o instanceof Iterable) {
            b.append('[');
            boolean f = true;
            for (Object x : (Iterable<?>) o) { if (!f) b.append(','); f = false; w(b, x); }
            b.append(']');
        } else if (o instanceof Boolean || o instanceof Integer || o instanceof Long) b.append(o);
        else if (o instanceof Double) {
            double d = (Double) o;
            if (d == Math.rint(d) && Math.abs(d) < 1e15) b.append((long) d); else b.append(d);
        } else q(b, o.toString());
    }

    private static void q(StringBuilder b, String s) {
        b.append('"');
        for (int k = 0; k < s.length(); k++) {
            char c = s.charAt(k);
            if (c == '"' || c == '\\') b.append('\\').append(c);
            else if (c < ' ' || c == '\u2028' || c == '\u2029') b.append(String.format("\\u%04x", (int) c));
            else b.append(c);
        }
        b.append('"');
    }
}
