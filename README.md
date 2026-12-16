# Pocket-Organizer

Werkzeug zum Aufräumen der SD-Karte des Analogue Pocket (openFPGA-Cores). Läuft unter Windows per Doppelklick auf `Pocket_Aufraeumer.bat`.

**Status: Entwurf, noch wenig getestet. Vor dem ersten Lauf die ganze SD-Karte sichern.**

## Was es kann
- Karte prüfen (Vorschau, ändert nichts): findet Cores ohne Spieledateien, mit nur `.bin`-Dateien, ohne Assets-Ordner.
- Pro Core Entfernen oder Behalten wählen, mit Suche und Filter.
- Entfernte Cores samt Assets, Platforms, Settings und Presets landen in `_to_delete\<Zeitstempel>` und können zurückgeholt werden. Endgültig gelöscht wird nur nach zweifacher Bestätigung.
- Saves, Save States, Settings und Presets als ZIP sichern und zurückspielen.
- Optional: entfernte Cores im Pocket Updater (pupdate) auf "überspringen" setzen (mit Sicherung der Einstellungsdatei).

## Benutzung
1. Karte sichern.
2. `Pocket_Aufraeumer.bat` auf die Karte (oder irgendwohin) legen und doppelklicken. Bei der Windows-Warnung "Weitere Informationen" und "Trotzdem ausführen".
3. "Karte prüfen (Vorschau)", Cores auswählen, "Vorschau der Aktion", dann verschieben.

## Hinweise
- Spieledateien werden nie verschoben: Assets-Ordner mit Spielen bleiben immer liegen, ebenso Plattformen, die noch ein anderer Core nutzt.
- Die eingebauten Core-Bilder und Beschreibungen stammen aus der openFPGA Library. Deren Lizenzlage ist uneinheitlich. Vor einer Veröffentlichung klären oder entfernen.

## Haftung
Nutzung auf eigene Gefahr. Keine Gewähr. Lizenz folgt.
