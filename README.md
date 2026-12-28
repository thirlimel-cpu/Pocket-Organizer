# Tobis Pocket Organizer

Werkzeug zum Aufräumen der SD-Karte des Analogue Pocket (openFPGA-Cores). Läuft unter Windows per Doppelklick auf `Tobis_Pocket_Organizer.bat`. Oberfläche in Deutsch, English und Español (Auswahl oben rechts).

**Status: Entwurf, noch wenig getestet. Vor dem ersten Lauf die ganze SD-Karte sichern.**

## Was es kann
- Karte prüfen (Vorschau, ändert nichts): findet Cores ohne Spieledateien, mit nur `.bin`-Dateien, ohne Assets-Ordner und Cores, deren Startdateien (JSON) auf fehlende ROMs zeigen (Spiele erscheinen im Menü, starten aber nicht).
- Pro Core Behalten oder Entfernen wählen, mit Bild, Beschreibung, Suche und Filter.
- Ansicht "Nach Konsole gruppieren": alle Cores einer Konsole zusammen, "Nur diesen behalten" entfernt die übrigen.
- Entfernte Cores samt Assets, Platforms, Settings und Presets landen in `_to_delete\<Zeitstempel>` und können zurückgeholt werden. Endgültig gelöscht wird nur nach zweifacher Bestätigung.
- Saves, Save States, Settings und Presets als ZIP sichern und zurückspielen.
- pupdate: entfernte Cores werden auf "skip" gesetzt (mit Sicherung der Einstellungsdatei), damit "Update All" sie nicht zurückholt. Die Sperre lässt sich jederzeit erneuern.
- "Neue Cores aus dem Archiv abrufen": lädt die aktuelle Core-Liste samt Bildern aus der openFPGA Library (GitHub). Installiert wird weiterhin mit dem Pocket Updater.

- Reiter **Core-Updates**: "Core-Updates prüfen" vergleicht die Cores auf der Karte mit dem öffentlichen Release-Verzeichnis (openfpga-cores-inventory). Angekreuzte Cores werden heruntergeladen und nur Cores, Assets und Platforms auf die Karte kopiert (Tools optional). Alle Dateien des Releases ersetzen gleichnamige Dateien auf der Karte (wie Entpacken auf die Root); eigene Dateien, die nicht im Release stehen, bleiben unberührt.
- Zielordner für Saves-Backup und für aussortierte Cores per Dropdown (SD-Karte, Dokumente, Desktop, Downloads, andere Laufwerke) oder frei wählbar; "Alle Saves sofort sichern" mit einem Klick.

## Benutzung
1. Karte sichern.
2. `Tobis_Pocket_Organizer.bat` auf die Karte (oder irgendwohin) legen und doppelklicken. Bei der Windows-Warnung "Weitere Informationen" und "Trotzdem ausführen".
3. "Karte prüfen (Vorschau)", Cores auswählen, "Vorschau der Aktion", dann unten **AUSFÜHREN**. Der Knopf setzt die Änderungen aus allen Reitern um (Cores nach `_to_delete`, optional Saves-Backup und pupdate-Sperre).

## Hinweise
- Spieledateien werden nie verschoben: Assets-Ordner mit Spielen bleiben immer liegen, ebenso Plattformen, die noch ein anderer Core nutzt.
- Saves und Save States werden nur mitgenommen, wenn der Haken dafür gesetzt ist.
- Gesperrt wird nur über pupdate (`pupdate_settings.json`). Andere Updater sind nicht berücksichtigt.
- Die eingebauten Core-Bilder und Beschreibungen stammen aus der openFPGA Library. Deren Lizenzlage ist uneinheitlich. Vor einer Veröffentlichung klären oder entfernen.

## Haftung
Nutzung auf eigene Gefahr. Keine Gewähr. Lizenz folgt.

## Android-App

Dieselben Funktionen gibt es als App für Android 11 und neuer, gedacht für ein Handy mit USB-C-Kartenleser. Die APK liegt unter [Releases](../../releases) (`Tobis_Pocket_Organizer.apk`).

1. APK herunterladen, öffnen und die Installation aus dieser Quelle erlauben.
2. Kartenleser anstecken, App öffnen, "Kartenleser öffnen" antippen und den USB-Zugriff erlauben. Meldet Android, die Karte müsse formatiert werden: ablehnen.
3. Bereiche unten: Cores, Updates, Saves, Rückgängig.
4. Vor dem Abziehen: Menü, "Karte sicher auswerfen".

Unterschiede zur Windows-Version: Entfernte Cores landen immer in `_to_delete` auf der Karte. Saves-Backups gehen ins Handy (`Download/Pocket-Backups`) oder auf die Karte. Der Quellcode liegt in `android/`, GitHub Actions testet und baut bei jeder Änderung. Der Signaturschlüssel `sideload.keystore` ist absichtlich offen: APKs deshalb nur aus diesem Repo installieren.

exFAT: Pixel-Handys binden exFAT-Karten nicht selbst ein. Die App spricht den Kartenleser deshalb direkt per USB an und bringt einen eigenen exFAT-Treiber mit (`ExFatFs.java`, `UsbDisk.java`). `android/devtest/exfat.sh` prüft ihn bei jedem Bau gegen fsck.exfat und den Linux-Kernel. Die Karte ist damit nur in dieser App sichtbar, nicht in anderen Apps.
