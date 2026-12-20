@echo off
rem Analogue Pocket - SD-Karte aufraeumen (Doppelklick). Startet ein Fenster, loescht nichts endgueltig.
set "SELF=%~f0"
powershell -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -Command "try { $t=[IO.File]::ReadAllText($env:SELF,[Text.Encoding]::UTF8); $i=$t.LastIndexOf('#==PS1==#'); Invoke-Expression $t.Substring($i) } catch { Add-Type -AssemblyName System.Windows.Forms; [void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Fehler beim Start') }"
exit /b
#==PS1==#
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.Windows.Forms.Application]::EnableVisualStyles()

try {

# ======================================================================
#  Analogue Pocket - SD-Karte aufräumen  (Deutsch / English / Español)
#  - zeigt zuerst immer eine Vorschau, verschiebt erst nach Bestaetigung
#  - loescht nichts endgültig: alles wandert nach <Karte>\_to_delete\<Zeitstempel>
# ======================================================================

$global:PA = @{
    Root      = $null
    Busy      = $false
    Loading   = $false
    Rows      = @()
    ByName    = @{}
    Users     = @{}
    Runs      = @()
    Info      = @{}
    PlatNames = @{}
    Remove    = @{}
    SaveRows  = @()
    LangIdx   = 0
    DataDir   = (Join-Path $env:LOCALAPPDATA 'PocketAufraeumer')
    Protected = @('_none', 'common', 'jtpatreon', 'coinopkey', 'analogizer')
    AllowedExt = @('.json', '.txt', '.md', '.placeholder', '.ps1', '.py', '.md5', '.keep', '.gitkeep', '.db', '.ds_store')
}

# ---------------------------------------------------------------- Sprachen
$global:TR = @{}
function T([string]$k, [string]$de, [string]$en, [string]$es) { $global:TR[$k] = @($de, $en, $es) }
function L([string]$k) {
    $v = $global:TR[$k]
    if (-not $v) { return $k }
    return $v[$global:PA.LangIdx]
}

T 'form' 'Tobis Pocket Organizer' 'Tobis Pocket Organizer' 'Tobis Pocket Organizer'
T 'drive' 'Laufwerk der SD-Karte:' 'SD card drive:' 'Unidad de la tarjeta SD:'
T 'find' 'Suchen' 'Search' 'Buscar'
T 'scan' 'Karte prüfen (Vorschau)' 'Check card (preview)' 'Revisar tarjeta (vista previa)'
T 'lang' 'Sprache:' 'Language:' 'Idioma:'
T 'tab1' 'Cores: behalten oder entfernen' 'Cores: keep or remove' 'Cores: conservar o quitar'
T 'tab2' 'Rückgängig / _to_delete' 'Undo / _to_delete' 'Deshacer / _to_delete'
T 'tab3' 'Saves sichern' 'Back up saves' 'Copia de partidas'
T 'search' 'Suche:' 'Search:' 'Buscar:'
T 'show' 'Anzeigen:' 'Show:' 'Mostrar:'
T 'f0' 'Alle Cores' 'All cores' 'Todos los cores'
T 'f1' 'Nur Cores ohne Spieledateien' 'Only cores without game files' 'Solo cores sin archivos de juego'
T 'f2' 'Nur Cores mit Spieledateien' 'Only cores with game files' 'Solo cores con archivos de juego'
T 'f3' 'Nur zum Entfernen markierte' 'Only those marked for removal' 'Solo los marcados para quitar'
T 'f4' 'Nur zum Behalten (nicht markierte)' 'Only those to keep (not marked)' 'Solo los que se conservan (sin marcar)'
T 'f5' 'Nur Konsolen mit mehreren Cores' 'Only consoles with several cores' 'Solo consolas con varios cores'
T 'group' 'Nach Konsole gruppieren' 'Group by console' 'Agrupar por consola'
T 'col1' 'Core  (Haken = ENTFERNEN)' 'Core  (tick = REMOVE)' 'Core  (marca = QUITAR)'
T 'col2' 'Beschreibung (openFPGA Library)' 'Description (openFPGA Library)' 'Descripción (openFPGA Library)'
T 'col3' 'Plattform' 'Platform' 'Plataforma'
T 'col4' 'Größe' 'Size' 'Tamaño'
T 'col5' 'Entscheidung' 'Decision' 'Decisión'
T 'col6' 'Hinweis' 'Note' 'Nota'
T 'keep' 'Behalten' 'Keep' 'Conservar'
T 'remove' 'ENTFERNEN' 'REMOVE' 'QUITAR'
T 'cbAssets' 'Assets-Ordner mitnehmen' 'Move Assets folders too' 'Mover también las carpetas Assets'
T 'cbPlat' 'Platforms-Dateien mitnehmen' 'Move Platforms files too' 'Mover también los archivos Platforms'
T 'cbData' 'Settings und Presets dieser Cores' 'Settings and Presets of these cores' 'Settings y Presets de estos cores'
T 'cbSaves' 'Auch Saves und Save States dieser Cores (Spielstände!)' 'Also saves and save states of these cores (your progress!)' 'También partidas y save states de estos cores (¡tu progreso!)'
T 'cbSkip' 'pupdate: entfernte Cores sperren ("überspringen"), damit "Update All" sie nicht zurückholt' 'pupdate: lock removed cores ("skip") so "Update All" does not bring them back' 'pupdate: bloquear los cores quitados ("skip") para que "Update All" no los vuelva a instalar'
T 'btnRec' 'Empfehlung setzen' 'Apply recommendation' 'Aplicar recomendación'
T 'btnNone' 'Alle behalten' 'Keep all' 'Conservar todos'
T 'btnRem' 'Auswahl: Entfernen' 'Selection: remove' 'Selección: quitar'
T 'btnKeepSel' 'Auswahl: Behalten' 'Selection: keep' 'Selección: conservar'
T 'btnOnly' 'Nur diesen behalten' 'Keep only this one' 'Conservar solo este'
T 'btnPrev' 'Vorschau der Aktion' 'Preview action' 'Vista previa de la acción'
T 'btnRun' 'Markierte nach _to_delete verschieben' 'Move marked to _to_delete' 'Mover marcados a _to_delete'
T 'btnLib' 'Neue Cores aus dem Archiv abrufen' 'Fetch new cores from the archive' 'Obtener nuevos cores del archivo'
T 'tip' 'Tipp: Haken = Core wird entfernt (rot). Fahre mit der Maus über eine markierte Zeile: unten in der Hilfeleiste steht dann, welche Ordner verschoben werden.' 'Tip: tick = core will be removed (red). Hover over a marked row: the help bar below shows which folders will be moved.' 'Consejo: marca = el core se quitara (rojo). Pasa el raton sobre una fila marcada: abajo se ve que carpetas se moveran.'
T 'selLabel' '{0} Cores zum Entfernen markiert (Core-Dateien ca. {1} MB)' '{0} cores marked for removal (core files approx. {1} MB)' '{0} cores marcados para quitar (archivos del core aprox. {1} MB)'
T 'selGames' ', davon {0} MIT Spieledateien' ', {0} of them WITH game files' ', {0} de ellos CON archivos de juego'
T 'gA' 'Keine Spieledateien im Assets-Ordner (Empfehlung: entfernen)' 'No game files in the Assets folder (recommended: remove)' 'Sin archivos de juego en la carpeta Assets (recomendado: quitar)'
T 'gC' 'Nur .bin-Dateien (BIOS oder Spiel - bitte selbst entscheiden)' 'Only .bin files (BIOS or game - please decide yourself)' 'Solo archivos .bin (BIOS o juego - decide tú)'
T 'gB' 'Kein Assets-Ordner (Tools / Mini-Cores)' 'No Assets folder (tools / mini cores)' 'Sin carpeta Assets (herramientas / mini cores)'
T 'gE' 'Ohne eigene Plattform (Tools / Zusatz-Cores)' 'No platform of its own (tools / extra cores)' 'Sin plataforma propia (herramientas / cores extra)'
T 'gD' 'Mit Spieledateien (bleiben, außer du markierst sie selbst)' 'With game files (kept unless you mark them yourself)' 'Con archivos de juego (se conservan salvo que los marques tú)'
T 'gPlat' '{0} ({1}) - {2} Cores' '{0} ({1}) - {2} cores' '{0} ({1}) - {2} cores'
T 'gNone' '(ohne Plattform)' '(no platform)' '(sin plataforma)'
T 'hGames' 'Hat {0} Dateien ({1}) - nur der Core-Ordner würde verschoben, die Spiele bleiben' 'Has {0} files ({1}) - only the core folder would be moved, the games stay' 'Tiene {0} archivos ({1}): solo se movería la carpeta del core, los juegos se quedan'
T 'hNoPlat' 'Keine eigene Plattform (Tool / Zusatz-Core)' 'No platform of its own (tool / extra core)' 'Sin plataforma propia (herramienta / core extra)'
T 'hNoAssets' 'Kein Assets-Ordner (Tool oder Mini-Core, braucht evtl. keine Spiele)' 'No Assets folder (tool or mini core, may not need games)' 'Sin carpeta Assets (herramienta o mini core, quizá no necesita juegos)'
T 'hBin' 'Nur .bin-Dateien (BIOS oder Spiel?): {0}' 'Only .bin files (BIOS or game?): {0}' 'Solo archivos .bin (¿BIOS o juego?): {0}'
T 'hBaz' 'Spiele müssen erst mit dem BAZSET-ROM-Builder erzeugt werden' 'Games must first be created with the BAZSET ROM builder' 'Los juegos hay que crearlos antes con el BAZSET ROM builder'
T 'hNotLib' 'Nicht in der openFPGA Library (eigener Build?)' 'Not in the openFPGA Library (custom build?)' 'No está en la openFPGA Library (¿build propio?)'
T 'hShares' 'Teilt Plattform mit: {0}' 'Shares platform with: {0}' 'Comparte plataforma con: {0}'
T 'hAlso' 'Auch für: {0}' 'Also for: {0}' 'También para: {0}'
T 'msgTitleKeep' 'Behalten' 'Keep' 'Conservar'
T 'noRoot' 'Bitte zuerst die SD-Karte auswählen ("Suchen") und "Karte prüfen" klicken.' 'Please select the SD card first ("Search") and click "Check card".' 'Primero selecciona la tarjeta SD ("Buscar") y pulsa "Revisar tarjeta".'
T 'noRootTitle' 'Keine Karte' 'No card' 'Sin tarjeta'
T 'noCard' 'Keine Pocket-SD-Karte gefunden. Bitte Karte einstecken und auf "Suchen" klicken.' 'No Pocket SD card found. Please insert the card and click "Search".' 'No se encontró ninguna tarjeta SD del Pocket. Inserta la tarjeta y pulsa "Buscar".'
T 'cardFound' 'Karte gefunden: {0}' 'Card found: {0}' 'Tarjeta encontrada: {0}'
T 'cardNone' 'Keine Pocket-Karte gefunden (Ordner Cores und Assets). SD-Karte einstecken und "Suchen" klicken.' 'No Pocket card found (folders Cores and Assets). Insert the SD card and click "Search".' 'No se encontró tarjeta del Pocket (carpetas Cores y Assets). Inserta la tarjeta SD y pulsa "Buscar".'
T 'ready' 'Bereit. Zuerst "Karte prüfen (Vorschau)" klicken.' 'Ready. First click "Check card (preview)".' 'Listo. Primero pulsa "Revisar tarjeta (vista previa)".'
T 'scanning' 'Prüfe {0} ... (das kann bei einer SD-Karte eine Minute dauern)' 'Checking {0} ... (this can take a minute on an SD card)' 'Revisando {0} ... (en una tarjeta SD puede tardar un minuto)'
T 'readCores' 'Lese Cores ... {0} von {1}' 'Reading cores ... {0} of {1}' 'Leyendo cores ... {0} de {1}'
T 'readAssets' 'Prüfe Assets-Ordner ... {0} von {1}  ({2})' 'Checking Assets folders ... {0} of {1}  ({2})' 'Revisando carpetas Assets ... {0} de {1}  ({2})'
T 'loadImg' 'Lade Bilder ... {0} von {1}' 'Loading images ... {0} of {1}' 'Cargando imágenes ... {0} de {1}'
T 'scanCount' '{0} Cores auf der Karte.' '{0} cores on the card.' '{0} cores en la tarjeta.'
T 'scanStats' 'Ohne Spieledateien: {0}   Nur .bin: {1}   Ohne Assets-Ordner: {2}   Ohne Plattform: {3}   Mit Spieledateien: {4}   Startdateien ohne ROMs: {5}' 'Without game files: {0}   Only .bin: {1}   No Assets folder: {2}   No platform: {3}   With game files: {4}   Launchers without ROMs: {5}' 'Sin archivos de juego: {0}   Solo .bin: {1}   Sin carpeta Assets: {2}   Sin plataforma: {3}   Con archivos de juego: {4}   Arranque sin ROMs: {5}'
T 'scanTip' 'Es ist nichts vorausgewählt. Hake die Cores an, die entfernt werden sollen (oder "Empfehlung setzen"), dann "Vorschau der Aktion" und unten "AUSFÜHREN". Gruppe "Startdateien ohne ROMs" bitte einzeln prüfen.' 'Nothing is pre-selected. Tick the cores to remove (or "Apply recommendation"), then "Preview" and finally "EXECUTE" below. Please review the group "Launchers without ROMs" one by one.' 'No hay nada preseleccionado. Marca los cores a quitar (o "Aplicar recomendacion"), luego la vista previa y abajo EJECUTAR. Revisa uno por uno el grupo "Arranque sin ROMs".'
T 'scanDone' 'Prüfung fertig.' 'Check finished.' 'Revisión terminada.'
T 'nothingMarked' 'Es ist nichts zum Entfernen markiert.' 'Nothing is marked for removal.' 'No hay nada marcado para quitar.'
T 'previewTitle' 'Vorschau' 'Preview' 'Vista previa'
T 'previewDone' 'Vorschau fertig. Es wurde nichts verändert.' 'Preview finished. Nothing was changed.' 'Vista previa terminada. No se cambió nada.'
T 'moveTitle' 'Wirklich verschieben?' 'Really move?' '¿Mover de verdad?'
T 'moveQ' '{0} Cores werden mit den angehakten Zusatzordnern nach {1}_to_delete verschoben.' '{0} cores will be moved to {1}_to_delete together with the ticked extra folders.' 'Se moverán {0} cores a {1}_to_delete junto con las carpetas extra marcadas.'
T 'moveWarnD' 'ACHTUNG: {0} dieser Cores haben Spieledateien. Von ihnen wird nur der Core-Ordner verschoben, die Spiele-Ordner (Assets) bleiben liegen.' 'WARNING: {0} of these cores have game files. Only their core folder is moved, the game folders (Assets) stay in place.' 'ATENCIÓN: {0} de estos cores tienen archivos de juego. Solo se mueve su carpeta del core; las carpetas de juegos (Assets) se quedan.'
T 'moveSaves' 'Auch Saves und Save States dieser Cores wandern nach _to_delete.' 'Saves and save states of these cores are moved to _to_delete as well.' 'También las partidas y save states de estos cores se mueven a _to_delete.'
T 'moveSafe' 'Nichts wird endgültig gelöscht, du kannst alles unter "Rückgängig" zurückholen.' 'Nothing is deleted permanently, you can bring everything back under "Undo".' 'No se borra nada definitivamente; puedes recuperarlo todo en "Deshacer".'
T 'moveNow' 'Jetzt verschieben?' 'Move now?' '¿Mover ahora?'
T 'moveDoneStatus' 'Fertig. Pocket testen, dann später _to_delete löschen.' 'Done. Test the Pocket, delete _to_delete later.' 'Listo. Prueba el Pocket y borra _to_delete más tarde.'
T 'moveDoneMsg' 'Fertig. Details siehst du im Protokollfenster. Der Durchlauf liegt unter _to_delete und kann zurückgeholt werden.' 'Done. See the log window for details. The run is stored in _to_delete and can be restored.' 'Listo. Los detalles están en la ventana de registro. La ejecución está en _to_delete y se puede restaurar.'
T 'doneTitle' 'Fertig' 'Done' 'Listo'
T 'err' 'Fehler' 'Error' 'Error'
T 'errText' 'Fehler: {0}' 'Error: {0}' 'Error: {0}'
T 'errUnexpected' 'Unerwarteter Fehler: {0}' 'Unexpected error: {0}' 'Error inesperado: {0}'
T 'info' 'Information' 'Information' 'Información'
# Aufraeumen (Log)
T 'dryHead' '=== VORSCHAU (es wird nichts verändert) ===' '=== PREVIEW (nothing is changed) ===' '=== VISTA PREVIA (no se cambia nada) ==='
T 'execHead' '=== AUSFÜHRUNG -> {0} ===' '=== EXECUTION -> {0} ===' '=== EJECUCIÓN -> {0} ==='
T 'vMoved' 'verschoben' 'moved' 'movido'
T 'vWould' 'würde verschieben' 'would move' 'se movería'
T 'skipName' '  Übersprungen (ungültiger Name): {0}' '  Skipped (invalid name): {0}' '  Omitido (nombre no válido): {0}'
T 'skipJson' '  Übersprungen (keine core.json): {0}' '  Skipped (no core.json): {0}' '  Omitido (sin core.json): {0}'
T 'warnUsed' '  Warnung: Plattform {0} bleibt, wird noch genutzt von {1}' '  Warning: platform {0} stays, still used by {1}' '  Aviso: la plataforma {0} se queda, aún la usa {1}'
T 'infoStay' '  Info: Assets\{0} bleibt, dort liegen {1} Spieledateien' '  Info: Assets\{0} stays, it contains {1} game files' '  Info: Assets\{0} se queda, contiene {1} archivos de juego'
T 'noFileList' '  Hinweis: Dateiliste von {0} nicht verfügbar (kein Internet?), zusätzliche Dateien bleiben liegen' '  Note: file list of {0} not available (no internet?), extra files stay' '  Aviso: lista de archivos de {0} no disponible, los archivos extra se quedan'
T 'fileListDone' '  Dateien aus dem Release von {0}: {1} verschoben' '  Files from the release of {0}: {1} moved' '  Archivos del release de {0}: {1} movidos'
T 'warnGames' '  Warnung: Plattform {0} bleibt, dort liegen jetzt {1} Spieledateien' '  Warning: platform {0} stays, it now contains {1} game files' '  Aviso: la plataforma {0} se queda, ahora contiene {1} archivos de juego'
T 'stays' '  Bleibt    {0}  (enthält Spielstände)' '  Stays     {0}  (contains saves)' '  Se queda  {0}  (contiene partidas)'
T 'result' 'Ergebnis: {0} Cores, {1} Assets-Ordner, {2} Platforms-Dateien, {3} Daten-Ordner {4}, {5} Warnungen.' 'Result: {0} cores, {1} Assets folders, {2} Platforms files, {3} data folders {4}, {5} warnings.' 'Resultado: {0} cores, {1} carpetas Assets, {2} archivos Platforms, {3} carpetas de datos {4}, {5} avisos.'
T 'allIn' 'Alles liegt in: {0}' 'Everything is in: {0}' 'Todo está en: {0}'
T 'updNone' '  Hinweis: pupdate_settings.json nicht gefunden (Pocket Updater nicht auf der Karte).' '  Note: pupdate_settings.json not found (Pocket Updater is not on the card).' '  Nota: no se encontró pupdate_settings.json (el Pocket Updater no está en la tarjeta).'
T 'updDry' '  pupdate: {0} Cores würden auf skip={1} gesetzt (mit Sicherung der Einstellungen)' '  pupdate: {0} cores would be set to skip={1} (settings are backed up first)' '  pupdate: {0} cores se pondrían en skip={1} (con copia de seguridad de los ajustes)'
T 'updDone' '  pupdate: {0} von {1} Cores auf skip={2} gesetzt. Sicherung: pupdate_settings.json.bak_{3}' '  pupdate: {0} of {1} cores set to skip={2}. Backup: pupdate_settings.json.bak_{3}' '  pupdate: {0} de {1} cores en skip={2}. Copia: pupdate_settings.json.bak_{3}'
T 'updMiss' '  pupdate hat für {0} Cores noch keinen Eintrag. Sie lassen sich erst sperren, nachdem pupdate sie einmal kennt (dann "Sperre erneuern" klicken).' '  pupdate has no entry for {0} cores yet. They can only be locked once pupdate knows them (then click "Refresh lock").' '  pupdate aún no tiene entrada para {0} cores. Solo se pueden bloquear cuando pupdate los conozca (luego pulsa "Renovar bloqueo").'
# Rueckgaengig
T 'runLine' '{0}   |   {1} Cores   |   {2} MB' '{0}   |   {1} cores   |   {2} MB' '{0}   |   {1} cores   |   {2} MB'
T 'runNone' '(Kein Durchlauf in _to_delete vorhanden)' '(No run in _to_delete)' '(No hay ninguna ejecución en _to_delete)'
T 'cbReset' 'Beim Zurückholen auch die pupdate-Sperre (skip) wieder aufheben' 'When restoring, also remove the pupdate lock (skip)' 'Al restaurar, quitar tambien el bloqueo de pupdate (skip)'
T 'btnRestore' 'Entfernte Cores dieses Durchlaufs zurück auf die Karte holen' 'Move removed cores of this run back to the card' 'Devolver a la tarjeta los cores quitados de esta ejecucion'
T 'btnOpen' 'Ordner im Explorer öffnen' 'Open folder in Explorer' 'Abrir carpeta en el Explorador'
T 'btnLock' 'pupdate-Sperre für alle Cores in _to_delete setzen' 'Set pupdate lock for all cores in _to_delete' 'Bloquear en pupdate todos los cores de _to_delete'
T 'btnDel' 'Ausgewählten Durchlauf ENDGÜLTIG löschen' 'Delete selected run PERMANENTLY' 'Borrar DEFINITIVAMENTE la ejecución seleccionada'
T 'delWarn' 'Erst löschen, wenn du den Pocket getestet hast. Danach gibt es kein Zurück mehr.' 'Delete only after you have tested the Pocket. There is no way back afterwards.' 'Borra solo después de probar el Pocket. Después ya no hay vuelta atrás.'
T 'pickRun' 'Bitte zuerst einen Durchlauf in der Liste auswählen.' 'Please select a run in the list first.' 'Primero selecciona una ejecución de la lista.'
T 'restoreTitle' 'Zurückholen' 'Restore' 'Restaurar'
T 'restoreQ' 'Durchlauf {0} zurück auf die Karte holen?' 'Restore run {0} to the card?' '¿Restaurar la ejecución {0} en la tarjeta?'
T 'restoreSkip' 'Vorhandene Dateien werden NICHT überschrieben.' 'Existing files are NOT overwritten.' 'Los archivos existentes NO se sobrescriben.'
T 'restoring' 'Hole zurück: {0}' 'Restoring: {0}' 'Restaurando: {0}'
T 'restoredStatus' 'Zurückgeholt. "Karte prüfen" aktualisiert die Liste.' 'Restored. "Check card" refreshes the list.' 'Restaurado. "Revisar tarjeta" actualiza la lista.'
T 'rBack' '  Zurück: {0}' '  Restoring: {0}' '  Restaurando: {0}'
T 'rErr' 'robocopy meldet einen Fehler (Code {0}) bei {1}' 'robocopy reports an error (code {0}) at {1}' 'robocopy informa de un error (código {0}) en {1}'
T 'rDone' '  Durchlauf vollständig zurückgeholt, leerer Ordner entfernt.' '  Run fully restored, empty folder removed.' '  Ejecución restaurada por completo, carpeta vacía eliminada.'
T 'rLeft' '  {0} Dateien blieben im Durchlauf-Ordner (lagen schon auf der Karte und wurden übersprungen).' '  {0} files stayed in the run folder (they already existed on the card and were skipped).' '  {0} archivos se quedaron en la carpeta de la ejecución (ya existían en la tarjeta y se omitieron).'
T 'noTd' 'Es gibt noch keinen Ordner _to_delete.' 'There is no _to_delete folder yet.' 'Todavía no existe la carpeta _to_delete.'
T 'folderTitle' 'Ordner' 'Folder' 'Carpeta'
T 'delTitle' 'Endgültig löschen?' 'Delete permanently?' '¿Borrar definitivamente?'
T 'delQ' 'Durchlauf {0} ({1} MB) ENDGÜLTIG löschen?' 'Delete run {0} ({1} MB) PERMANENTLY?' '¿Borrar DEFINITIVAMENTE la ejecución {0} ({1} MB)?'
T 'delNoBack' 'Danach kann er nicht mehr zurückgeholt werden.' 'It cannot be restored afterwards.' 'Después no se podrá recuperar.'
T 'delLast' 'Wirklich sicher? Das kann nicht rückgängig gemacht werden.' 'Really sure? This cannot be undone.' '¿Seguro? Esto no se puede deshacer.'
T 'delLastTitle' 'Letzte Rückfrage' 'Final confirmation' 'Última confirmación'
T 'deleted' 'Gelöscht: {0}' 'Deleted: {0}' 'Borrado: {0}'
T 'lockNone' 'In _to_delete liegen keine Cores.' 'There are no cores in _to_delete.' 'No hay cores en _to_delete.'
T 'lockStatus' 'pupdate-Sperre erneuert.' 'pupdate lock refreshed.' 'Bloqueo de pupdate renovado.'
# Saves
T 'sGroupSaves' 'Saves (Spielstände, pro Plattform)' 'Saves (progress, per platform)' 'Saves (partidas, por plataforma)'
T 'sGroupStates' 'Save States (pro Core)' 'Save States (per core)' 'Save States (por core)'
T 'sGroupSettings' 'Settings (pro Core)' 'Settings (per core)' 'Settings (por core)'
T 'sGroupPresets' 'Presets (pro Core)' 'Presets (per core)' 'Presets (por core)'
T 'sCol1' 'Ordner auf der Karte' 'Folder on the card' 'Carpeta en la tarjeta'
T 'sCol2' 'Dateien' 'Files' 'Archivos'
T 'sCol3' 'Größe' 'Size' 'Tamaño'
T 'sRefresh' 'Liste aktualisieren' 'Refresh list' 'Actualizar lista'
T 'sAll' 'Alle markieren' 'Select all' 'Marcar todo'
T 'sNone' 'Keine markieren' 'Select none' 'Desmarcar todo'
T 'sTotal' '{0} Ordner markiert: {1} Dateien, {2}' '{0} folders selected: {1} files, {2}' '{0} carpetas marcadas: {1} archivos, {2}'
T 'sDest' 'Zielordner für das Backup (Liste öffnen oder Ordner wählen):' 'Backup target folder (open the list or pick a folder):' 'Carpeta de destino de la copia (abre la lista o elige carpeta):'
T 'sPick' 'Wählen ...' 'Browse ...' 'Elegir ...'
T 'sBackup' 'Backup erstellen (ZIP)' 'Create backup (ZIP)' 'Crear copia (ZIP)'
T 'sRestore' 'Backup zurückspielen ...' 'Restore backup ...' 'Restaurar copia ...'
T 'sOver' 'Beim Zurückspielen vorhandene Dateien überschreiben' 'Overwrite existing files when restoring' 'Sobrescribir archivos existentes al restaurar'
T 'sNote' 'Standard-Ziel ist die SD-Karte (Ordner Pocket-Backups). Wähle über "Ordner wählen" gern einen Ordner auf deinem Computer: bei einer defekten Karte wäre ein Backup auf der Karte mit verloren. Gesichert wird nur, es wird nichts verändert. Beim Zurückspielen werden vorhandene Dateien standardmäßig übersprungen.' 'Default target is the SD card (folder Pocket-Backups). Pick a folder on your computer if you like: with a broken card a backup on the card would be lost too. Backing up only copies, nothing is changed. When restoring, existing files are skipped by default.' 'El destino por defecto es la tarjeta SD (carpeta Pocket-Backups). Elige una carpeta de tu ordenador si quieres: con una tarjeta danada la copia en la tarjeta tambien se perderia. Solo se copia, no se cambia nada. Al restaurar, los archivos existentes se omiten por defecto.'
T 'sSearching' 'Suche Saves, Save States, Settings und Presets ...' 'Looking for saves, save states, settings and presets ...' 'Buscando saves, save states, settings y presets ...'
T 'sFound' '{0} Ordner mit Dateien gefunden.' '{0} folders with files found.' 'Se encontraron {0} carpetas con archivos.'
T 'sDlgDesc' 'Wohin soll das Backup (ZIP-Datei) gespeichert werden?' 'Where should the backup (ZIP file) be saved?' '¿Dónde se debe guardar la copia (archivo ZIP)?'
T 'sNothing' 'Es ist nichts markiert. Bitte zuerst "Liste aktualisieren" klicken und Ordner markieren.' 'Nothing is selected. Please click "Refresh list" first and select folders.' 'No hay nada marcado. Pulsa primero "Actualizar lista" y marca carpetas.'
T 'sNoDest' 'Bitte einen Zielordner angeben.' 'Please enter a target folder.' 'Indica una carpeta de destino.'
T 'sInside' 'Der Zielordner darf nicht in einem der gesicherten Ordner liegen.' 'The target folder must not be inside one of the folders being backed up.' 'La carpeta de destino no puede estar dentro de una de las carpetas copiadas.'
T 'sOnCard' 'Der Zielordner liegt auf der SD-Karte selbst. Ein Backup auf derselben Karte schützt nicht, wenn die Karte kaputtgeht. Trotzdem dort speichern?' 'The target folder is on the SD card itself. A backup on the same card does not help if the card fails. Save there anyway?' 'La carpeta de destino está en la propia tarjeta SD. Una copia en la misma tarjeta no protege si la tarjeta se estropea. ¿Guardar ahí de todos modos?'
T 'sOnCardTitle' 'Ziel auf der Karte' 'Target on the card' 'Destino en la tarjeta'
T 'sCreating' 'Erstelle {0}' 'Creating {0}' 'Creando {0}'
T 'sBacking' 'Sichere ... {0} Dateien' 'Backing up ... {0} files' 'Copiando ... {0} archivos'
T 'sFailFile' '  Nicht gesichert: {0}  ({1})' '  Not backed up: {0}  ({1})' '  No copiado: {0}  ({1})'
T 'sDoneFolder' '  gesichert: {0}' '  backed up: {0}' '  copiado: {0}'
T 'sDoneLog' 'Fertig: {0} Dateien gesichert (im ZIP gezählt: {1}), {2} Fehler, ZIP-Größe {3}.' 'Done: {0} files backed up (counted in ZIP: {1}), {2} errors, ZIP size {3}.' 'Listo: {0} archivos copiados (contados en el ZIP: {1}), {2} errores, tamaño del ZIP {3}.'
T 'sDoneStatus' 'Backup fertig: {0}' 'Backup finished: {0}' 'Copia terminada: {0}'
T 'sDoneMsg' 'Backup fertig.' 'Backup finished.' 'Copia terminada.'
T 'sDoneCount' '{0} Dateien gesichert.' '{0} files backed up.' '{0} archivos copiados.'
T 'sDoneFail' '{0} Dateien konnten nicht gesichert werden (siehe Protokoll).' '{0} files could not be backed up (see log).' 'No se pudieron copiar {0} archivos (ver registro).'
T 'sBackupTitle' 'Backup' 'Backup' 'Copia'
T 'sRestFilter' 'Pocket-Backup (*.zip)|*.zip' 'Pocket backup (*.zip)|*.zip' 'Copia del Pocket (*.zip)|*.zip'
T 'sRestPick' 'Backup auswählen' 'Select backup' 'Elegir copia'
T 'sRestQ' 'Backup auf die Karte {0} zurückspielen?' 'Restore backup to card {0}?' '¿Restaurar la copia en la tarjeta {0}?'
T 'sRestOver' 'Vorhandene Dateien werden ÜBERSCHRIEBEN.' 'Existing files will be OVERWRITTEN.' 'Los archivos existentes se SOBRESCRIBIRÁN.'
T 'sRestSkip' 'Vorhandene Dateien werden übersprungen.' 'Existing files will be skipped.' 'Los archivos existentes se omitirán.'
T 'sRestTitle' 'Zurückspielen' 'Restore' 'Restaurar'
T 'sRestLog' 'Spiele zurück: {0}' 'Restoring: {0}' 'Restaurando: {0}'
T 'sRestProg' 'Spiele zurück ... {0} Dateien' 'Restoring ... {0} files' 'Restaurando ... {0} archivos'
T 'sRestRes' 'Zurückgespielt: {0} Dateien. Übersprungen weil schon vorhanden: {1}. Übersprungen (nicht erlaubter Ordner): {2}.' 'Restored: {0} files. Skipped because they already exist: {1}. Skipped (folder not allowed): {2}.' 'Restaurados: {0} archivos. Omitidos por existir ya: {1}. Omitidos (carpeta no permitida): {2}.'
T 'sRestStatus' 'Backup zurückgespielt.' 'Backup restored.' 'Copia restaurada.'
# Bibliothek
T 'libData' '{0} Core-Beschreibungen und Bilder aus der openFPGA Library sind geladen.' '{0} core descriptions and images from the openFPGA Library are loaded.' 'Se han cargado {0} descripciones e imágenes de cores de la openFPGA Library.'
T 'libQ' 'Die App lädt jetzt die aktuelle Core-Liste samt Bildern aus dem openFPGA-Library-Archiv auf GitHub herunter (ca. 30 bis 50 MB). Auf der SD-Karte wird nichts verändert. Fortfahren?' 'The app will now download the current core list with images from the openFPGA Library archive on GitHub (about 30 to 50 MB). Nothing on the SD card is changed. Continue?' 'La aplicación descargará ahora la lista actual de cores con imágenes del archivo de la openFPGA Library en GitHub (unos 30 a 50 MB). No se cambia nada en la tarjeta SD. ¿Continuar?'
T 'libTitle' 'Archiv abrufen' 'Fetch archive' 'Obtener archivo'
T 'libDl' 'Lade Archiv von GitHub herunter ...' 'Downloading archive from GitHub ...' 'Descargando el archivo de GitHub ...'
T 'libRead' 'Lese Archiv ...' 'Reading archive ...' 'Leyendo el archivo ...'
T 'libDone' 'Archiv geladen: {0} Cores in der Library, {1} davon neu seit dem letzten Stand.' 'Archive loaded: {0} cores in the library, {1} of them new since the last state.' 'Archivo cargado: {0} cores en la library, {1} nuevos desde el último estado.'
T 'libNew' '  neu: {0}{1}' '  new: {0}{1}' '  nuevo: {0}{1}'
T 'libNotOnCard' '  (noch nicht auf deiner Karte)' '  (not on your card yet)' '  (aún no está en tu tarjeta)'
T 'libHowInstall' 'Installieren kannst du neue Cores weiterhin mit dem Pocket Updater (pupdate).' 'You can still install new cores with the Pocket Updater (pupdate).' 'Los cores nuevos se siguen instalando con el Pocket Updater (pupdate).'
T 'libStatus' 'Library aktualisiert.' 'Library updated.' 'Library actualizada.'
T 'libErr' 'Das Archiv konnte nicht geladen werden: {0}. Die eingebauten Daten bleiben erhalten.' 'The archive could not be loaded: {0}. The built-in data is kept.' 'No se pudo cargar el archivo: {0}. Se conservan los datos incluidos.'

T 'gF' 'Startdateien (JSON) ohne ROMs - Spiele starten vermutlich nicht (bitte pruefen, nicht vorgewaehlt)' 'Launcher files (JSON) without ROMs - games probably do not start (please review, not pre-selected)' 'Archivos de arranque (JSON) sin ROMs: los juegos probablemente no arrancan (revisar, no preseleccionado)'
T 'hLaunch' '{0} Startdateien (JSON), aber keine davon hat ihre ROMs: die Spiele starten nicht' '{0} launcher files (JSON), but none of them has its ROMs: the games do not start' '{0} archivos de arranque (JSON), pero ninguno tiene sus ROMs: los juegos no arrancan'
T 'hLaunchPart' '{0} von {1} Startdateien haben ihre ROMs' '{0} of {1} launcher files have their ROMs' '{0} de {1} archivos de arranque tienen sus ROMs'
T 'infoCommon' '  Info: Assets\{0}\common bleibt ({1} Dateien), nur die Startdateien des Cores werden verschoben' '  Info: Assets\{0}\common stays ({1} files), only the launcher files of the core are moved' '  Info: Assets\{0}\common se queda ({1} archivos), solo se mueven los archivos de arranque del core'
T 'btnExec' 'AUSFÜHREN - alle Änderungen umsetzen' 'EXECUTE - apply all changes' 'EJECUTAR - aplicar todos los cambios'
T 'execHint' 'Ein Klick auf AUSFÜHREN setzt ALLE Änderungen aus ALLEN Reitern um (markierte Cores nach _to_delete verschieben, Plattform-Änderungen, Saves-Backup). Es sind keine Haken vorgesetzt: ohne eigene Auswahl passiert nichts. Vorher siehst du eine Zusammenfassung und bestätigst. Nichts wird endgültig gelöscht.' 'One click on EXECUTE applies ALL changes from ALL tabs (move marked cores to _to_delete, platform changes, saves backup). Nothing is ticked by default: without your own selection nothing happens. You see a summary and confirm first. Nothing is deleted permanently.' 'Un clic en EJECUTAR aplica TODOS los cambios de TODAS las pestanas (mover cores marcados a _to_delete, cambios de plataforma, copia de saves). No hay nada marcado por defecto: sin tu seleccion no pasa nada. Antes ves un resumen y confirmas. No se borra nada definitivamente.'
T 'cbBackupRun' 'Beim Ausführen vorher die markierten Saves/Save States als ZIP auf meinem Computer sichern' 'When executing, first back up the selected saves/save states as a ZIP on my computer' 'Al ejecutar, antes copiar los saves marcados en un ZIP en mi ordenador'
T 'cbLockRun' '' '' ''
T 'exNothing' 'Es gibt nichts auszuführen: kein Core zum Entfernen markiert, kein Backup und keine Sperre gewählt.' 'There is nothing to execute: no core marked for removal, no backup and no lock selected.' 'No hay nada que ejecutar: ningún core marcado para quitar, ni copia ni bloqueo seleccionados.'
T 'exTitle' 'Ausführen' 'Execute' 'Ejecutar'
T 'exIntro' 'Folgendes wird jetzt ausgeführt:' 'The following will be executed now:' 'Ahora se ejecutará lo siguiente:'
T 'exBackup' '- Backup: {0} Ordner ({1} Dateien, {2}) werden zuerst als ZIP gesichert nach {3}' '- Backup: {0} folders ({1} files, {2}) are first saved as ZIP to {3}' '- Copia: primero se guardan {0} carpetas ({1} archivos, {2}) como ZIP en {3}'
T 'exMove' '- {0} Cores werden in den Ordner {1} verschoben (Zusatzordner nach den Haken im Reiter Cores).' '- {0} cores are moved to the folder {1} (extra folders as ticked in the Cores tab).' '- Se mueven {0} cores a la carpeta {1} (carpetas extra segun las marcas de la pestana Cores).'
T 'exLock' '- Die pupdate-Sperre wird für alle Cores in _to_delete erneuert.' '- The pupdate lock is refreshed for all cores in _to_delete.' '- Se renueva el bloqueo de pupdate de todos los cores de _to_delete.'
T 'exAsk' 'Jetzt ausführen?' 'Execute now?' '¿Ejecutar ahora?'
T 'exBackupFail' 'Beim Backup konnten {0} Dateien nicht gesichert werden. Trotzdem fortfahren und die Cores verschieben?' '{0} files could not be backed up. Continue anyway and move the cores?' 'No se pudieron copiar {0} archivos. ¿Continuar de todos modos y mover los cores?'
T 'exDone' 'Alles ausgeführt. Details siehst du im Protokoll. Alles Verschobene liegt in _to_delete und kann zurückgeholt werden.' 'Everything executed. See the log for details. Everything moved is in _to_delete and can be restored.' 'Todo ejecutado. Los detalles están en el registro. Lo movido está en _to_delete y se puede restaurar.'
T 'exDoneStatus' 'Ausführung abgeschlossen.' 'Execution finished.' 'Ejecución terminada.'
T 'pvBackup' 'Backup (Vorschau): {0} Ordner, {1} Dateien, {2} würden gesichert nach {3}' 'Backup (preview): {0} folders, {1} files, {2} would be saved to {3}' 'Copia (vista previa): se guardarían {0} carpetas, {1} archivos, {2} en {3}'
T 'pvLock' 'pupdate-Sperre (Vorschau): würde für alle Cores in _to_delete erneuert' 'pupdate lock (preview): would be refreshed for all cores in _to_delete' 'Bloqueo de pupdate (vista previa): se renovaría para todos los cores de _to_delete'
T 'scanLaunch' 'Prüfe Startdateien ... {0} von {1}  ({2})' 'Checking launcher files ... {0} of {1}  ({2})' 'Revisando archivos de arranque ... {0} de {1}  ({2})'
T 'col7' 'pupdate sperren' 'lock in pupdate' 'bloquear en pupdate'
T 'col8' 'Nur unter Hauptkonsole' 'Under main console only' 'Solo en consola principal'
T 'sDestInfo' 'WICHTIG - Speicherort: Die Saves werden als ZIP-Datei in diesem Ordner gespeichert: {0} {1}. Dateiname: Pocket_Backup_Datum.zip. Ohne Haken oben wird beim Ausführen KEIN Backup erstellt.' 'IMPORTANT - location: the saves are stored as a ZIP file in this folder: {0} {1}. File name: Pocket_Backup_date.zip. Without the tick above NO backup is made when executing.' 'IMPORTANTE - ubicacion: los saves se guardan como ZIP en esta carpeta: {0} {1}. Archivo: Pocket_Backup_fecha.zip. Sin la marca de arriba NO se hace copia al ejecutar.'
T 'lockExplain' 'Was passiert hier? Der Pocket Updater (pupdate) holt beim Aktualisieren fehlende Cores wieder auf die Karte. Mit der "Sperre" trägt dieses Tool in pupdate_settings.json bei einem Core skip=true ein, dann überspringt pupdate ihn. Die Sperre wird pro Core auf der ersten Seite gesetzt (Spalte "pupdate sperren"). Der Knopf unten setzt sie nachträglich für alle Cores, die gerade in _to_delete liegen.' 'What happens here? When updating, the Pocket Updater (pupdate) brings missing cores back to the card. With the lock this tool writes skip=true for a core into pupdate_settings.json, so pupdate skips it. The lock is set per core on the first page (column "lock in pupdate"). The button below sets it afterwards for all cores currently in _to_delete.' 'Que pasa aqui? Al actualizar, el Pocket Updater (pupdate) vuelve a poner en la tarjeta los cores que faltan. Con el bloqueo esta herramienta escribe skip=true del core en pupdate_settings.json y pupdate lo omite. El bloqueo se pone por core en la primera pagina (columna "bloquear en pupdate"). El boton de abajo lo pone despues en todos los cores que estan ahora en _to_delete.'
T 'exLockCores' '- Für {0} Core(s) wird die pupdate-Sperre gesetzt (pupdate überspringt sie).' '- The pupdate lock is set for {0} core(s) (pupdate skips them).' '- Se pone el bloqueo de pupdate en {0} core(s) (pupdate los omite).'
T 'exPlat' '- Bei {0} Core(s) wird die Plattform-Zuordnung auf die Hauptplattform beschränkt (die alte core.json bleibt als core.json.orig im Core-Ordner).' '- For {0} core(s) the platform assignment is limited to the main platform (the old core.json is kept as core.json.orig in the core folder).' '- En {0} core(s) la plataforma se limita a la principal (la core.json antigua queda como core.json.orig en la carpeta del core).'
T 'pvLockCores' 'pupdate-Sperre (Vorschau): würde für {0} Core(s) gesetzt' 'pupdate lock (preview): would be set for {0} core(s)' 'Bloqueo de pupdate (vista previa): se pondria en {0} core(s)'
T 'pvPlat' 'Plattform-Zuordnung (Vorschau): {0} wird von {1} auf {2} beschränkt' 'Platform assignment (preview): {0} would be limited from {1} to {2}' 'Plataforma (vista previa): {0} se limitaria de {1} a {2}'
T 'platDone' 'Plattform-Zuordnung geändert: {0} von {1} auf {2} (Sicherung: core.json.orig)' 'Platform assignment changed: {0} from {1} to {2} (backup: core.json.orig)' 'Plataforma cambiada: {0} de {1} a {2} (copia: core.json.orig)'
T 'platSkip' 'Plattform-Zuordnung übersprungen (nicht gefunden oder nur eine Plattform): {0}' 'Platform assignment skipped (not found or only one platform): {0}' 'Plataforma omitida (no encontrada o solo una): {0}'
T 'busy' 'Bitte warten ... Vorgang läuft (die Karte wird gelesen oder analysiert)' 'Please wait ... working (the card is being read or analyzed)' 'Espera ... en curso (se esta leyendo o analizando la tarjeta)'
T 'col9' 'GitHub' 'GitHub' 'GitHub'
T 'ghOpen' 'GitHub öffnen' 'Open GitHub' 'Abrir GitHub'
T 'ghNone' 'Kein GitHub-Link für diesen Core gefunden.' 'No GitHub link found for this core.' 'No se encontro enlace de GitHub para este core.'
T 'ghTip' 'GitHub-Spalte: Klick öffnet die Seite des Cores, Strg+Klick das Profil des Entwicklers.' 'GitHub column: click opens the core page, Ctrl+click opens the developer profile.' 'Columna GitHub: clic abre la pagina del core, Ctrl+clic el perfil del desarrollador.'
T 'btnImg' 'Bilder laden' 'Load images' 'Cargar imagenes'
T 'imgStatus' 'Bilder geladen.' 'Images loaded.' 'Imagenes cargadas.'
T 'delDirLbl' 'Speicherort für aussortierte Cores (Liste öffnen oder Ordner wählen; Standard = Ordner _to_delete auf der SD-Karte):' 'Location for removed cores (open the list or pick a folder; default = _to_delete folder on the SD card):' 'Ubicacion de los cores quitados (abre la lista o elige carpeta; por defecto = carpeta _to_delete de la tarjeta SD):'
T 'delDirNow' 'Aktuell: {0}' 'Currently: {0}' 'Actual: {0}'
T 'delDirPick' 'Ordner wählen ...' 'Choose folder ...' 'Elegir carpeta ...'
T 'delDirReset' 'Zurück auf SD-Karte' 'Back to SD card' 'Volver a la tarjeta SD'
T 'delDirCard' '_to_delete auf der SD-Karte' '_to_delete on the SD card' '_to_delete en la tarjeta SD'
T 'locCard' '(auf der SD-Karte)' '(on the SD card)' '(en la tarjeta SD)'
T 'locPc' '(auf deinem Computer)' '(on your computer)' '(en tu ordenador)'
T 'helpDefault' 'Hilfe: Fahre mit der Maus über ein Feld oder einen Knopf, hier erscheint eine kurze Erklärung.' 'Help: move the mouse over a field or button, a short explanation appears here.' 'Ayuda: pasa el raton sobre un campo o boton y aqui aparece una breve explicacion.'
T 'hDrive' 'Laufwerk, in dem die SD-Karte des Pocket steckt.' 'Drive that holds the Pocket SD card.' 'Unidad con la tarjeta SD del Pocket.'
T 'hFind' 'Liest die Laufwerke neu ein und sucht nach einer Pocket-Karte.' 'Re-reads the drives and looks for a Pocket card.' 'Vuelve a leer las unidades y busca una tarjeta del Pocket.'
T 'hScan' 'Liest die Karte ein und zeigt alle Cores. Es wird nichts verändert und nichts vorausgewählt.' 'Reads the card and lists all cores. Nothing is changed and nothing is pre-selected.' 'Lee la tarjeta y muestra todos los cores. No cambia nada ni preselecciona nada.'
T 'hImg' 'Zeigt die Core-Bilder in der Liste (ohne Internet). Beim Start sind keine Bilder geladen.' 'Shows the core images in the list (no internet needed). No images are loaded at start.' 'Muestra las imagenes de los cores (sin internet). Al iniciar no hay imagenes cargadas.'
T 'hLang' 'Sprache der Oberfläche.' 'Interface language.' 'Idioma de la interfaz.'
T 'hSearch' 'Filtert die Liste nach Name, Beschreibung oder Plattform.' 'Filters the list by name, description or platform.' 'Filtra la lista por nombre, descripcion o plataforma.'
T 'hFilter' 'Zeigt nur bestimmte Cores, zum Beispiel nur markierte oder nur Konsolen mit mehreren Cores.' 'Shows only certain cores, e.g. only marked ones or only consoles with several cores.' 'Muestra solo ciertos cores, p. ej. los marcados o consolas con varios cores.'
T 'hGroup' 'Ordnet die Liste nach Konsole, so siehst du welche Cores zur selben Konsole gehören.' 'Groups the list by console so you see which cores belong to the same console.' 'Agrupa la lista por consola para ver que cores pertenecen a la misma.'
T 'hListMain' 'Haken = Core wird beim Ausführen entfernt (in den Sammelordner verschoben, nicht gelöscht).' 'Tick = core is removed when you execute (moved to the collection folder, not deleted).' 'Marca = el core se quita al ejecutar (se mueve a la carpeta de recogida, no se borra).'
T 'hColLock' 'Klick schaltet um: pupdate soll diesen Core bei Updates überspringen (skip). So kommt ein entfernter Core nicht zurück.' 'Click to toggle: pupdate should skip this core when updating (skip). A removed core then does not come back.' 'Clic para cambiar: pupdate omite este core al actualizar (skip). Asi un core quitado no vuelve.'
T 'hColPlat' 'Klick schaltet um. Manche Cores erscheinen im Pocket unter mehreren Konsolen (z. B. N64-Core auch unter Game Boy). Mit Haken bleibt nur die erste Konsole eingetragen, die anderen Menüs zeigen den Core nicht mehr. Die alte core.json wird als core.json.orig gesichert.' 'Click to toggle. Some cores appear on the Pocket under several consoles (e.g. an N64 core also under Game Boy). Ticked keeps only the first console, other menus no longer show the core. The old core.json is kept as core.json.orig.' 'Clic para cambiar. Algunos cores aparecen en el Pocket en varias consolas (p. ej. un core N64 tambien en Game Boy). Con marca solo queda la primera consola; los demas menus ya no lo muestran. La core.json antigua queda como core.json.orig.'
T 'hColGh' 'Klick öffnet die GitHub-Seite des Cores, Strg+Klick das Profil des Entwicklers.' 'Click opens the core GitHub page, Ctrl+click the developer profile.' 'Clic abre la pagina de GitHub del core, Ctrl+clic el perfil del desarrollador.'
T 'hColDec' 'Zeigt, ob der Core behalten oder entfernt wird. Ändern geht mit dem Haken links.' 'Shows whether the core is kept or removed. Change it with the tick on the left.' 'Muestra si el core se conserva o se quita. Se cambia con la marca de la izquierda.'
T 'hAssets' 'Beim Entfernen auch den Assets-Ordner des Cores (Spieldateien) mit in den Sammelordner verschieben.' 'When removing, also move the core Assets folder (game files) to the collection folder.' 'Al quitar, mover tambien la carpeta Assets del core (archivos de juego).'
T 'hPlatCb' 'Beim Entfernen auch die Plattform-Dateien mitnehmen, aber nur wenn kein anderer Core sie braucht.' 'When removing, also move the platform files, but only if no other core needs them.' 'Al quitar, mover tambien los archivos de plataforma, solo si ningun otro core los necesita.'
T 'hData' 'Beim Entfernen auch Einstellungen (Settings) und Presets dieser Cores verschieben.' 'When removing, also move the settings and presets of these cores.' 'Al quitar, mover tambien los ajustes y presets de estos cores.'
T 'hSavesCb' 'Beim Entfernen auch Saves und Save States dieser Cores verschieben. Vorsicht: das sind deine Spielstände.' 'When removing, also move saves and save states of these cores. Careful: this is your progress.' 'Al quitar, mover tambien saves y save states de estos cores. Ojo: es tu progreso.'
T 'hRec' 'Markiert die empfohlenen Cores: die ohne Spieledateien. Du kannst danach einzeln ändern.' 'Marks the recommended cores: those without game files. You can still change them one by one.' 'Marca los cores recomendados: los que no tienen archivos de juego. Despues puedes cambiarlos.'
T 'hNone' 'Setzt alle Cores auf Behalten und löscht alle Markierungen.' 'Sets all cores to keep and clears all marks.' 'Pone todos los cores en conservar y borra las marcas.'
T 'hRem' 'Markiert die in der Liste ausgewählten Zeilen zum Entfernen.' 'Marks the selected rows for removal.' 'Marca las filas seleccionadas para quitar.'
T 'hKeep' 'Setzt die in der Liste ausgewählten Zeilen auf Behalten.' 'Sets the selected rows to keep.' 'Pone las filas seleccionadas en conservar.'
T 'hOnly' 'Behält nur den ausgewählten Core seiner Konsole und markiert alle anderen Cores dieser Konsole zum Entfernen.' 'Keeps only the selected core of its console and marks all other cores of that console for removal.' 'Conserva solo el core seleccionado de su consola y marca los demas para quitar.'
T 'hPrev' 'Zeigt im Protokoll, was beim Ausführen passieren würde. Es wird nichts verändert.' 'Shows in the log what would happen on execute. Nothing is changed.' 'Muestra en el registro que pasaria al ejecutar. No se cambia nada.'
T 'hLib' 'Lädt die aktuelle Core-Liste und Bilder aus dem Internet (Archiv openFPGA Library, 30 bis 50 MB).' 'Downloads the current core list and images from the internet (openFPGA Library archive, 30 to 50 MB).' 'Descarga la lista de cores e imagenes de internet (archivo openFPGA Library, 30 a 50 MB).'
T 'hSList' 'Haken = dieser Ordner wird beim Ausführen in das Backup aufgenommen (ZIP). Nichts wird verändert.' 'Tick = this folder is included in the backup (ZIP) on execute. Nothing is changed.' 'Marca = esta carpeta entra en la copia (ZIP) al ejecutar. No se cambia nada.'
T 'hSRefresh' 'Liest die Saves auf der Karte neu ein.' 'Re-reads the saves on the card.' 'Vuelve a leer los saves de la tarjeta.'
T 'hSAll' 'Hakt alle Ordner der Liste an.' 'Ticks all folders in the list.' 'Marca todas las carpetas de la lista.'
T 'hSNone' 'Entfernt alle Haken in der Liste.' 'Clears all ticks in the list.' 'Quita todas las marcas de la lista.'
T 'hDest' 'Zielordner für das Saves-Backup. Liste öffnen: SD-Karte, Dokumente, Desktop, Downloads oder anderes Laufwerk. Oder Pfad eintippen bzw. Wählen klicken.' 'Target folder for the saves backup. Open the list: SD card, Documents, Desktop, Downloads or another drive. Or type a path or click Browse.' 'Carpeta de destino de la copia. Abre la lista: tarjeta SD, Documentos, Escritorio, Descargas u otra unidad. O escribe una ruta o pulsa Elegir.'
T 'hDestPick' 'Wähle einen anderen Speicherort, zum Beispiel einen Ordner auf deinem Computer.' 'Choose another location, for example a folder on your computer.' 'Elige otra ubicacion, por ejemplo una carpeta de tu ordenador.'
T 'hBackup' 'Erstellt sofort ein ZIP-Backup der angehakten Ordner im Zielordner. Die Karte wird nicht verändert.' 'Creates a ZIP backup of the ticked folders in the target folder right now. The card is not changed.' 'Crea ahora un ZIP de las carpetas marcadas en la carpeta de destino. No cambia la tarjeta.'
T 'hRestoreZip' 'Spielt ein früheres Backup (ZIP) auf die Karte zurück. Vorhandene Dateien werden nur mit dem Haken daneben überschrieben.' 'Restores an earlier backup (ZIP) to the card. Existing files are only overwritten with the tick next to it.' 'Restaura una copia anterior (ZIP) en la tarjeta. Los archivos existentes solo se sobrescriben con la marca.'
T 'hOver' 'Mit Haken werden beim Zurückspielen vorhandene Dateien überschrieben, sonst übersprungen.' 'Ticked: existing files are overwritten when restoring, otherwise skipped.' 'Con marca se sobrescriben los archivos existentes al restaurar; si no, se omiten.'
T 'hBackupRun' 'Mit Haken erstellt AUSFÜHREN zuerst das Backup der angehakten Ordner. Ohne Haken wird kein Backup gemacht.' 'Ticked: EXECUTE first creates the backup of the ticked folders. Without the tick no backup is made.' 'Con marca, EJECUTAR crea antes la copia de las carpetas marcadas. Sin marca no hay copia.'
T 'hRuns' 'Frühere Aufräum-Durchläufe. Jeder Eintrag ist ein Ordner mit den verschobenen Cores und kann zurückgeholt werden.' 'Earlier cleanup runs. Each entry is a folder with the moved cores and can be restored.' 'Ejecuciones anteriores. Cada entrada es una carpeta con los cores movidos y se puede restaurar.'
T 'hReset' 'Mit Haken wird beim Zurückholen auch die pupdate-Sperre (skip) des Cores aufgehoben.' 'Ticked: restoring also removes the pupdate lock (skip) of the core.' 'Con marca, al restaurar tambien se quita el bloqueo (skip) de pupdate.'
T 'hRestoreRun' 'Verschiebt alle Cores, Assets und Platforms des gewählten Durchlaufs aus dem Sammelordner zurück an ihren alten Platz auf der SD-Karte. Vorhandene Dateien werden nicht überschrieben. Danach ist der Durchlauf leer und wird entfernt.' 'Moves all cores, assets and platforms of the selected run from the collection folder back to their old place on the SD card. Existing files are not overwritten. Afterwards the run is empty and removed.' 'Mueve todos los cores, assets y platforms de la ejecucion elegida de la carpeta de recogida a su sitio original en la tarjeta SD. No sobrescribe archivos existentes. Despues la ejecucion queda vacia y se elimina.'
T 'hOpenRun' 'Öffnet den Sammelordner im Explorer.' 'Opens the collection folder in Explorer.' 'Abre la carpeta de recogida en el Explorador.'
T 'hLockBtn' 'Trägt für alle Cores, die gerade in _to_delete liegen, in pupdate_settings.json skip=true ein, damit pupdate sie nicht wieder auf die Karte holt. Einzelne Cores sperrst du über die Spalte pupdate sperren.' 'Writes skip=true into pupdate_settings.json for all cores currently in _to_delete so pupdate does not bring them back. Single cores are locked via the column lock in pupdate.' 'Escribe skip=true en pupdate_settings.json para todos los cores que estan en _to_delete para que pupdate no los vuelva a poner. Los cores sueltos se bloquean en la columna bloquear en pupdate.'
T 'hDelRun' 'Löscht den gewählten Durchlauf ENDGÜLTIG. Danach gibt es kein Zurück mehr.' 'Deletes the selected run PERMANENTLY. There is no way back.' 'Borra la ejecucion elegida DEFINITIVAMENTE. No hay vuelta atras.'
T 'hDelDir' 'Hier landen aussortierte Cores. Liste öffnen: SD-Karte (Standard), Dokumente, Desktop, Downloads oder anderes Laufwerk. Oder Ordner wählen.' 'Removed cores end up here. Open the list: SD card (default), Documents, Desktop, Downloads or another drive. Or pick a folder.' 'Aqui van los cores quitados. Abre la lista: tarjeta SD (por defecto), Documentos, Escritorio, Descargas u otra unidad. O elige una carpeta.'
T 'hExec' 'Setzt ALLE Änderungen aus ALLEN Reitern um. Vorher kommt eine Zusammenfassung zur Bestätigung. Ohne eigene Auswahl passiert nichts.' 'Applies ALL changes from ALL tabs. A summary asks for confirmation first. Without your own selection nothing happens.' 'Aplica TODOS los cambios de TODAS las pestanas. Antes pide confirmacion con un resumen. Sin seleccion propia no pasa nada.'
T 'tab4' 'Core-Updates' 'Core updates' 'Actualizaciones de cores'
T 'uCheck' 'Core-Updates prüfen' 'Check core updates' 'Buscar actualizaciones'
T 'uMode0' 'Updates für meine Cores + neue Cores der letzten 14 Tage' 'Updates for my cores + new cores of the last 14 days' 'Actualizaciones de mis cores + cores nuevos de los ultimos 14 dias'
T 'uMode1' 'Alle Releases von heute und gestern' 'All releases from today and yesterday' 'Todos los lanzamientos de hoy y ayer'
T 'uMode2' 'Alle Releases der letzten 7 Tage' 'All releases of the last 7 days' 'Todos los lanzamientos de los ultimos 7 dias'
T 'uMode3' 'Alle Releases der letzten 30 Tage' 'All releases of the last 30 days' 'Todos los lanzamientos de los ultimos 30 dias'
T 'uMode4' 'Ganze Library prüfen (alle Cores, auch nicht installierte)' 'Check the whole library (all cores, also not installed)' 'Revisar toda la libreria (todos los cores, tambien no instalados)'
T 'uCatLbl' 'Kategorie:' 'Category:' 'Categoria:'
T 'uPlatLbl' 'Plattform:' 'Platform:' 'Plataforma:'
T 'uAllCat' '(alle Kategorien)' '(all categories)' '(todas las categorias)'
T 'uAllPlat' '(alle Plattformen)' '(all platforms)' '(todas las plataformas)'
T 'hUCat' 'Nur Cores einer Kategorie der Library zeigen: Arcade, Arcade Multi, Computer, Console, Handheld, Others. Wirkt beim nächsten Klick auf Core-Updates prüfen.' 'Show only cores of one library category: Arcade, Arcade Multi, Computer, Console, Handheld, Others. Takes effect on the next click on Check core updates.' 'Muestra solo cores de una categoria de la libreria. Se aplica al pulsar de nuevo Buscar actualizaciones.'
T 'hUPlat' 'Nur Cores einer bestimmten Plattform zeigen, zum Beispiel nur SNES. Die Liste richtet sich nach der gewählten Kategorie. Wirkt beim nächsten Klick auf Core-Updates prüfen.' 'Show only cores of one platform, for example SNES only. The list follows the chosen category. Takes effect on the next click on Check core updates.' 'Muestra solo cores de una plataforma, por ejemplo solo SNES. La lista sigue la categoria elegida. Se aplica al pulsar de nuevo Buscar actualizaciones.'
T 'uCol1' 'Core' 'Core' 'Core'
T 'uCol2' 'Auf der Karte' 'On the card' 'En la tarjeta'
T 'uCol3' 'Neueste Version' 'Latest version' 'Ultima version'
T 'uCol4' 'Datum' 'Date' 'Fecha'
T 'uCol5' 'Status' 'Status' 'Estado'
T 'uColP' 'Plattform' 'Platform' 'Plataforma'
T 'uCol7' 'GitHub-Seite (README): ROMs?' 'GitHub page (README): ROMs?' 'Pagina GitHub (README): ROMs?'
T 'uRNo' 'README: ROMs NICHT enthalten, selbst beschaffen' 'README: ROMs NOT included, get them yourself' 'README: ROMs NO incluidas, consiguelas tu mismo'
T 'uRYes' 'README: erwähnt mitgelieferte Spiele/ROMs' 'README: mentions included games/ROMs' 'README: menciona juegos/ROMs incluidos'
T 'uRMixed' 'README: gemischt, bitte Seite lesen (Doppelklick)' 'README: mixed, please read the page (double-click)' 'README: mixto, lee la pagina (doble clic)'
T 'uRNone' 'README: keine Angabe zu ROMs' 'README: nothing about ROMs' 'README: nada sobre ROMs'
T 'uRUnk' 'README nicht lesbar' 'README not readable' 'README no legible'
T 'planHead' 'Wird nach _to_delete verschoben:' 'Will be moved to _to_delete:' 'Se movera a _to_delete:'
T 'planCore' 'Cores\{0}' 'Cores\{0}' 'Cores\{0}'
T 'planStay' 'Assets und Platforms von {0} bleiben (noch genutzt von {1})' 'Assets and platforms of {0} stay (still used by {1})' 'Assets y platforms de {0} se quedan (usados por {1})'
T 'planAssetsCore' 'Assets\{0}\{1} (common mit Spielen bleibt)' 'Assets\{0}\{1} (common with games stays)' 'Assets\{0}\{1} (common con juegos se queda)'
T 'planAssetsAll' 'Assets\{0} komplett inkl. common' 'Assets\{0} completely incl. common' 'Assets\{0} completo incl. common'
T 'planPlat' 'Platforms\{0}.json und Bild' 'Platforms\{0}.json and image' 'Platforms\{0}.json e imagen'
T 'planData' 'Settings, Presets und Save States dieses Cores' 'Settings, presets and save states of this core' 'Settings, presets y save states de este core'
T 'planSaves' 'Saves (Spielstände)' 'Saves' 'Saves (partidas)'
T 'planSavesStay' 'Saves bleiben liegen' 'Saves stay in place' 'Los saves se quedan'
T 'uCol6' 'Spiele dabei? (GitHub-Seite und Release)' 'Games included? (GitHub page and release)' 'Juegos incluidos? (pagina GitHub y lanzamiento)'
T 'uChecking2' 'Prüfe zusätzlich das Release-ZIP ({0}): {1}' 'Also checking the release ZIP ({0}): {1}' 'Revisando tambien el ZIP ({0}): {1}'
T 'vZipGames' 'JA - ZIP enthält Spieledateien ({0} Dateien, {1})' 'YES - ZIP contains game files ({0} files, {1})' 'SI - el ZIP incluye juegos ({0} archivos, {1})'
T 'vBuilder' 'WAHRSCHEINLICH NEIN - ROM-Builder/Tools dabei, Spiele selbst bauen' 'PROBABLY NO - ROM builder/tools included, build the games yourself' 'PROBABLEMENTE NO - incluye ROM builder/herramientas, crea los juegos tu mismo'
T 'vOnlyLaunch' '(im ZIP nur Launcher)' '(only launchers in the ZIP)' '(solo lanzadores en el ZIP)'
T 'vNo' 'NEIN - laut GitHub-Seite keine ROMs dabei' 'NO - GitHub page says no ROMs included' 'NO - segun GitHub no hay ROMs'
T 'vZipLaunch' 'NEIN - im ZIP nur Launcher, Spiele selbst beschaffen' 'NO - only launchers in the ZIP, get the games yourself' 'NO - solo lanzadores en el ZIP, consigue los juegos'
T 'vYes' 'wahrscheinlich JA - GitHub-Seite erwähnt mitgelieferte Spiele' 'probably YES - GitHub page mentions included games' 'probablemente SI - GitHub menciona juegos incluidos'
T 'vMixed' 'unklar - GitHub-Seite widersprüchlich, bitte lesen (Doppelklick)' 'unclear - GitHub page ambiguous, please read (double-click)' 'poco claro - GitHub ambiguo, lee la pagina (doble clic)'
T 'vZipNone' 'NEIN - keine Assets im Release' 'NO - no assets in the release' 'NO - sin assets en el lanzamiento'
T 'vUnclear' 'unklar - keine Angabe gefunden (Doppelklick öffnet GitHub)' 'unclear - nothing found (double-click opens GitHub)' 'poco claro - sin datos (doble clic abre GitHub)'
T 'uLib' 'Analogue Pocket Library öffnen' 'Open Analogue Pocket Library' 'Abrir Analogue Pocket Library'
T 'hULib' 'Öffnet die Analogue Pocket Library im Browser. Dort siehst du alle Cores mit Beschreibung und Release-Datum.' 'Opens the Analogue Pocket Library in the browser. It lists all cores with description and release date.' 'Abre la Analogue Pocket Library en el navegador. Muestra todos los cores con descripcion y fecha.'
T 'uCGames' 'JA - enthält Spieledateien ({0} Dateien, {1})' 'YES - contains game files ({0} files, {1})' 'SI - incluye archivos de juego ({0} archivos, {1})'
T 'uCLaunch' 'NEIN - nur Launcher, Spiele selbst beschaffen' 'NO - launchers only, get the games yourself' 'NO - solo lanzadores, consigue los juegos tu mismo'
T 'uCNone' 'NEIN - keine Assets im Release' 'NO - no assets in the release' 'NO - sin assets en el lanzamiento'
T 'uCUnk' 'unbekannt (Inhalt nicht lesbar)' 'unknown (content not readable)' 'desconocido (contenido no legible)'
T 'uCSkip' 'nicht geprüft (nur die ersten 60)' 'not checked (first 60 only)' 'sin revisar (solo los primeros 60)'
T 'uChecking' 'Lese GitHub-Seite {0} von {1}: {2}' 'Reading GitHub page {0} of {1}: {2}' 'Leyendo pagina GitHub {0} de {1}: {2}'
T 'uStUpd' 'Update verfügbar' 'Update available' 'Actualizacion disponible'
T 'uStOk' 'aktuell' 'up to date' 'al dia'
T 'uStNew' 'nicht auf der Karte' 'not on the card' 'no esta en la tarjeta'
T 'uNone' 'nicht installiert' 'not installed' 'no instalado'
T 'uAll' 'Alle Updates ankreuzen' 'Tick all updates' 'Marcar todas las actualizaciones'
T 'uNoneBtn' 'Nichts ankreuzen' 'Tick nothing' 'No marcar nada'
T 'uInstall' 'Angekreuzte installieren' 'Install ticked' 'Instalar las marcadas'
T 'uTools' 'Tools-Ordner auch mitnehmen (meist nicht nötig)' 'Also take the Tools folder (usually not needed)' 'Incluir tambien la carpeta Tools (normalmente innecesario)'
T 'uInfo' 'Die Liste kommt aus dem öffentlichen Core-Verzeichnis (openfpga-cores-inventory). Beim Installieren wird das ZIP des neuesten Releases geladen und nur Cores, Assets und Platforms auf die Karte kopiert. Dateien im Core-Ordner werden ersetzt, bereits vorhandene Dateien in Assets und Platforms (z. B. deine Spiele) werden NICHT überschrieben. Es wird keine Sicherung des alten Cores angelegt. Die Standardansicht zeigt Updates für deine Cores und neue Cores der letzten 14 Tage; Cores, die du früher aussortiert hast, können dort wieder als neu erscheinen.' 'The list comes from the public core directory (openfpga-cores-inventory). Installing downloads the ZIP of the latest release and copies only Cores, Assets and Platforms to the card. Files in the core folder are replaced, existing files in Assets and Platforms (for example your games) are NOT overwritten. No backup of the old core is made. The default view shows updates for your cores and new cores of the last 14 days; cores you removed earlier may show up again as new.' 'La lista viene del directorio publico de cores (openfpga-cores-inventory). Al instalar se descarga el ZIP del ultimo lanzamiento y solo se copian Cores, Assets y Platforms a la tarjeta. Los archivos de la carpeta del core se reemplazan; los existentes en Assets y Platforms (por ejemplo tus juegos) NO se sobrescriben. No se hace copia del core antiguo. La vista estandar muestra actualizaciones de tus cores y cores nuevos de los ultimos 14 dias; los cores que quitaste pueden volver a aparecer como nuevos.'
T 'uTitle' 'Core-Updates' 'Core updates' 'Actualizaciones de cores'
T 'uLoading' 'Lade die Liste der neuesten Core-Releases ...' 'Loading the list of latest core releases ...' 'Cargando la lista de ultimos lanzamientos ...'
T 'uNoNet' 'Die Update-Liste konnte nicht geladen werden (Internet?): {0}' 'The update list could not be loaded (internet?): {0}' 'No se pudo cargar la lista de actualizaciones (internet?): {0}'
T 'uResult' '{0} Cores in der Liste, davon {1} mit Update.' '{0} cores in the list, {1} of them with an update.' '{0} cores en la lista, {1} con actualizacion.'
T 'uSel' 'Angekreuzt: {0}' 'Ticked: {0}' 'Marcados: {0}'
T 'uNothing' 'Es ist kein Core angekreuzt.' 'No core is ticked.' 'No hay ningun core marcado.'
T 'uQ' '{0} Core(s) von GitHub laden und auf die Karte {1} installieren:' 'Download {0} core(s) from GitHub and install them on the card {1}:' 'Descargar {0} core(s) de GitHub e instalarlos en la tarjeta {1}:'
T 'uQ2' 'Vorhandene Dateien in Assets und Platforms werden nicht überschrieben. Dateien im Core-Ordner werden ersetzt.' 'Existing files in Assets and Platforms are not overwritten. Files in the core folder are replaced.' 'Los archivos existentes en Assets y Platforms no se sobrescriben. Los archivos de la carpeta del core se reemplazan.'
T 'uQTools' 'Der Tools-Ordner wird ebenfalls mitkopiert.' 'The Tools folder is copied as well.' 'La carpeta Tools tambien se copia.'
T 'uAsk' 'Jetzt installieren?' 'Install now?' 'Instalar ahora?'
T 'uInstalling' 'Installiere {0} von {1}: {2}' 'Installing {0} of {1}: {2}' 'Instalando {0} de {1}: {2}'
T 'uOne' '  fertig: {0} Dateien geschrieben, {1} vorhandene übersprungen, {2} Fehler' '  done: {0} files written, {1} existing skipped, {2} errors' '  listo: {0} archivos escritos, {1} existentes omitidos, {2} errores'
T 'uFail' '  FEHLER bei {0}: {1}' '  ERROR for {0}: {1}' '  ERROR en {0}: {1}'
T 'uDone' 'Fertig: {0} Core(s) installiert, {1} mit Fehler. Scanne die Karte danach erneut, damit die Core-Liste im ersten Reiter aktuell ist.' 'Done: {0} core(s) installed, {1} with errors. Scan the card again afterwards so the core list in the first tab is up to date.' 'Listo: {0} core(s) instalados, {1} con errores. Despues vuelve a revisar la tarjeta para actualizar la lista del primer tab.'
T 'uDoneStatus' 'Core-Updates installiert' 'Core updates installed' 'Actualizaciones instaladas'
T 'sBackupAll' 'Alle Saves sofort sichern' 'Back up all saves now' 'Copiar todas las partidas ya'
T 'hSBackupAll' 'Sichert mit einem Klick ALLE Saves in der Liste in den Zielordner, auch ohne Haken.' 'Backs up ALL saves in the list to the target folder with one click, even without ticks.' 'Copia TODAS las partidas de la lista a la carpeta de destino con un clic, incluso sin marcas.'
T 'hUCheck' 'Lädt die aktuelle Release-Liste aus dem Internet und vergleicht sie mit den Cores auf deiner Karte. Es wird nichts installiert.' 'Loads the current release list from the internet and compares it with the cores on your card. Nothing is installed.' 'Carga la lista actual de lanzamientos y la compara con los cores de tu tarjeta. No instala nada.'
T 'hUMode' 'Was die Liste zeigen soll: nur Updates für deine Cores oder alle Releases der letzten Tage (auch Cores, die nicht auf der Karte sind).' 'What the list shows: only updates for your cores or all releases of the last days (also cores that are not on the card).' 'Que muestra la lista: solo actualizaciones de tus cores o todos los lanzamientos de los ultimos dias (tambien cores que no estan en la tarjeta).'
T 'hUList' 'Haken setzen = dieser Core wird bei Klick auf Angekreuzte installieren geladen. Standardmäßig ist nichts angekreuzt.' 'Tick = this core is downloaded when you click Install ticked. Nothing is ticked by default.' 'Marca = este core se descarga al pulsar Instalar las marcadas. Por defecto no hay nada marcado.'
T 'hUAll' 'Kreuzt alle Cores mit verfügbarem Update an.' 'Ticks all cores with an available update.' 'Marca todos los cores con actualizacion disponible.'
T 'hUNone' 'Entfernt alle Haken.' 'Clears all ticks.' 'Quita todas las marcas.'
T 'hUInstall' 'Lädt die angekreuzten Cores herunter und kopiert Cores, Assets und Platforms auf die Karte. Vorher kommt eine Bestätigung.' 'Downloads the ticked cores and copies Cores, Assets and Platforms to the card. A confirmation comes first.' 'Descarga los cores marcados y copia Cores, Assets y Platforms a la tarjeta. Antes pide confirmacion.'
T 'hUTools' 'Manche Releases enthalten einen Tools-Ordner (kleine Hilfsprogramme). Die Karte braucht ihn nicht. Mit Haken wird er mitkopiert.' 'Some releases contain a Tools folder (small helper programs). The card does not need it. Ticked: it is copied too.' 'Algunos lanzamientos incluyen una carpeta Tools (pequenos programas). La tarjeta no la necesita. Con marca tambien se copia.'
T 'uRun' 'CORE-UPDATE DURCHFÜHREN' 'RUN CORE UPDATE' 'EJECUTAR ACTUALIZACION'
T 'uRunHint' 'Lädt alle angekreuzten Cores herunter, entpackt sie und kopiert Cores, Assets und Platforms in die Hauptebene der SD-Karte. Vorher kommt eine Bestätigung. Ohne Haken passiert nichts.' 'Downloads all ticked cores, unpacks them and copies Cores, Assets and Platforms to the root of the SD card. A confirmation comes first. Without ticks nothing happens.' 'Descarga todos los cores marcados, los descomprime y copia Cores, Assets y Platforms a la raiz de la tarjeta SD. Antes pide confirmacion. Sin marcas no pasa nada.'
T 'hURun' 'Startet nur die Core-Updates: herunterladen, entpacken, auf die SD-Karte kopieren. Betrifft nur die im Reiter Core-Updates angekreuzten Cores.' 'Starts only the core updates: download, unpack, copy to the SD card. Affects only cores ticked in the Core updates tab.' 'Inicia solo las actualizaciones: descargar, descomprimir, copiar a la tarjeta SD. Solo afecta a los cores marcados en este tab.'

# ---------------------------------------------------------------- Hilfsfunktionen
function Write-Log([string]$msg) {
    $global:PA.Log.AppendText($msg + "`r`n")
    [System.Windows.Forms.Application]::DoEvents()
}

function Set-Status([string]$msg) {
    $global:PA.Status.Text = $msg
    [System.Windows.Forms.Application]::DoEvents()
}

function Show-Msg([string]$text, [string]$title, [string]$buttons, [string]$icon) {
    return [System.Windows.Forms.MessageBox]::Show($text, $title, $buttons, $icon)
}

function Format-MB($bytes) {
    if (-not $bytes) { return '0' }
    return ([math]::Round($bytes / 1MB, 1)).ToString()
}

function Format-Size($bytes) {
    if (-not $bytes) { return '0 KB' }
    if ($bytes -ge 1MB) { return ('{0} MB' -f ([math]::Round($bytes / 1MB, 1))) }
    return ('{0} KB' -f ([math]::Max(1, [math]::Round($bytes / 1KB))))
}

function Get-FolderBytes([string]$path) {
    $sum = (Get-ChildItem -LiteralPath $path -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
    if (-not $sum) { return 0 }
    return [long]$sum
}

function Get-CardRoots {
    $list = @()
    foreach ($d in [System.IO.DriveInfo]::GetDrives()) {
        try {
            if ($d.IsReady) {
                $r = $d.RootDirectory.FullName
                if ((Test-Path -LiteralPath (Join-Path $r 'Cores')) -and (Test-Path -LiteralPath (Join-Path $r 'Assets'))) {
                    $list += $r
                }
            }
        } catch { }
    }
    return $list
}

function Get-PlatName([string]$id) {
    if ($id -and $global:PA.PlatNames.ContainsKey($id)) { return $global:PA.PlatNames[$id] }
    return $id
}

# ---------------------------------------------------------------- Scan

function Get-PlatformInfo([string]$root, [string]$p) {
    $dir = Join-Path (Join-Path $root 'Assets') $p
    $set = New-Object 'System.Collections.Generic.HashSet[string]'
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) {
        return @{ State = 'none'; Count = 0; Ext = ''; Set = $set }
    }
    $allFiles = @(Get-ChildItem -LiteralPath $dir -Recurse -File -Force -ErrorAction SilentlyContinue)
    $len = $dir.Length
    foreach ($af in $allFiles) { [void]$set.Add($af.FullName.Substring($len).TrimStart('\').ToLower()) }
    $files = @($allFiles |
        Where-Object { ($global:PA.AllowedExt -notcontains $_.Extension.ToLower()) -and ($_.Name -notmatch '^(LICENSE|README)') })
    if ($files.Count -eq 0) {
        return @{ State = 'empty'; Count = 0; Ext = ''; Set = $set; Total = $allFiles.Count }
    }
    $exts = @($files | Group-Object { $_.Extension.ToLower() } | ForEach-Object { '{0} x{1}' -f $_.Name, $_.Count })
    $notBin = @($files | Where-Object { $_.Extension.ToLower() -ne '.bin' })
    if (($notBin.Count -eq 0) -and ($files.Count -le 12)) {
        return @{ State = 'bin'; Count = $files.Count; Ext = ($exts -join ' '); Set = $set; Total = $allFiles.Count }
    }
    return @{ State = 'games'; Count = $files.Count; Ext = ($exts -join ' '); Set = $set; Total = $allFiles.Count }
}

function Get-LauncherStats([string]$root, $c, $pinfo) {
    $launch = 0; $ok = 0
    $coreLow2 = $c.Name.ToLower()
    $nv = @{}
    try {
        $dj = [System.IO.File]::ReadAllText((Join-Path $c.Path 'data.json'))
        foreach ($sm in [regex]::Matches($dj, '\{[^{}]*\}')) {
            if ($sm.Value -match '"nonvolatile"\s*:\s*true') {
                $im = [regex]::Match($sm.Value, '"id"\s*:\s*(\d+)')
                if ($im.Success) { $nv[$im.Groups[1].Value] = $true }
            }
        }
    } catch { }
    foreach ($p in $c.Own) {
        $cdir = Join-Path (Join-Path (Join-Path $root 'Assets') $p) $c.Name
        if (-not (Test-Path -LiteralPath $cdir -PathType Container)) { continue }
        $set = $pinfo[$p].Set
        $coreLow = $c.Name.ToLower()
        foreach ($jf in @(Get-ChildItem -LiteralPath $cdir -Recurse -File -Filter '*.json' -Force -ErrorAction SilentlyContinue)) {
            $txt = ''
            try { $txt = [System.IO.File]::ReadAllText($jf.FullName) } catch { continue }
            if (($txt.IndexOf('"instance"') -lt 0) -or ($txt.IndexOf('"data_slots"') -lt 0)) { continue }
            $dp = ''
            $m = [regex]::Match($txt, '"data_path"\s*:\s*"([^"]*)"')
            if ($m.Success) { $dp = $m.Groups[1].Value }
            $names = @()
            foreach ($sm in [regex]::Matches($txt, '\{[^{}]*"filename"\s*:\s*"([^"]+)"[^{}]*\}')) {
                $fnm = $sm.Groups[1].Value
                $idm = [regex]::Match($sm.Value, '"id"\s*:\s*(\d+)')
                if ($idm.Success -and $nv.ContainsKey($idm.Groups[1].Value)) { continue }
                if ($fnm -match '\.(sav|cfg|srm|nv|eeprom|mcr|sta|ovr|pal|png|bmp|jpg|txt|cht|ini)$') { continue }
                $names += $fnm
            }
            $launch++
            $allThere = $true
            foreach ($fn in $names) {
                $rel = ($dp.Replace('/', '\').Trim('\') + '\' + $fn.Replace('/', '\')).Trim('\').ToLower()
                if (-not ($set.Contains('common\' + $rel) -or $set.Contains($coreLow + '\' + $rel))) { $allThere = $false; break }
            }
            if ($allThere) { $ok++ }
        }
    }
    if (($launch -gt 0) -and ($ok -eq 0)) {
        # Cores mit Dateiauswahl im Pocket: liegen ROMs mit passender Endung im Assets-Ordner, kann man sie dort direkt waehlen
        $exts = @{}
        try {
            $dj2 = [System.IO.File]::ReadAllText((Join-Path $c.Path 'data.json'))
            foreach ($em in [regex]::Matches($dj2, '"extensions"\s*:\s*\[([^\]]*)\]')) {
                foreach ($xm in [regex]::Matches($em.Groups[1].Value, '"([^"]+)"')) {
                    $x = $xm.Groups[1].Value.ToLower().TrimStart('.')
                    if ($x -match '^(json|sav|cfg|srm|nv|eeprom|mcr|sta|ovr|pal|png|bmp|jpg|txt|cht|ini)$') { continue }
                    $exts['.' + $x] = $true
                }
            }
        } catch { }
        if ($exts.Count -gt 0) {
            $found = $false
            foreach ($p in $c.Own) {
                $set2 = $pinfo[$p].Set
                foreach ($e in $set2) {
                    $el = [string]$e
                    if (-not ($el.StartsWith('common\') -or $el.StartsWith($coreLow2 + '\'))) { continue }
                    $dotp = $el.LastIndexOf('.')
                    if ($dotp -lt 0) { continue }
                    if ($exts.ContainsKey($el.Substring($dotp))) {
                        if ($el.EndsWith('\vectrex.bin') -or $el.EndsWith('bios.bin')) { continue }
                        $found = $true; break
                    }
                }
                if ($found) { break }
            }
            if ($found) { $ok = [math]::Max($ok, 1) }
        }
    }
    return @{ Launch = $launch; Ok = $ok }
}

function Invoke-Scan {
    $root = $global:PA.Root
    $coresDir = Join-Path $root 'Cores'
    $dirs = @(Get-ChildItem -LiteralPath $coresDir -Directory -ErrorAction Stop | Sort-Object Name)
    $cores = @()
    $users = @{}
    $i = 0
    foreach ($d in $dirs) {
        $i++
        if (($i % 10) -eq 0) { Set-Status ((L 'readCores') -f $i, $dirs.Count) }
        $cj = Join-Path $d.FullName 'core.json'
        if (-not (Test-Path -LiteralPath $cj)) { continue }
        $plats = @()
        $url = ''; $author = ''
        try {
            $txt = Get-Content -LiteralPath $cj -Raw -Encoding UTF8
            $um = [regex]::Match($txt, '"url"\s*:\s*"([^"]*)"'); if ($um.Success) { $url = $um.Groups[1].Value.Trim() }
            $am = [regex]::Match($txt, '"author"\s*:\s*"([^"]*)"'); if ($am.Success) { $author = $am.Groups[1].Value.Trim() }
            $m = [regex]::Match($txt, '"platform_ids"\s*:\s*\[(.*?)\]', 'Singleline')
            if ($m.Success) {
                $plats = @([regex]::Matches($m.Groups[1].Value, '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
            }
        } catch { $plats = @() }
        $own = @($plats | Where-Object { $global:PA.Protected -notcontains $_ })
        $cores += [pscustomobject]@{ Name = $d.Name; Path = $d.FullName; Plats = $plats; Own = $own; Url = $url; Author = $author }
        foreach ($p in $plats) {
            if (-not $users.ContainsKey($p)) { $users[$p] = @() }
            $users[$p] += $d.Name
        }
    }

    $pinfo = @{}
    $allPlats = @($cores | ForEach-Object { $_.Own } | Sort-Object -Unique)
    $i = 0
    foreach ($p in $allPlats) {
        $i++
        Set-Status ((L 'readAssets') -f $i, $allPlats.Count, $p)
        $pinfo[$p] = Get-PlatformInfo $root $p
    }

    $rows = @()
    $withGames = 0
    $byName = @{}
    foreach ($c in $cores) {
        $states = @($c.Own | ForEach-Object { $pinfo[$_].State })
        $gameCount = 0
        $exAll = ''
        foreach ($p in $c.Own) { if ($pinfo[$p].State -eq 'games') { $gameCount += $pinfo[$p].Count } }
        if ($c.Own.Count -eq 0) { $cat = 'E' }
        elseif ($states -contains 'games') { $cat = 'D'; $withGames++ }
        elseif ($states -contains 'bin') { $cat = 'C' }
        elseif (@($states | Where-Object { $_ -ne 'none' }).Count -eq 0) { $cat = 'B' }
        else { $cat = 'A' }
        if (($cat -eq 'C') -or ($cat -eq 'D')) {
            $exAll = (@($c.Own | ForEach-Object { $pinfo[$_].Ext } | Where-Object { $_ }) -join ' | ')
            if ($exAll.Length -gt 70) { $exAll = $exAll.Substring(0, 68) + '..' }
        }
        $launch = 0; $launchOk = 0
        if ($cat -eq 'D') {
            Set-Status ((L 'scanLaunch') -f $withGames, $cores.Count, $c.Name)
            $ls = Get-LauncherStats $root $c $pinfo
            $launch = $ls.Launch; $launchOk = $ls.Ok
            if (($launch -gt 0) -and ($launchOk -eq 0)) { $cat = 'F'; $withGames-- }
        }
        $others = @($c.Own | ForEach-Object { $users[$_] } | Where-Object { $_ -ne $c.Name } | Sort-Object -Unique)
        $oTxt = ''
        if ($others.Count -gt 0) {
            $oTxt = ($others | Select-Object -First 4) -join ', '
            if ($others.Count -gt 4) { $oTxt += ' ...' }
        }
        $primary = ''
        $platCount = 0
        if ($c.Own.Count -gt 0) { $primary = $c.Own[0]; $platCount = @($users[$primary]).Count }
        $row = [pscustomobject]@{
            Name = $c.Name; Cat = $cat; Own = $c.Own; Bytes = (Get-FolderBytes $c.Path); Games = $gameCount; Launch = $launch; LaunchOk = $launchOk
            Url = $c.Url; Author = $c.Author; Ex = $exAll; Others = $oTxt; Primary = $primary; PlatCount = $platCount; Multi = ($platCount -ge 2)
        }
        $rows += $row
        $byName[$c.Name] = $row
    }
    $global:PA.Rows = $rows
    $global:PA.ByName = $byName
    $global:PA.Users = $users
    return @{ Total = $cores.Count; WithGames = $withGames }
}

function Get-Desc($r) {
    if ($global:PA.Info.ContainsKey($r.Name)) { return ([string]$global:PA.Info[$r.Name].Desc).TrimStart([char]39, [char]34) }
    return ''
}

function Get-Hint($r) {
    $h = @()
    if ($r.Cat -eq 'D') { $h += ((L 'hGames') -f $r.Games, $r.Ex) }
    if ($r.Cat -eq 'F') { $h += ((L 'hLaunch') -f $r.Launch) }
    if (($r.Cat -eq 'D') -and ($r.Launch -gt 0) -and ($r.LaunchOk -lt $r.Launch)) { $h += ((L 'hLaunchPart') -f $r.LaunchOk, $r.Launch) }
    if ($r.Cat -eq 'E') { $h += (L 'hNoPlat') }
    if ($r.Cat -eq 'B') { $h += (L 'hNoAssets') }
    if ($r.Cat -eq 'C') { $h += ((L 'hBin') -f $r.Ex) }
    if ($r.Name -like 'bazset.*') { $h += (L 'hBaz') }
    if (($global:PA.Info.Count -gt 0) -and (-not $global:PA.Info.ContainsKey($r.Name))) { $h += (L 'hNotLib') }
    if ($r.Own.Count -gt 1) { $h += ((L 'hAlso') -f ((@($r.Own | Select-Object -Skip 1)) -join ', ')) }
    if ($r.Others) { $h += ((L 'hShares') -f $r.Others) }
    return ($h -join ' - ')
}

# ---------------------------------------------------------------- Aufräumen

function Move-One([string]$Src, [string]$Dst, [bool]$Dry) {
    if (-not (Test-Path -LiteralPath $Src)) { return $false }
    if (-not $Dry) {
        $parent = Split-Path -Parent $Dst
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        Move-Item -LiteralPath $Src -Destination $Dst
    }
    return $true
}

function Set-UpdaterSkip([string[]]$Names, [bool]$Value, [bool]$Dry, [string]$Stamp) {
    $cfg = Join-Path $global:PA.Root 'pupdate_settings.json'
    if (-not (Test-Path -LiteralPath $cfg)) { Write-Log (L 'updNone'); return 0 }
    if ($Dry) { Write-Log ((L 'updDry') -f $Names.Count, $Value.ToString().ToLower()); return $Names.Count }
    Copy-Item -LiteralPath $cfg -Destination ($cfg + '.bak_' + $Stamp)
    $json = Get-Content -LiteralPath $cfg -Raw -Encoding UTF8 | ConvertFrom-Json
    $n = 0
    foreach ($name in $Names) {
        $prop = $json.core_settings.PSObject.Properties[$name]
        if ($prop) { $prop.Value.skip = $Value; $n++ }
    }
    $out = ($json | ConvertTo-Json -Depth 20)
    [System.IO.File]::WriteAllText($cfg, $out, (New-Object System.Text.UTF8Encoding($false)))
    Write-Log ((L 'updDone') -f $n, $Names.Count, $Value.ToString().ToLower(), $Stamp)
    if ($n -lt $Names.Count) { Write-Log ((L 'updMiss') -f ($Names.Count - $n)) }
    return $n
}

function Set-CorePlatforms([string[]]$Names, [bool]$Dry) {
    foreach ($name in $Names) {
        $cj = Join-Path (Join-Path (Join-Path $global:PA.Root 'Cores') $name) 'core.json'
        if (-not (Test-Path -LiteralPath $cj)) { Write-Log ((L 'platSkip') -f $name); continue }
        $txt = [System.IO.File]::ReadAllText($cj)
        $m = [regex]::Match($txt, '("platform_ids"\s*:\s*)\[(.*?)\]', 'Singleline')
        if (-not $m.Success) { Write-Log ((L 'platSkip') -f $name); continue }
        $ids = @([regex]::Matches($m.Groups[2].Value, '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
        if ($ids.Count -lt 2) { Write-Log ((L 'platSkip') -f $name); continue }
        $first = $ids[0]
        $rest = ($ids | Select-Object -Skip 1) -join ', '
        if ($Dry) { Write-Log ((L 'pvPlat') -f $name, ($ids -join ', '), $first); continue }
        $orig = $cj + '.orig'
        if (-not (Test-Path -LiteralPath $orig)) { Copy-Item -LiteralPath $cj -Destination $orig }
        $new = $txt.Substring(0, $m.Index) + $m.Groups[1].Value + '[ "' + $first + '" ]' + $txt.Substring($m.Index + $m.Length)
        [System.IO.File]::WriteAllText($cj, $new, (New-Object System.Text.UTF8Encoding($false)))
        Write-Log ((L 'platDone') -f $name, ($ids -join ', '), $first)
    }
}

function Invoke-Cleanup([string[]]$Selected, [bool]$Dry, [bool]$DoAssets, [bool]$DoPlat, [bool]$DoData, [bool]$DoSaves, [bool]$DoSkip) {
    $root = $global:PA.Root
    $stamp = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
    $base = Join-Path (Get-DelRoot) $stamp
    $verb = L 'vMoved'
    if ($Dry) { $verb = L 'vWould' }
    $csv = New-Object System.Collections.ArrayList
    $cnt = @{ Core = 0; Assets = 0; Plat = 0; Data = 0; Warn = 0 }
    $sel = @{}
    foreach ($n in $Selected) { $sel[$n] = $true }

    if ($Dry) { Write-Log (L 'dryHead') } else { Write-Log ((L 'execHead') -f $base) }

    # 1. Cores
    $done = @()
    foreach ($name in $Selected) {
        if ($name -match '[\\/:*?"<>|]' -or $name -match '\.\.') { Write-Log ((L 'skipName') -f $name); $cnt.Warn++; continue }
        $src = Join-Path (Join-Path $root 'Cores') $name
        if (-not (Test-Path -LiteralPath (Join-Path $src 'core.json'))) { Write-Log ((L 'skipJson') -f $name); $cnt.Warn++; continue }
        if (Move-One $src (Join-Path (Join-Path $base 'Cores') $name) $Dry) {
            $cnt.Core++; $done += $name
            Write-Log ('  Core      {0}  {1}' -f $verb, $name)
            [void]$csv.Add([pscustomobject]@{ Was = 'Core'; Name = $name; Status = $verb })
        }
    }

    # 2. Plattformen: Assets und Platforms-Dateien
    $plats = @($done | ForEach-Object { $r = $global:PA.ByName[$_]; if ($r) { $r.Own } } | Sort-Object -Unique)
    $freePlats = @()
    foreach ($p in $plats) {
        if ($p -notmatch '^[A-Za-z0-9_\-]+$' -or $global:PA.Protected -contains $p) { continue }
        $others = @($global:PA.Users[$p] | Where-Object { -not $sel.ContainsKey($_) })
        if ($others.Count -gt 0) {
            Write-Log ((L 'warnUsed') -f $p, ($others -join ', ')); $cnt.Warn++; continue
        }
        $inf = Get-PlatformInfo $root $p
        $ownersDone = @($done | Where-Object { $global:PA.ByName[$_] -and ($global:PA.ByName[$_].Own -contains $p) })
        $onlyF = ($ownersDone.Count -gt 0) -and (@($ownersDone | Where-Object { $global:PA.ByName[$_].Cat -ne 'F' }).Count -eq 0)
        if (($inf.State -eq 'games') -and (-not $onlyF)) {
            $isD = @($done | Where-Object { $global:PA.ByName[$_] -and $global:PA.ByName[$_].Cat -eq 'D' -and ($global:PA.ByName[$_].Own -contains $p) }).Count -gt 0
            if ($isD) {
                if ($DoAssets) {
                    foreach ($fc in $ownersDone) {
                        $src = Join-Path (Join-Path (Join-Path $root 'Assets') $p) $fc
                        if (Move-One $src (Join-Path (Join-Path (Join-Path $base 'Assets') $p) $fc) $Dry) {
                            $cnt.Assets++
                            Write-Log ('  Assets    {0}  {1}\{2}' -f $verb, $p, $fc)
                            [void]$csv.Add([pscustomobject]@{ Was = 'Assets'; Name = ($p + '\' + $fc); Status = $verb })
                        }
                    }
                }
                Write-Log ((L 'infoStay') -f $p, $inf.Count)
            } else {
                Write-Log ((L 'warnGames') -f $p, $inf.Count); $cnt.Warn++
            }
            continue
        }
        if ($DoAssets) {
            if ($inf.State -eq 'games') {
                foreach ($fc in $ownersDone) {
                    $src = Join-Path (Join-Path (Join-Path $root 'Assets') $p) $fc
                    if (Move-One $src (Join-Path (Join-Path (Join-Path $base 'Assets') $p) $fc) $Dry) {
                        $cnt.Assets++
                        Write-Log ('  Assets    {0}  {1}\{2}' -f $verb, $p, $fc)
                        [void]$csv.Add([pscustomobject]@{ Was = 'Assets'; Name = ($p + '\' + $fc); Status = $verb })
                    }
                }
                Write-Log ((L 'infoCommon') -f $p, $inf.Total)
            } else {
                $src = Join-Path (Join-Path $root 'Assets') $p
                if (Move-One $src (Join-Path (Join-Path $base 'Assets') $p) $Dry) {
                    $cnt.Assets++
                    Write-Log ('  Assets    {0}  {1}' -f $verb, $p)
                    [void]$csv.Add([pscustomobject]@{ Was = 'Assets'; Name = $p; Status = $verb })
                }
            }
        }
        $freePlats += $p
        if ($DoPlat) {
            $items = @(
                @{ S = (Join-Path (Join-Path $root 'Platforms') ($p + '.json')); D = (Join-Path (Join-Path $base 'Platforms') ($p + '.json')) },
                @{ S = (Join-Path (Join-Path (Join-Path $root 'Platforms') '_images') ($p + '.bin')); D = (Join-Path (Join-Path (Join-Path $base 'Platforms') '_images') ($p + '.bin')) }
            )
            foreach ($it in $items) {
                if (Move-One $it.S $it.D $Dry) {
                    $cnt.Plat++
                    Write-Log ('  Platform  {0}  {1}' -f $verb, (Split-Path -Leaf $it.S))
                    [void]$csv.Add([pscustomobject]@{ Was = 'Platforms'; Name = (Split-Path -Leaf $it.S); Status = $verb })
                }
            }
        }
    }

    # 2b. Genau die Dateien, die beim Installieren des Cores auf die Karte kamen (laut Release-Liste)
    if (($DoAssets -or $DoPlat) -and $done.Count -gt 0) {
        $rootFull = [System.IO.Path]::GetFullPath($root).TrimEnd('\') + '\'
        foreach ($name in $done) {
            $files = Get-CoreFiles $name
            if ($null -eq $files) { Write-Log ((L 'noFileList') -f $name); $cnt.Warn++; continue }
            $r = $global:PA.ByName[$name]
            $nf = 0
            foreach ($rel in $files) {
                if ($rel -match '^Cores\\') { continue }
                $parts = $rel.Split('\')
                if ($parts.Count -lt 2) { continue }
                $pid2 = ''
                if ($parts[0] -eq 'Assets') { $pid2 = $parts[1] }
                elseif ($parts[0] -eq 'Platforms') {
                    if (($parts[1] -eq '_images') -and ($parts.Count -ge 3)) { $pid2 = [System.IO.Path]::GetFileNameWithoutExtension($parts[2]) }
                    else { $pid2 = [System.IO.Path]::GetFileNameWithoutExtension($parts[1]) }
                }
                if (($pid2 -notmatch '^[A-Za-z0-9_\-]+$') -or ($global:PA.Protected -contains $pid2)) { continue }
                if (($parts[0] -eq 'Assets') -and ($parts.Count -ge 3) -and ($parts[2] -ieq 'common')) { continue }
                if ($parts[0] -eq 'Assets' -and (-not $DoAssets)) { continue }
                if ($parts[0] -eq 'Platforms' -and (-not $DoPlat)) { continue }
                $others = @($global:PA.Users[$pid2] | Where-Object { -not $sel.ContainsKey($_) })
                if ($others.Count -gt 0) { continue }
                $full = [System.IO.Path]::GetFullPath((Join-Path $root $rel))
                if (-not $full.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
                if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { continue }
                if (Move-One $full (Join-Path $base $rel) $Dry) {
                    $nf++
                    [void]$csv.Add([pscustomobject]@{ Was = $parts[0]; Name = $rel; Status = $verb })
                }
            }
            if ($nf -gt 0) {
                $cnt.Assets += $nf
                Write-Log ((L 'fileListDone') -f $name, $nf)
            }
        }
        if (-not $Dry) {
            foreach ($p in $plats) {
                $pd = Join-Path (Join-Path $root 'Assets') $p
                if (-not (Test-Path -LiteralPath $pd -PathType Container)) { continue }
                foreach ($sd in @(Get-ChildItem -LiteralPath $pd -Directory -Recurse -Force -ErrorAction SilentlyContinue | Sort-Object { $_.FullName.Length } -Descending)) {
                    if (-not (Get-ChildItem -LiteralPath $sd.FullName -Force -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $sd.FullName -Force -ErrorAction SilentlyContinue }
                }
                if (-not (Get-ChildItem -LiteralPath $pd -Force -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $pd -Force -ErrorAction SilentlyContinue }
            }
        }
    }

    # 3. Einstellungen, Presets, Save States, Spielstände genau dieser Cores
    if ($DoData -or $DoSaves) {
        foreach ($name in $done) {
            $r = $global:PA.ByName[$name]
            $cands = @(
                @{ S = (Join-Path (Join-Path $root 'Settings') $name); D = (Join-Path (Join-Path (Join-Path $base 'Daten') 'Settings') $name); L = ('Settings\' + $name) },
                @{ S = (Join-Path (Join-Path $root 'Presets') $name); D = (Join-Path (Join-Path (Join-Path $base 'Daten') 'Presets') $name); L = ('Presets\' + $name) },
                @{ S = (Join-Path (Join-Path (Join-Path $root 'Memories') 'Save States') $name); D = (Join-Path (Join-Path (Join-Path (Join-Path $base 'Daten') 'Memories') 'Save States') $name); L = ('Memories\Save States\' + $name); K = 'Saves' }
            )
            if ($r) {
                foreach ($p in $r.Own) {
                    if ($p -match '^[A-Za-z0-9_\-]+$' -and ($global:PA.Protected -notcontains $p)) {
                        $cands += @{ S = (Join-Path (Join-Path (Join-Path $root 'Saves') $p) $name); D = (Join-Path (Join-Path (Join-Path (Join-Path $base 'Daten') 'Saves') $p) $name); L = ('Saves\' + $p + '\' + $name); K = 'Saves' }
                    }
                }
            }
            foreach ($c in $cands) {
                if ($c.K -eq 'Saves') {
                    $hasFiles = $false
                    if (Test-Path -LiteralPath $c.S -PathType Container) {
                        $hasFiles = @(Get-ChildItem -LiteralPath $c.S -Recurse -File -Force -ErrorAction SilentlyContinue).Count -gt 0
                    }
                    if ($hasFiles -and -not $DoSaves) {
                        Write-Log ((L 'stays') -f $c.L)
                        continue
                    }
                } elseif (-not $DoData) {
                    continue
                }
                if (Move-One $c.S $c.D $Dry) {
                    $cnt.Data++
                    Write-Log ('  Daten     {0}  {1}' -f $verb, $c.L)
                    [void]$csv.Add([pscustomobject]@{ Was = 'Daten'; Name = $c.L; Status = $verb })
                }
            }
        }
        if ((-not $Dry) -and $DoData) {
            foreach ($p in $freePlats) {
                $sp = Join-Path (Join-Path $root 'Saves') $p
                if ((Test-Path -LiteralPath $sp -PathType Container) -and -not (Get-ChildItem -LiteralPath $sp -Force -ErrorAction SilentlyContinue)) {
                    Move-One $sp (Join-Path (Join-Path (Join-Path $base 'Daten') 'Saves') $p) $false | Out-Null
                }
            }
        }
    }

    # 4. Pocket Updater (pupdate)
    if ($DoSkip -and $done.Count -gt 0) {
        [void](Set-UpdaterSkip $done $true $Dry $stamp)
    }

    if ((-not $Dry) -and $csv.Count -gt 0 -and (Test-Path -LiteralPath $base)) {
        $csv | Export-Csv -LiteralPath (Join-Path $base 'protokoll.csv') -NoTypeInformation -Encoding UTF8 -Delimiter ';'
    }
    Write-Log ((L 'result') -f $cnt.Core, $cnt.Assets, $cnt.Plat, $cnt.Data, $verb, $cnt.Warn)
    if ((-not $Dry) -and $cnt.Core -gt 0) { Write-Log ((L 'allIn') -f $base) }
    return $cnt
}

# ---------------------------------------------------------------- Rückgängig

function Get-Runs {
    $td = Get-DelRoot
    $runs = @()
    if (Test-Path -LiteralPath $td) {
        foreach ($d in (Get-ChildItem -LiteralPath $td -Directory | Sort-Object Name -Descending)) {
            $cores = 0
            $cd = Join-Path $d.FullName 'Cores'
            if (Test-Path -LiteralPath $cd) { $cores = @(Get-ChildItem -LiteralPath $cd -Directory).Count }
            $bytes = Get-FolderBytes $d.FullName
            $runs += [pscustomobject]@{ Name = $d.Name; Path = $d.FullName; Cores = $cores; Bytes = $bytes }
        }
    }
    return $runs
}

function Invoke-Restore([string]$RunPath, [bool]$ResetSkip) {
    $root = $global:PA.Root
    $names = @()
    $cd = Join-Path $RunPath 'Cores'
    if (Test-Path -LiteralPath $cd) { $names = @(Get-ChildItem -LiteralPath $cd -Directory | ForEach-Object { $_.Name }) }
    $pairs = @(
        @{ S = (Join-Path $RunPath 'Cores');     D = (Join-Path $root 'Cores') },
        @{ S = (Join-Path $RunPath 'Assets');    D = (Join-Path $root 'Assets') },
        @{ S = (Join-Path $RunPath 'Platforms'); D = (Join-Path $root 'Platforms') }
    )
    foreach ($sub in @('Settings', 'Presets', 'Memories', 'Saves')) {
        $pairs += @{ S = (Join-Path (Join-Path $RunPath 'Daten') $sub); D = (Join-Path $root $sub) }
    }
    foreach ($p in $pairs) {
        if (Test-Path -LiteralPath $p.S) {
            Write-Log ((L 'rBack') -f $p.S.Substring($RunPath.Length + 1))
            if (-not (Test-Path -LiteralPath $p.D)) { New-Item -ItemType Directory -Force -Path $p.D | Out-Null }
            & robocopy $p.S $p.D /E /MOVE /XC /XN /XO /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
            if ($LASTEXITCODE -ge 8) { throw ((L 'rErr') -f $LASTEXITCODE, $p.S) }
        }
    }
    if ($ResetSkip -and $names.Count -gt 0) {
        [void](Set-UpdaterSkip $names $false $false (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'))
    }
    $left = @(Get-ChildItem -LiteralPath $RunPath -Recurse -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'protokoll.csv' })
    if ($left.Count -eq 0) {
        Remove-Item -LiteralPath $RunPath -Recurse -Force
        Write-Log (L 'rDone')
    } else {
        Write-Log ((L 'rLeft') -f $left.Count)
    }
}

function Update-Locks {
    $td = Get-DelRoot
    $names = @()
    if (Test-Path -LiteralPath $td) {
        foreach ($run in (Get-ChildItem -LiteralPath $td -Directory)) {
            $cd = Join-Path $run.FullName 'Cores'
            if (Test-Path -LiteralPath $cd) { $names += @(Get-ChildItem -LiteralPath $cd -Directory | ForEach-Object { $_.Name }) }
        }
    }
    $names = @($names | Sort-Object -Unique)
    if ($names.Count -eq 0) { Write-Log (L 'lockNone'); return }
    [void](Set-UpdaterSkip $names $true $false (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'))
}

function Get-GitHubLink($r, [bool]$Profile) {
    $url = [string]$r.Url
    $author = ([string]$r.Author).Trim()
    $m = [regex]::Match($url, '^https?://(www\.)?github\.com/([^/\s]+)', 'IgnoreCase')
    if ($Profile) {
        if ($m.Success) { return ('https://github.com/' + $m.Groups[2].Value) }
        if ($author -match '^[A-Za-z0-9][A-Za-z0-9-]*$') { return ('https://github.com/' + $author) }
        return ''
    }
    if ($url -match '^https?://') { return $url }
    if ($author -match '^[A-Za-z0-9][A-Za-z0-9-]*$') { return ('https://github.com/' + $author) }
    return ''
}

function Get-DelRoot {
    $c = ([string]$global:PA.DelDir).Trim()
    if ($c -ne '') { return $c }
    return (Join-Path $global:PA.Root '_to_delete')
}

function Save-Settings {
    try {
        if (-not (Test-Path -LiteralPath $global:PA.DataDir)) { New-Item -ItemType Directory -Force -Path $global:PA.DataDir | Out-Null }
        $txt = 'lang=' + $global:PA.LangIdx + "`r`n" + 'deldir=' + ([string]$global:PA.DelDir).Trim() + "`r`n" + 'backdir=' + ([string]$global:PA.BackDir).Trim() + "`r`n"
        [System.IO.File]::WriteAllText((Join-Path $global:PA.DataDir 'settings.txt'), $txt, (New-Object System.Text.UTF8Encoding($false)))
    } catch { }
}

# ---------------------------------------------------------------- Core-Bilder, Beschreibungen, Bibliothek

function Read-CoreLines([string]$raw, $info, $plats) {
    foreach ($line in ($raw -split "`n")) {
        $l = $line.TrimEnd("`r")
        if ($l.Length -lt 3) { continue }
        $p = $l.Split('|')
        if ($p.Count -lt 3) { continue }
        if ($p[0] -eq '@P') { $plats[$p[1]] = $p[2]; continue }
        $info[$p[0]] = @{ Desc = $p[1]; Png = $p[2] }
    }
}

function Load-CoreData {
    $info = @{}
    $plats = @{}
    Read-CoreLines ([string]$global:PA.CoreRaw) $info $plats
    $cache = Join-Path $global:PA.DataDir 'coredata.txt'
    if (Test-Path -LiteralPath $cache) {
        try { Read-CoreLines ([System.IO.File]::ReadAllText($cache, [System.Text.Encoding]::UTF8)) $info $plats } catch { }
    }
    $global:PA.Info = $info
    $global:PA.PlatNames = $plats
}

function Save-CoreCache {
    if (-not (Test-Path -LiteralPath $global:PA.DataDir)) { New-Item -ItemType Directory -Force -Path $global:PA.DataDir | Out-Null }
    $lines = New-Object System.Collections.ArrayList
    foreach ($k in ($global:PA.Info.Keys | Sort-Object)) {
        [void]$lines.Add(($k + '|' + $global:PA.Info[$k].Desc + '|' + $global:PA.Info[$k].Png))
    }
    foreach ($k in ($global:PA.PlatNames.Keys | Sort-Object)) {
        [void]$lines.Add('@P|' + $k + '|' + $global:PA.PlatNames[$k])
    }
    [System.IO.File]::WriteAllText((Join-Path $global:PA.DataDir 'coredata.txt'), (($lines -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding($false)))
}

function Refresh-Library {
    $url = 'https://github.com/openfpga-library/analogue-pocket/archive/refs/heads/main.zip'
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('pocket_library_' + [guid]::NewGuid().ToString('N') + '.zip')
    Set-Status (L 'libDl')
    Write-Log (L 'libDl')
    try {
        $wc = New-Object System.Net.WebClient
        $wc.Headers.Add('User-Agent', 'PocketAufraeumer')
        $wc.DownloadFile($url, $tmp)
        $wc.Dispose()
        Set-Status (L 'libRead')
        $descs = @{}; $pngs = @{}; $pn = @{}
        $zip = [System.IO.Compression.ZipFile]::OpenRead($tmp)
        try {
            foreach ($e in $zip.Entries) {
                $n = $e.FullName
                if ($n -match '^[^/]+/_data/cores/(.+)\.yml$') {
                    $id = $Matches[1]
                    if ($id -match '[|\r\n]') { continue }
                    $sr = New-Object System.IO.StreamReader($e.Open(), [System.Text.Encoding]::UTF8)
                    $t = $sr.ReadToEnd(); $sr.Dispose()
                    $d = ''
                    $m = [regex]::Match($t, '(?s)metadata:.*?\r?\n\s+description: ([^\r\n]*)\r?\n')
                    if ($m.Success) {
                        $d = $m.Groups[1].Value.Trim()
                        if ($d.Length -gt 1 -and ($d[0] -eq "'" -or $d[0] -eq '"') -and $d[$d.Length - 1] -eq $d[0]) { $d = $d.Substring(1, $d.Length - 2) }
                        $d = $d.Replace('|', '/').Replace("''", "'")
                        if ($d.Length -gt 90) { $d = $d.Substring(0, 88) + '..' }
                    }
                    $descs[$id] = $d
                }
                elseif ($n -match '^[^/]+/assets/images/authors/(.+)\.png$') {
                    $id = $Matches[1]
                    if (($id -match '[|\r\n]') -or ($e.Length -gt 200000)) { continue }
                    $st = $e.Open(); $ms = New-Object System.IO.MemoryStream
                    $st.CopyTo($ms); $st.Dispose()
                    $pngs[$id] = [Convert]::ToBase64String($ms.ToArray()); $ms.Dispose()
                }
                elseif ($n -match '^[^/]+/_data/platforms/(.+)\.yml$') {
                    $pid2 = $Matches[1]
                    $sr = New-Object System.IO.StreamReader($e.Open(), [System.Text.Encoding]::UTF8)
                    $t = $sr.ReadToEnd(); $sr.Dispose()
                    $m = [regex]::Match($t, '(?m)^name: ([^\r\n]*)\r?$')
                    if ($m.Success -and ($pid2 -notmatch '[|\r\n]')) {
                        $nm = $m.Groups[1].Value.Trim()
                        if ($nm.Length -gt 1 -and ($nm[0] -eq "'" -or $nm[0] -eq '"') -and $nm[$nm.Length - 1] -eq $nm[0]) { $nm = $nm.Substring(1, $nm.Length - 2) }
                        $pn[$pid2] = $nm.Replace('|', '/').Replace("''", "'")
                    }
                }
            }
        } finally { $zip.Dispose() }
    } finally {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
    $added = @()
    $ids = @($descs.Keys) + @($pngs.Keys) | Sort-Object -Unique
    foreach ($id in $ids) {
        $d = ''; if ($descs.ContainsKey($id)) { $d = $descs[$id] }
        $p = ''; if ($pngs.ContainsKey($id)) { $p = $pngs[$id] }
        if (-not $d -and -not $p) { continue }
        if (-not $global:PA.Info.ContainsKey($id)) { $added += $id }
        else {
            if (-not $d) { $d = $global:PA.Info[$id].Desc }
            if (-not $p) { $p = $global:PA.Info[$id].Png }
        }
        $global:PA.Info[$id] = @{ Desc = $d; Png = $p }
    }
    foreach ($k in $pn.Keys) { $global:PA.PlatNames[$k] = $pn[$k] }
    Save-CoreCache
    Write-Log ((L 'libDone') -f $global:PA.Info.Count, $added.Count)
    foreach ($id in ($added | Select-Object -First 60)) {
        $sfx = ''
        if ($global:PA.ByName.Count -gt 0 -and -not $global:PA.ByName.ContainsKey($id)) { $sfx = (L 'libNotOnCard') }
        Write-Log ((L 'libNew') -f $id, $sfx)
    }
    if ($added.Count -gt 60) { Write-Log ('  ... +' + ($added.Count - 60)) }
    Write-Log (L 'libHowInstall')
    return $added.Count
}

function New-CoreIcon([string]$name, [string]$b64) {
    $bmp = New-Object System.Drawing.Bitmap(40, 40)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $g.Clear([System.Drawing.Color]::FromArgb(255, 24, 24, 28))
        $done = $false
        if ($b64) {
            try {
                $bytes = [Convert]::FromBase64String($b64)
                $ms = New-Object System.IO.MemoryStream(, $bytes)
                $img = [System.Drawing.Image]::FromStream($ms)
                $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
                $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
                $g.DrawImage($img, 2, 2, 36, 36)
                $img.Dispose(); $ms.Dispose()
                $done = $true
            } catch { $done = $false }
        }
        if (-not $done) {
            $author = $name; $core = $name
            $dot = $name.IndexOf('.')
            if ($dot -gt 0) { $author = $name.Substring(0, $dot); $core = $name.Substring($dot + 1) }
            $h = 0
            foreach ($ch in $author.ToCharArray()) { $h = ($h * 31 + [int]$ch) % 997 }
            $pal = @(
                [System.Drawing.Color]::FromArgb(255, 70, 110, 160), [System.Drawing.Color]::FromArgb(255, 150, 80, 80),
                [System.Drawing.Color]::FromArgb(255, 80, 140, 100), [System.Drawing.Color]::FromArgb(255, 140, 110, 60),
                [System.Drawing.Color]::FromArgb(255, 110, 85, 150), [System.Drawing.Color]::FromArgb(255, 60, 130, 140),
                [System.Drawing.Color]::FromArgb(255, 150, 90, 130), [System.Drawing.Color]::FromArgb(255, 100, 100, 100)
            )
            $br = New-Object System.Drawing.SolidBrush($pal[$h % $pal.Count])
            $g.FillRectangle($br, 3, 3, 34, 34)
            $br.Dispose()
            $txt = $core.Substring(0, [math]::Min(2, $core.Length)).ToUpper()
            $font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
            $sf = New-Object System.Drawing.StringFormat
            $sf.Alignment = [System.Drawing.StringAlignment]::Center
            $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
            $rect = New-Object System.Drawing.RectangleF(0, 0, 40, 40)
            $g.DrawString($txt, $font, [System.Drawing.Brushes]::White, $rect, $sf)
            $font.Dispose(); $sf.Dispose()
        }
    } finally { $g.Dispose() }
    return $bmp
}

# ---------------------------------------------------------------- Saves sichern

function Get-SaveEntries {
    $root = $global:PA.Root
    $defs = @(
        @{ G = 'sGroupSaves'; Base = 'Saves' },
        @{ G = 'sGroupStates'; Base = 'Memories\Save States' },
        @{ G = 'sGroupSettings'; Base = 'Settings' },
        @{ G = 'sGroupPresets'; Base = 'Presets' }
    )
    $list = @()
    foreach ($d in $defs) {
        $bp = Join-Path $root $d.Base
        if (-not (Test-Path -LiteralPath $bp -PathType Container)) { continue }
        foreach ($sub in @(Get-ChildItem -LiteralPath $bp -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
            $files = @(Get-ChildItem -LiteralPath $sub.FullName -Recurse -File -Force -ErrorAction SilentlyContinue)
            if ($files.Count -eq 0) { continue }
            $sum = ($files | Measure-Object -Property Length -Sum).Sum
            $list += [pscustomobject]@{ Group = $d.G; Rel = ($d.Base + '\' + $sub.Name); Files = $files.Count; Bytes = [long]$sum }
        }
    }
    return $list
}

function Invoke-Backup($Entries, [string]$DestDir) {
    $root = $global:PA.Root
    if (-not (Test-Path -LiteralPath $DestDir)) { New-Item -ItemType Directory -Force -Path $DestDir | Out-Null }
    $stamp = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
    $zipPath = Join-Path $DestDir ('Pocket_Backup_' + $stamp + '.zip')
    Write-Log ((L 'sCreating') -f $zipPath)
    $zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
    $n = 0; $fail = 0
    try {
        foreach ($e in $Entries) {
            $dir = Join-Path $root $e.Rel
            foreach ($f in @(Get-ChildItem -LiteralPath $dir -Recurse -File -Force -ErrorAction SilentlyContinue)) {
                $rel = $f.FullName.Substring($root.Length).TrimStart('\')
                $entryName = $rel.Replace('\', '/')
                try {
                    [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, $entryName, [System.IO.Compression.CompressionLevel]::Optimal)
                    $n++
                } catch {
                    $fail++
                    Write-Log ((L 'sFailFile') -f $rel, $_.Exception.Message)
                }
                if (($n % 25) -eq 0) { Set-Status ((L 'sBacking') -f $n) }
            }
            Write-Log ((L 'sDoneFolder') -f $e.Rel)
        }
    } finally { $zip.Dispose() }
    $check = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
    $cnt = $check.Entries.Count
    $check.Dispose()
    $size = (Get-Item -LiteralPath $zipPath).Length
    Write-Log ((L 'sDoneLog') -f $n, $cnt, $fail, (Format-Size $size))
    return @{ Path = $zipPath; Count = $n; Fail = $fail; InZip = $cnt }
}

function Invoke-RestoreBackup([string]$ZipPath, [bool]$Overwrite) {
    $rootFull = [System.IO.Path]::GetFullPath($global:PA.Root)
    if (-not $rootFull.EndsWith('\')) { $rootFull += '\' }
    $allowed = @('Saves', 'Memories', 'Settings', 'Presets')
    $zip = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
    $n = 0; $skipExist = 0; $skipOther = 0
    try {
        foreach ($e in $zip.Entries) {
            if ([string]::IsNullOrEmpty($e.Name)) { continue }
            $parts = $e.FullName.Split('/')
            if ($allowed -notcontains $parts[0]) { $skipOther++; continue }
            $dest = [System.IO.Path]::GetFullPath((Join-Path $rootFull ($e.FullName.Replace('/', '\'))))
            if (-not $dest.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase)) { $skipOther++; continue }
            if ((Test-Path -LiteralPath $dest) -and (-not $Overwrite)) { $skipExist++; continue }
            $parent = Split-Path -Parent $dest
            if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
            $n++
            if (($n % 25) -eq 0) { Set-Status ((L 'sRestProg') -f $n) }
        }
    } finally { $zip.Dispose() }
    Write-Log ((L 'sRestRes') -f $n, $skipExist, $skipOther)
}

# ---------------------------------------------------------------- Core-Updates

function Get-CoreInventory {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
    Add-Type -AssemblyName System.Web.Extensions
    $wc = New-Object System.Net.WebClient
    $wc.Encoding = [System.Text.Encoding]::UTF8
    $wc.Headers.Add('User-Agent', 'PocketOrganizer')
    try { $txt = $wc.DownloadString('https://openfpga-cores-inventory.github.io/analogue-pocket/api/v3/cores.json') } finally { $wc.Dispose() }
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer
    $ser.MaxJsonLength = [int]::MaxValue
    $ser.RecursionLimit = 200
    $doc = $ser.DeserializeObject($txt)
    $res = @{}
    foreach ($c in $doc['data']) {
        $id = [string]$c['id']
        if ($id -eq '') { continue }
        $best = $null; $bestDate = ''
        foreach ($r in $c['releases']) {
            $dr = ''
            try { $dr = [string]$r['core']['metadata']['date_release'] } catch { }
            if (($null -eq $best) -or ([string]::CompareOrdinal($dr, $bestDate) -gt 0)) { $best = $r; $bestDate = $dr }
        }
        if ($null -eq $best) { continue }
        $url = ''; $ver = ''; $lic = $false
        try { $url = [string]$best['download_url'] } catch { }
        try { $ver = [string]$best['core']['metadata']['version'] } catch { }
        try { $lic = [bool]$best['requires_license'] } catch { }
        if ($url -eq '') { continue }
        $pls = ''
        try { $pls = (@($best['core']['metadata']['platform_ids'] | ForEach-Object { [string]$_ }) -join ',') } catch { }
        $ro = ''; $rn = ''
        try { $ro = [string]$c['repository']['owner']; $rn = [string]$c['repository']['name'] } catch { }
        $res[$id] = @{ Id = $id; Url = $url; Ver = $ver; Date = $bestDate; Lic = $lic; Owner = $ro; Repo = $rn; Plats = $pls }
    }
    return $res
}

function Get-InstalledCore([string]$root, [string]$id) {
    $cj = Join-Path (Join-Path (Join-Path $root 'Cores') $id) 'core.json'
    if (-not (Test-Path -LiteralPath $cj)) { return $null }
    $ver = ''; $date = ''
    try {
        $j = (Get-Content -LiteralPath $cj -Raw -Encoding UTF8) | ConvertFrom-Json
        $ver = [string]$j.core.metadata.version
        $date = [string]$j.core.metadata.date_release
    } catch { }
    return @{ Ver = $ver; Date = $date }
}

function Get-UpdStatus($inst, $inv) {
    if ($null -eq $inst) { return 'new' }
    $a = $inst.Ver.Trim().TrimStart('v', 'V').ToLowerInvariant()
    $b = ([string]$inv.Ver).Trim().TrimStart('v', 'V').ToLowerInvariant()
    if ($a -eq $b) { return 'ok' }
    if (($inst.Date -ne '') -and ($inv.Date -ne '') -and ([string]::CompareOrdinal($inv.Date, $inst.Date) -lt 0)) { return 'ok' }
    return 'upd'
}

function Install-CoreRelease([string]$id, [string]$url, [bool]$withTools, [string]$stamp) {
    $root = $global:PA.Root
    $res = @{ Ok = $false; Written = 0; Skipped = 0; Failed = 0; Err = '' }
    $rels = New-Object System.Collections.ArrayList
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('pocket_core_' + [guid]::NewGuid().ToString('N') + '.zip')
    try {
        $wc = New-Object System.Net.WebClient
        $wc.Headers.Add('User-Agent', 'PocketOrganizer')
        try { $wc.DownloadFile($url, $tmp) } finally { $wc.Dispose() }
        $rootFull = [System.IO.Path]::GetFullPath($root).TrimEnd('\') + '\'
        $zip = [System.IO.Compression.ZipFile]::OpenRead($tmp)
        try {
            foreach ($e in $zip.Entries) {
                $n = $e.FullName.Replace('\', '/')
                if ($n.EndsWith('/')) { continue }
                $m = [regex]::Match($n, '^(?:[^/]+/)??(Cores|Assets|Platforms|Tools)/(.+)$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                if (-not $m.Success) { continue }
                $cat = $m.Groups[1].Value.ToLowerInvariant()
                if ($cat -eq 'tools' -and (-not $withTools)) { continue }
                $catName = (Get-Culture).TextInfo.ToTitleCase($cat)
                $rel = $catName + '\' + $m.Groups[2].Value.Replace('/', '\')
                if ($cat -ne 'tools') { [void]$rels.Add($rel) }
                try {
                    $dest = [System.IO.Path]::GetFullPath((Join-Path $root $rel))
                    if (-not $dest.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase)) { $res.Failed++; continue }
                    $exists = Test-Path -LiteralPath $dest
                    $own = $false
                    if ($cat -eq 'assets') { $sp = $m.Groups[2].Value.Replace('/', '\').Split('\'); if (($sp.Count -ge 3) -and ($sp[1] -ine 'common')) { $own = $true } }
                    if ($exists -and ($cat -ne 'cores') -and (-not $own)) { $res.Skipped++; continue }
                    $dd = [System.IO.Path]::GetDirectoryName($dest)
                    if (-not (Test-Path -LiteralPath $dd)) { New-Item -ItemType Directory -Force -Path $dd | Out-Null }
                    if ($exists) { try { [System.IO.File]::SetAttributes($dest, [System.IO.FileAttributes]::Normal) } catch { } }
                    [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
                    $res.Written++
                } catch { $res.Failed++ }
            }
        } finally { $zip.Dispose() }
        $res.Ok = $true
        try {
            $md = Join-Path $env:LOCALAPPDATA 'PocketAufraeumer\manifests'
            if (-not (Test-Path -LiteralPath $md)) { New-Item -ItemType Directory -Force -Path $md | Out-Null }
            [System.IO.File]::WriteAllLines((Join-Path $md ($id + '.txt')), [string[]]@($rels), (New-Object System.Text.UTF8Encoding($false)))
        } catch { }
    } catch {
        $res.Err = $_.Exception.Message
    } finally {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
    return $res
}

function Get-HttpBytes([string]$url, [long]$from, [long]$to, [int]$suffix) {
    $req = [System.Net.HttpWebRequest]::Create($url)
    $req.UserAgent = 'PocketOrganizer'
    $req.Timeout = 30000
    $req.ReadWriteTimeout = 30000
    if ($suffix -gt 0) { $req.AddRange(-$suffix) } else { $req.AddRange($from, $to) }
    $resp = $req.GetResponse()
    try {
        $total = [long]0
        $cr = [string]$resp.Headers['Content-Range']
        $m = [regex]::Match($cr, '/(\d+)\s*$')
        if ($m.Success) { $total = [long]$m.Groups[1].Value }
        $st = $resp.GetResponseStream()
        $ms = New-Object System.IO.MemoryStream
        $st.CopyTo($ms)
        $st.Dispose()
        return @{ Bytes = $ms.ToArray(); Total = $total }
    } finally { $resp.Close() }
}

function Get-ZipEntriesRange([string]$url) {
    $t = Get-HttpBytes $url 0 0 65536
    $b = $t.Bytes
    $total = [long]$t.Total
    if ($total -le 0) { $total = [long]$b.Length }
    $eocd = -1
    for ($i = $b.Length - 22; $i -ge 0; $i--) {
        if ($b[$i] -eq 0x50 -and $b[$i + 1] -eq 0x4b -and $b[$i + 2] -eq 0x05 -and $b[$i + 3] -eq 0x06) { $eocd = $i; break }
    }
    if ($eocd -lt 0) { throw 'kein ZIP-Verzeichnis gefunden' }
    $cdSize = [System.BitConverter]::ToUInt32($b, $eocd + 12)
    $cdOff = [System.BitConverter]::ToUInt32($b, $eocd + 16)
    if ($cdSize -eq [uint32]::MaxValue -or $cdOff -eq [uint32]::MaxValue) { throw 'ZIP64' }
    $tailStart = $total - $b.Length
    if ([long]$cdOff -ge $tailStart) {
        $cd = New-Object byte[] $cdSize
        [System.Array]::Copy($b, ([long]$cdOff - $tailStart), $cd, 0, $cdSize)
    } else {
        $r = Get-HttpBytes $url ([long]$cdOff) ([long]$cdOff + [long]$cdSize - 1) 0
        $cd = $r.Bytes
    }
    $list = New-Object System.Collections.ArrayList
    $p = 0
    while (($p + 46) -le $cd.Length -and $cd[$p] -eq 0x50 -and $cd[$p + 1] -eq 0x4b -and $cd[$p + 2] -eq 0x01 -and $cd[$p + 3] -eq 0x02) {
        $usz = [System.BitConverter]::ToUInt32($cd, $p + 24)
        $nl = [System.BitConverter]::ToUInt16($cd, $p + 28)
        $el = [System.BitConverter]::ToUInt16($cd, $p + 30)
        $cl = [System.BitConverter]::ToUInt16($cd, $p + 32)
        $name = [System.Text.Encoding]::UTF8.GetString($cd, $p + 46, $nl)
        $p += 46 + $nl + $el + $cl
        [void]$list.Add(@{ Name = $name; Size = [long]$usz })
    }
    return $list
}

function Get-ZipEntriesFull([string]$url) {
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('pocket_peek_' + [guid]::NewGuid().ToString('N') + '.zip')
    try {
        $wc = New-Object System.Net.WebClient
        $wc.Headers.Add('User-Agent', 'PocketOrganizer')
        try { $wc.DownloadFile($url, $tmp) } finally { $wc.Dispose() }
        $zip = [System.IO.Compression.ZipFile]::OpenRead($tmp)
        $list = New-Object System.Collections.ArrayList
        try { foreach ($e in $zip.Entries) { [void]$list.Add(@{ Name = $e.FullName; Size = [long]$e.Length }) } } finally { $zip.Dispose() }
        return $list
    } finally {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
}

function Get-ReleaseContent([string]$url) {
    if (-not $global:PA.RelCache) { $global:PA.RelCache = @{} }
    if ($global:PA.RelCache.ContainsKey($url)) { return $global:PA.RelCache[$url] }
    $res = @{ Kind = 'unknown'; Files = 0; Bytes = [long]0; Err = ''; Builder = $false }
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
    $entries = $null
    $err1 = ''
    try { $entries = Get-ZipEntriesRange $url } catch { $err1 = $_.Exception.Message }
    if ($null -eq $entries) {
        try { $entries = Get-ZipEntriesFull $url } catch { $res.Err = ($err1 + ' / ' + $_.Exception.Message) }
    }
    if ($null -ne $entries) {
        $files = 0; $bytes = [long]0; $hasAssets = $false
        $skipExt = $global:PA.AllowedExt
        foreach ($en in $entries) {
            $name = ([string]$en.Name).Replace('\', '/')
            if ($name.EndsWith('/')) { continue }
            if (-not [regex]::IsMatch($name, '^(?:[^/]+/)??Assets/(.+)$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) { continue }
            $hasAssets = $true
            $ext = [System.IO.Path]::GetExtension($name).ToLowerInvariant()
            if ($skipExt -contains $ext) { continue }
            $files++; $bytes += [long]$en.Size
        }
        foreach ($en in $entries) {
            $nm2 = ([string]$en.Name).Replace('\', '/')
            if ($nm2 -match '(?i)(^|/)Tools/.*(build|conver|rom|dump|extract|make)') { $res.Builder = $true; break }
        }
        $res.Files = $files; $res.Bytes = $bytes
        if ($files -gt 0 -and $bytes -ge 262144) { $res.Kind = 'games' }
        elseif ($hasAssets) { $res.Kind = 'launcher' }
        else { $res.Kind = 'none' }
    }
    $global:PA.RelCache[$url] = $res
    return $res
}

function Get-ReadmeHint([string]$owner, [string]$repo) {
    if (-not $global:PA.ReadmeCache) { $global:PA.ReadmeCache = @{} }
    $key = $owner + '/' + $repo
    if ($global:PA.ReadmeCache.ContainsKey($key)) { return $global:PA.ReadmeCache[$key] }
    $res = @{ Kind = 'unknown' }
    if (($owner -ne '') -and ($repo -ne '')) {
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
        $txt = $null
        foreach ($fn in @('README.md', 'readme.md', 'Readme.md', 'README.txt', 'README')) {
            try {
                $wc = New-Object System.Net.WebClient
                $wc.Encoding = [System.Text.Encoding]::UTF8
                $wc.Headers.Add('User-Agent', 'PocketOrganizer')
                try { $txt = $wc.DownloadString('https://raw.githubusercontent.com/' + $owner + '/' + $repo + '/HEAD/' + $fn) } finally { $wc.Dispose() }
                if ($txt) { break }
            } catch { $txt = $null }
        }
        if ($txt) {
            if ($txt.Length -gt 400000) { $txt = $txt.Substring(0, 400000) }
            $neg = @(
                '(roms?|games?|game files?|game data|assets?|carts?|cartridges?|images?|bios|dumps?|discs?|isos?|firmware)\W+(?:\w+\W+){0,4}?(is|are)?\s*(not|n.t)\s+(included|provided|supplied|bundled|distributed|shipped)',
                '\b(it|they|these|those|both)\s+(is|are)?\s*(not|n.t)\s+(included|provided|supplied|bundled)',
                '(is|are)\s+not\s+(included|provided|supplied|bundled|covered by this license)',
                '(not|n.t|no)\s+(include|provide|supply|bundle|distribute|ship)\w*\W+(?:\w+\W+){0,4}?(roms?|games?|game files?)',
                'bring your own|\bbyo\b|\bbyor\b',
                '(you|users?)\s+(must|need to|have to|will need to|should)\s+(provide|supply|obtain|dump|bring|source|acquire|get)\w*\W+(?:\w+\W+){0,6}?(roms?|games?|game files?|data|bios)',
                '(your own|legally)\s+(obtained\s+|acquired\s+|dumped\s+)?(roms?|dumps?|copies|game files?)',
                '\bno\s+(roms?|games?)\s+(are\s+)?(included|provided)',
                'roms?\s+(must|need to|have to|has to)\s+be\s+(provided|supplied|obtained|added|placed|copied)'
            )
            $pos = @(
                '(roms?|games?|game files?)\W+(?:\w+\W+){0,4}?(included|bundled|provided|shipped)',
                'includes?\W+(?:\w+\W+){0,4}?(roms?|games?|game files?)',
                'homebrew|freeware|public domain|open[- ]source game|free games?'
            )
            $nc = 0; $pc = 0; $snip = ''
            foreach ($p in $neg) {
                $m = [regex]::Match($txt, $p, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                if ($m.Success) { $nc++; if (-not $snip) { $snip = $m.Value } }
            }
            foreach ($p in $pos) {
                foreach ($m in [regex]::Matches($txt, $p, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
                    if ($m.Value -match "(?i)\bnot\b|n.t\b|\bno\b|never") { continue }
                    $pc++; if (-not $snip) { $snip = $m.Value }
                    break
                }
            }
            $bld = $false; $bsn = ''
            $bm = [regex]::Match($txt, '(rom|game)[ _-]?builder|rombuilder|build (the |your )?(roms?|games?)|(scripts?|tools?) (to|for) (build|create|generate|convert|extract|dump)\w* (the |your )?\w*\s?(roms?|games?|assets?)|extract(ing)? (the )?(roms?|games?|assets?) from|convert(ing)? (your )?(roms?|games?|isos?|discs?|cdi|gdi)|make_?rom', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            if ($bm.Success) { $bld = $true; $bsn = ($bm.Value -replace '\s+', ' ').Trim() }
            $snip = ($snip -replace '\s+', ' ').Trim()
            if ($snip.Length -gt 70) { $snip = $snip.Substring(0, 68) + '..' }
            if (($nc -gt 0) -and ($pc -eq 0)) { $res = @{ Kind = 'no'; Snip = $snip } }
            elseif (($pc -gt 0) -and ($nc -eq 0)) { $res = @{ Kind = 'yes'; Snip = $snip } }
            elseif (($pc -gt 0) -and ($nc -gt 0)) { $res = @{ Kind = 'mixed'; Snip = $snip } }
            else { $res = @{ Kind = 'none'; Snip = '' } }
            $res.Builder = $bld; $res.BSnip = $bsn
        }
    }
    $global:PA.ReadmeCache[$key] = $res
    return $res
}

function Get-PlatformInventory {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
    Add-Type -AssemblyName System.Web.Extensions
    $wc = New-Object System.Net.WebClient
    $wc.Encoding = [System.Text.Encoding]::UTF8
    $wc.Headers.Add('User-Agent', 'PocketOrganizer')
    try { $txt = $wc.DownloadString('https://openfpga-cores-inventory.github.io/analogue-pocket/api/v3/platforms.json') } finally { $wc.Dispose() }
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer
    $ser.MaxJsonLength = [int]::MaxValue
    $doc = $ser.DeserializeObject($txt)
    $res = @{}
    foreach ($p in $doc['data']) {
        $id = [string]$p['id']
        if ($id -eq '') { continue }
        $res[$id] = @{ Id = $id; Name = [string]$p['name']; Cat = [string]$p['category'] }
    }
    return $res
}

function Get-CoreFiles([string]$id) {
    $mf = Join-Path (Join-Path $env:LOCALAPPDATA 'PocketAufraeumer\manifests') ($id + '.txt')
    if (Test-Path -LiteralPath $mf) {
        $l = @([System.IO.File]::ReadAllLines($mf) | Where-Object { $_ })
        if ($l.Count -gt 0) { return $l }
    }
    try {
        if (-not $global:PA.InvCache) { $global:PA.InvCache = Get-CoreInventory }
        if (-not $global:PA.InvCache.ContainsKey($id)) { return $null }
        $url = [string]$global:PA.InvCache[$id].Url
        if ($url -eq '') { return $null }
        try { $ents = Get-ZipEntriesRange $url } catch { $ents = Get-ZipEntriesFull $url }
    } catch { return $null }
    $out = New-Object System.Collections.ArrayList
    foreach ($e in $ents) {
        $n = ([string]$e.Name).Replace('\', '/')
        if ($n.EndsWith('/')) { continue }
        $m = [regex]::Match($n, '^(?:[^/]+/)??(Cores|Assets|Platforms)/(.+)$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if (-not $m.Success) { continue }
        $cat = (Get-Culture).TextInfo.ToTitleCase($m.Groups[1].Value.ToLowerInvariant())
        [void]$out.Add($cat + '\' + $m.Groups[2].Value.Replace('/', '\'))
    }
    return @($out)
}

# ---------------------------------------------------------------- Oberflaeche

function New-Flow([int]$x, [int]$y, [int]$w, [int]$h) {
    $f = New-Object System.Windows.Forms.FlowLayoutPanel
    $f.Location = New-Object System.Drawing.Point($x, $y)
    $f.Size = New-Object System.Drawing.Size($w, $h)
    $f.WrapContents = $false
    $f.FlowDirection = [System.Windows.Forms.FlowDirection]::LeftToRight
    $f.Anchor = 'Bottom,Left'
    return $f
}
function New-Cb([bool]$checked) {
    $c = New-Object System.Windows.Forms.CheckBox
    $c.Checked = $checked
    $c.AutoSize = $true
    $c.Margin = New-Object System.Windows.Forms.Padding(0, 3, 16, 3)
    return $c
}
function New-Btn([int]$h) {
    $b = New-Object System.Windows.Forms.Button
    $b.AutoSize = $true
    $b.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $b.MinimumSize = New-Object System.Drawing.Size(0, $h)
    $b.Padding = New-Object System.Windows.Forms.Padding(8, 2, 8, 2)
    $b.Margin = New-Object System.Windows.Forms.Padding(0, 0, 8, 0)
    return $b
}

try {
    $sfile = Join-Path $global:PA.DataDir 'settings.txt'
    if (Test-Path -LiteralPath $sfile) {
        $mm = [regex]::Match((Get-Content -LiteralPath $sfile -Raw), 'lang=(\d)')
        if ($mm.Success) { $li = [int]$mm.Groups[1].Value; if ($li -ge 0 -and $li -le 2) { $global:PA.LangIdx = $li } }
        $dm = [regex]::Match((Get-Content -LiteralPath $sfile -Raw), '(?m)^deldir=(.*?)\r?$')
        if ($dm.Success) { $global:PA.DelDir = $dm.Groups[1].Value.Trim() }
        $bm2 = [regex]::Match((Get-Content -LiteralPath $sfile -Raw), '(?m)^backdir=(.*?)\r?$')
        if ($bm2.Success) { $global:PA.BackDir = $bm2.Groups[1].Value.Trim() }
    } else {
        $two = [System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName
        if ($two -eq 'de') { $global:PA.LangIdx = 0 } elseif ($two -eq 'es') { $global:PA.LangIdx = 2 } else { $global:PA.LangIdx = 1 }
    }
} catch { }

$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$form = New-Object System.Windows.Forms.Form
$form.Size = New-Object System.Drawing.Size(1120, ([math]::Min(850, $wa.Height)))
$form.MinimumSize = New-Object System.Drawing.Size(1000, 600)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Location = New-Object System.Drawing.Point(12, 17)
$lbl.AutoSize = $true
$form.Controls.Add($lbl)

$combo = New-Object System.Windows.Forms.ComboBox
$combo.DropDownStyle = 'DropDownList'
$combo.Location = New-Object System.Drawing.Point(190, 13)
$combo.Width = 80
$form.Controls.Add($combo)

$btnFind = New-Object System.Windows.Forms.Button
$btnFind.Location = New-Object System.Drawing.Point(280, 11)
$btnFind.Size = New-Object System.Drawing.Size(90, 28)
$form.Controls.Add($btnFind)

$btnScan = New-Object System.Windows.Forms.Button
$btnScan.Location = New-Object System.Drawing.Point(380, 11)
$btnScan.Size = New-Object System.Drawing.Size(200, 28)
$btnScan.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($btnScan)

$btnImg = New-Object System.Windows.Forms.Button
$btnImg.Location = New-Object System.Drawing.Point(590, 11)
$btnImg.Size = New-Object System.Drawing.Size(110, 28)
$form.Controls.Add($btnImg)

$lblLang = New-Object System.Windows.Forms.Label
$lblLang.Location = New-Object System.Drawing.Point(870, 17)
$lblLang.AutoSize = $true
$lblLang.Anchor = 'Top,Right'
$form.Controls.Add($lblLang)

$cmbLang = New-Object System.Windows.Forms.ComboBox
$cmbLang.DropDownStyle = 'DropDownList'
$cmbLang.Location = New-Object System.Drawing.Point(960, 13)
$cmbLang.Width = 130
$cmbLang.Anchor = 'Top,Right'
[void]$cmbLang.Items.Add('Deutsch')
[void]$cmbLang.Items.Add('English')
[void]$cmbLang.Items.Add('Español')
$cmbLang.SelectedIndex = $global:PA.LangIdx
$form.Controls.Add($cmbLang)

$bannerColor = [System.Drawing.Color]::FromArgb(255, 226, 222, 248)
$pnlBanner = New-Object System.Windows.Forms.Panel
$pnlBanner.Location = New-Object System.Drawing.Point(0, 0)
$pnlBanner.Size = New-Object System.Drawing.Size($form.ClientSize.Width, 46)
$pnlBanner.Anchor = 'Top,Left,Right'
$pnlBanner.BackColor = $bannerColor
$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = 'Tobis Pocket Organizer'
$lblTitle.Font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
$lblTitle.ForeColor = [System.Drawing.Color]::FromArgb(255, 70, 60, 130)
$lblTitle.AutoSize = $true
$lblTitle.Location = New-Object System.Drawing.Point(714, 12)
$pnlBanner.Controls.Add($lblTitle)
$form.Controls.Add($pnlBanner)
$pnlBanner.SendToBack()
$lbl.BackColor = $bannerColor
$lblLang.BackColor = $bannerColor

$tabs = New-Object System.Windows.Forms.TabControl
$tabs.Location = New-Object System.Drawing.Point(12, 52)
$tabs.Size = New-Object System.Drawing.Size(1080, ($form.ClientSize.Height - 52 - 164))
$tabs.Anchor = 'Top,Left,Right,Bottom'
$form.Controls.Add($tabs)

$tab1 = New-Object System.Windows.Forms.TabPage
$tab1.AutoScroll = $true
$tabs.TabPages.Add($tab1)
$tab3 = New-Object System.Windows.Forms.TabPage
$tab3.AutoScroll = $true
$tabs.TabPages.Add($tab3)
$tab2 = New-Object System.Windows.Forms.TabPage
$tabs.TabPages.Add($tab2)
$tab1.UseVisualStyleBackColor = $false; $tab1.BackColor = [System.Drawing.Color]::FromArgb(255, 224, 238, 252)
$tab3.UseVisualStyleBackColor = $false; $tab3.BackColor = [System.Drawing.Color]::FromArgb(255, 252, 228, 237)
$tab2.UseVisualStyleBackColor = $false; $tab2.BackColor = [System.Drawing.Color]::FromArgb(255, 226, 246, 233)
$global:PA.TabCols = @(
    [System.Drawing.Color]::FromArgb(255, 140, 195, 245),
    [System.Drawing.Color]::FromArgb(255, 245, 160, 195),
    [System.Drawing.Color]::FromArgb(255, 140, 215, 165),
    [System.Drawing.Color]::FromArgb(255, 250, 200, 120)
)
$tabs.DrawMode = [System.Windows.Forms.TabDrawMode]::OwnerDrawFixed
$tabs.SizeMode = [System.Windows.Forms.TabSizeMode]::Fixed
$tabs.ItemSize = New-Object System.Drawing.Size(240, 38)
$tabs.Padding = New-Object System.Drawing.Point(16, 6)
$tabs.Add_DrawItem({
    param($s, $e)
    $i = $e.Index
    $base = $global:PA.TabCols[$i]
    $sel = ($i -eq $s.SelectedIndex)
    if (-not $sel) {
        $base = [System.Drawing.Color]::FromArgb(255, [int](($base.R + 255 * 1.2) / 2.2), [int](($base.G + 255 * 1.2) / 2.2), [int](($base.B + 255 * 1.2) / 2.2))
    }
    $br = New-Object System.Drawing.SolidBrush($base)
    $e.Graphics.FillRectangle($br, $e.Bounds)
    $br.Dispose()
    if ($sel) {
        $dk = [System.Drawing.Color]::FromArgb(255, [int]($global:PA.TabCols[$i].R * 0.55), [int]($global:PA.TabCols[$i].G * 0.55), [int]($global:PA.TabCols[$i].B * 0.55))
        $bb = New-Object System.Drawing.SolidBrush($dk)
        $e.Graphics.FillRectangle($bb, $e.Bounds.X, ($e.Bounds.Bottom - 5), $e.Bounds.Width, 5)
        $bb.Dispose()
    }
    $fs = [System.Drawing.FontStyle]::Regular
    if ($sel) { $fs = [System.Drawing.FontStyle]::Bold }
    $f = New-Object System.Drawing.Font('Segoe UI', 10.5, $fs)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $rc = New-Object System.Drawing.RectangleF($e.Bounds.X, $e.Bounds.Y, $e.Bounds.Width, ($e.Bounds.Height - 4))
    $e.Graphics.DrawString($s.TabPages[$i].Text, $f, [System.Drawing.Brushes]::Black, $rc, $sf)
    $f.Dispose(); $sf.Dispose()
})
$tab4 = New-Object System.Windows.Forms.TabPage
$tab4.AutoScroll = $true
$tabs.TabPages.Add($tab4)
$tab4.UseVisualStyleBackColor = $false; $tab4.BackColor = [System.Drawing.Color]::FromArgb(255, 255, 241, 214)

# --- Tab 1
$lblS = New-Object System.Windows.Forms.Label
$lblS.Location = New-Object System.Drawing.Point(10, 13)
$lblS.AutoSize = $true
$tab1.Controls.Add($lblS)

$txtSearch = New-Object System.Windows.Forms.TextBox
$txtSearch.Location = New-Object System.Drawing.Point(70, 9)
$txtSearch.Width = 200
$tab1.Controls.Add($txtSearch)

$lblF = New-Object System.Windows.Forms.Label
$lblF.Location = New-Object System.Drawing.Point(290, 13)
$lblF.AutoSize = $true
$tab1.Controls.Add($lblF)

$cmbFilter = New-Object System.Windows.Forms.ComboBox
$cmbFilter.DropDownStyle = 'DropDownList'
$cmbFilter.Location = New-Object System.Drawing.Point(365, 9)
$cmbFilter.Width = 290
$tab1.Controls.Add($cmbFilter)

$cbGroup = New-Object System.Windows.Forms.CheckBox
$cbGroup.AutoSize = $true
$cbGroup.Location = New-Object System.Drawing.Point(680, 11)
$tab1.Controls.Add($cbGroup)

$imgList = New-Object System.Windows.Forms.ImageList
$imgList.ImageSize = New-Object System.Drawing.Size(40, 40)
$imgList.ColorDepth = [System.Windows.Forms.ColorDepth]::Depth32Bit

function New-CheckImages([int]$sz, $color) {
    $il = New-Object System.Windows.Forms.ImageList
    $il.ImageSize = New-Object System.Drawing.Size($sz, $sz)
    $il.ColorDepth = [System.Windows.Forms.ColorDepth]::Depth32Bit
    foreach ($on in @($false, $true)) {
        $bmp = New-Object System.Drawing.Bitmap($sz, $sz)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g.Clear([System.Drawing.Color]::Transparent)
        $rect = New-Object System.Drawing.Rectangle(2, 2, ($sz - 5), ($sz - 5))
        if ($on) {
            $br = New-Object System.Drawing.SolidBrush($color)
            $g.FillRectangle($br, $rect)
            $br.Dispose()
            $pw = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 2.5)
            $pts = @(
                (New-Object System.Drawing.PointF(($sz * 0.24), ($sz * 0.52))),
                (New-Object System.Drawing.PointF(($sz * 0.43), ($sz * 0.72))),
                (New-Object System.Drawing.PointF(($sz * 0.78), ($sz * 0.28)))
            )
            $g.DrawLines($pw, $pts)
            $pw.Dispose()
        } else {
            $wb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
            $g.FillRectangle($wb, $rect)
            $wb.Dispose()
            $pg = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 110, 110, 110), 1.5)
            $g.DrawRectangle($pg, $rect)
            $pg.Dispose()
        }
        $g.Dispose()
        $il.Images.Add($bmp)
    }
    return $il
}

$lv = New-Object System.Windows.Forms.ListView
$lv.View = 'Details'
$lv.CheckBoxes = $true
$lv.FullRowSelect = $true
$lv.GridLines = $true
$lv.HideSelection = $false
$lv.SmallImageList = $imgList
$lv.Location = New-Object System.Drawing.Point(6, 38)
$lv.Size = New-Object System.Drawing.Size(1058, 262)
$lv.ShowItemToolTips = $true
$lv.StateImageList = (New-CheckImages 24 ([System.Drawing.Color]::FromArgb(255, 205, 70, 60)))
$lv.Anchor = 'Top,Left,Right,Bottom'
[void]$lv.Columns.Add('c1', 230)
[void]$lv.Columns.Add('c2', 200)
[void]$lv.Columns.Add('c3', 90)
[void]$lv.Columns.Add('c4', 60)
[void]$lv.Columns.Add('c5', 80)
[void]$lv.Columns.Add('c6', 170)
[void]$lv.Columns.Add('c7', 100)
[void]$lv.Columns.Add('c8', 160)
[void]$lv.Columns.Add('c9', 80)
$tab1.Controls.Add($lv)

$pnlCb = New-Flow 6 306 1058 28
$cbAssets = New-Cb $true
$cbPlat = New-Cb $true
$cbData = New-Cb $true
$cbSaves = New-Cb $false
foreach ($c in @($cbAssets, $cbPlat, $cbData, $cbSaves)) { $pnlCb.Controls.Add($c) }
$tab1.Controls.Add($pnlCb)

$pnlSkip = New-Flow 6 332 1058 28
$cbSkip = New-Cb $false
$cbSkip.Visible = $false
$pnlSkip.Controls.Add($cbSkip)
$tab1.Controls.Add($pnlSkip)

$pnlA = New-Flow 6 362 1058 32
$btnRec = New-Btn 28; $btnNone = New-Btn 28; $btnMarkRem = New-Btn 28; $btnMarkKeep = New-Btn 28; $btnOnly = New-Btn 28
foreach ($c in @($btnRec, $btnNone, $btnMarkRem, $btnMarkKeep, $btnOnly)) { $pnlA.Controls.Add($c) }
$tab1.Controls.Add($pnlA)

$pnlB = New-Flow 6 396 1058 32
$btnPreview = New-Btn 28; $btnLib = New-Btn 28
foreach ($c in @($btnPreview, $btnLib)) { $pnlB.Controls.Add($c) }
$tab1.Controls.Add($pnlB)

$lblSel = New-Object System.Windows.Forms.Label
$lblSel.Location = New-Object System.Drawing.Point(10, 432)
$lblSel.AutoSize = $true
$lblSel.Anchor = 'Bottom,Left'
$tab1.Controls.Add($lblSel)

$lblTip = New-Object System.Windows.Forms.Label
$lblTip.Location = New-Object System.Drawing.Point(10, 452)
$lblTip.Size = New-Object System.Drawing.Size(1050, 32)
$lblTip.Anchor = 'Bottom,Left'
$tab1.Controls.Add($lblTip)

# --- Tab 3: Saves sichern
$lvS = New-Object System.Windows.Forms.ListView
$lvS.View = 'Details'
$lvS.CheckBoxes = $true
$lvS.FullRowSelect = $true
$lvS.GridLines = $true
$lvS.HideSelection = $false
$lvS.StateImageList = (New-CheckImages 24 ([System.Drawing.Color]::FromArgb(255, 50, 120, 200)))
$lvS.Location = New-Object System.Drawing.Point(6, 6)
$lvS.Size = New-Object System.Drawing.Size(1058, 262)
$lvS.Anchor = 'Top,Left,Right,Bottom'
[void]$lvS.Columns.Add('c1', 560)
[void]$lvS.Columns.Add('c2', 90)
[void]$lvS.Columns.Add('c3', 100)
$tab3.Controls.Add($lvS)

$pnlS1 = New-Flow 6 274 1058 32
$btnSRefresh = New-Btn 28; $btnSAll = New-Btn 28; $btnSNone = New-Btn 28
foreach ($c in @($btnSRefresh, $btnSAll, $btnSNone)) { $pnlS1.Controls.Add($c) }
$tab3.Controls.Add($pnlS1)

$lblSTotal = New-Object System.Windows.Forms.Label
$lblSTotal.Location = New-Object System.Drawing.Point(10, 310)
$lblSTotal.AutoSize = $true
$lblSTotal.Anchor = 'Bottom,Left'
$tab3.Controls.Add($lblSTotal)

$lblDest = New-Object System.Windows.Forms.Label
$lblDest.Location = New-Object System.Drawing.Point(10, 338)
$lblDest.AutoSize = $true
$lblDest.Anchor = 'Bottom,Left'
$tab3.Controls.Add($lblDest)

$txtDest = New-Object System.Windows.Forms.ComboBox
$txtDest.DropDownStyle = 'DropDown'
$txtDest.Location = New-Object System.Drawing.Point(210, 334)
$txtDest.Width = 600
$txtDest.Anchor = 'Bottom,Left'
$txtDest.Text = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Pocket-Backups')
$tab3.Controls.Add($txtDest)

$btnDest = New-Object System.Windows.Forms.Button
$btnDest.Location = New-Object System.Drawing.Point(820, 332)
$btnDest.Size = New-Object System.Drawing.Size(120, 28)
$btnDest.Anchor = 'Bottom,Left'
$tab3.Controls.Add($btnDest)

$pnlS2 = New-Flow 6 368 1058 32
$btnBackup = New-Btn 28; $btnBackupAll = New-Btn 28; $btnRestoreZip = New-Btn 28
$btnBackupAll.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$btnBackup.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$cbOver = New-Cb $false
$cbOver.Margin = New-Object System.Windows.Forms.Padding(8, 5, 0, 3)
foreach ($c in @($btnBackup, $btnBackupAll, $btnRestoreZip, $cbOver)) { $pnlS2.Controls.Add($c) }
$tab3.Controls.Add($pnlS2)

$cbBackupRun = New-Object System.Windows.Forms.CheckBox
$cbBackupRun.Checked = $false
$cbBackupRun.AutoSize = $true
$cbBackupRun.Location = New-Object System.Drawing.Point(10, 408)
$cbBackupRun.Anchor = 'Bottom,Left'
$tab3.Controls.Add($cbBackupRun)

$lblDestInfo = New-Object System.Windows.Forms.Label
$lblDestInfo.Location = New-Object System.Drawing.Point(10, 482)
$lblDestInfo.Size = New-Object System.Drawing.Size(1050, 48)
$lblDestInfo.Anchor = 'Bottom,Left'
$lblDestInfo.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$lblDestInfo.ForeColor = [System.Drawing.Color]::FromArgb(255, 0, 70, 140)
$tab3.Controls.Add($lblDestInfo)

$lblSNote = New-Object System.Windows.Forms.Label
$lblSNote.Location = New-Object System.Drawing.Point(10, 438)
$lblSNote.Size = New-Object System.Drawing.Size(1050, 44)
$lblSNote.Anchor = 'Bottom,Left'
$tab3.Controls.Add($lblSNote)

# --- Tab 2
$lb = New-Object System.Windows.Forms.ListBox
$lb.Location = New-Object System.Drawing.Point(6, 6)
$lb.Size = New-Object System.Drawing.Size(1058, 200)
$lb.Anchor = 'Top,Left,Right'
$tab2.Controls.Add($lb)

$cbReset = New-Object System.Windows.Forms.CheckBox
$cbReset.Checked = $false
$cbReset.Location = New-Object System.Drawing.Point(10, 218)
$cbReset.AutoSize = $true
$tab2.Controls.Add($cbReset)

$pnlR1 = New-Object System.Windows.Forms.FlowLayoutPanel
$pnlR1.Location = New-Object System.Drawing.Point(6, 250)
$pnlR1.Size = New-Object System.Drawing.Size(1058, 32)
$pnlR1.WrapContents = $false
$btnRestore = New-Btn 28; $btnOpen = New-Btn 28
foreach ($c in @($btnRestore, $btnOpen)) { $pnlR1.Controls.Add($c) }
$tab2.Controls.Add($pnlR1)

$btnLock = New-Btn 28
$btnLock.Location = New-Object System.Drawing.Point(10, 290)
$tab2.Controls.Add($btnLock)

$cbLockRun = New-Object System.Windows.Forms.CheckBox
$cbLockRun.Checked = $false
$cbLockRun.Visible = $false
$cbLockRun.AutoSize = $true
$cbLockRun.Location = New-Object System.Drawing.Point(10, 378)
$tab2.Controls.Add($cbLockRun)

$lblLockInfo = New-Object System.Windows.Forms.Label
$lblLockInfo.Location = New-Object System.Drawing.Point(10, 324)
$lblLockInfo.Size = New-Object System.Drawing.Size(1040, 66)
$tab2.Controls.Add($lblLockInfo)

$btnDel = New-Btn 28
$btnDel.Location = New-Object System.Drawing.Point(10, 396)
$btnDel.ForeColor = [System.Drawing.Color]::DarkRed
$tab2.Controls.Add($btnDel)

$lblDel = New-Object System.Windows.Forms.Label
$lblDel.Location = New-Object System.Drawing.Point(10, 430)

$lblDelDir = New-Object System.Windows.Forms.Label
$lblDelDir.Location = New-Object System.Drawing.Point(10, 458)
$lblDelDir.AutoSize = $true
$tab2.Controls.Add($lblDelDir)

$txtDelDir = New-Object System.Windows.Forms.ComboBox
$txtDelDir.DropDownStyle = 'DropDown'
$txtDelDir.Location = New-Object System.Drawing.Point(10, 480)
$txtDelDir.Width = 560
$txtDelDir.Text = [string]$global:PA.DelDir
$tab2.Controls.Add($txtDelDir)

$btnDelDirPick = New-Btn 26
$btnDelDirPick.Location = New-Object System.Drawing.Point(580, 478)
$tab2.Controls.Add($btnDelDirPick)

$btnDelDirReset = New-Btn 26
$btnDelDirReset.Location = New-Object System.Drawing.Point(720, 478)
$tab2.Controls.Add($btnDelDirReset)

$lblDelDirNow = New-Object System.Windows.Forms.Label
$lblDelDirNow.Location = New-Object System.Drawing.Point(10, 508)
$lblDelDirNow.Size = New-Object System.Drawing.Size(1040, 20)
$lblDelDirNow.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$lblDelDirNow.ForeColor = [System.Drawing.Color]::FromArgb(255, 0, 90, 60)
$tab2.Controls.Add($lblDelDirNow)
$lblDel.AutoSize = $true
$tab2.Controls.Add($lblDel)

# --- Tab 4: Core-Updates
$btnUpdCheck = New-Object System.Windows.Forms.Button
$btnUpdCheck.Location = New-Object System.Drawing.Point(6, 6)
$btnUpdCheck.Size = New-Object System.Drawing.Size(200, 28)
$btnUpdCheck.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$tab4.Controls.Add($btnUpdCheck)

$btnUpdLib = New-Object System.Windows.Forms.Button
$btnUpdLib.Location = New-Object System.Drawing.Point(668, 6)
$btnUpdLib.Size = New-Object System.Drawing.Size(260, 28)
$tab4.Controls.Add($btnUpdLib)

$cmbUpdMode = New-Object System.Windows.Forms.ComboBox
$cmbUpdMode.DropDownStyle = 'DropDownList'
$cmbUpdMode.Location = New-Object System.Drawing.Point(216, 9)
$cmbUpdMode.Width = 440
$tab4.Controls.Add($cmbUpdMode)

$lblUpdCat = New-Object System.Windows.Forms.Label
$lblUpdCat.Location = New-Object System.Drawing.Point(10, 48)
$lblUpdCat.AutoSize = $true
$tab4.Controls.Add($lblUpdCat)
$cmbUpdCat = New-Object System.Windows.Forms.ComboBox
$cmbUpdCat.DropDownStyle = 'DropDownList'
$cmbUpdCat.Location = New-Object System.Drawing.Point(90, 44)
$cmbUpdCat.Width = 170
$tab4.Controls.Add($cmbUpdCat)
$lblUpdPlat = New-Object System.Windows.Forms.Label
$lblUpdPlat.Location = New-Object System.Drawing.Point(290, 48)
$lblUpdPlat.AutoSize = $true
$tab4.Controls.Add($lblUpdPlat)
$cmbUpdPlat = New-Object System.Windows.Forms.ComboBox
$cmbUpdPlat.DropDownStyle = 'DropDownList'
$cmbUpdPlat.Location = New-Object System.Drawing.Point(370, 44)
$cmbUpdPlat.Width = 300
$tab4.Controls.Add($cmbUpdPlat)

$lvU = New-Object System.Windows.Forms.ListView
$lvU.View = 'Details'
$lvU.CheckBoxes = $true
$lvU.FullRowSelect = $true
$lvU.GridLines = $true
$lvU.HideSelection = $false
$lvU.StateImageList = (New-CheckImages 24 ([System.Drawing.Color]::FromArgb(255, 50, 150, 90)))
$lvU.Location = New-Object System.Drawing.Point(6, 42)
$lvU.Size = New-Object System.Drawing.Size(1058, 224)
$lvU.Anchor = 'Top,Left,Right,Bottom'
[void]$lvU.Columns.Add('c1', 300)
[void]$lvU.Columns.Add('c2', 110)
[void]$lvU.Columns.Add('c3', 130)
[void]$lvU.Columns.Add('c4', 130)
[void]$lvU.Columns.Add('c5', 90)
[void]$lvU.Columns.Add('c6', 150)
[void]$lvU.Columns.Add('c7', 640)
$tab4.Controls.Add($lvU)

$pnlU1 = New-Flow 6 272 1058 32
$btnUpdAll = New-Btn 28; $btnUpdNone = New-Btn 28; $btnUpdInstall = New-Btn 28
$btnUpdInstall.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
foreach ($c in @($btnUpdAll, $btnUpdNone, $btnUpdInstall)) { $pnlU1.Controls.Add($c) }
$tab4.Controls.Add($pnlU1)

$cbUpdTools = New-Object System.Windows.Forms.CheckBox
$cbUpdTools.Checked = $false
$cbUpdTools.AutoSize = $true
$cbUpdTools.Location = New-Object System.Drawing.Point(10, 308)
$cbUpdTools.Anchor = 'Bottom,Left'
$tab4.Controls.Add($cbUpdTools)

$lblUpdSel = New-Object System.Windows.Forms.Label
$lblUpdSel.Location = New-Object System.Drawing.Point(10, 334)
$lblUpdSel.AutoSize = $true
$lblUpdSel.Anchor = 'Bottom,Left'
$tab4.Controls.Add($lblUpdSel)

$lblUpdInfo = New-Object System.Windows.Forms.Label
$lblUpdInfo.Location = New-Object System.Drawing.Point(10, 358)
$lblUpdInfo.Size = New-Object System.Drawing.Size(1050, 90)
$lblUpdInfo.Anchor = 'Bottom,Left'
$tab4.Controls.Add($lblUpdInfo)

# --- Globaler Ausfuehren-Bereich (in jedem Reiter sichtbar)
$pnlRun = New-Object System.Windows.Forms.Panel
$pnlRun.Location = New-Object System.Drawing.Point(12, ($form.ClientSize.Height - 156))
$pnlRun.Size = New-Object System.Drawing.Size(1080, 52)
$pnlRun.Anchor = 'Bottom,Left,Right'
$form.Controls.Add($pnlRun)

$btnExec = New-Object System.Windows.Forms.Button
$btnExec.Location = New-Object System.Drawing.Point(0, 2)
$btnExec.Size = New-Object System.Drawing.Size(360, 48)
$btnExec.Font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
$btnExec.BackColor = [System.Drawing.Color]::FromArgb(255, 30, 120, 60)
$btnExec.ForeColor = [System.Drawing.Color]::White
$btnExec.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$pnlRun.Controls.Add($btnExec)

$btnUpdRun = New-Object System.Windows.Forms.Button
$btnUpdRun.Location = New-Object System.Drawing.Point(0, 2)
$btnUpdRun.Size = New-Object System.Drawing.Size(360, 48)
$btnUpdRun.Font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
$btnUpdRun.BackColor = [System.Drawing.Color]::FromArgb(255, 30, 100, 170)
$btnUpdRun.ForeColor = [System.Drawing.Color]::White
$btnUpdRun.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnUpdRun.Visible = $false
$pnlRun.Controls.Add($btnUpdRun)

$lblUpdRunHint = New-Object System.Windows.Forms.Label
$lblUpdRunHint.Location = New-Object System.Drawing.Point(372, 2)
$lblUpdRunHint.Size = New-Object System.Drawing.Size(700, 48)
$lblUpdRunHint.Anchor = 'Top,Left,Right'
$lblUpdRunHint.Visible = $false
$pnlRun.Controls.Add($lblUpdRunHint)

$lblExecHint = New-Object System.Windows.Forms.Label
$lblExecHint.Location = New-Object System.Drawing.Point(372, 2)
$lblExecHint.Size = New-Object System.Drawing.Size(700, 48)
$lblExecHint.Anchor = 'Top,Left,Right'
$pnlRun.Controls.Add($lblExecHint)

# --- Log und Status
$lblHelp = New-Object System.Windows.Forms.Label
$lblHelp.Location = New-Object System.Drawing.Point(12, ($form.ClientSize.Height - 100))
$lblHelp.Size = New-Object System.Drawing.Size(1080, 34)
$lblHelp.Anchor = 'Bottom,Left,Right'
$lblHelp.BorderStyle = 'FixedSingle'
$lblHelp.BackColor = [System.Drawing.Color]::FromArgb(255, 255, 251, 230)
$lblHelp.Padding = New-Object System.Windows.Forms.Padding(4, 2, 4, 2)
$form.Controls.Add($lblHelp)
$global:PA.Help = $lblHelp

$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = 'Vertical'
$txtLog.Font = New-Object System.Drawing.Font('Consolas', 9)
$txtLog.Location = New-Object System.Drawing.Point(12, ($form.ClientSize.Height - 62))
$txtLog.Size = New-Object System.Drawing.Size(1080, 38)
$txtLog.Anchor = 'Bottom,Left,Right'
$form.Controls.Add($txtLog)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Location = New-Object System.Drawing.Point(12, ($form.ClientSize.Height - 22))
$lblStatus.Size = New-Object System.Drawing.Size(1080, 20)
$lblStatus.Anchor = 'Bottom,Left,Right'
$form.Controls.Add($lblStatus)

$global:PA.Log = $txtLog
$global:PA.Status = $lblStatus

$pnlBusy = New-Object System.Windows.Forms.Panel
$pnlBusy.Size = New-Object System.Drawing.Size(560, 90)
$pnlBusy.Location = New-Object System.Drawing.Point(280, 220)
$pnlBusy.BorderStyle = 'FixedSingle'
$pnlBusy.BackColor = [System.Drawing.Color]::FromArgb(255, 255, 250, 225)
$pnlBusy.Visible = $false
$lblBusy = New-Object System.Windows.Forms.Label
$lblBusy.Location = New-Object System.Drawing.Point(12, 12)
$lblBusy.Size = New-Object System.Drawing.Size(530, 36)
$lblBusy.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
$pbBusy = New-Object System.Windows.Forms.ProgressBar
$pbBusy.Style = 'Marquee'
$pbBusy.MarqueeAnimationSpeed = 25
$pbBusy.Location = New-Object System.Drawing.Point(12, 56)
$pbBusy.Size = New-Object System.Drawing.Size(530, 18)
$pnlBusy.Controls.Add($lblBusy)
$pnlBusy.Controls.Add($pbBusy)
$form.Controls.Add($pnlBusy)

function Show-Busy([bool]$on) {
    if ($on) {
        $lblBusy.Text = L 'busy'
        $pnlBusy.Location = New-Object System.Drawing.Point([int](($form.ClientSize.Width - $pnlBusy.Width) / 2), 200)
        $pnlBusy.Visible = $true
        $pnlBusy.BringToFront()
        $pnlBusy.Refresh()
        [System.Windows.Forms.Application]::DoEvents()
    } else {
        $pnlBusy.Visible = $false
    }
}
$global:PA.ImgList = $imgList

# ---------------------------------------------------------------- Logik der Oberfläche

function Apply-Language {
    $prevBusy = $global:PA.Busy
    $global:PA.Busy = $true
    $form.Text = L 'form'
    $lbl.Text = L 'drive'
    $btnFind.Text = L 'find'
    $btnScan.Text = L 'scan'
    $lblLang.Text = L 'lang'
    $tab1.Text = L 'tab1'
    $tab2.Text = L 'tab2'
    $tab3.Text = L 'tab3'
    $lblS.Text = L 'search'
    $lblF.Text = L 'show'
    $idx = $cmbFilter.SelectedIndex
    $cmbFilter.Items.Clear()
    foreach ($k in @('f0', 'f1', 'f2', 'f3', 'f4', 'f5')) { [void]$cmbFilter.Items.Add((L $k)) }
    if ($idx -lt 0) { $idx = 0 }
    $cmbFilter.SelectedIndex = $idx
    $cbGroup.Text = L 'group'
    $lv.Columns[0].Text = L 'col1'; $lv.Columns[1].Text = L 'col2'; $lv.Columns[2].Text = L 'col3'
    $lv.Columns[3].Text = L 'col4'; $lv.Columns[4].Text = L 'col5'; $lv.Columns[5].Text = L 'col6'
    $lv.Columns[6].Text = L 'col7'; $lv.Columns[7].Text = L 'col8'; $lv.Columns[8].Text = L 'col9'
    $cbAssets.Text = L 'cbAssets'; $cbPlat.Text = L 'cbPlat'; $cbData.Text = L 'cbData'; $cbSaves.Text = L 'cbSaves'; $cbSkip.Text = L 'cbSkip'
    $btnRec.Text = L 'btnRec'; $btnNone.Text = L 'btnNone'; $btnMarkRem.Text = L 'btnRem'; $btnMarkKeep.Text = L 'btnKeepSel'; $btnOnly.Text = L 'btnOnly'
    $btnPreview.Text = L 'btnPrev'; $btnImg.Text = L 'btnImg'; $btnLib.Text = L 'btnLib'
    $btnExec.Text = L 'btnExec'; $lblExecHint.Text = L 'execHint'
    $cbBackupRun.Text = L 'cbBackupRun'; $cbLockRun.Text = L 'cbLockRun'
    $lblTip.Text = ((L 'tip') + ' ' + (L 'ghTip'))
    $lvS.Columns[0].Text = L 'sCol1'; $lvS.Columns[1].Text = L 'sCol2'; $lvS.Columns[2].Text = L 'sCol3'
    $btnSRefresh.Text = L 'sRefresh'; $btnSAll.Text = L 'sAll'; $btnSNone.Text = L 'sNone'
    $lblDest.Text = L 'sDest'; $btnDest.Text = L 'sPick'
    $btnBackup.Text = L 'sBackup'; $btnRestoreZip.Text = L 'sRestore'; $cbOver.Text = L 'sOver'
    $lblSNote.Text = L 'sNote'
    $lblDestInfo.Text = Get-DestInfo
    $lblLockInfo.Text = L 'lockExplain'
    $cbReset.Text = L 'cbReset'
    $btnRestore.Text = L 'btnRestore'; $btnOpen.Text = L 'btnOpen'; $btnLock.Text = L 'btnLock'; $btnDel.Text = L 'btnDel'
    $lblDel.Text = L 'delWarn'
    $lblHelp.Text = L 'helpDefault'
    $lblDelDir.Text = L 'delDirLbl'; $btnDelDirPick.Text = L 'delDirPick'; $btnDelDirReset.Text = L 'delDirReset'
    $tab4.Text = L 'tab4'
    $btnUpdCheck.Text = L 'uCheck'
    $um = $cmbUpdMode.SelectedIndex
    $cmbUpdMode.Items.Clear()
    foreach ($k in @('uMode0', 'uMode1', 'uMode2', 'uMode3', 'uMode4')) { [void]$cmbUpdMode.Items.Add((L $k)) }
    if ($um -lt 0) { $um = 0 }
    $cmbUpdMode.SelectedIndex = $um
    $lvU.Columns[0].Text = L 'uCol1'; $lvU.Columns[1].Text = L 'uColP'; $lvU.Columns[2].Text = L 'uCol2'; $lvU.Columns[3].Text = L 'uCol3'; $lvU.Columns[4].Text = L 'uCol4'; $lvU.Columns[5].Text = L 'uCol5'; $lvU.Columns[6].Text = L 'uCol6'
    $btnUpdAll.Text = L 'uAll'; $btnUpdNone.Text = L 'uNoneBtn'; $btnUpdInstall.Text = L 'uInstall'
    $cbUpdTools.Text = L 'uTools'
    $lblUpdInfo.Text = L 'uInfo'
    $btnBackupAll.Text = L 'sBackupAll'
    $btnUpdLib.Text = L 'uLib'
    $lblUpdCat.Text = L 'uCatLbl'; $lblUpdPlat.Text = L 'uPlatLbl'
    Fill-CatCombo; Fill-PlatCombo
    $btnUpdRun.Text = L 'uRun'; $lblUpdRunHint.Text = L 'uRunHint'
    Update-DelInfo
    $global:PA.Busy = $prevBusy
    if ($global:PA.Rows.Count -eq 0) { $lblStatus.Text = L 'ready' }
}

function Test-RowVisible($r) {
    $q = $txtSearch.Text.Trim()
    if ($q -ne '') {
        $hay = ($r.Name + ' ' + (Get-Desc $r) + ' ' + ($r.Own -join ' ') + ' ' + (Get-PlatName $r.Primary))
        if ($hay.IndexOf($q, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) { return $false }
    }
    $mode = $cmbFilter.SelectedIndex
    if ($mode -eq 1) { return ($r.Cat -ne 'D') }
    if ($mode -eq 2) { return ($r.Cat -eq 'D') }
    if ($mode -eq 3) { return [bool]$global:PA.Remove[$r.Name] }
    if ($mode -eq 4) { return (-not [bool]$global:PA.Remove[$r.Name]) }
    if ($mode -eq 5) { return [bool]$r.Multi }
    return $true
}

function Set-ItemState($it, [bool]$remove) {
    $prev = $global:PA.Loading
    $global:PA.Loading = $true
    $it.Checked = $remove
    $global:PA.Loading = $prev
    $global:PA.Remove[$it.Tag.Name] = $remove
    $global:PA.LockSel[$it.Tag.Name] = $remove
    $it.SubItems[6].Text = Get-Box $remove
    if ($remove) {
        $it.SubItems[4].Text = L 'remove'
        $it.BackColor = [System.Drawing.Color]::FromArgb(255, 226, 222)
    } else {
        $it.SubItems[4].Text = L 'keep'
        $it.BackColor = [System.Drawing.SystemColors]::Window
    }
}

function Get-RemoveNames {
    return @($global:PA.Rows | Where-Object { $global:PA.Remove[$_.Name] } | ForEach-Object { $_.Name })
}

function Update-SelLabel {
    if ($global:PA.Loading) { return }
    $n = 0; $bytes = 0; $d = 0
    foreach ($r in $global:PA.Rows) {
        if ($global:PA.Remove[$r.Name]) { $n++; $bytes += $r.Bytes; if ($r.Cat -eq 'D') { $d++ } }
    }
    $t = ((L 'selLabel') -f $n, (Format-MB $bytes))
    if ($d -gt 0) { $t += ((L 'selGames') -f $d) }
    $lblSel.Text = $t
}

function Build-Images {
    $il = $global:PA.ImgList
    $il.Images.Clear()
    if (-not $global:PA.ShowImages) { $lv.SmallImageList = $null; return }
    $lv.SmallImageList = $imgList
    $i = 0
    foreach ($r in $global:PA.Rows) {
        $i++
        if (($i % 40) -eq 0) { Set-Status ((L 'loadImg') -f $i, $global:PA.Rows.Count) }
        $b64 = ''
        if ($global:PA.Info.ContainsKey($r.Name)) { $b64 = $global:PA.Info[$r.Name].Png }
        $bmp = New-CoreIcon $r.Name $b64
        $il.Images.Add($r.Name, $bmp)
        $bmp.Dispose()
    }
}

function Fill-Roots {
    $combo.Items.Clear()
    $roots = @(Get-CardRoots)
    foreach ($r in $roots) { [void]$combo.Items.Add($r) }
    if ($combo.Items.Count -gt 0) {
        $idx = 0
        $self = $env:SELF
        if ($self) {
            $selfRoot = [System.IO.Path]::GetPathRoot($self)
            for ($k = 0; $k -lt $combo.Items.Count; $k++) { if ($combo.Items[$k] -eq $selfRoot) { $idx = $k } }
        }
        $combo.SelectedIndex = $idx
        Set-Status ((L 'cardFound') -f $combo.SelectedItem)
    } else {
        Set-Status (L 'cardNone')
    }
}

function Fill-List {
    $global:PA.Loading = $true
    $lv.BeginUpdate()
    $lv.Items.Clear()
    $lv.Groups.Clear()
    $vis = @($global:PA.Rows | Where-Object { Test-RowVisible $_ })
    $gr = @{}
    $byGroup = $cbGroup.Checked
    if ($byGroup) {
        $pc = @{}
        foreach ($r in $vis) { $pk = [string]$r.Primary; if ($pc.ContainsKey($pk)) { $pc[$pk] = $pc[$pk] + 1 } else { $pc[$pk] = 1 } }
        $keys = @($pc.Keys | Sort-Object @{ Expression = { -1 * $pc[$_] } }, @{ Expression = { (Get-PlatName $_) } })
        foreach ($k in $keys) {
            if ($k -eq '') { $title = L 'gNone' } else { $title = ((L 'gPlat') -f (Get-PlatName $k), $k, $pc[$k]) }
            $g = New-Object System.Windows.Forms.ListViewGroup($title)
            [void]$lv.Groups.Add($g)
            $gr[$k] = $g
        }
    } else {
        $titles = @{ A = 'gA'; F = 'gF'; C = 'gC'; B = 'gB'; E = 'gE'; D = 'gD' }
        foreach ($k in @('A', 'F', 'C', 'B', 'E', 'D')) {
            $g = New-Object System.Windows.Forms.ListViewGroup((L $titles[$k]))
            [void]$lv.Groups.Add($g)
            $gr[$k] = $g
        }
    }
    foreach ($r in $vis) {
        $it = New-Object System.Windows.Forms.ListViewItem($r.Name)
        $it.ImageKey = $r.Name
        [void]$it.SubItems.Add((Get-Desc $r))
        [void]$it.SubItems.Add(($r.Own -join ', '))
        [void]$it.SubItems.Add((Format-MB $r.Bytes) + ' MB')
        [void]$it.SubItems.Add((L 'keep'))
        [void]$it.SubItems.Add((Get-Hint $r))
        [void]$it.SubItems.Add((Get-Box ([bool]$global:PA.LockSel[$r.Name])))
        if ($r.Own.Count -gt 1) { [void]$it.SubItems.Add((Get-Box ([bool]$global:PA.PlatSel[$r.Name]))) } else { [void]$it.SubItems.Add('-') }
        [void]$it.SubItems.Add($(if ((Get-GitHubLink $r $false) -ne '') { (L 'ghOpen') } else { '-' }))
        $it.Tag = $r
        if ($byGroup) { $it.Group = $gr[[string]$r.Primary] } else { $it.Group = $gr[$r.Cat] }
        [void]$lv.Items.Add($it)
        if ($global:PA.Remove[$r.Name]) {
            $it.Checked = $true
            $it.SubItems[4].Text = L 'remove'
            $it.BackColor = [System.Drawing.Color]::FromArgb(255, 226, 222)
        }
    }
    $lv.EndUpdate()
    $global:PA.Loading = $false
    Update-SelLabel
}

function Fill-Runs {
    $lb.Items.Clear()
    $global:PA.Runs = @(Get-Runs)
    foreach ($r in $global:PA.Runs) {
        [void]$lb.Items.Add(((L 'runLine') -f $r.Name, $r.Cores, (Format-MB $r.Bytes)))
    }
    if ($global:PA.Runs.Count -eq 0) { [void]$lb.Items.Add((L 'runNone')) }
}

function Update-SaveLabel {
    if ($global:PA.Loading) { return }
    $n = 0; $f = 0; $b = 0
    foreach ($it in $lvS.CheckedItems) { $n++; $f += $it.Tag.Files; $b += $it.Tag.Bytes }
    $lblSTotal.Text = ((L 'sTotal') -f $n, $f, (Format-Size $b))
}

function Render-Saves {
    $global:PA.Loading = $true
    $lvS.BeginUpdate()
    $lvS.Items.Clear()
    $lvS.Groups.Clear()
    $groups = @{}
    foreach ($e in @($global:PA.SaveRows)) {
        if (-not $groups.ContainsKey($e.Group)) {
            $g = New-Object System.Windows.Forms.ListViewGroup((L $e.Group))
            [void]$lvS.Groups.Add($g)
            $groups[$e.Group] = $g
        }
        $it = New-Object System.Windows.Forms.ListViewItem($e.Rel)
        [void]$it.SubItems.Add([string]$e.Files)
        [void]$it.SubItems.Add((Format-Size $e.Bytes))
        $it.Tag = $e
        $it.Group = $groups[$e.Group]
        [void]$lvS.Items.Add($it)
        $it.Checked = $false
    }
    $lvS.EndUpdate()
    $global:PA.Loading = $false
    Update-SaveLabel
}

function Fill-Saves {
    if (-not $global:PA.Root) { return }
    Set-Status (L 'sSearching')
    $global:PA.SaveRows = @(Get-SaveEntries)
    Render-Saves
    Set-Status ((L 'sFound') -f $global:PA.SaveRows.Count)
}

function Use-Safe([scriptblock]$Action) {
    if ($global:PA.Busy) { return }
    $global:PA.Busy = $true
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    Show-Busy $true
    try { & $Action }
    catch { Show-Msg ((L 'errText') -f $_.Exception.Message) (L 'err') 'OK' 'Error' | Out-Null; Write-Log ('ERROR: ' + $_.Exception.Message) }
    finally { Show-Busy $false; $form.Cursor = [System.Windows.Forms.Cursors]::Default; $global:PA.Busy = $false }
}

function Get-DestInfo {
    $p = $txtDest.Text.Trim()
    $loc = L 'locPc'
    if ($global:PA.Root -and $p.StartsWith($global:PA.Root, [System.StringComparison]::OrdinalIgnoreCase)) { $loc = L 'locCard' }
    return ((L 'sDestInfo') -f $p, $loc)
}

function Get-LocationList([string]$leaf) {
    $l = New-Object System.Collections.ArrayList
    if ($global:PA.Root) { [void]$l.Add((Join-Path $global:PA.Root $leaf)) }
    foreach ($sf in @('MyDocuments', 'Desktop')) {
        try { $p = [Environment]::GetFolderPath($sf); if ($p) { [void]$l.Add((Join-Path $p $leaf)) } } catch { }
    }
    try { [void]$l.Add((Join-Path (Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads') $leaf)) } catch { }
    try {
        foreach ($dr in [System.IO.DriveInfo]::GetDrives()) {
            if ((-not $dr.IsReady) -or ($dr.DriveType -eq [System.IO.DriveType]::CDRom)) { continue }
            $rt = $dr.RootDirectory.FullName
            if ($global:PA.Root -and ($rt.TrimEnd('\') -ieq ([string]$global:PA.Root).TrimEnd('\'))) { continue }
            [void]$l.Add((Join-Path $rt $leaf))
        }
    } catch { }
    return @($l | Select-Object -Unique)
}

function Refresh-Locations {
    $global:PA.SetDest = $true
    $t = $txtDest.Text
    $txtDest.Items.Clear()
    foreach ($p in (Get-LocationList 'Pocket-Backups')) { [void]$txtDest.Items.Add($p) }
    $txtDest.Text = $t
    $global:PA.SetDest = $false
    $global:PA.SetDel = $true
    $txtDelDir.Items.Clear()
    foreach ($p in (Get-LocationList '_to_delete')) { [void]$txtDelDir.Items.Add($p) }
    if (([string]$global:PA.DelDir).Trim() -ne '') { $txtDelDir.Text = [string]$global:PA.DelDir }
    elseif ($global:PA.Root) { $txtDelDir.Text = (Join-Path $global:PA.Root '_to_delete') }
    else { $txtDelDir.Text = '' }
    $global:PA.SetDel = $false
    $lblDestInfo.Text = Get-DestInfo
}

function Set-DefaultDest {
    if (-not $global:PA.Root) { return }
    if (-not $global:PA.DestCustom) {
        $global:PA.SetDest = $true
        $txtDest.Text = (Join-Path $global:PA.Root 'Pocket-Backups')
        $global:PA.SetDest = $false
    }
    Refresh-Locations
}

$txtDest.Add_TextChanged({
    if (-not $global:PA.SetDest) {
        $t = $txtDest.Text.Trim()
        $def = ''
        if ($global:PA.Root) { $def = Join-Path $global:PA.Root 'Pocket-Backups' }
        if (($t -eq '') -or ($t -ieq $def)) { $global:PA.DestCustom = $false; $global:PA.BackDir = '' }
        else { $global:PA.DestCustom = $true; $global:PA.BackDir = $t }
        Save-Settings
    }
    $lblDestInfo.Text = Get-DestInfo
})

function Update-DelInfo {
    $c = ([string]$global:PA.DelDir).Trim()
    if ($c -ne '') { $p = $c } else { $p = L 'delDirCard' }
    $lblDelDirNow.Text = ((L 'delDirNow') -f $p)
}

$txtDelDir.Add_TextChanged({
    if ($global:PA.SetDel) { return }
    $t = $txtDelDir.Text.Trim()
    $def = ''
    if ($global:PA.Root) { $def = Join-Path $global:PA.Root '_to_delete' }
    if (($t -eq '') -or ($t -ieq $def)) { $global:PA.DelDir = '' } else { $global:PA.DelDir = $t }
    Save-Settings
    Update-DelInfo
    if ($global:PA.Root) { Fill-Runs }
})
$btnDelDirPick.Add_Click({
    $fb = New-Object System.Windows.Forms.FolderBrowserDialog
    if ($fb.ShowDialog() -eq 'OK') { $txtDelDir.Text = $fb.SelectedPath }
})
$btnDelDirReset.Add_Click({
    $global:PA.DelDir = ''
    Save-Settings
    Refresh-Locations
    Update-DelInfo
    if ($global:PA.Root) { Fill-Runs }
})

function Require-Root {
    if (-not $global:PA.Root) {
        Show-Msg (L 'noRoot') (L 'noRootTitle') 'OK' 'Information' | Out-Null
        return $false
    }
    return $true
}

function Reset-Marks {
    $global:PA.Remove = @{}
    $global:PA.LockSel = @{}
    $global:PA.PlatSel = @{}
    foreach ($r in $global:PA.Rows) { $global:PA.Remove[$r.Name] = $false; $global:PA.LockSel[$r.Name] = $false; $global:PA.PlatSel[$r.Name] = $false }
}

function Get-Box([bool]$on) { if ($on) { return [string][char]0x2611 } else { return [string][char]0x2610 } }
function Get-LockNames { return @() }
function Get-PlatNames { return @($global:PA.Rows | Where-Object { $global:PA.PlatSel[$_.Name] -and ($_.Own.Count -gt 1) } | ForEach-Object { $_.Name }) }

$lv.Add_ItemChecked({
    if ($global:PA.Loading) { return }
    $it = $args[1].Item
    if ($it -and $it.Tag) {
        Set-ItemState $it $it.Checked; Update-SelLabel
        if ($it.Checked) { $global:PA.Help.Text = Get-RemovePlan $it.Tag }
    }
})
$lvS.Add_ItemChecked({ Update-SaveLabel })

$lv.Add_MouseClick({
    param($sender, $e)
    $h = $lv.HitTest($e.X, $e.Y)
    if ((-not $h.Item) -or (-not $h.SubItem)) { return }
    $idx = $h.Item.SubItems.IndexOf($h.SubItem)
    $r = $h.Item.Tag
    if (-not $r) { return }
    if ($idx -eq 8) {
        $prof = (([System.Windows.Forms.Control]::ModifierKeys -band [System.Windows.Forms.Keys]::Control) -ne 0)
        $link = Get-GitHubLink $r $prof
        if (($link -ne '') -and ($link -match '^https?://')) { Start-Process $link }
        else { Show-Msg (L 'ghNone') (L 'ghOpen') 'OK' 'Information' | Out-Null }
    } elseif ($idx -eq 6) {
        $v = -not [bool]$global:PA.LockSel[$r.Name]
        $global:PA.LockSel[$r.Name] = $v
        $h.Item.SubItems[6].Text = Get-Box $v
    } elseif (($idx -eq 7) -and ($r.Own.Count -gt 1)) {
        $v = -not [bool]$global:PA.PlatSel[$r.Name]
        $global:PA.PlatSel[$r.Name] = $v
        $h.Item.SubItems[7].Text = Get-Box $v
    }
})

$txtSearch.Add_TextChanged({ if (-not $global:PA.Busy) { Fill-List } })
$cmbFilter.Add_SelectedIndexChanged({
    if ($global:PA.Busy) { return }
    if (($cmbFilter.SelectedIndex -eq 5) -and (-not $cbGroup.Checked)) { $cbGroup.Checked = $true }
    Fill-List
})
$cbGroup.Add_CheckedChanged({ if (-not $global:PA.Busy) { Fill-List } })

$cmbLang.Add_SelectedIndexChanged({
    if ($cmbLang.SelectedIndex -lt 0) { return }
    $global:PA.LangIdx = $cmbLang.SelectedIndex
    try {
        Save-Settings
    } catch { }
    Apply-Language
    if ($global:PA.Rows.Count -gt 0) { Fill-List }
    if ($global:PA.Root) { Fill-Runs }
    if ($global:PA.SaveRows.Count -gt 0) { Render-Saves }
})

$combo.Add_SelectedIndexChanged({
    if ($combo.SelectedItem) { $global:PA.Root = [string]$combo.SelectedItem; Set-DefaultDest }
})

$btnFind.Add_Click({ Use-Safe { Fill-Roots } })

$btnScan.Add_Click({
    Use-Safe {
        if (-not $combo.SelectedItem) { Fill-Roots }
        if (-not $combo.SelectedItem) { Show-Msg (L 'noCard') (L 'noRootTitle') 'OK' 'Warning' | Out-Null; return }
        $global:PA.Root = [string]$combo.SelectedItem
        Set-DefaultDest
        $txtLog.Clear()
        Write-Log ((L 'scanning') -f $global:PA.Root)
        $res = Invoke-Scan
        Build-Images
        Reset-Marks
        Fill-List
        Fill-Runs
        Fill-Saves
        $cnt = @{ A = 0; B = 0; C = 0; D = 0; E = 0; F = 0 }
        foreach ($r in $global:PA.Rows) { $cnt[$r.Cat]++ }
        Write-Log ((L 'scanCount') -f $res.Total)
        Write-Log ((L 'scanStats') -f $cnt.A, $cnt.C, $cnt.B, $cnt.E, $cnt.D, $cnt.F)
        Write-Log (L 'scanTip')
        Set-Status (L 'scanDone')
    }
})

$btnRec.Add_Click({ foreach ($r in $global:PA.Rows) { $on = ($r.Cat -eq 'A'); $global:PA.Remove[$r.Name] = $on; $global:PA.LockSel[$r.Name] = $on }; Fill-List })
$btnNone.Add_Click({ Reset-Marks; Fill-List })
$btnMarkRem.Add_Click({ foreach ($it in @($lv.SelectedItems)) { Set-ItemState $it $true }; Update-SelLabel })
$btnMarkKeep.Add_Click({ foreach ($it in @($lv.SelectedItems)) { Set-ItemState $it $false }; Update-SelLabel })
$btnOnly.Add_Click({
    if ($lv.SelectedItems.Count -lt 1) { return }
    $sel = $lv.SelectedItems[0].Tag
    if (-not $sel.Primary) { return }
    foreach ($r in $global:PA.Rows) {
        if ($r.Primary -eq $sel.Primary) { $global:PA.Remove[$r.Name] = ($r.Name -ne $sel.Name) }
    }
    Fill-List
})

$btnPreview.Add_Click({
    Use-Safe {
        $names = Get-RemoveNames
        $lockN = @(Get-LockNames)
        $platN = @(Get-PlatNames | Where-Object { $names -notcontains $_ })
        if (($names.Count -eq 0) -and ($lockN.Count -eq 0) -and ($platN.Count -eq 0)) { Show-Msg (L 'nothingMarked') (L 'previewTitle') 'OK' 'Information' | Out-Null; return }
        $txtLog.Clear()
        if ($names.Count -gt 0) { [void](Invoke-Cleanup $names $true $cbAssets.Checked $cbPlat.Checked $cbData.Checked $cbSaves.Checked $false) }
        if ($lockN.Count -gt 0) { Write-Log ((L 'pvLockCores') -f $lockN.Count) }
        if ($platN.Count -gt 0) { Set-CorePlatforms $platN $true }
        if ($cbBackupRun.Checked) {
            $pv = @($lvS.CheckedItems | ForEach-Object { $_.Tag })
            if ($pv.Count -gt 0) {
                $pf = 0; $pb = 0
                foreach ($e in $pv) { $pf += $e.Files; $pb += $e.Bytes }
                Write-Log ((L 'pvBackup') -f $pv.Count, $pf, (Format-Size $pb), $txtDest.Text)
            }
        }
        Set-Status (L 'previewDone')
    }
})

$btnImg.Add_Click({
    Use-Safe {
        $global:PA.ShowImages = $true
        if ($global:PA.Rows.Count -gt 0) { Build-Images; Fill-List }
        Set-Status (L 'imgStatus')
    }
})

$btnLib.Add_Click({
    Use-Safe {
        if ((Show-Msg (L 'libQ') (L 'libTitle') 'YesNo' 'Question') -ne 'Yes') { return }
        $txtLog.Clear()
        try {
            [void](Refresh-Library)
        } catch {
            Write-Log ((L 'libErr') -f $_.Exception.Message)
            Show-Msg ((L 'libErr') -f $_.Exception.Message) (L 'libTitle') 'OK' 'Warning' | Out-Null
            return
        }
        $global:PA.ShowImages = $true
        if ($global:PA.Rows.Count -gt 0) { Build-Images; Fill-List }
        Set-Status (L 'libStatus')
    }
})

$btnSRefresh.Add_Click({ Use-Safe { if (Require-Root) { Fill-Saves } } })
$btnSAll.Add_Click({ $global:PA.Loading = $true; foreach ($it in $lvS.Items) { $it.Checked = $true }; $global:PA.Loading = $false; Update-SaveLabel })
$btnSNone.Add_Click({ $global:PA.Loading = $true; foreach ($it in $lvS.Items) { $it.Checked = $false }; $global:PA.Loading = $false; Update-SaveLabel })

$btnDest.Add_Click({
    $fbd = New-Object System.Windows.Forms.FolderBrowserDialog
    $fbd.Description = L 'sDlgDesc'
    if ($fbd.ShowDialog() -eq 'OK') { $txtDest.Text = $fbd.SelectedPath }
})

function Get-BackupDest {
    $dest = $txtDest.Text.Trim()
    if ($dest -eq '') { Show-Msg (L 'sNoDest') (L 'sBackupTitle') 'OK' 'Information' | Out-Null; return $null }
    $destFull = [System.IO.Path]::GetFullPath($dest)
    if ($destFull.StartsWith($global:PA.Root, [System.StringComparison]::OrdinalIgnoreCase)) {
        $relDest = $destFull.Substring($global:PA.Root.Length)
        foreach ($b in @('Saves', 'Memories', 'Settings', 'Presets')) {
            if (($relDest -ieq $b) -or $relDest.StartsWith($b + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
                Show-Msg (L 'sInside') (L 'sBackupTitle') 'OK' 'Warning' | Out-Null; return $null
            }
        }
    }
    return $destFull
}

function Start-SaveBackup($sel) {
    if (-not (Require-Root)) { return }
    $sel = @($sel)
    if ($sel.Count -eq 0) { Show-Msg (L 'sNothing') (L 'sBackupTitle') 'OK' 'Information' | Out-Null; return }
    $destFull = Get-BackupDest
    if (-not $destFull) { return }
    $txtLog.Clear()
    $r = Invoke-Backup $sel $destFull
    Set-Status ((L 'sDoneStatus') -f $r.Path)
    $msg = ((L 'sDoneMsg') + "`r`n`r`n" + $r.Path + "`r`n`r`n" + ((L 'sDoneCount') -f $r.Count))
    if ($r.Fail -gt 0) { $msg += ("`r`n" + ((L 'sDoneFail') -f $r.Fail)) }
    Show-Msg $msg (L 'sBackupTitle') 'OK' 'Information' | Out-Null
}

$btnBackup.Add_Click({
    Use-Safe { Start-SaveBackup @($lvS.CheckedItems | ForEach-Object { $_.Tag }) }
})
$btnBackupAll.Add_Click({
    Use-Safe { Start-SaveBackup @($lvS.Items | ForEach-Object { $_.Tag }) }
})

$btnExec.Add_Click({
    Use-Safe {
        if (-not (Require-Root)) { return }
        $names = Get-RemoveNames
        $selSaves = @()
        if ($cbBackupRun.Checked) { $selSaves = @($lvS.CheckedItems | ForEach-Object { $_.Tag }) }
        $lockN = @(Get-LockNames)
        $platN = @(Get-PlatNames | Where-Object { $names -notcontains $_ })
        if (($names.Count -eq 0) -and ($selSaves.Count -eq 0) -and ($lockN.Count -eq 0) -and ($platN.Count -eq 0)) {
            Show-Msg (L 'exNothing') (L 'exTitle') 'OK' 'Information' | Out-Null; return
        }
        $q = (L 'exIntro')
        if ($selSaves.Count -gt 0) {
            $sf = 0; $sb = 0
            foreach ($e in $selSaves) { $sf += $e.Files; $sb += $e.Bytes }
            $q += ("`r`n" + ((L 'exBackup') -f $selSaves.Count, $sf, (Format-Size $sb), $txtDest.Text))
        }
        if ($names.Count -gt 0) {
            $q += ("`r`n" + ((L 'exMove') -f $names.Count, (Get-DelRoot)))
            $dN = @($names | Where-Object { $global:PA.ByName[$_] -and $global:PA.ByName[$_].Cat -eq 'D' }).Count
            if ($dN -gt 0) { $q += ("`r`n`r`n" + ((L 'moveWarnD') -f $dN)) }
            if ($cbSaves.Checked) { $q += ("`r`n`r`n" + (L 'moveSaves')) }
        }
        if ($lockN.Count -gt 0) { $q += ("`r`n" + ((L 'exLockCores') -f $lockN.Count)) }
        if ($platN.Count -gt 0) { $q += ("`r`n" + ((L 'exPlat') -f $platN.Count)) }
        $q += ("`r`n`r`n" + (L 'moveSafe') + "`r`n`r`n" + (L 'exAsk'))
        if ((Show-Msg $q (L 'exTitle') 'YesNo' 'Question') -ne 'Yes') { return }
        $txtLog.Clear()
        if ($selSaves.Count -gt 0) {
            $destFull = Get-BackupDest
            if (-not $destFull) { return }
            $r = Invoke-Backup $selSaves $destFull
            if ($r.Fail -gt 0) {
                if ((Show-Msg ((L 'exBackupFail') -f $r.Fail) (L 'exTitle') 'YesNo' 'Warning') -ne 'Yes') { return }
            }
        }
        if ($names.Count -gt 0) {
            [void](Invoke-Cleanup $names $false $cbAssets.Checked $cbPlat.Checked $cbData.Checked $cbSaves.Checked $false)
        }
        if ($lockN.Count -gt 0) { [void](Set-UpdaterSkip $lockN $true $false (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss')) }
        if ($platN.Count -gt 0) { Set-CorePlatforms $platN $false }
        Set-Status (L 'exDoneStatus')
        Show-Msg (L 'exDone') (L 'exTitle') 'OK' 'Information' | Out-Null
        $res = Invoke-Scan
        Build-Images
        Reset-Marks
        Fill-List
        Fill-Runs
        Fill-Saves
    }
})

function Update-UpdLabel {
    if ($global:PA.Loading) { return }
    $lblUpdSel.Text = ((L 'uSel') -f $lvU.CheckedItems.Count)
}
$lvU.Add_ItemChecked({ Update-UpdLabel })

function Get-UpdStatusText([string]$st) {
    if ($st -eq 'upd') { return (L 'uStUpd') }
    if ($st -eq 'new') { return (L 'uStNew') }
    return (L 'uStOk')
}

function Get-ContentText($c) {
    if ($null -eq $c) { return (L 'uCSkip') }
    if ($c.Kind -eq 'games') { return ((L 'uCGames') -f $c.Files, (Format-Size $c.Bytes)) }
    if ($c.Kind -eq 'launcher') { return (L 'uCLaunch') }
    if ($c.Kind -eq 'none') { return (L 'uCNone') }
    $u = L 'uCUnk'
    if ($c.Err) { $e = [string]$c.Err; if ($e.Length -gt 60) { $e = $e.Substring(0, 58) + '..' }; $u += (' [' + $e + ']') }
    return $u
}

function Fill-CatCombo {
    $prev = [string]$cmbUpdCat.SelectedItem
    $global:PA.UpdFill = $true
    $cmbUpdCat.Items.Clear()
    [void]$cmbUpdCat.Items.Add((L 'uAllCat'))
    $cats = New-Object System.Collections.ArrayList
    foreach ($k in @('Arcade', 'Arcade Multi', 'Computer', 'Console', 'Handheld', 'Others')) { [void]$cats.Add($k) }
    if ($global:PA.PlatInv) {
        foreach ($k in @($global:PA.PlatInv.Values | ForEach-Object { $_.Cat } | Where-Object { $_ } | Sort-Object -Unique)) { if ($cats -notcontains $k) { [void]$cats.Add($k) } }
    }
    foreach ($k in $cats) { [void]$cmbUpdCat.Items.Add($k) }
    $ix = $cmbUpdCat.Items.IndexOf($prev)
    if ($ix -lt 0) { $ix = 0 }
    $cmbUpdCat.SelectedIndex = $ix
    $global:PA.UpdFill = $false
}

function Fill-PlatCombo {
    $prev = [string]$cmbUpdPlat.SelectedItem
    $global:PA.UpdFill = $true
    $cmbUpdPlat.Items.Clear()
    [void]$cmbUpdPlat.Items.Add((L 'uAllPlat'))
    $ids = New-Object System.Collections.ArrayList
    [void]$ids.Add('')
    if ($global:PA.PlatInv) {
        $cat = ''
        if ($cmbUpdCat.SelectedIndex -gt 0) { $cat = [string]$cmbUpdCat.SelectedItem }
        $items = @($global:PA.PlatInv.Values | Where-Object { ($cat -eq '') -or ($_.Cat -eq $cat) } | Sort-Object { $_.Name })
        foreach ($p in $items) { [void]$cmbUpdPlat.Items.Add([string]$p.Name); [void]$ids.Add([string]$p.Id) }
    }
    $global:PA.UpdPlatIds = @($ids)
    $ix = $cmbUpdPlat.Items.IndexOf($prev)
    if ($ix -lt 0) { $ix = 0 }
    $cmbUpdPlat.SelectedIndex = $ix
    $global:PA.UpdFill = $false
}

$cmbUpdCat.Add_SelectedIndexChanged({ if (-not $global:PA.UpdFill) { Fill-PlatCombo } })

function Load-PlatInv {
    if ($global:PA.PlatInv) { return }
    try {
        $global:PA.PlatInv = Get-PlatformInventory
        foreach ($k in $global:PA.PlatInv.Keys) { if (-not $global:PA.PlatNames.ContainsKey($k)) { $global:PA.PlatNames[$k] = $global:PA.PlatInv[$k].Name } }
        Fill-CatCombo; Fill-PlatCombo
    } catch { }
}

function Get-VerdictText($r) {
    $z = $r.Content; $h = $r.Readme
    $zk = ''; if ($z) { $zk = $z.Kind }
    $hk = ''; if ($h) { $hk = $h.Kind }
    $bld = $false
    if ($h -and $h.Builder) { $bld = $true }
    if ($z -and $z.Builder) { $bld = $true }
    $sn = ''
    if ($h -and $h.Snip) { $sn = ' [' + $h.Snip + ']' }
    if ($zk -eq 'games') { return ((L 'vZipGames') -f $z.Files, (Format-Size $z.Bytes)) }
    if ($bld) { return ((L 'vBuilder') + $(if ($zk -eq 'launcher') { ' ' + (L 'vOnlyLaunch') } else { '' })) }
    if ($hk -eq 'no') { return ((L 'vNo') + $sn) }
    if ($zk -eq 'launcher') { return (L 'vZipLaunch') }
    if ($hk -eq 'yes') { return ((L 'vYes') + $sn) }
    if ($hk -eq 'mixed') { return ((L 'vMixed') + $sn) }
    if ($zk -eq 'none') { return (L 'vZipNone') }
    if ($null -eq $h -and $null -eq $z) { return (L 'uCSkip') }
    if (($hk -eq 'none') -or ($hk -eq 'unknown')) { return (L 'vUnclear') }
    return (L 'vUnclear')
}

function Get-ReadmeText($h) {
    if ($null -eq $h) { return (L 'uCSkip') }
    $t = ''
    if ($h.Kind -eq 'no') { $t = L 'uRNo' }
    elseif ($h.Kind -eq 'yes') { $t = L 'uRYes' }
    elseif ($h.Kind -eq 'mixed') { $t = L 'uRMixed' }
    elseif ($h.Kind -eq 'none') { $t = L 'uRNone' }
    else { return (L 'uRUnk') }
    if ($h.Snip) { $t += (' [' + $h.Snip + ']') }
    return $t
}

function Fill-Updates {
    $global:PA.Loading = $true
    $lvU.BeginUpdate()
    $lvU.Items.Clear()
    $order = @{ 'upd' = 0; 'new' = 1; 'ok' = 2 }
    $rows = @($global:PA.Upd | Sort-Object @{ Expression = { $order[$_.Status] } }, @{ Expression = { $_.NewDate }; Descending = $true }, @{ Expression = { $_.Id } })
    foreach ($r in $rows) {
        $inst = $r.InstVer
        if ($r.Status -eq 'new') { $inst = L 'uNone' }
        $it = New-Object System.Windows.Forms.ListViewItem($r.Id)
        $pn = (@(([string]$r.Plats).Split(',') | Where-Object { $_ } | ForEach-Object { Get-PlatName $_ }) -join ', ')
        [void]$it.SubItems.Add($pn)
        [void]$it.SubItems.Add([string]$inst)
        [void]$it.SubItems.Add([string]$r.NewVer)
        [void]$it.SubItems.Add([string]$r.NewDate)
        [void]$it.SubItems.Add((Get-UpdStatusText $r.Status))
        [void]$it.SubItems.Add((Get-VerdictText $r))
        $it.Tag = $r
        $it.Checked = $false
        if ($r.Status -eq 'upd') { $it.ForeColor = [System.Drawing.Color]::FromArgb(255, 20, 110, 50) }
        elseif ($r.Status -eq 'ok') { $it.ForeColor = [System.Drawing.Color]::Gray }
        [void]$lvU.Items.Add($it)
    }
    $lvU.EndUpdate()
    $global:PA.Loading = $false
    Update-UpdLabel
}

$btnUpdCheck.Add_Click({
    Use-Safe {
        if (-not (Require-Root)) { return }
        $txtLog.Clear()
        Set-Status (L 'uLoading')
        Write-Log (L 'uLoading')
        try { $inv = Get-CoreInventory }
        catch { Show-Msg ((L 'uNoNet') -f $_.Exception.Message) (L 'uTitle') 'OK' 'Warning' | Out-Null; return }
        Load-PlatInv
        $mode = $cmbUpdMode.SelectedIndex
        $catSel = ''
        if ($cmbUpdCat.SelectedIndex -gt 0) { $catSel = [string]$cmbUpdCat.SelectedItem }
        $platSel = ''
        if (($cmbUpdPlat.SelectedIndex -gt 0) -and ($global:PA.UpdPlatIds.Count -gt $cmbUpdPlat.SelectedIndex)) { $platSel = [string]$global:PA.UpdPlatIds[$cmbUpdPlat.SelectedIndex] }
        $days = -1
        if ($mode -eq 1) { $days = 1 } elseif ($mode -eq 2) { $days = 7 } elseif ($mode -eq 3) { $days = 30 }
        $cut = ''
        $cut14 = (Get-Date).AddDays(-14).ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
        if ($days -ge 0) { $cut = (Get-Date).AddDays(-$days).ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture) }
        $coresDir = Join-Path $global:PA.Root 'Cores'
        $have = @{}
        if (Test-Path -LiteralPath $coresDir) {
            foreach ($dd in (Get-ChildItem -LiteralPath $coresDir -Directory -ErrorAction SilentlyContinue)) { $have[$dd.Name] = $true }
        }
        $list = New-Object System.Collections.ArrayList
        $nUpd = 0
        foreach ($id in $inv.Keys) {
            $x = $inv[$id]
            $inst = $null
            if ($have.ContainsKey($id)) { $inst = Get-InstalledCore $global:PA.Root $id }
            $st = Get-UpdStatus $inst $x
            $pids = @(([string]$x.Plats).Split(',') | Where-Object { $_ })
            if ($platSel -ne '') { if ($pids -notcontains $platSel) { continue } }
            elseif ($catSel -ne '') {
                $hit = $false
                foreach ($q in $pids) { if ($global:PA.PlatInv -and $global:PA.PlatInv.ContainsKey($q) -and ($global:PA.PlatInv[$q].Cat -eq $catSel)) { $hit = $true; break } }
                if (-not $hit) { continue }
            }
            if ($mode -eq 4) { }
            elseif ($days -lt 0) {
                $isNew = (($st -eq 'new') -and ([string]$x.Date -ne '') -and ([string]::CompareOrdinal([string]$x.Date, $cut14) -ge 0))
                if (($st -ne 'upd') -and (-not $isNew)) { continue }
            }
            else { if (([string]$x.Date -eq '') -or ([string]::CompareOrdinal([string]$x.Date, $cut) -lt 0)) { continue } }
            if ($st -eq 'upd') { $nUpd++ }
            $iv = ''; $idt = ''
            if ($inst) { $iv = $inst.Ver; $idt = $inst.Date }
            [void]$list.Add(@{ Plats = $x.Plats; Owner = $x.Owner; Repo = $x.Repo; Id = $id; Url = $x.Url; NewVer = $x.Ver; NewDate = $x.Date; InstVer = $iv; InstDate = $idt; Status = $st })
        }
        $ordered = @($list | Sort-Object @{ Expression = { if ($_.Status -eq 'upd') { 0 } elseif ($_.Status -eq 'new') { 1 } else { 2 } } })
        $n = 0
        foreach ($r in $ordered) {
            if ($n -ge 150) { break }
            $n++
            Set-Status ((L 'uChecking') -f $n, [math]::Min(150, $ordered.Count), $r.Id)
            [System.Windows.Forms.Application]::DoEvents()
            $r.Readme = Get-ReadmeHint $r.Owner $r.Repo
        }
        $zn = 0
        foreach ($r in $ordered) {
            if ($zn -ge 30) { break }
            if ($null -eq $r.Readme) { continue }
            if (($r.Readme.Kind -eq 'no') -and (-not $r.Readme.Builder)) { continue }
            $zn++
            Set-Status ((L 'uChecking2') -f $zn, $r.Id)
            [System.Windows.Forms.Application]::DoEvents()
            $r.Content = Get-ReleaseContent $r.Url
        }
        $global:PA.Upd = @($list)
        Fill-Updates
        Write-Log ((L 'uResult') -f $list.Count, $nUpd)
        Set-Status ((L 'uResult') -f $list.Count, $nUpd)
    }
})

$lvU.Add_DoubleClick({
    if ($lvU.SelectedItems.Count -gt 0) {
        $t = $lvU.SelectedItems[0].Tag
        if ($t.Owner -and $t.Repo) { Start-Process ('https://github.com/' + $t.Owner + '/' + $t.Repo) }
    }
})
$btnUpdLib.Add_Click({ Start-Process 'https://openfpga-library.github.io/analogue-pocket/' })

$btnUpdAll.Add_Click({
    $global:PA.Loading = $true
    foreach ($it in $lvU.Items) { if ($it.Tag.Status -eq 'upd') { $it.Checked = $true } }
    $global:PA.Loading = $false
    Update-UpdLabel
})
$btnUpdNone.Add_Click({
    $global:PA.Loading = $true
    foreach ($it in $lvU.Items) { $it.Checked = $false }
    $global:PA.Loading = $false
    Update-UpdLabel
})

$btnUpdInstall.Add_Click({
    Use-Safe {
        if (-not (Require-Root)) { return }
        $sel = @($lvU.CheckedItems | ForEach-Object { $_.Tag })
        if ($sel.Count -eq 0) { Show-Msg (L 'uNothing') (L 'uTitle') 'OK' 'Information' | Out-Null; return }
        $names = (@($sel | Select-Object -First 15 | ForEach-Object { '  ' + $_.Id + '  ' + $_.NewVer }) -join "`r`n")
        if ($sel.Count -gt 15) { $names += ("`r`n  ... +" + ($sel.Count - 15)) }
        $q = (((L 'uQ') -f $sel.Count, $global:PA.Root) + "`r`n`r`n" + $names + "`r`n`r`n" + (L 'uQ2'))
        if ($cbUpdTools.Checked) { $q += ("`r`n" + (L 'uQTools')) }
        $q += ("`r`n`r`n" + (L 'uAsk'))
        if ((Show-Msg $q (L 'uTitle') 'YesNo' 'Question') -ne 'Yes') { return }
        $txtLog.Clear()
        $stamp = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
        $okN = 0; $failN = 0; $i = 0
        foreach ($r in $sel) {
            $i++
            $msg = ((L 'uInstalling') -f $i, $sel.Count, $r.Id)
            Set-Status $msg
            Write-Log $msg
            [System.Windows.Forms.Application]::DoEvents()
            $x = Install-CoreRelease $r.Id $r.Url $cbUpdTools.Checked $stamp
            if ($x.Ok) {
                $okN++
                Write-Log ((L 'uOne') -f $x.Written, $x.Skipped, $x.Failed)
                $r.Status = 'ok'; $r.InstVer = $r.NewVer; $r.InstDate = $r.NewDate
            } else {
                $failN++
                Write-Log ((L 'uFail') -f $r.Id, $x.Err)
            }
        }
        Fill-Updates
        Set-Status (L 'uDoneStatus')
        Write-Log ((L 'uDone') -f $okN, $failN)
        Show-Msg ((L 'uDone') -f $okN, $failN) (L 'uTitle') 'OK' 'Information' | Out-Null
    }
})

$btnRestoreZip.Add_Click({
    Use-Safe {
        if (-not (Require-Root)) { return }
        $ofd = New-Object System.Windows.Forms.OpenFileDialog
        $ofd.Filter = L 'sRestFilter'
        $ofd.Title = L 'sRestPick'
        if ($ofd.ShowDialog() -ne 'OK') { return }
        $q = ((L 'sRestQ') -f $global:PA.Root) + "`r`n`r`n" + $ofd.FileName
        if ($cbOver.Checked) { $q += ("`r`n`r`n" + (L 'sRestOver')) } else { $q += ("`r`n`r`n" + (L 'sRestSkip')) }
        if ((Show-Msg $q (L 'sRestTitle') 'YesNo' 'Question') -ne 'Yes') { return }
        $txtLog.Clear()
        Write-Log ((L 'sRestLog') -f $ofd.FileName)
        Invoke-RestoreBackup $ofd.FileName $cbOver.Checked
        Fill-Saves
        Set-Status (L 'sRestStatus')
    }
})

$btnRestore.Add_Click({
    Use-Safe {
        if (-not (Require-Root)) { return }
        $i = $lb.SelectedIndex
        if ($i -lt 0 -or $i -ge $global:PA.Runs.Count) { Show-Msg (L 'pickRun') (L 'restoreTitle') 'OK' 'Information' | Out-Null; return }
        $run = $global:PA.Runs[$i]
        if ((Show-Msg (((L 'restoreQ') -f $run.Name) + "`r`n`r`n" + (L 'restoreSkip')) (L 'restoreTitle') 'YesNo' 'Question') -ne 'Yes') { return }
        $txtLog.Clear()
        Write-Log ((L 'restoring') -f $run.Name)
        Invoke-Restore $run.Path $cbReset.Checked
        Fill-Runs
        Set-Status (L 'restoredStatus')
    }
})

$btnOpen.Add_Click({
    Use-Safe {
        if (-not (Require-Root)) { return }
        $td = Get-DelRoot
        if (Test-Path -LiteralPath $td) { Start-Process explorer.exe -ArgumentList ('"' + $td + '"') }
        else { Show-Msg (L 'noTd') (L 'folderTitle') 'OK' 'Information' | Out-Null }
    }
})

$btnLock.Add_Click({
    Use-Safe {
        if (-not (Require-Root)) { return }
        $txtLog.Clear()
        Update-Locks
        Set-Status (L 'lockStatus')
    }
})

$btnDel.Add_Click({
    Use-Safe {
        if (-not (Require-Root)) { return }
        $i = $lb.SelectedIndex
        if ($i -lt 0 -or $i -ge $global:PA.Runs.Count) { Show-Msg (L 'pickRun') (L 'delTitle') 'OK' 'Information' | Out-Null; return }
        $run = $global:PA.Runs[$i]
        $q1 = (((L 'delQ') -f $run.Name, (Format-MB $run.Bytes)) + "`r`n`r`n" + (L 'delNoBack'))
        if ((Show-Msg $q1 (L 'delTitle') 'YesNo' 'Warning') -ne 'Yes') { return }
        if ((Show-Msg (L 'delLast') (L 'delLastTitle') 'YesNo' 'Stop') -ne 'Yes') { return }
        Remove-Item -LiteralPath $run.Path -Recurse -Force
        Write-Log ((L 'deleted') -f $run.Name)
        Fill-Runs
    }
})

function Add-Help($ctrl, [string]$key) {
    $k = $key
    $ctrl.Add_MouseEnter({ $global:PA.Help.Text = L $k }.GetNewClosure())
    $ctrl.Add_MouseLeave({ $global:PA.Help.Text = L 'helpDefault' })
}
Add-Help $combo 'hDrive'; Add-Help $btnFind 'hFind'; Add-Help $btnScan 'hScan'; Add-Help $btnImg 'hImg'; Add-Help $cmbLang 'hLang'
Add-Help $txtSearch 'hSearch'; Add-Help $cmbFilter 'hFilter'; Add-Help $cbGroup 'hGroup'
Add-Help $cbAssets 'hAssets'; Add-Help $cbPlat 'hPlatCb'; Add-Help $cbData 'hData'; Add-Help $cbSaves 'hSavesCb'
Add-Help $btnRec 'hRec'; Add-Help $btnNone 'hNone'; Add-Help $btnMarkRem 'hRem'; Add-Help $btnMarkKeep 'hKeep'; Add-Help $btnOnly 'hOnly'
Add-Help $btnPreview 'hPrev'; Add-Help $btnLib 'hLib'
Add-Help $lvS 'hSList'; Add-Help $btnSRefresh 'hSRefresh'; Add-Help $btnSAll 'hSAll'; Add-Help $btnSNone 'hSNone'
Add-Help $txtDest 'hDest'; Add-Help $btnDest 'hDestPick'; Add-Help $btnBackup 'hBackup'; Add-Help $btnRestoreZip 'hRestoreZip'; Add-Help $cbOver 'hOver'; Add-Help $cbBackupRun 'hBackupRun'
Add-Help $lb 'hRuns'; Add-Help $cbReset 'hReset'; Add-Help $btnRestore 'hRestoreRun'; Add-Help $btnOpen 'hOpenRun'; Add-Help $btnLock 'hLockBtn'; Add-Help $btnDel 'hDelRun'
Add-Help $txtDelDir 'hDelDir'; Add-Help $btnDelDirPick 'hDelDir'; Add-Help $btnDelDirReset 'hDelDir'
Add-Help $btnExec 'hExec'; Add-Help $lblExecHint 'hExec'
Add-Help $btnBackupAll 'hSBackupAll'
Add-Help $btnUpdRun 'hURun'; Add-Help $lblUpdRunHint 'hURun'
$tabs.Add_SelectedIndexChanged({
    $on = ($tabs.SelectedTab -eq $tab4)
    $btnUpdRun.Visible = $on; $lblUpdRunHint.Visible = $on
    $btnExec.Visible = (-not $on); $lblExecHint.Visible = (-not $on)
    if ($on -and (-not $global:PA.PlatInv) -and (-not $global:PA.Busy)) { Use-Safe { Load-PlatInv } }
})
$btnUpdRun.Add_Click({ $btnUpdInstall.PerformClick() })
Add-Help $cmbUpdCat 'hUCat'; Add-Help $cmbUpdPlat 'hUPlat'; Add-Help $btnUpdLib 'hULib'; Add-Help $btnUpdCheck 'hUCheck'; Add-Help $cmbUpdMode 'hUMode'; Add-Help $lvU 'hUList'; Add-Help $btnUpdAll 'hUAll'; Add-Help $btnUpdNone 'hUNone'; Add-Help $btnUpdInstall 'hUInstall'; Add-Help $cbUpdTools 'hUTools'

function Get-RemovePlan($r) {
    $parts = New-Object System.Collections.ArrayList
    [void]$parts.Add(((L 'planCore') -f $r.Name))
    foreach ($p in $r.Own) {
        $others = @($global:PA.Users[$p] | Where-Object { ($_ -ne $r.Name) -and (-not $global:PA.Remove[$_]) })
        if ($others.Count -gt 0) { $oj = (@($others | Select-Object -First 2) -join ', '); [void]$parts.Add(((L 'planStay') -f $p, $oj)); continue }
        if ($r.Cat -eq 'D' -or $r.Cat -eq 'F') { if ($cbAssets.Checked) { [void]$parts.Add(((L 'planAssetsCore') -f $p, $r.Name)) } }
        else { if ($cbAssets.Checked) { [void]$parts.Add(((L 'planAssetsAll') -f $p)) } }
        if ($cbPlat.Checked) { [void]$parts.Add(((L 'planPlat') -f $p)) }
    }
    if ($cbData.Checked) { [void]$parts.Add((L 'planData')) }
    if ($cbSaves.Checked) { [void]$parts.Add((L 'planSaves')) } else { [void]$parts.Add((L 'planSavesStay')) }
    return ((L 'planHead') + ' ' + ($parts -join ' | '))
}

$lv.Add_MouseMove({
    param($sender, $e)
    $h = $lv.HitTest($e.X, $e.Y)
    $key = 'hListMain'
    if ($h.Item -and $h.Item.Tag -and $global:PA.Remove[$h.Item.Tag.Name]) {
        $pt = Get-RemovePlan $h.Item.Tag
        if ($global:PA.Help.Text -ne $pt) { $global:PA.Help.Text = $pt }
        return
    }
    if ($h.Item -and $h.SubItem) {
        $idx = $h.Item.SubItems.IndexOf($h.SubItem)
        if ($idx -eq 4) { $key = 'hColDec' } elseif ($idx -eq 6) { $key = 'hColLock' } elseif ($idx -eq 7) { $key = 'hColPlat' } elseif ($idx -eq 8) { $key = 'hColGh' }
    }
    $t = L $key
    if ($global:PA.Help.Text -ne $t) { $global:PA.Help.Text = $t }
})
$lv.Add_MouseLeave({ $global:PA.Help.Text = L 'helpDefault' })

# --- Reiter 2 und 4: feste Leisten oben/unten, damit die Knoepfe immer sichtbar sind
function Dock-Strip($tab, $ctrls, [string]$dock, [int]$h, [int]$offY) {
    $pnl = New-Object System.Windows.Forms.Panel
    $pnl.Dock = $dock
    $pnl.Height = $h
    foreach ($c in $ctrls) {
        $tab.Controls.Remove($c)
        $c.Location = New-Object System.Drawing.Point($c.Location.X, ($c.Location.Y - $offY))
        $c.Anchor = 'Top,Left'
        $pnl.Controls.Add($c)
    }
    $tab.Controls.Add($pnl)
}
# Reiter 1
$tab1.AutoScroll = $false; $tab1.Padding = New-Object System.Windows.Forms.Padding(6)
$pnlSkip.Visible = $false
$pnlA.Visible = $false
$btnLock.Visible = $false
$lblLockInfo.Visible = $false
$cbReset.Visible = $false
$lv.Columns[6].Width = 0
$pnlCb.Location = New-Object System.Drawing.Point(6, 2)
$pnlB.Location = New-Object System.Drawing.Point(6, 34)
$lblSel.Location = New-Object System.Drawing.Point(10, 70)
$lblTip.Location = New-Object System.Drawing.Point(10, 90)
$lblTip.Height = 34
Dock-Strip $tab1 @($lblS, $txtSearch, $lblF, $cmbFilter, $cbGroup) 'Top' 38 0
Dock-Strip $tab1 @($pnlCb, $pnlB, $lblSel, $lblTip) 'Bottom' 126 0
$lv.Dock = 'Fill'
$lv.BringToFront()
# Reiter 2: Platz neu verteilt
$lb.Height = 260
$cbReset.Top += 60
$pnlR1.Top += 60
foreach ($c in @($btnDel, $lblDel, $lblDelDir, $txtDelDir, $btnDelDirPick, $btnDelDirReset, $lblDelDirNow)) { $c.Top -= 40 }
# Reiter 3
$tab3.AutoScroll = $false; $tab3.Padding = New-Object System.Windows.Forms.Padding(6)
$pnlS1.Location = New-Object System.Drawing.Point(6, 0)
$lblSTotal.Location = New-Object System.Drawing.Point(10, 36)
$lblDest.Location = New-Object System.Drawing.Point(10, 60)
$txtDest.Location = New-Object System.Drawing.Point(10, 80)
$txtDest.Width = 800
$btnDest.Location = New-Object System.Drawing.Point(820, 78)
$pnlS2.Location = New-Object System.Drawing.Point(6, 112)
$cbBackupRun.Location = New-Object System.Drawing.Point(10, 148)
$lblSNote.Location = New-Object System.Drawing.Point(10, 172)
$lblDestInfo.Location = New-Object System.Drawing.Point(10, 218)
Dock-Strip $tab3 @($pnlS1, $lblSTotal, $lblDest, $txtDest, $btnDest, $pnlS2, $cbBackupRun, $lblDestInfo, $lblSNote) 'Bottom' 270 0
$lvS.Dock = 'Fill'
$lvS.BringToFront()
# Reiter 4
$tab4.AutoScroll = $false; $tab4.Padding = New-Object System.Windows.Forms.Padding(6)
$pnlU1.Location = New-Object System.Drawing.Point(6, 0)
$cbUpdTools.Location = New-Object System.Drawing.Point(10, 34)
$lblUpdSel.Location = New-Object System.Drawing.Point(10, 58)
$lblUpdInfo.Location = New-Object System.Drawing.Point(10, 80)
$lblUpdInfo.Size = New-Object System.Drawing.Size(1050, 64)
Dock-Strip $tab4 @($btnUpdCheck, $btnUpdLib, $cmbUpdMode, $lblUpdCat, $cmbUpdCat, $lblUpdPlat, $cmbUpdPlat) 'Top' 78 0
Dock-Strip $tab4 @($pnlU1, $cbUpdTools, $lblUpdSel, $lblUpdInfo) 'Bottom' 150 0
$lvU.Dock = 'Fill'
$lvU.BringToFront()

$lblHelp.Text = L 'helpDefault'
if (([string]$global:PA.BackDir).Trim() -ne '') {
    $global:PA.SetDest = $true
    $txtDest.Text = ([string]$global:PA.BackDir).Trim()
    $global:PA.SetDest = $false
    $global:PA.DestCustom = $true
}
Apply-Language

$form.Add_Shown({
    Use-Safe {
        Load-CoreData
        Write-Log ((L 'libData') -f $global:PA.Info.Count)
        Fill-Roots
        if ($global:PA.Root) { Fill-Runs }
    }
})

$global:PA.CoreRaw = @'
AR.Alpha96V|Alpha Denshi 68K96V arcade hardware|
Alius.ChisKit|GB, GBC and GBA cartridge ROM, save and RTC tools.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAc0lEQVR42u2SwQ7AIAxCwez/f5ndZhDMDtvRntS+0pYInPgtOI/ya4UUVQmpiVeIvelYGNBUHXpIAYD0NlOORltfnaLrsO7J0oxeBFyelW2qopTbMyxgplV8miStZLiVadeqpMnIaG78tvTY/6L984kPcQP0RB8Yrnjt/gAAAABJRU5ErkJggg==
August and Doctor Lucy.Tron|Tron - Analogue Pocket FPGA Adaptation|
August.Macross II|Super Spacefortress Macross II arcade core|
August.Macross|August Wong / Doctor Lucy van Pelt / Codex Jordan|
August.Mazinger|Mazinger Z (Cave) - BR-AX hardware-validated build|
AwesomeDolphin.SpaceInvaders|Space Invaders arcade machine|
BananaWiFi.GBPrinter|Digital Game Boy Printer for Analogue Pocket.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAEN0lEQVR42oWUzW9UZRTGn/PeOx935k47004rnUJL6UdaaLBiGyhWrEgRhUiEQICNSFyo/4AkbNy4cWGCQkgaI4SNSoAaIBGwKGKRABYtrQiFKXXaDDDQTjtzZ+7M/XiPi1Zxpc/mbH45m3N+DzH+P+rcYJJEeBxPTOUd8gQra+vCYBATAIAYABOzwN3BP00iATBL6HUr6iAFmOYhJmaROn8XXgihEKR0mS3RvC4qiZgA4jnmxrmijz0eK5OxSCvRFculgrahbY4iBpjF9xf9ULzJm7cf2AC0RUuXlReYi2u7JRFAzGBxsV93takL1yUqogE2UjPQVq8JFhRjXbckEDGkuHk8ILXBb3Lhlc3RgAI793D4uhXd0pxXctuWSwFiSelel3z9Z/HKCxGlkDNJ0732owuDtH2FBfFuhAWxFMd+9/kH+kI7mpEe+SOZQ8mi1page6UPH1S6buNWKVRQ4pbmupHaTfXWje/SCFXJ9PBw9WuNXSIdPpWoy66KgRgnhgIuq8zy3AA6VlT6OD957Q7efF74Jw723Csc2AQVs2NeCdhu4OeB8NYm1bWoLNoy2NdXH2Kj9JFVNpaOqBjL+SRAwlnSvrrGGh16SDXPVXcGpkttfbRn185tmXi7igQzGExO+TY7c+EygIkrr7c3q3kFw7uuxmJPEu0qUmL+Idxi8MblyLpad/T8maZI1q/2Nqx5r4GVx1BhCJZzx1aspu5n66Y8PbFMxNaMzzv3mg5BGBCwiPzeEEmAZHBD1a/7DyXq2xxv4cDbvbBb4gwbAkz2V1+ccv0uQK6Bq5kHt8kQysHde8el2ZQzBSCg+IZGknxoMiwlSJFtnnBj0Rs82LUv4SimRjZ5oELPevUd+05+2LGWTUmF1gXekMfd3/jptAnXMuG1gxCodPRn9oxtPjH72bCnNKhR9QJl5JOuw8Wso+SR8Gt2BVQsHqlKj7Tcjx07fvTHqoUlwkgmSj/aPJO1BacDvzQQaqGiwe8J/7RUeRjcvvnapdH7bsmSPS8GUqZDyhSN330/pzdARWn97a6zG6Nqbjyw6mWnyF6vNZu2mRRjuvzj5eWP2sIQ4FXWMv2IVfBIYzKenM2mxidmiiwU40HFyclXDXUlQ4AXLp/eefGMPasocAtGNm+5EAqeJKM/fLlb5FtrGCqI18expxfrU7qmgAEC3ExaVpw+/E5FNtTDADGkGD0amTzy0i6/4/F5BFzbNDmUOTz0Vixv7WyRAsRMUlzrK8t/XXyjI+S6kkEeNX3p2wVbvIXCxs55pcAsrp72h34bkM1LY7pwMhMj90LdTWZRbuicl3NO8zun0uXi/q2kyZAUrGmtlmahdFPLvzQnZjHbf9Mp0WS+4CqaJoqmpS7rCT8tDIBBUiBxPZ6FqgqWjkt6XcdiSMH4u3r+aaiZ+Hgqa8OjV9Y0lGF+zVPov/MXk2QhHtfWpB4AAAAASUVORK5CYII=
BarabashkaD.Radio86RK|Radio-86RK: monitor, ROM disk, on-screen keyboard, beeper|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAA+UlEQVR42tWUPUoDURSFvxdciOASTDEWsUhjoYXZhDtyDUEQQYQgiCDCkCZbENK5inOexVznL3EyhYUOvDmHy+Xj3AvvpU8Of0ce06SRpOPBjm2QPgZ6ThSZBnM5SIO5/jhpGqUNMGUDtRomkpBq1qmk6h+KpCZTBiCxjiBnrAvcz1RWrKL8rhTl7nRuxsHnvM+qSpekZhwEs7c9e0oAvM4xpNAf9jR/6WqPlEnkln/eu/FVnPAXq5o0sY1twE85Xbrnje3WxqVHuOp5IalNsh9yuu76XZJ0D4uO75DuMnZo2xvb9XTLmGvZ8/z723JzgJRuf+19GtP0Bayg++q3yWPdAAAAAElFTkSuQmCC
BitBird.GBA|BitBird GBA: Game Boy Advance compatible openFPGA core.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAVElEQVR42mP8z0AYMDGMeEUsEIoRxv+PjUt16+AmY7WUUusY4aZTaBLCIFJ9x4jqRSSDKHMTskE4ApM4k1AMosRNqAaRFU4IAxhpkugYR8sCohQBABuZEE2XIn2IAAAAAElFTkSuQmCC
Buyukcaglar.lotus2|PocketLotus2 on openfpgaOS|
Chainy.Model1|'Sega Model 1 arcade board: Virtua Racing, Virtua Formula, Virtua|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAnElEQVR42u3QvQpBARiH8Z+PxYLsJoMssriGs5JwQbK7CJNVypHNciaDqzDpZJGBLCJFHUzKM749Pf17+fOrpOBgqgfGOnIoGmkrXKV0klIWjqoyTlIqjmBqonWTkpdYa4o0bNRA19bgo1IoEAmE+mD7IKUTPyuOS6XVisUin4/j+/WTTTtnZeyfSu+UmBtavpDeK80M1b8p/UnGBSZGIQf8QScpAAAAAElFTkSuQmCC
Chainy.Screamer|Screamer (1995): RISC-V soft core and a hardware 3D renderer|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
Chainy.Screamer2|Screamer 2 (1996): RISC-V soft core and a hardware 3D renderer|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
EmDav.Alpha96V|Alpha Denshi 68K96V arcade hardware|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.CPS3Jojo|JoJo's Venture. By EmDav.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.CPS3JojoHFTF|JoJo's Bizarre Adventure: Heritage for the Future. By EmDav.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.CPS3Multi|Capcom CPS-3 collection, six games. By EmDav.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.CPS3NewGeneration|'Street Fighter III: New Generation for Analogue Pocket. Proof|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.CPS3RedEarth|Red Earth for Analogue Pocket. Proof of concept by EmDav.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.CPS3SecondImpact|Street Fighter III: 2nd Impact. By EmDav.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.CPS3ThirdStrike|'Street Fighter III: 3rd Strike for Analogue Pocket. Proof of concept|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.CapcomZN1|Capcom ZN-1 / Early Release / Pocket port by EmDav|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.ChangeAirBlade|SSV board: meathax. V60: mmnbass. Pocket port: EmDav. GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.DriftOut94|SSV board: meathax. V60: mmnbass. Pocket port: EmDav. GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.DynaGear|Dyna Gear (Sammy SSV). Board RTL: meathax, V60: mmnbass. GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.IGSPGM|IGS PolyGame Master. Demon Front bring-up.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.IGSPGMClassic|IGS PGM boards with ASIC3 or IGS022/025 protection.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.IGSPGMGladiator|The Gladiator v107 on IGS PolyGame Master.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.IGSPGMType2|IGS PolyGame Master Type 2 protection boards.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.IGSPGMType3|IGS PGM Type 3 expansion|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.MK2|Mortal Kombat II (Midway T-Unit). Board RTL: Gm0rk, GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.MonsterSlider|SSV board: meathax. V60: mmnbass. Pocket port: EmDav. GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.NBAHangtime|NBA Hangtime / Maximum Hangtime (Midway Wolf Unit), GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.NamcoS2|Namco System 2 Standard (C65). Board RTL: kuzearcade, GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.PGMBeeStorm|DoDonPachi II - Bee Storm on IGS PGM.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.PGMCave|CAVE PGM shooters: Ketsui, Espgaluda and DoDonPachi DaiOuJou.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.PGMType1|IGS PGM Type 1 horizontal arcade games.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.RampageWT|Rampage World Tour (Midway Wolf Unit), GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.SSV|SSV board: meathax. V60: mmnbass. Pocket port: EmDav. GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.STV|Sega ST-V / 23 game entries / Port by EmDav|
EmDav.SegaXMulti|Sega X Board - Nine arcade games|
EmDav.SegaXabcop|A.B. Cop / Sega X Board / Port by EmDav|
EmDav.SegaXaburner131|After Burner / Sega X Board / Port by EmDav|
EmDav.SegaXaburner2|After Burner II / Sega X Board / Port by EmDav|
EmDav.SegaXgpriders|GP Rider / Sega X Board / Port by EmDav|
EmDav.SegaXlastsurv|Last Survivor / Sega X Board / Port by EmDav|
EmDav.SegaXloffire|Line of Fire / Sega X Board / Port by EmDav|
EmDav.SegaXrachero|Racing Hero / Sega X Board / Port by EmDav|
EmDav.SegaXsmgp|Super Monaco GP / Sega X Board / Port by EmDav|
EmDav.SegaXthndrbld|Thunder Blade / Sega X Board / Port by EmDav|
EmDav.SegaYMulti|Sega Y Board|
EmDav.SegaYgforce2|Galaxy Force II / Early Release / Port by EmDav|
EmDav.SegaYgloc|G-LOC Air Battle / Early Release / Port by EmDav|
EmDav.SegaYpdrift|Power Drift / Early Release / Port by EmDav|
EmDav.SegaYrchase|Rail Chase / Early Release / Port by EmDav|
EmDav.SegaYstrkfgtr|Strike Fighter / Early Release / Port by EmDav|
EmDav.StormBlade|SSV board: meathax. V60: mmnbass. Pocket port: EmDav. GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.TUnit|Midway T-Unit for Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.TwinEagleII|SSV board: meathax. V60: mmnbass. Pocket port: EmDav. GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.UltraXWeapons|SSV board: meathax. V60: mmnbass. Pocket port: EmDav. GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.Vasara|SSV board: meathax. V60: mmnbass. Pocket port: EmDav. GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.Vasara2|SSV board: meathax. V60: mmnbass. Pocket port: EmDav. GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.WWFMania|WWF WrestleMania (Midway Wolf Unit), GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.WolfUnit|Midway Wolf Unit arcade. Core by Gm0rk (MiSTer), GPL-3.0|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.YUnit|Midway Y-Unit for Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.ZN1Gallop|Capcom ZN-1 / Early Release / Pocket port by EmDav|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.ZN1SFEX|Capcom ZN-1 / Early Release / Pocket port by EmDav|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.ZN1SFEXPlus|Capcom ZN-1 / Early Release / Pocket port by EmDav|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.ZN1StarGlad|Capcom ZN-1 / Early Release / Pocket port by EmDav|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.ZN1Toshinden2|Capcom ZN-1 / Early Release / Pocket port by EmDav|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAN0lEQVR42mP8z0AYMDHQVRELAwMDAwMjTvn/A+AmRkQ4McLdgMwcADeNKhpVRP00Pmjz3aAJJwAnuQhDvNozEQAAAABJRU5ErkJggg==
EmDav.mk|Mortal Kombat for Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.nbajam|NBA Jam for Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.nbajamte|NBA Jam Tournament Edition for Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.smashtv|Smash T.V. for Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.term2|Terminator 2 for Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.totcarn|Total Carnage for Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
EmDav.trog|Trog for Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAiElEQVR42sWUwQ7AIAhDrdn//3J3mBuwUJyX6cVEXgoUItjmp7cNEFQYXgkV86RDwVhN0MwFQdeM2B2kkLcAigk+QTDtUIHts/sNAq13mgl0b0tK0kb6mlgxa92xEFr0iVrIKVEyPh0Vc/tkS0d3p7MbwJuJSmF2eguYltezljjbJyZm4Mt3eAKbXR9AoE2zJAAAAABJRU5ErkJggg==
Essemyth.Nibbler|Rock-Ola Nibbler (1982) arcade core.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAaElEQVR42r2TUQ7AIAhDXxfvf+Xud3GDCTHya23oS5H5n2tBw4ifBIBXneTp53OMABedtCld5uMGJ78oFTiNeJNiupSTK06pSOrsFFHvcPJnM/ek613LnmaKvAurTsLB1fX6dAbmYdENVV4TT3csQgAAAAAASUVORK5CYII=
Gm0rk.AtariG1_PitFight|Pit-Fighter on the Atari G1 arcade hardware|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAC9UlEQVR42qWUzW8bVRTFz7w3H449tieeOIlxaYL7lVSq1ECEaNQKWCBVIIUNYsOqC9iyQF4i/gtWbFl00U2lCgkhlVZtChFSAxFpG6MmOPXYtT1Tz4zfzHg+3rAAiZraAom7e1dH5/503tUVUvx7kf+ggTj+3HAPvVn+qnJjrCs8P+4yf/qwpq9sEYONpo5rjWqyKfx4ZDwLhTGr9O96t1xeFucpIcp4P32eyViorAzONqKn+wy9ja3J4Do5t4lKu7f7yk7PnMb0U+lYz28bXa1WKGuDKRGQrpajopJJrRxP9yY7bV4OaiiIj3eM3AKpnJyYU711ml/4/EjrbRp3KyUZ9NYkp4+fXIrf+2Jt9QPmVWPGlYlM5DP+9Xdls+5U6Q9h/oQ6keleYEDLHT1StdLK6vHytxP/7nXxU96Jguz9hvF20ro1OYLtBTu01MwZ0TObSjotzMQfCgfbdm1ZZhCm7dMV6pulN25fk2ox7KmrIiz1VPmjL9+kmkWmLF39Ioud75Viu6X6VnH7RVEdwPklv0kaX4V6sY95cpR0x0V1LMr6GZYGbmD/fqepMHGxAyRd6X1c/UtUxwow6CwvzgWR9NvPwvBup6ofWin0t86yJnAVInAqK2WRyT/45ZhCUr66s/HJ9YeNtXR2YU3oU92XAREoI1UU9RA6HYVhOEL/WbX4Gs3wmSezBVvKeoAIJLl0Ru3uBS8rtuS7cbtPIoHyUEoia35upKmACBQzrB82ttbnHNWj4EFBJorsccl1GJtZyhuACKjc6vnNXjETx17WTlztuCk4ksCGbifOnxRGAAEKjtX59Z4XutVMXpnlub19Tkt5+DFr3OxXIgEggBPJpZpgvkTDjBjaJB0G+azsdm2Pwl3rtgNABDzphBfL+0vWY9H1h52INqrwvDROZ/ofrt+PXUAEHuSQyKfmvtHlUdqnMczd9UEQRImy+84VSyW5P5mKnA26oXPT4Y7bGgwKiTlgLBEODi55NF9y/3F6/tel+wOq/HDeCY14ywAAAABJRU5ErkJggg==
Gm0rk.AtariG42|Guardians of the 'Hood and Danger Express|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACHUlEQVR42n3U32tSYRjA8e856rGcbg6twTBFzLQ1VCgoqCihm6igmy4aFQXd1I03/Vh/QDdN6CKJ1k10s8uIYOsyVqMMgtYaDEKmi2IqTmdO3dSjXWirc9Lz3jzv+/Dhfd7zPuccocXjJFrDfRMRtA1J0CszO8wlM6WBQkORFZVo/y3f+Ljnjg0tJChCD2RoB70mMraDpInMMtDEpImsdUBmQBMNbQF1dmshcWgD2MShhQZ1JaBRc+g0kJ88QF509EbCcdIAPznWG/ltpAC+ERzshaQLrGUBlprCRaE7Eq9YmAGgGsd9uiuSrvlIfm3PZ8qEz4r/IWHkrp/Cs1Z7tfVE5kRk+xE7/T4fNEMuVv2TTsduSMOR3Gz8352OmuHTw/LfY/x48B3sIeWb05h/kwWgU5Dio71hr7JcNCd3EsuT/GrPEgnJokAZdLJgAJrlhNgEDNShsa4sF7gU27gHfJ666rrf4MxJys+TYc9TxRUc4VAxOl2KThtH+pzgnp2Yu65X3ZPB8zEgZ1brmaKr+mUUSGffSmYV2tN4bbIDMLowHwRgpFlRoQOLlRVf+3CLyX4rCJfHXtZUKGQ/tzMEYOs7eEreB6Lr/QdV76z9K3LKZQR8+UI9FQR56rAFZe+8q68QAi4g9G6O4YgBlhfGJkFstbZ3csahFXfW1vSmJUhndq1v8sLkrRQtJgChxW3t/xMT6o+z+xDBrS3c8BuyCqKwMcFq6QAAAABJRU5ErkJggg==
Gorek.TamagotchiColor|Colour Tamagotchi (Epson S1C33). Hardware port of tamaemu|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADYUlEQVR42m2UX2hbVRzHv79zbpY2TdI0TdImrls6WdqyreioOF9kznVuuIf5B9pNRfBBivNFRXQvgiB79EHwQdQiPrTMKVRwHRuzFMdEVFhbplTZKtLONkmbNMv/5J7z8+Emt7e683K5537u93fO7/f7/ojhWKwhAWgtyblNTkhJQOXJ3QJoovtCDCpOX/4rDW/v46ei0OI+kBYY/2iFJABtBkfOeZX8H6RFbuyyT1faAlTYdLlzA58MmsZ/IC1yoz9GNg48M/QAZeanZ72lwMVBW4uZmVnrzImOeOSD9Vo+k7lXLU4morHEPCvrawMy1Rn/7r5LtfRqMpVKrq1Vbx3pjh5IKeWATL7o2xu6wHdTaWv9U7nVF29/i01mZiYGwMgeXS+++W7KZd+6Hvz+FU9p6pCSAAQAKLqypPeNZY2t/Lmyw8/naxPWiwAAWfvcU3rJZzprISovt/i+W5IagAFAi8XfjJ1PFiWQn7zye84T6nviWX954ND16sweLawU1PmzYOfZ6mo6PR1tCk2l16rjwdCrbDKzAYDwE9EQE5ZG8hh6Z4iW57+WEJXB9vJcycMEAwBxllw7FeF8HgNTbqC/fwSAGWkvFcoe6+As8ndkMF6j+lXgNbddVTMQ15nb0I3bsQkyGKkysA+YCYfD4TMAhAFt2imAALT1f8XZkU0RS0mBBBBpBf4AjqTHGwEFWDUgYm+v3lzewa5jwMd1u1Hl5jIF94AsJTY6uLwqGee8uD36c6XyNwDAyGZEq78JaTyk9ZxkPDgRxg9P9/S8DwC6ZTGr+ts0WWUhPCpd1zMuxmM3vrz6Z6E9kjh2FOBrZD5CSljty5Q/nKx8eiInnRZ0pU5Wq9MHlbTCkfK9UDImttkUpvebjcrhh7XdT4Tn/K2z33bWHT71LY77q6dJ23kSavfZDe97cwGbUu7yG8Xi8EltbFmKufjUEiW+iG4KIkDrNrx9oaN0bX/DxpZbFC8kYrH9l2qF9WQyfa++cDzUG5xs+KBpKTZ5PtG9q+v12buFYvrX83u74sGJJsO2zU1j4cWVQN61q4fW7xT8ZfrwtG3zphKzycmxUGesOxzuioUDx2/aOg4lQAv88tXMRpF2BA+ODsutobJtiDELlFdS5O31wTmetk86aJaNp3B68F90YsqCLYfVswAAAABJRU5ErkJggg==
GuardianSoul.NintendoDS|A Nintendo DS core for the Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAVUlEQVR42u2TOwoAIAxDE+n9rxwHBxXET+0kdn48G0wprCdtMDAA4ATQrikOsv71dug0aZCL4Yt/6HHIag+jmjm7vlNT23Rem0pGenaiFsl0aAr4uwwBKQtTUTyqwAAAAABJRU5ErkJggg==
GuardianSoul.PlayStation|PlayStation core built on the MiSTer PSX core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAa0lEQVR42sWUUQ7AIAhD6eL9r9z9ubkAAyHRLxPwiaUIyv+6Ajkyni0+IeZIoMF5szIkGGEmSZhnoLKiOsG/SphS3H/jTu90/TMk1P3UlzTsEGetOyQoDq/VtPYySqKrNw9NS+cEd/4qZT/dXa4YTSXCyKIAAAAASUVORK5CYII=
HarpMudd.Berzerk|Berzerk (Stern, 1980)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADiklEQVR42m2UfVBUZRTGn/fuiixTrEOhFOKMTkPk2BCJUtBUAxhoRQNWk5DytYKrizZD6kQmfSjTx5QzjoCW1YriYBL0B7pOFCxIXyMz0AeGWyimYStKLLurW3Lv0x/37u61ev+5973vb573nHuecwQRXkpAAIICQISk+24Mv54fOlu1NFZAEO5T++KT54ZOREjpDWdXbdTKAzcgGFHY7t/xeMZL/4KUqbftj5XOqOKYAkCKF3u9+52VVWbtUpIk7QkFvx1NM+fn/z007h72FxREpx/5NT++RT1VoZb5Dpai9CBlW2pPZ9oI2VQEGzs0CiRv2Bc4vVWRlR7SItDbibsvk54SU7XvxLwWWYMuJhyfssBGkiuAnk5gJUmWw+o/fse4Bm19ljaUDNtVqDcIeZ5HNZ+sVaHtc0YrTBtciVYN+lyFxpafqZhpGzXvJI2AN/fk+xWbil2ZWrpCfdY4fB8H9mTlXAPA7+7qSS3zHATWhWOae4w984GjV9c82Js0QEn+utgwkhWtqxSBi05v3zlAxGSfjnr6K8KDXfcVkjcrQawXAFrJJx6oM1yXsDQvqFCXl9evKoENWk0l5ZlUYcScfb/3AwA+pAwAAvrVevuhWEiATAMAYFoOHSWmYuG9qpWoEBJVXQEIkfhlmgotTBcpi8OZSFoQACrk4czbNAPteqQphFDvTKGLRioL21dAAmZIAX2oKrpa2wWEEZDotsSX6yHelN6qewrHIeFUh6L/2zkLErN1mgo+7Yd063ue+o7DobtS7PHzDizSqiOhybnbtztCMmQ0I6nbG6RWxAF35gZ1J7sX+dvSJZAvrDmEda7GvT0kj02T5F8Okl2NjWfL0L6qhgT5auyZctMGH31brd6Nlxq6HR8ULWtzZTnotZg2jcTUqfatXjxoQ8m1xk8+a7A+tDP7qbcefo2vf/SztwgvDia/QtIIYPO7lhalIXpjfV+pWUHh9FVl6MTEn49uabauLfrBqTXntH1W8rA1svLkmNfvngxcn/zjwtSFvrKoLa6kmGY51JyHzUtO12TinT2jasueq38Ty7b9dP+sVpKkNguOPJfSNTFY7EuPAyB46ZtbmlJMOd+35etngXxl8+zSgcvjawUAGNZfcQ8Uxb08IVOvBGD7t1/URhbsVwTFzNXtvh25Gdv+O59w/sdfqpfMpgDg7q9PSE74nyEGQAkEnUKT3gv/AFxN64r3JmefAAAAAElFTkSuQmCC
HarpMudd.BombJack|Bomb Jack (Tehkan, 1984)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADiklEQVR42m2UfVBUZRTGn/fuiixTrEOhFOKMTkPk2BCJUtBUAxhoRQNWk5DytYKrizZD6kQmfSjTx5QzjoCW1YriYBL0B7pOFCxIXyMz0AeGWyimYStKLLurW3Lv0x/37u61ev+5973vb573nHuecwQRXkpAAIICQISk+24Mv54fOlu1NFZAEO5T++KT54ZOREjpDWdXbdTKAzcgGFHY7t/xeMZL/4KUqbftj5XOqOKYAkCKF3u9+52VVWbtUpIk7QkFvx1NM+fn/z007h72FxREpx/5NT++RT1VoZb5Dpai9CBlW2pPZ9oI2VQEGzs0CiRv2Bc4vVWRlR7SItDbibsvk54SU7XvxLwWWYMuJhyfssBGkiuAnk5gJUmWw+o/fse4Bm19ljaUDNtVqDcIeZ5HNZ+sVaHtc0YrTBtciVYN+lyFxpafqZhpGzXvJI2AN/fk+xWbil2ZWrpCfdY4fB8H9mTlXAPA7+7qSS3zHATWhWOae4w984GjV9c82Js0QEn+utgwkhWtqxSBi05v3zlAxGSfjnr6K8KDXfcVkjcrQawXAFrJJx6oM1yXsDQvqFCXl9evKoENWk0l5ZlUYcScfb/3AwA+pAwAAvrVevuhWEiATAMAYFoOHSWmYuG9qpWoEBJVXQEIkfhlmgotTBcpi8OZSFoQACrk4czbNAPteqQphFDvTKGLRioL21dAAmZIAX2oKrpa2wWEEZDotsSX6yHelN6qewrHIeFUh6L/2zkLErN1mgo+7Yd063ue+o7DobtS7PHzDizSqiOhybnbtztCMmQ0I6nbG6RWxAF35gZ1J7sX+dvSJZAvrDmEda7GvT0kj02T5F8Okl2NjWfL0L6qhgT5auyZctMGH31brd6Nlxq6HR8ULWtzZTnotZg2jcTUqfatXjxoQ8m1xk8+a7A+tDP7qbcefo2vf/SztwgvDia/QtIIYPO7lhalIXpjfV+pWUHh9FVl6MTEn49uabauLfrBqTXntH1W8rA1svLkmNfvngxcn/zjwtSFvrKoLa6kmGY51JyHzUtO12TinT2jasueq38Ty7b9dP+sVpKkNguOPJfSNTFY7EuPAyB46ZtbmlJMOd+35etngXxl8+zSgcvjawUAGNZfcQ8Uxb08IVOvBGD7t1/URhbsVwTFzNXtvh25Gdv+O59w/sdfqpfMpgDg7q9PSE74nyEGQAkEnUKT3gv/AFxN64r3JmefAAAAAElFTkSuQmCC
HarpMudd.Mp3Player|MP3 Player|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADiklEQVR42m2UfVBUZRTGn/fuiixTrEOhFOKMTkPk2BCJUtBUAxhoRQNWk5DytYKrizZD6kQmfSjTx5QzjoCW1YriYBL0B7pOFCxIXyMz0AeGWyimYStKLLurW3Lv0x/37u61ev+5973vb573nHuecwQRXkpAAIICQISk+24Mv54fOlu1NFZAEO5T++KT54ZOREjpDWdXbdTKAzcgGFHY7t/xeMZL/4KUqbftj5XOqOKYAkCKF3u9+52VVWbtUpIk7QkFvx1NM+fn/z007h72FxREpx/5NT++RT1VoZb5Dpai9CBlW2pPZ9oI2VQEGzs0CiRv2Bc4vVWRlR7SItDbibsvk54SU7XvxLwWWYMuJhyfssBGkiuAnk5gJUmWw+o/fse4Bm19ljaUDNtVqDcIeZ5HNZ+sVaHtc0YrTBtciVYN+lyFxpafqZhpGzXvJI2AN/fk+xWbil2ZWrpCfdY4fB8H9mTlXAPA7+7qSS3zHATWhWOae4w984GjV9c82Js0QEn+utgwkhWtqxSBi05v3zlAxGSfjnr6K8KDXfcVkjcrQawXAFrJJx6oM1yXsDQvqFCXl9evKoENWk0l5ZlUYcScfb/3AwA+pAwAAvrVevuhWEiATAMAYFoOHSWmYuG9qpWoEBJVXQEIkfhlmgotTBcpi8OZSFoQACrk4czbNAPteqQphFDvTKGLRioL21dAAmZIAX2oKrpa2wWEEZDotsSX6yHelN6qewrHIeFUh6L/2zkLErN1mgo+7Yd063ue+o7DobtS7PHzDizSqiOhybnbtztCMmQ0I6nbG6RWxAF35gZ1J7sX+dvSJZAvrDmEda7GvT0kj02T5F8Okl2NjWfL0L6qhgT5auyZctMGH31brd6Nlxq6HR8ULWtzZTnotZg2jcTUqfatXjxoQ8m1xk8+a7A+tDP7qbcefo2vf/SztwgvDia/QtIIYPO7lhalIXpjfV+pWUHh9FVl6MTEn49uabauLfrBqTXntH1W8rA1svLkmNfvngxcn/zjwtSFvrKoLa6kmGY51JyHzUtO12TinT2jasueq38Ty7b9dP+sVpKkNguOPJfSNTFY7EuPAyB46ZtbmlJMOd+35etngXxl8+zSgcvjawUAGNZfcQ8Uxb08IVOvBGD7t1/URhbsVwTFzNXtvh25Gdv+O59w/sdfqpfMpgDg7q9PSE74nyEGQAkEnUKT3gv/AFxN64r3JmefAAAAAElFTkSuQmCC
HarpMudd.Mpatrol|Moon Patrol (Irem, 1982)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADiklEQVR42m2UfVBUZRTGn/fuiixTrEOhFOKMTkPk2BCJUtBUAxhoRQNWk5DytYKrizZD6kQmfSjTx5QzjoCW1YriYBL0B7pOFCxIXyMz0AeGWyimYStKLLurW3Lv0x/37u61ev+5973vb573nHuecwQRXkpAAIICQISk+24Mv54fOlu1NFZAEO5T++KT54ZOREjpDWdXbdTKAzcgGFHY7t/xeMZL/4KUqbftj5XOqOKYAkCKF3u9+52VVWbtUpIk7QkFvx1NM+fn/z007h72FxREpx/5NT++RT1VoZb5Dpai9CBlW2pPZ9oI2VQEGzs0CiRv2Bc4vVWRlR7SItDbibsvk54SU7XvxLwWWYMuJhyfssBGkiuAnk5gJUmWw+o/fse4Bm19ljaUDNtVqDcIeZ5HNZ+sVaHtc0YrTBtciVYN+lyFxpafqZhpGzXvJI2AN/fk+xWbil2ZWrpCfdY4fB8H9mTlXAPA7+7qSS3zHATWhWOae4w984GjV9c82Js0QEn+utgwkhWtqxSBi05v3zlAxGSfjnr6K8KDXfcVkjcrQawXAFrJJx6oM1yXsDQvqFCXl9evKoENWk0l5ZlUYcScfb/3AwA+pAwAAvrVevuhWEiATAMAYFoOHSWmYuG9qpWoEBJVXQEIkfhlmgotTBcpi8OZSFoQACrk4czbNAPteqQphFDvTKGLRioL21dAAmZIAX2oKrpa2wWEEZDotsSX6yHelN6qewrHIeFUh6L/2zkLErN1mgo+7Yd063ue+o7DobtS7PHzDizSqiOhybnbtztCMmQ0I6nbG6RWxAF35gZ1J7sX+dvSJZAvrDmEda7GvT0kj02T5F8Okl2NjWfL0L6qhgT5auyZctMGH31brd6Nlxq6HR8ULWtzZTnotZg2jcTUqfatXjxoQ8m1xk8+a7A+tDP7qbcefo2vf/SztwgvDia/QtIIYPO7lhalIXpjfV+pWUHh9FVl6MTEn49uabauLfrBqTXntH1W8rA1svLkmNfvngxcn/zjwtSFvrKoLa6kmGY51JyHzUtO12TinT2jasueq38Ty7b9dP+sVpKkNguOPJfSNTFY7EuPAyB46ZtbmlJMOd+35etngXxl8+zSgcvjawUAGNZfcQ8Uxb08IVOvBGD7t1/URhbsVwTFzNXtvh25Gdv+O59w/sdfqpfMpgDg7q9PSE74nyEGQAkEnUKT3gv/AFxN64r3JmefAAAAAElFTkSuQmCC
HarpMudd.Popeye|Popeye (rev D / rev F / unprotected / bootleg) and Sky Skipper|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADiklEQVR42m2UfVBUZRTGn/fuiixTrEOhFOKMTkPk2BCJUtBUAxhoRQNWk5DytYKrizZD6kQmfSjTx5QzjoCW1YriYBL0B7pOFCxIXyMz0AeGWyimYStKLLurW3Lv0x/37u61ev+5973vb573nHuecwQRXkpAAIICQISk+24Mv54fOlu1NFZAEO5T++KT54ZOREjpDWdXbdTKAzcgGFHY7t/xeMZL/4KUqbftj5XOqOKYAkCKF3u9+52VVWbtUpIk7QkFvx1NM+fn/z007h72FxREpx/5NT++RT1VoZb5Dpai9CBlW2pPZ9oI2VQEGzs0CiRv2Bc4vVWRlR7SItDbibsvk54SU7XvxLwWWYMuJhyfssBGkiuAnk5gJUmWw+o/fse4Bm19ljaUDNtVqDcIeZ5HNZ+sVaHtc0YrTBtciVYN+lyFxpafqZhpGzXvJI2AN/fk+xWbil2ZWrpCfdY4fB8H9mTlXAPA7+7qSS3zHATWhWOae4w984GjV9c82Js0QEn+utgwkhWtqxSBi05v3zlAxGSfjnr6K8KDXfcVkjcrQawXAFrJJx6oM1yXsDQvqFCXl9evKoENWk0l5ZlUYcScfb/3AwA+pAwAAvrVevuhWEiATAMAYFoOHSWmYuG9qpWoEBJVXQEIkfhlmgotTBcpi8OZSFoQACrk4czbNAPteqQphFDvTKGLRioL21dAAmZIAX2oKrpa2wWEEZDotsSX6yHelN6qewrHIeFUh6L/2zkLErN1mgo+7Yd063ue+o7DobtS7PHzDizSqiOhybnbtztCMmQ0I6nbG6RWxAF35gZ1J7sX+dvSJZAvrDmEda7GvT0kj02T5F8Okl2NjWfL0L6qhgT5auyZctMGH31brd6Nlxq6HR8ULWtzZTnotZg2jcTUqfatXjxoQ8m1xk8+a7A+tDP7qbcefo2vf/SztwgvDia/QtIIYPO7lhalIXpjfV+pWUHh9FVl6MTEn49uabauLfrBqTXntH1W8rA1svLkmNfvngxcn/zjwtSFvrKoLa6kmGY51JyHzUtO12TinT2jasueq38Ty7b9dP+sVpKkNguOPJfSNTFY7EuPAyB46ZtbmlJMOd+35etngXxl8+zSgcvjawUAGNZfcQ8Uxb08IVOvBGD7t1/URhbsVwTFzNXtvh25Gdv+O59w/sdfqpfMpgDg7q9PSE74nyEGQAkEnUKT3gv/AFxN64r3JmefAAAAAElFTkSuQmCC
HarpMudd.Ringking|Ring King (Woodplace / Data East, 1985)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADiklEQVR42m2UfVBUZRTGn/fuiixTrEOhFOKMTkPk2BCJUtBUAxhoRQNWk5DytYKrizZD6kQmfSjTx5QzjoCW1YriYBL0B7pOFCxIXyMz0AeGWyimYStKLLurW3Lv0x/37u61ev+5973vb573nHuecwQRXkpAAIICQISk+24Mv54fOlu1NFZAEO5T++KT54ZOREjpDWdXbdTKAzcgGFHY7t/xeMZL/4KUqbftj5XOqOKYAkCKF3u9+52VVWbtUpIk7QkFvx1NM+fn/z007h72FxREpx/5NT++RT1VoZb5Dpai9CBlW2pPZ9oI2VQEGzs0CiRv2Bc4vVWRlR7SItDbibsvk54SU7XvxLwWWYMuJhyfssBGkiuAnk5gJUmWw+o/fse4Bm19ljaUDNtVqDcIeZ5HNZ+sVaHtc0YrTBtciVYN+lyFxpafqZhpGzXvJI2AN/fk+xWbil2ZWrpCfdY4fB8H9mTlXAPA7+7qSS3zHATWhWOae4w984GjV9c82Js0QEn+utgwkhWtqxSBi05v3zlAxGSfjnr6K8KDXfcVkjcrQawXAFrJJx6oM1yXsDQvqFCXl9evKoENWk0l5ZlUYcScfb/3AwA+pAwAAvrVevuhWEiATAMAYFoOHSWmYuG9qpWoEBJVXQEIkfhlmgotTBcpi8OZSFoQACrk4czbNAPteqQphFDvTKGLRioL21dAAmZIAX2oKrpa2wWEEZDotsSX6yHelN6qewrHIeFUh6L/2zkLErN1mgo+7Yd063ue+o7DobtS7PHzDizSqiOhybnbtztCMmQ0I6nbG6RWxAF35gZ1J7sX+dvSJZAvrDmEda7GvT0kj02T5F8Okl2NjWfL0L6qhgT5auyZctMGH31brd6Nlxq6HR8ULWtzZTnotZg2jcTUqfatXjxoQ8m1xk8+a7A+tDP7qbcefo2vf/SztwgvDia/QtIIYPO7lhalIXpjfV+pWUHh9FVl6MTEn49uabauLfrBqTXntH1W8rA1svLkmNfvngxcn/zjwtSFvrKoLa6kmGY51JyHzUtO12TinT2jasueq38Ty7b9dP+sVpKkNguOPJfSNTFY7EuPAyB46ZtbmlJMOd+35etngXxl8+zSgcvjawUAGNZfcQ8Uxb08IVOvBGD7t1/URhbsVwTFzNXtvh25Gdv+O59w/sdfqpfMpgDg7q9PSE74nyEGQAkEnUKT3gv/AFxN64r3JmefAAAAAElFTkSuQmCC
HarpMudd.Shollow|Satan's Hollow (Bally Midway, 1982)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADiklEQVR42m2UfVBUZRTGn/fuiixTrEOhFOKMTkPk2BCJUtBUAxhoRQNWk5DytYKrizZD6kQmfSjTx5QzjoCW1YriYBL0B7pOFCxIXyMz0AeGWyimYStKLLurW3Lv0x/37u61ev+5973vb573nHuecwQRXkpAAIICQISk+24Mv54fOlu1NFZAEO5T++KT54ZOREjpDWdXbdTKAzcgGFHY7t/xeMZL/4KUqbftj5XOqOKYAkCKF3u9+52VVWbtUpIk7QkFvx1NM+fn/z007h72FxREpx/5NT++RT1VoZb5Dpai9CBlW2pPZ9oI2VQEGzs0CiRv2Bc4vVWRlR7SItDbibsvk54SU7XvxLwWWYMuJhyfssBGkiuAnk5gJUmWw+o/fse4Bm19ljaUDNtVqDcIeZ5HNZ+sVaHtc0YrTBtciVYN+lyFxpafqZhpGzXvJI2AN/fk+xWbil2ZWrpCfdY4fB8H9mTlXAPA7+7qSS3zHATWhWOae4w984GjV9c82Js0QEn+utgwkhWtqxSBi05v3zlAxGSfjnr6K8KDXfcVkjcrQawXAFrJJx6oM1yXsDQvqFCXl9evKoENWk0l5ZlUYcScfb/3AwA+pAwAAvrVevuhWEiATAMAYFoOHSWmYuG9qpWoEBJVXQEIkfhlmgotTBcpi8OZSFoQACrk4czbNAPteqQphFDvTKGLRioL21dAAmZIAX2oKrpa2wWEEZDotsSX6yHelN6qewrHIeFUh6L/2zkLErN1mgo+7Yd063ue+o7DobtS7PHzDizSqiOhybnbtztCMmQ0I6nbG6RWxAF35gZ1J7sX+dvSJZAvrDmEda7GvT0kj02T5F8Okl2NjWfL0L6qhgT5auyZctMGH31brd6Nlxq6HR8ULWtzZTnotZg2jcTUqfatXjxoQ8m1xk8+a7A+tDP7qbcefo2vf/SztwgvDia/QtIIYPO7lhalIXpjfV+pWUHh9FVl6MTEn49uabauLfrBqTXntH1W8rA1svLkmNfvngxcn/zjwtSFvrKoLa6kmGY51JyHzUtO12TinT2jasueq38Ty7b9dP+sVpKkNguOPJfSNTFY7EuPAyB46ZtbmlJMOd+35etngXxl8+zSgcvjawUAGNZfcQ8Uxb08IVOvBGD7t1/URhbsVwTFzNXtvh25Gdv+O59w/sdfqpfMpgDg7q9PSE74nyEGQAkEnUKT3gv/AFxN64r3JmefAAAAAElFTkSuQmCC
HarpMudd.SpyHunter|Spy Hunter (Bally Midway, 1983)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADiklEQVR42m2UfVBUZRTGn/fuiixTrEOhFOKMTkPk2BCJUtBUAxhoRQNWk5DytYKrizZD6kQmfSjTx5QzjoCW1YriYBL0B7pOFCxIXyMz0AeGWyimYStKLLurW3Lv0x/37u61ev+5973vb573nHuecwQRXkpAAIICQISk+24Mv54fOlu1NFZAEO5T++KT54ZOREjpDWdXbdTKAzcgGFHY7t/xeMZL/4KUqbftj5XOqOKYAkCKF3u9+52VVWbtUpIk7QkFvx1NM+fn/z007h72FxREpx/5NT++RT1VoZb5Dpai9CBlW2pPZ9oI2VQEGzs0CiRv2Bc4vVWRlR7SItDbibsvk54SU7XvxLwWWYMuJhyfssBGkiuAnk5gJUmWw+o/fse4Bm19ljaUDNtVqDcIeZ5HNZ+sVaHtc0YrTBtciVYN+lyFxpafqZhpGzXvJI2AN/fk+xWbil2ZWrpCfdY4fB8H9mTlXAPA7+7qSS3zHATWhWOae4w984GjV9c82Js0QEn+utgwkhWtqxSBi05v3zlAxGSfjnr6K8KDXfcVkjcrQawXAFrJJx6oM1yXsDQvqFCXl9evKoENWk0l5ZlUYcScfb/3AwA+pAwAAvrVevuhWEiATAMAYFoOHSWmYuG9qpWoEBJVXQEIkfhlmgotTBcpi8OZSFoQACrk4czbNAPteqQphFDvTKGLRioL21dAAmZIAX2oKrpa2wWEEZDotsSX6yHelN6qewrHIeFUh6L/2zkLErN1mgo+7Yd063ue+o7DobtS7PHzDizSqiOhybnbtztCMmQ0I6nbG6RWxAF35gZ1J7sX+dvSJZAvrDmEda7GvT0kj02T5F8Okl2NjWfL0L6qhgT5auyZctMGH31brd6Nlxq6HR8ULWtzZTnotZg2jcTUqfatXjxoQ8m1xk8+a7A+tDP7qbcefo2vf/SztwgvDia/QtIIYPO7lhalIXpjfV+pWUHh9FVl6MTEn49uabauLfrBqTXntH1W8rA1svLkmNfvngxcn/zjwtSFvrKoLa6kmGY51JyHzUtO12TinT2jasueq38Ty7b9dP+sVpKkNguOPJfSNTFY7EuPAyB46ZtbmlJMOd+35etngXxl8+zSgcvjawUAGNZfcQ8Uxb08IVOvBGD7t1/URhbsVwTFzNXtvh25Gdv+O59w/sdfqpfMpgDg7q9PSE74nyEGQAkEnUKT3gv/AFxN64r3JmefAAAAAElFTkSuQmCC
HarpMudd.Tapper|Tapper - all editions (Budweiser, Root Beer, Suntory) plus Timber,|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADiklEQVR42m2UfVBUZRTGn/fuiixTrEOhFOKMTkPk2BCJUtBUAxhoRQNWk5DytYKrizZD6kQmfSjTx5QzjoCW1YriYBL0B7pOFCxIXyMz0AeGWyimYStKLLurW3Lv0x/37u61ev+5973vb573nHuecwQRXkpAAIICQISk+24Mv54fOlu1NFZAEO5T++KT54ZOREjpDWdXbdTKAzcgGFHY7t/xeMZL/4KUqbftj5XOqOKYAkCKF3u9+52VVWbtUpIk7QkFvx1NM+fn/z007h72FxREpx/5NT++RT1VoZb5Dpai9CBlW2pPZ9oI2VQEGzs0CiRv2Bc4vVWRlR7SItDbibsvk54SU7XvxLwWWYMuJhyfssBGkiuAnk5gJUmWw+o/fse4Bm19ljaUDNtVqDcIeZ5HNZ+sVaHtc0YrTBtciVYN+lyFxpafqZhpGzXvJI2AN/fk+xWbil2ZWrpCfdY4fB8H9mTlXAPA7+7qSS3zHATWhWOae4w984GjV9c82Js0QEn+utgwkhWtqxSBi05v3zlAxGSfjnr6K8KDXfcVkjcrQawXAFrJJx6oM1yXsDQvqFCXl9evKoENWk0l5ZlUYcScfb/3AwA+pAwAAvrVevuhWEiATAMAYFoOHSWmYuG9qpWoEBJVXQEIkfhlmgotTBcpi8OZSFoQACrk4czbNAPteqQphFDvTKGLRioL21dAAmZIAX2oKrpa2wWEEZDotsSX6yHelN6qewrHIeFUh6L/2zkLErN1mgo+7Yd063ue+o7DobtS7PHzDizSqiOhybnbtztCMmQ0I6nbG6RWxAF35gZ1J7sX+dvSJZAvrDmEda7GvT0kj02T5F8Okl2NjWfL0L6qhgT5auyZctMGH31brd6Nlxq6HR8ULWtzZTnotZg2jcTUqfatXjxoQ8m1xk8+a7A+tDP7qbcefo2vf/SztwgvDia/QtIIYPO7lhalIXpjfV+pWUHh9FVl6MTEn49uabauLfrBqTXntH1W8rA1svLkmNfvngxcn/zjwtSFvrKoLa6kmGY51JyHzUtO12TinT2jasueq38Ty7b9dP+sVpKkNguOPJfSNTFY7EuPAyB46ZtbmlJMOd+35etngXxl8+zSgcvjawUAGNZfcQ8Uxb08IVOvBGD7t1/URhbsVwTFzNXtvh25Gdv+O59w/sdfqpfMpgDg7q9PSE74nyEGQAkEnUKT3gv/AFxN64r3JmefAAAAAElFTkSuQmCC
HarpMudd.Zaxxon|Zaxxon, Super Zaxxon and Future Spy - Sega Zaxxon arcade hardware|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADiklEQVR42m2UfVBUZRTGn/fuiixTrEOhFOKMTkPk2BCJUtBUAxhoRQNWk5DytYKrizZD6kQmfSjTx5QzjoCW1YriYBL0B7pOFCxIXyMz0AeGWyimYStKLLurW3Lv0x/37u61ev+5973vb573nHuecwQRXkpAAIICQISk+24Mv54fOlu1NFZAEO5T++KT54ZOREjpDWdXbdTKAzcgGFHY7t/xeMZL/4KUqbftj5XOqOKYAkCKF3u9+52VVWbtUpIk7QkFvx1NM+fn/z007h72FxREpx/5NT++RT1VoZb5Dpai9CBlW2pPZ9oI2VQEGzs0CiRv2Bc4vVWRlR7SItDbibsvk54SU7XvxLwWWYMuJhyfssBGkiuAnk5gJUmWw+o/fse4Bm19ljaUDNtVqDcIeZ5HNZ+sVaHtc0YrTBtciVYN+lyFxpafqZhpGzXvJI2AN/fk+xWbil2ZWrpCfdY4fB8H9mTlXAPA7+7qSS3zHATWhWOae4w984GjV9c82Js0QEn+utgwkhWtqxSBi05v3zlAxGSfjnr6K8KDXfcVkjcrQawXAFrJJx6oM1yXsDQvqFCXl9evKoENWk0l5ZlUYcScfb/3AwA+pAwAAvrVevuhWEiATAMAYFoOHSWmYuG9qpWoEBJVXQEIkfhlmgotTBcpi8OZSFoQACrk4czbNAPteqQphFDvTKGLRioL21dAAmZIAX2oKrpa2wWEEZDotsSX6yHelN6qewrHIeFUh6L/2zkLErN1mgo+7Yd063ue+o7DobtS7PHzDizSqiOhybnbtztCMmQ0I6nbG6RWxAF35gZ1J7sX+dvSJZAvrDmEda7GvT0kj02T5F8Okl2NjWfL0L6qhgT5auyZctMGH31brd6Nlxq6HR8ULWtzZTnotZg2jcTUqfatXjxoQ8m1xk8+a7A+tDP7qbcefo2vf/SztwgvDia/QtIIYPO7lhalIXpjfV+pWUHh9FVl6MTEn49uabauLfrBqTXntH1W8rA1svLkmNfvngxcn/zjwtSFvrKoLa6kmGY51JyHzUtO12TinT2jasueq38Ty7b9dP+sVpKkNguOPJfSNTFY7EuPAyB46ZtbmlJMOd+35etngXxl8+zSgcvjawUAGNZfcQ8Uxb08IVOvBGD7t1/URhbsVwTFzNXtvh25Gdv+O59w/sdfqpfMpgDg7q9PSE74nyEGQAkEnUKT3gv/AFxN64r3JmefAAAAAElFTkSuQmCC
HtheB.Dstroy|Dstroy on VexRiscv RISC-V CPU|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAD1klEQVR42gXBOXNcRRAA4O6enpl3SyvrKlnCFy5jqqAoIgKOjICQ30tAABmBE1e5OIyNtb5krbz7rpk3R/N9+JMkgQwEiUQIATIJCBAkrKru9Jj63PICIEQZWEUCAAGUBISY5Nb9QwPBOQu8E0AE5mBVyApyFCZSxaqxZ62DjIXVwD/OPsrycQceJHosjivRoFeryuprIbIFRYfPYsK4fbuxIfIyxvqkcHlJKonZbYwSVdfJs94vmOK4KKV0zpDT5Jf5w7XHrNrRBUIC4b8bi5q1DTNzUXGaHbGlTJAKgnlBlRLxHEo9Tgfne3GYlp0v91sc9b7bpkWkkAyCiOr7DPM4OjhYGU4hC1pwGSMWEMUjoFWAfDWNWaxpGHJIupZRCsOpNEvRXScMpBCBIQnQrcdnaZsVkUDpqF7cPo5Ql1eTXxIDseZS9h6dxinrktmNlf1oE2NT97fEfMh9QhQ25CZDfW8sW2XUkpvdKBLUcSjuHrQsWYmon5l2m0hUViULqiR7NHiWeepvPBRpEUBgg6odhtiUlclKg5n7bUghr6/CSzg8s6RyBiZSJ58f2KrRxDC8vkrh7a1V9tO79bOpvXjcBgbkMuuLh7IrCvFw+fuTcXXq5rJWJ8MzzHG2emNrYJBcl67uZPfq6R9PvX6tPiXfmCP8TSzvnenrKMA+Ay3Sxbf/XP56lZYqv/j2hFrc7766geYLu54rUExi5zXqV68P7/11Yxk9XjyakDh9c7vO4d83BWyJTYJNzPkyf3L0nXqeq5PzJdYAaeke1usna1PmD4EVxl2U4PHPF+VnD9qz4/z+8tSSwq5YSkWss06MlKNzGZa1U4fnF3dXIW/0HZVQNWgdTUp0ZpuB3AhsgMZXk+pscbJ93ldX7/SXR/W9zTpNIbPJKEXlWYJRXukyDUm9/CWO7usHsSs5iHfIUTAp42bvbbHXNS4NM5XT63D/kVxJrQ9KG2fOMUomcbNuVge2KJppxNMfnr6/Mz/TsVAPDofLN6yVidF0LTGrIZ2UN9OwWaBopjempAHum/LebR4Um7r+6H2/hZMjerv92Ptl2sbg1fKG73dzRMOzcJHG91sfyrP2xV8lFcALrrSSPpuqtLtMkZmUCkPfQ3uk/usLzYcxq07lYbvk22bblV6QK0WQrCmbdn45Htc99D5lI25egIL5YM5VVGxRgABa8/5mWVW9q+Y0JERAizD6cNl0KRMxFzhTeXPp28bN1ohCAWFDkGFKu2vFxAyoArV+qEi5BYslIQFCppxI7UoeZ9SkEaIU6LpSix+cG0KIlAWzQJo3M/o+yf923000RfFGkQAAAABJRU5ErkJggg==
Interface2037.PocketWIDENES|PocketWIDE NES: Blaster Master in 16:9, based on agg23 NES|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAA0UlEQVR42q1U0Q7EIAgrF392fBD73O7hUFHnxiW3F5OllpaCQiS+BIjlHSYoAOSt1CcjKQUqzukleQLAUQX4b6GwaeIJNYUB0K5JCHZ3NAAGAPY9XDi7JvLs16HGwSEDjzPB0LgINk22mtJZEyuqH16QYJlum05EoZmUp/DLDcVClYrF3XE3JdHdbK42fu54ZlR07aYdI0i4k/Sru1x2j1MQQLTovc3T0AKRw2LQsixCs6jOozfbUi0TsLAt4/hy/1B0TbIPGP9ecyZAksguUe4CgaJq+5kIabcAAAAASUVORK5CYII=
K3V.GBA|GBA with RTC, save states and fast-forward|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAb0lEQVR42t2SwQ6AIAxDX4n//8v1YDAj7ODmxbgDMNI061r4XgkcGqeQ8YTpiI0neeiAIpNuHm8TjoY6En0P1W0gab3r6q7NaHm7uScwRomD40UKtPzWvZuK4tmbKfevk0zSFNBMQRukfCLVmf5dJxA1Gzx96U1dAAAAAElFTkSuQmCC
Koala_Koa.Paprium|Paprium (WaterMelon) - single-game core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMklEQVR42mP8z0AYMDGMKqKaIhYsYoxQ+v8QcDgjsth/dA8MRocz/h+iIc44mjkHoyIAjnsHRxBQXlAAAAAASUVORK5CYII=
M4chanic.PocketVGM|'Chiptune jukebox: VGM / NSF / GBS / SID / MIDI playback on simulated|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAbUlEQVR42sWUwQ7AIAhD6cL//3J3cEvIxMyKiR64AJXXoKD9n8uUIiCPulK5CI0OgzQlJYSeT/LJTCl500CiQW0mz6ZY8sn77ugcCnRcddxt6HSdrndepcsIeWLHAx1rdFtfy3s703juL9igdAOWrRxVDYGrBAAAAABJRU5ErkJggg==
M4chanic.PocketVGMArcade|Chiptune jukebox, arcade chips. Companion to PocketVGM|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAbUlEQVR42sWUwQ7AIAhD6cL//3J3cEvIxMyKiR64AJXXoKD9n8uUIiCPulK5CI0OgzQlJYSeT/LJTCl500CiQW0mz6ZY8sn77ugcCnRcddxt6HSdrndepcsIeWLHAx1rdFtfy3s703juL9igdAOWrRxVDYGrBAAAAABJRU5ErkJggg==
Mazamars312.Amiga|Amiga 500 Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACZUlEQVR42p2UPW/TUBSG33Ntx+lHUrURbQoZQEiVWhgZKlUMSEzMrPwIJMQACyAqwcJfYGWBv8BCxdAuEZWggpK2uEppnaZJHH9d+x4Gt7EvqkSFJ+v49XM+7nsuMf79iAtoYI7eqBjm/ycRnqwoQCgAEJ9Jo+XpKvfyXzfPIxGe35kDsO7MLwPrztJHMj/RiHVGsm9nagOASdMrQLPYBzMzsMrMzEEvYGbuBczsfnl1+pXPuhtHx+mjXC0DQLWMvmPdtIo1EV48qGDzqLGcJ9j7XrnLeuHGVcAu2wAcv1rvdMYbYWSfN/EM02rP1X860w3ZF2Ag6zATpQdWzfGrdWBscgJ+YG57UDu2TkqGaW37uFEHbgE4OY62BiJuXm+9f1QQtd8uLQwHPpyjS40DV1LalwTEW6WcxCCswusP0HaiRtsJKXaNkjXr7s20PxB4VHjqBIn/dd+14R7KpDwTx4cb1fm4rYpWkb+C2Gsddvroul5o3l+0fr95lkp9BEknJYYQAISg4J0UIjfiiDRQxJJZgMAI9joCAMjSRETEEws2BRsByrVJw2AAlPwIdfuyKi3aSLoJ7PrY6bGpXqQdi5qqmWue7HpSdr00NgQAmJe7GokrV6yeTINeoMKBn6bMgKJ5SyMZ+ztAjKna8YkAFKK5x5M2vvm6CyJPADBnvawenrgmBPtSFwlBAHrNhBjEAFlU2n1asMpoh0mFJAAIAjMnkT5xORwbB4gpW3JS6e7L0YKeiVRolBhZHgYojvy/7csgPLwR5WG79frcNR8OZS6SXnHNifOyp/NwV7t8LnT10EWuwz+ufB4LBSSJQQAAAABJRU5ErkJggg==
Mazamars312.Amiga_Analogizer|[Analogizer] Amiga Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
Mazamars312.NeoGeo|Neogeo cart based core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACZUlEQVR42p2UPW/TUBSG33Ntx+lHUrURbQoZQEiVWhgZKlUMSEzMrPwIJMQACyAqwcJfYGWBv8BCxdAuEZWggpK2uEppnaZJHH9d+x4Gt7EvqkSFJ+v49XM+7nsuMf79iAtoYI7eqBjm/ycRnqwoQCgAEJ9Jo+XpKvfyXzfPIxGe35kDsO7MLwPrztJHMj/RiHVGsm9nagOASdMrQLPYBzMzsMrMzEEvYGbuBczsfnl1+pXPuhtHx+mjXC0DQLWMvmPdtIo1EV48qGDzqLGcJ9j7XrnLeuHGVcAu2wAcv1rvdMYbYWSfN/EM02rP1X860w3ZF2Ag6zATpQdWzfGrdWBscgJ+YG57UDu2TkqGaW37uFEHbgE4OY62BiJuXm+9f1QQtd8uLQwHPpyjS40DV1LalwTEW6WcxCCswusP0HaiRtsJKXaNkjXr7s20PxB4VHjqBIn/dd+14R7KpDwTx4cb1fm4rYpWkb+C2Gsddvroul5o3l+0fr95lkp9BEknJYYQAISg4J0UIjfiiDRQxJJZgMAI9joCAMjSRETEEws2BRsByrVJw2AAlPwIdfuyKi3aSLoJ7PrY6bGpXqQdi5qqmWue7HpSdr00NgQAmJe7GokrV6yeTINeoMKBn6bMgKJ5SyMZ+ztAjKna8YkAFKK5x5M2vvm6CyJPADBnvawenrgmBPtSFwlBAHrNhBjEAFlU2n1asMpoh0mFJAAIAjMnkT5xORwbB4gpW3JS6e7L0YKeiVRolBhZHgYojvy/7csgPLwR5WG79frcNR8OZS6SXnHNifOyp/NwV7t8LnT10EWuwz+ufB4LBSSJQQAAAABJRU5ErkJggg==
Mazamars312.NeoGeo_Analogizer|[ANALOGIZER] Neogeo cart based core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
Mazamars312.PC Engine CD|PC Engine (known as TurboGrafx-16 in the US) by NEC|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACZUlEQVR42p2UPW/TUBSG33Ntx+lHUrURbQoZQEiVWhgZKlUMSEzMrPwIJMQACyAqwcJfYGWBv8BCxdAuEZWggpK2uEppnaZJHH9d+x4Gt7EvqkSFJ+v49XM+7nsuMf79iAtoYI7eqBjm/ycRnqwoQCgAEJ9Jo+XpKvfyXzfPIxGe35kDsO7MLwPrztJHMj/RiHVGsm9nagOASdMrQLPYBzMzsMrMzEEvYGbuBczsfnl1+pXPuhtHx+mjXC0DQLWMvmPdtIo1EV48qGDzqLGcJ9j7XrnLeuHGVcAu2wAcv1rvdMYbYWSfN/EM02rP1X860w3ZF2Ag6zATpQdWzfGrdWBscgJ+YG57UDu2TkqGaW37uFEHbgE4OY62BiJuXm+9f1QQtd8uLQwHPpyjS40DV1LalwTEW6WcxCCswusP0HaiRtsJKXaNkjXr7s20PxB4VHjqBIn/dd+14R7KpDwTx4cb1fm4rYpWkb+C2Gsddvroul5o3l+0fr95lkp9BEknJYYQAISg4J0UIjfiiDRQxJJZgMAI9joCAMjSRETEEws2BRsByrVJw2AAlPwIdfuyKi3aSLoJ7PrY6bGpXqQdi5qqmWue7HpSdr00NgQAmJe7GokrV6yeTINeoMKBn6bMgKJ5SyMZ+ztAjKna8YkAFKK5x5M2vvm6CyJPADBnvawenrgmBPtSFwlBAHrNhBjEAFlU2n1asMpoh0mFJAAIAjMnkT5xORwbB4gpW3JS6e7L0YKeiVRolBhZHgYojvy/7csgPLwR5WG79frcNR8OZS6SXnHNifOyp/NwV7t8LnT10EWuwz+ufB4LBSSJQQAAAABJRU5ErkJggg==
Mazamars312.PC Engine CD_Analogizer|[ANALOGIZER] PC Engine (known as TurboGrafx-16 in the US) by NEC|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
McNast13.Dragon32|Dragon 32 (UK, 50 Hz), from the MiSTer CoCo2/Dragon core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAE3UlEQVR42lWReUyTdxzGv7/39/alpfaipYKlB0UZ4IGUS+SUojgnk4lbdCZzh5ItYSYzW7K5BZdlusGyLJsui0Y3vHagA4mKuBIgKjAUOQeOlgqlIKBI6d3S9v3tDxO2ff7+JM/z5MGAKILgGYheD1k6mYFfW552hYIlKAAFj2CEEAAiK0hK4HLhqNloUfHZ/0iI0JWKECEEEBFE2MfahLFneI3X49MBLUkYkC3ny4A30hsAvMVleyzf4A5VykKA2yjyr0QRhI9ujo+f9MRyns75eGKmoPrH5X5V3f86gbf3G8tPgOSyYeQWaTnF3xsmLoqSwpf2AA0s6s2rDoRTDs+qRLP4Jb76bG9YgB/TjTAhS3FABfHKPn/I5aIjjQdimBpjIEggd/AWITQAohABDIDI9PPzs2xoUWZVp7qPvsozC0uGZTGrVeYAASCEwhiAKAXt2wITi1hu4z9XxdKDHI3eoHWOXiqTM4S/Js/uAAp92tq6mSkpWc4RFR0uAhoAZGrpVzvhMzLd8NBh2EQhTPbk0a2+AaMz3yli+DCMAAGZe/eKeOzuOpk36sIBEwEoaymoAojgAGRs01ecZgADDW/sy7+F4IitZA8DGADXuruaFz/JS1bMj1BftKQp7oZwSPrx2Y2CBmbxfHSjm2IBcMn5mKbUN7nkBR3p0E81l3ntTu4xw53i9mHGKf9rBhEAwCoX7+68aEf+jDLDOL7HuE6zTP0d03TkXq9aXBhz89l/OCGlzep/7IlZ2x2ZeQ4EPx8eSpQd3OE+6SPSk0nXFygCALjyzPgCEicJmYSWrNijFdbrL3b8JrJfDMZ9lL1MQlqfSUXG+xSyUXqIiT61k3/oZcoyS4Kz4tdyHHtvS3n1AQQAOMffhwixzmCNnHP7ddPpFQ1jQuTXbm0qpeoEbGQHAgBKsjmdBRobJjs6s+U9+7nXcKbHMafs8gjekTbSOiWhAHBhD4wHV7D+LoNEktugGsdrRvhSkySKto9yIqLp4BBBBB9qHuTb421+mn2glmhmFee9qXm1vl3cuvaM9cl9/YmqewThtrVWO4SFuShZ7KWAslvRKoyod2WVGZuiij21bn0U0k3ZsO7qahMIIqe11vTpe+Idpv6HxpW0RNNr3/n7r9KcujsLCWFDeN+AiWUZ4ZSG6VTuTpGmDT7gRZq0qhvcxaH0zM7CglIbrcD79atF3HGH37G4++DWhbmMNGx8HL7rUughV7zpRLnXX7O2ZD0+FdXvT+SMUdHvSQ0pScflaoj7Y8PtRTt6+nm1NtySUTwlnKDbLme/Nffh5LRiRJZkTa/6IMOSJxi3L5/xftvFz29elU3ccWaqevLAk/6A2Dl5tXtj7Neq9z3adlcoKPEVba+ZP65K0DQb5IDjhl1u6kZneW+6rKeYaql5e+WNYRePnS+v72Z/Ka6Lbhzd0IdVHk3nI1WPbWhgk+5caU9VwcDfVp9wFi9cE9QkHlQpDRzBn1jqlM8FzTLnaHsgM/9MvW888bIbIy/zJHtf9hZjxd7DoWNPkJifGprFEvZ+lH32eDt1ouPOOh1gL1XnEFl4w9vFlQumWgTqyEB/WK4tJPzh0YXkLHPuTechHxcgSBMEnmPsK5bRCQwa1uaUZArYNlRROqZXjiiHYhHDslQQQv5wniUn+QHnH1BpKov9fGHSAAAAAElFTkSuQmCC
McNast13.NamcoSystem11|Namco System 11 arcade (experimental)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAE3UlEQVR42lWReUyTdxzGv7/39/alpfaipYKlB0UZ4IGUS+SUojgnk4lbdCZzh5ItYSYzW7K5BZdlusGyLJsui0Y3vHagA4mKuBIgKjAUOQeOlgqlIKBI6d3S9v3tDxO2ff7+JM/z5MGAKILgGYheD1k6mYFfW552hYIlKAAFj2CEEAAiK0hK4HLhqNloUfHZ/0iI0JWKECEEEBFE2MfahLFneI3X49MBLUkYkC3ny4A30hsAvMVleyzf4A5VykKA2yjyr0QRhI9ujo+f9MRyns75eGKmoPrH5X5V3f86gbf3G8tPgOSyYeQWaTnF3xsmLoqSwpf2AA0s6s2rDoRTDs+qRLP4Jb76bG9YgB/TjTAhS3FABfHKPn/I5aIjjQdimBpjIEggd/AWITQAohABDIDI9PPzs2xoUWZVp7qPvsozC0uGZTGrVeYAASCEwhiAKAXt2wITi1hu4z9XxdKDHI3eoHWOXiqTM4S/Js/uAAp92tq6mSkpWc4RFR0uAhoAZGrpVzvhMzLd8NBh2EQhTPbk0a2+AaMz3yli+DCMAAGZe/eKeOzuOpk36sIBEwEoaymoAojgAGRs01ecZgADDW/sy7+F4IitZA8DGADXuruaFz/JS1bMj1BftKQp7oZwSPrx2Y2CBmbxfHSjm2IBcMn5mKbUN7nkBR3p0E81l3ntTu4xw53i9mHGKf9rBhEAwCoX7+68aEf+jDLDOL7HuE6zTP0d03TkXq9aXBhz89l/OCGlzep/7IlZ2x2ZeQ4EPx8eSpQd3OE+6SPSk0nXFygCALjyzPgCEicJmYSWrNijFdbrL3b8JrJfDMZ9lL1MQlqfSUXG+xSyUXqIiT61k3/oZcoyS4Kz4tdyHHtvS3n1AQQAOMffhwixzmCNnHP7ddPpFQ1jQuTXbm0qpeoEbGQHAgBKsjmdBRobJjs6s+U9+7nXcKbHMafs8gjekTbSOiWhAHBhD4wHV7D+LoNEktugGsdrRvhSkySKto9yIqLp4BBBBB9qHuTb421+mn2glmhmFee9qXm1vl3cuvaM9cl9/YmqewThtrVWO4SFuShZ7KWAslvRKoyod2WVGZuiij21bn0U0k3ZsO7qahMIIqe11vTpe+Idpv6HxpW0RNNr3/n7r9KcujsLCWFDeN+AiWUZ4ZSG6VTuTpGmDT7gRZq0qhvcxaH0zM7CglIbrcD79atF3HGH37G4++DWhbmMNGx8HL7rUughV7zpRLnXX7O2ZD0+FdXvT+SMUdHvSQ0pScflaoj7Y8PtRTt6+nm1NtySUTwlnKDbLme/Nffh5LRiRJZkTa/6IMOSJxi3L5/xftvFz29elU3ccWaqevLAk/6A2Dl5tXtj7Neq9z3adlcoKPEVba+ZP65K0DQb5IDjhl1u6kZneW+6rKeYaql5e+WNYRePnS+v72Z/Ka6Lbhzd0IdVHk3nI1WPbWhgk+5caU9VwcDfVp9wFi9cE9QkHlQpDRzBn1jqlM8FzTLnaHsgM/9MvW888bIbIy/zJHtf9hZjxd7DoWNPkJifGprFEvZ+lH32eDt1ouPOOh1gL1XnEFl4w9vFlQumWgTqyEB/WK4tJPzh0YXkLHPuTechHxcgSBMEnmPsK5bRCQwa1uaUZArYNlRROqZXjiiHYhHDslQQQv5wniUn+QHnH1BpKov9fGHSAAAAAElFTkSuQmCC
McNast13.Tekken3|Tekken 3 arcade (Namco System 12, experimental)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAE3UlEQVR42lWReUyTdxzGv7/39/alpfaipYKlB0UZ4IGUS+SUojgnk4lbdCZzh5ItYSYzW7K5BZdlusGyLJsui0Y3vHagA4mKuBIgKjAUOQeOlgqlIKBI6d3S9v3tDxO2ff7+JM/z5MGAKILgGYheD1k6mYFfW552hYIlKAAFj2CEEAAiK0hK4HLhqNloUfHZ/0iI0JWKECEEEBFE2MfahLFneI3X49MBLUkYkC3ny4A30hsAvMVleyzf4A5VykKA2yjyr0QRhI9ujo+f9MRyns75eGKmoPrH5X5V3f86gbf3G8tPgOSyYeQWaTnF3xsmLoqSwpf2AA0s6s2rDoRTDs+qRLP4Jb76bG9YgB/TjTAhS3FABfHKPn/I5aIjjQdimBpjIEggd/AWITQAohABDIDI9PPzs2xoUWZVp7qPvsozC0uGZTGrVeYAASCEwhiAKAXt2wITi1hu4z9XxdKDHI3eoHWOXiqTM4S/Js/uAAp92tq6mSkpWc4RFR0uAhoAZGrpVzvhMzLd8NBh2EQhTPbk0a2+AaMz3yli+DCMAAGZe/eKeOzuOpk36sIBEwEoaymoAojgAGRs01ecZgADDW/sy7+F4IitZA8DGADXuruaFz/JS1bMj1BftKQp7oZwSPrx2Y2CBmbxfHSjm2IBcMn5mKbUN7nkBR3p0E81l3ntTu4xw53i9mHGKf9rBhEAwCoX7+68aEf+jDLDOL7HuE6zTP0d03TkXq9aXBhz89l/OCGlzep/7IlZ2x2ZeQ4EPx8eSpQd3OE+6SPSk0nXFygCALjyzPgCEicJmYSWrNijFdbrL3b8JrJfDMZ9lL1MQlqfSUXG+xSyUXqIiT61k3/oZcoyS4Kz4tdyHHtvS3n1AQQAOMffhwixzmCNnHP7ddPpFQ1jQuTXbm0qpeoEbGQHAgBKsjmdBRobJjs6s+U9+7nXcKbHMafs8gjekTbSOiWhAHBhD4wHV7D+LoNEktugGsdrRvhSkySKto9yIqLp4BBBBB9qHuTb421+mn2glmhmFee9qXm1vl3cuvaM9cl9/YmqewThtrVWO4SFuShZ7KWAslvRKoyod2WVGZuiij21bn0U0k3ZsO7qahMIIqe11vTpe+Idpv6HxpW0RNNr3/n7r9KcujsLCWFDeN+AiWUZ4ZSG6VTuTpGmDT7gRZq0qhvcxaH0zM7CglIbrcD79atF3HGH37G4++DWhbmMNGx8HL7rUughV7zpRLnXX7O2ZD0+FdXvT+SMUdHvSQ0pScflaoj7Y8PtRTt6+nm1NtySUTwlnKDbLme/Nffh5LRiRJZkTa/6IMOSJxi3L5/xftvFz29elU3ccWaqevLAk/6A2Dl5tXtj7Neq9z3adlcoKPEVba+ZP65K0DQb5IDjhl1u6kZneW+6rKeYaql5e+WNYRePnS+v72Z/Ka6Lbhzd0IdVHk3nI1WPbWhgk+5caU9VwcDfVp9wFi9cE9QkHlQpDRzBn1jqlM8FzTLnaHsgM/9MvW888bIbIy/zJHtf9hZjxd7DoWNPkJifGprFEvZ+lH32eDt1ouPOOh1gL1XnEFl4w9vFlQumWgTqyEB/WK4tJPzh0YXkLHPuTechHxcgSBMEnmPsK5bRCQwa1uaUZArYNlRROqZXjiiHYhHDslQQQv5wniUn+QHnH1BpKov9fGHSAAAAAElFTkSuQmCC
Miasmark.2600|Atari 2600 (VCS), from the MiSTer Atari7800 core by Kitrinx|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
Miasmark.7800|Atari 7800 ProSystem, ported from the MiSTer Atari7800 core by|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
Miasmark.Intellivision|Mattel Intellivision with the ECS, Intellivoice and JLP.|
MorganVieira.Rally-X|Namco Rally-X (1980) arcade core - work in progress.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAZElEQVR42u2SwQrAIAxDX8T//+Xs4AZ1W8GCR3OplDYJqXCwDQKPAow38tQQbYWpMuSpLDEpbqkmh52r3UOKSl97LUvvoVcxAoFTS/RfnZepnp3UYamUk8BIxQMrWNz3VQ424gIDfhMoC/vypAAAAABJRU5ErkJggg==
Newsdee.Apple2e|Apple IIe (native 560x192 streaming raster, no frame buffer; WOZ|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAHElEQVR42mP8z0AYMDGMKhpVNKpoVNGoIgYGBgDunAFHPNHWlgAAAABJRU5ErkJggg==
RetroDriven.CommanderKeen|Commander Keen|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAD40lEQVR42j1UbUyVBRg9530vXfN6u6CowcCPTcMtcjYjN2SVorXVYGgySTdNzVhptplla7qama3l1iinLX64/AiVURskY2QwNaUYMh3Fl2CCJfIl4MUA4X1OPy745/nznOc8H+fsAUjSAUAQAECXIAmQiAT6KIo2Zy1EGs3FH5WbkmUgnVBr3VkBAODQIRolySTJbOkqSSaTTBfmRXqQxJdmmoBZH8onKqTO0PgQXCezCYhJOYFxHplZNQGCcvJmhf0PRqPjQ85oKB7ojf04u9/k9M1PIrTpe5KA4lLnu96DpvJRYEp9ArWiUgCRsnGrD2ybK9BFTqdnklnNTIB7PCkPJKLPjs+QCpCvSKo61iJTh49Y6MmKQQZuaficSdIBAP4ByVKw15O0E4gakldF4LBsA4+aSWXwYUMQQAghR+CexLFkP5xuYdoWcEQxBBQN4Edp38apfGJznkwmM+kDYocd2NZRUr+5RqoFUGPyES442yIntf4QUCTimjbzDakWDnzUYpCOngYJDXqlqQNAv7a/nBjOTV8N3AJwWrrd8Cy3NPRLZvpuCukjMmU6GHNNkW24VTJbxB2mFkm6Mzmi+xlpCfdLUhKIQI+fONWYnta4uCQdQv1Tz60K4/6sXNZVbgoSxVkAkGURaRchfliSPksc94RkUngqAdfB1jGT6QsQOSYzm7nae2iDsSUgQQeYu7+g8BDhAKVmkkWVRqg8u5qCiJcBUAAco/DupAE+fmBk1yCAwPQLpQAoUkRK0AMbupaJ966OxnhuUk9rNOT0G570c/gvAsAMk0ml78mkK3+aZNdPStLtle2SLBs+ikt5YU/GLn+qTjdNqpiVkfnfodqvBl9LOBLOTTz/+6vzpsMnIg1dQwG0zkHmvZ3lDGQW7k6Iu34jRjcfseX2IsoAAFfMpMvZ4fb8k8+QjXqdn8hMHW92tYHqJkDG6d9Ddgs5GigsPso5ZvFs0jdSTLIGz9XrOAAgq+UjFDS/sK+xeXD4BNJuF+Exq8XeGxmoGzLrDhAE4tYMdE5OvKQUF7pctz7Y13YtuKy3bcW02ui+2f/8krCgHMBCSabtuyVT1TYVeaOYoZqTknXm2c8wTQHwvpWtKdGJ9rsLVtiVH7Tubp/b7KV2jBz8/Pky637JqgmgXDNwTPnqWrtbxy6OzO7v/dreipU38Cvazf7WhwD8Y0PBaaN3jkjS+ZW6iAYpjHdU9On6ZfrtprT8oZ3O3NDbw0pK02FUS9m4K+u5Wq30AikAHydfslj8lH/w8uHmnWks+ZanHjQWRlUFg5OaBvsqHk2uuI+JHwiQpOsCPoJwMZ4h4PJ//huXKr0WcU8AAAAASUVORK5CYII=
RetroDriven.SimCity|SimCity|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAD40lEQVR42j1UbUyVBRg9530vXfN6u6CowcCPTcMtcjYjN2SVorXVYGgySTdNzVhptplla7qama3l1iinLX64/AiVURskY2QwNaUYMh3Fl2CCJfIl4MUA4X1OPy745/nznOc8H+fsAUjSAUAQAECXIAmQiAT6KIo2Zy1EGs3FH5WbkmUgnVBr3VkBAODQIRolySTJbOkqSSaTTBfmRXqQxJdmmoBZH8onKqTO0PgQXCezCYhJOYFxHplZNQGCcvJmhf0PRqPjQ85oKB7ojf04u9/k9M1PIrTpe5KA4lLnu96DpvJRYEp9ArWiUgCRsnGrD2ybK9BFTqdnklnNTIB7PCkPJKLPjs+QCpCvSKo61iJTh49Y6MmKQQZuaficSdIBAP4ByVKw15O0E4gakldF4LBsA4+aSWXwYUMQQAghR+CexLFkP5xuYdoWcEQxBBQN4Edp38apfGJznkwmM+kDYocd2NZRUr+5RqoFUGPyES442yIntf4QUCTimjbzDakWDnzUYpCOngYJDXqlqQNAv7a/nBjOTV8N3AJwWrrd8Cy3NPRLZvpuCukjMmU6GHNNkW24VTJbxB2mFkm6Mzmi+xlpCfdLUhKIQI+fONWYnta4uCQdQv1Tz60K4/6sXNZVbgoSxVkAkGURaRchfliSPksc94RkUngqAdfB1jGT6QsQOSYzm7nae2iDsSUgQQeYu7+g8BDhAKVmkkWVRqg8u5qCiJcBUAAco/DupAE+fmBk1yCAwPQLpQAoUkRK0AMbupaJ966OxnhuUk9rNOT0G570c/gvAsAMk0ml78mkK3+aZNdPStLtle2SLBs+ikt5YU/GLn+qTjdNqpiVkfnfodqvBl9LOBLOTTz/+6vzpsMnIg1dQwG0zkHmvZ3lDGQW7k6Iu34jRjcfseX2IsoAAFfMpMvZ4fb8k8+QjXqdn8hMHW92tYHqJkDG6d9Ddgs5GigsPso5ZvFs0jdSTLIGz9XrOAAgq+UjFDS/sK+xeXD4BNJuF+Exq8XeGxmoGzLrDhAE4tYMdE5OvKQUF7pctz7Y13YtuKy3bcW02ui+2f/8krCgHMBCSabtuyVT1TYVeaOYoZqTknXm2c8wTQHwvpWtKdGJ9rsLVtiVH7Tubp/b7KV2jBz8/Pky637JqgmgXDNwTPnqWrtbxy6OzO7v/dreipU38Cvazf7WhwD8Y0PBaaN3jkjS+ZW6iAYpjHdU9On6ZfrtprT8oZ3O3NDbw0pK02FUS9m4K+u5Wq30AikAHydfslj8lH/w8uHmnWks+ZanHjQWRlUFg5OaBvsqHk2uuI+JHwiQpOsCPoJwMZ4h4PJ//huXKr0WcU8AAAAASUVORK5CYII=
RetroDriven.Streetrod|Street Rod|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAD40lEQVR42j1UbUyVBRg9530vXfN6u6CowcCPTcMtcjYjN2SVorXVYGgySTdNzVhptplla7qama3l1iinLX64/AiVURskY2QwNaUYMh3Fl2CCJfIl4MUA4X1OPy745/nznOc8H+fsAUjSAUAQAECXIAmQiAT6KIo2Zy1EGs3FH5WbkmUgnVBr3VkBAODQIRolySTJbOkqSSaTTBfmRXqQxJdmmoBZH8onKqTO0PgQXCezCYhJOYFxHplZNQGCcvJmhf0PRqPjQ85oKB7ojf04u9/k9M1PIrTpe5KA4lLnu96DpvJRYEp9ArWiUgCRsnGrD2ybK9BFTqdnklnNTIB7PCkPJKLPjs+QCpCvSKo61iJTh49Y6MmKQQZuaficSdIBAP4ByVKw15O0E4gakldF4LBsA4+aSWXwYUMQQAghR+CexLFkP5xuYdoWcEQxBBQN4Edp38apfGJznkwmM+kDYocd2NZRUr+5RqoFUGPyES442yIntf4QUCTimjbzDakWDnzUYpCOngYJDXqlqQNAv7a/nBjOTV8N3AJwWrrd8Cy3NPRLZvpuCukjMmU6GHNNkW24VTJbxB2mFkm6Mzmi+xlpCfdLUhKIQI+fONWYnta4uCQdQv1Tz60K4/6sXNZVbgoSxVkAkGURaRchfliSPksc94RkUngqAdfB1jGT6QsQOSYzm7nae2iDsSUgQQeYu7+g8BDhAKVmkkWVRqg8u5qCiJcBUAAco/DupAE+fmBk1yCAwPQLpQAoUkRK0AMbupaJ966OxnhuUk9rNOT0G570c/gvAsAMk0ml78mkK3+aZNdPStLtle2SLBs+ikt5YU/GLn+qTjdNqpiVkfnfodqvBl9LOBLOTTz/+6vzpsMnIg1dQwG0zkHmvZ3lDGQW7k6Iu34jRjcfseX2IsoAAFfMpMvZ4fb8k8+QjXqdn8hMHW92tYHqJkDG6d9Ddgs5GigsPso5ZvFs0jdSTLIGz9XrOAAgq+UjFDS/sK+xeXD4BNJuF+Exq8XeGxmoGzLrDhAE4tYMdE5OvKQUF7pctz7Y13YtuKy3bcW02ui+2f/8krCgHMBCSabtuyVT1TYVeaOYoZqTknXm2c8wTQHwvpWtKdGJ9rsLVtiVH7Tubp/b7KV2jBz8/Pky637JqgmgXDNwTPnqWrtbxy6OzO7v/dreipU38Cvazf7WhwD8Y0PBaaN3jkjS+ZW6iAYpjHdU9On6ZfrtprT8oZ3O3NDbw0pK02FUS9m4K+u5Wq30AikAHydfslj8lH/w8uHmnWks+ZanHjQWRlUFg5OaBvsqHk2uuI+JHwiQpOsCPoJwMZ4h4PJ//huXKr0WcU8AAAAASUVORK5CYII=
RetroDriven.Streetrod2|Street Rod 2|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAD40lEQVR42j1UbUyVBRg9530vXfN6u6CowcCPTcMtcjYjN2SVorXVYGgySTdNzVhptplla7qama3l1iinLX64/AiVURskY2QwNaUYMh3Fl2CCJfIl4MUA4X1OPy745/nznOc8H+fsAUjSAUAQAECXIAmQiAT6KIo2Zy1EGs3FH5WbkmUgnVBr3VkBAODQIRolySTJbOkqSSaTTBfmRXqQxJdmmoBZH8onKqTO0PgQXCezCYhJOYFxHplZNQGCcvJmhf0PRqPjQ85oKB7ojf04u9/k9M1PIrTpe5KA4lLnu96DpvJRYEp9ArWiUgCRsnGrD2ybK9BFTqdnklnNTIB7PCkPJKLPjs+QCpCvSKo61iJTh49Y6MmKQQZuaficSdIBAP4ByVKw15O0E4gakldF4LBsA4+aSWXwYUMQQAghR+CexLFkP5xuYdoWcEQxBBQN4Edp38apfGJznkwmM+kDYocd2NZRUr+5RqoFUGPyES442yIntf4QUCTimjbzDakWDnzUYpCOngYJDXqlqQNAv7a/nBjOTV8N3AJwWrrd8Cy3NPRLZvpuCukjMmU6GHNNkW24VTJbxB2mFkm6Mzmi+xlpCfdLUhKIQI+fONWYnta4uCQdQv1Tz60K4/6sXNZVbgoSxVkAkGURaRchfliSPksc94RkUngqAdfB1jGT6QsQOSYzm7nae2iDsSUgQQeYu7+g8BDhAKVmkkWVRqg8u5qCiJcBUAAco/DupAE+fmBk1yCAwPQLpQAoUkRK0AMbupaJ966OxnhuUk9rNOT0G570c/gvAsAMk0ml78mkK3+aZNdPStLtle2SLBs+ikt5YU/GLn+qTjdNqpiVkfnfodqvBl9LOBLOTTz/+6vzpsMnIg1dQwG0zkHmvZ3lDGQW7k6Iu34jRjcfseX2IsoAAFfMpMvZ4fb8k8+QjXqdn8hMHW92tYHqJkDG6d9Ddgs5GigsPso5ZvFs0jdSTLIGz9XrOAAgq+UjFDS/sK+xeXD4BNJuF+Exq8XeGxmoGzLrDhAE4tYMdE5OvKQUF7pctz7Y13YtuKy3bcW02ui+2f/8krCgHMBCSabtuyVT1TYVeaOYoZqTknXm2c8wTQHwvpWtKdGJ9rsLVtiVH7Tubp/b7KV2jBz8/Pky637JqgmgXDNwTPnqWrtbxy6OzO7v/dreipU38Cvazf7WhwD8Y0PBaaN3jkjS+ZW6iAYpjHdU9On6ZfrtprT8oZ3O3NDbw0pK02FUS9m4K+u5Wq30AikAHydfslj8lH/w8uHmnWks+ZanHjQWRlUFg5OaBvsqHk2uuI+JHwiQpOsCPoJwMZ4h4PJ//huXKr0WcU8AAAAASUVORK5CYII=
RndMnkIII.AnalogizerToolbox|Analogizer settings and controller/video tests|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAa0lEQVR42u2SQQ4AIQgDLf//c/dg4goUYjzbEyGTFhvHeDoR4oJiiYzktZ3EmTT6hwxRjhdxLFx3iPqhDqJqrLoJqG/aakS0sq5qdhVAxwWjEGg6zFNwFyI3gXiTYFYcO4YTYu/D+qs8XegD+vUeGUFVGU8AAAAASUVORK5CYII=
RndMnkIII.MiraxPocket|Mirax Arcade core for the Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
RndMnkIII.ModPlayer|Module Player based on XMP library|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
RndMnkIII.NES_Analogizer|ANALOGIZER Nintendo Entertainment System and Famicom. Nintendo's|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
RndMnkIII.XaindSleena|Xain'd Sleena Technos Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
RndMnkIII.alphamission|SNK Alpha Mission gateware IP Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABeklEQVR42o2Tv0oDQRCHv11XE4OgYNBKjEQrCTYKgqWFTRrxNWwUwdLKSrDxBfQFLC2ttBNBiIr/GgWJiGjOsIkmd2NxKscluc00s+x8Ozvz2x0luM2w2CmUye39rnTn8/ZqcdsJAcdbXUCcdAOx0g30EXYXWnEtHt48A2B3HTRSt9baXEuOZanVm1ABDOL5wLnHVxBBlLp5EZQZMOF1Ktz2j8o90UwVAWm8NyI1AZ7XpnBlThei3bVtNDd2f+2UYFJTQkPiP7j8xt4YSPnA6JifTsUAaQjPT3nKBj0IsAoX971/UQU8Vql+wlMeG+luI5ZoqanDdwkMUhVgvxCvxvMrdaAJGYPUfOBBxaGqZwEERvS/4h1M6JvW7jGYShBT/pwkQfIL3TkVB2mUDCoTABMtErz1UwugCa8qKc/OLcFQQWUTIQ4AyBqgpEC10cu/C33awOGnQ6isdo+emelC8TxuaHjeDQ0XwYCfgKTyc+HcjdsOn0WlZ8PFD1rCd118rFCdAAAAAElFTkSuQmCC
RndMnkIII.alphamission_Analogizer|[ANALOGIZER] SNK Alpha Mission gateware IP Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
RndMnkIII.irem_m72_Analogizer|"[Analogizer] Irem M72 Compatible Gateware IP Core with Analogizer|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
Rumbledethumps.RP6502|8-bit retro gaming computer|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAD6UlEQVR42mXUTWxUVRQH8P+5976Z106n0y9ptUDRVFogilSDYNCAipEYg8GFRsOCqAhLca8mxhh1o5ISTUhETFTcaIzEpoaN1FhBhTYCJZZUptOh0w79mGE689675x4XMwjq2ZzF+eWcs/oTo1YOBkiPZxYptaJ7OWChro9MrYvzMPrNb6XGlnqU5oqNG5/qRaSoOqTqJqdp+P2pzY+tvwUAkDszcLr7wHrnasuYmTmU8isb+xdFhKMwjFhE8u/2veYkYmZmVM3E1r1zImFkmZmZbRiKTD27Y6aqwMyRXLjnkEhQEzUXiLx1f0aiKorcVN+x/xBm5iiUQw/Ms2UG28ju6Jei4/+VK8gbz0jEDA7lnd1yqiS1K5bZ1l6Twq/yxGEJGZGb2DQdDVaRtSKWRcQys5XioLu4adZZJXRwZ3tUWYQDoPVUWqv0H3kNQLAQhKu3fERsvPzZL1zcu9BhGCqdzqbXudGmNWtaCUbGfE/27j9QpzDYs8yqFVdOFZQ+/+1wru7CWJJ//3pGq8LPueXK3rnsRzIY3iaQ7syf2Zb4GNWLxCESr5zsLixc67jDiWwZelxxbgNpF3u411s4PU9OAICcOfdT0azbZkTRfZdhZuQ2gCg7m2EttvowSaVpWiuTXemArkrJzHn1Dvh+IDKJzmspIdGlmKIgYcdw5viT24FGvaBCA6FoNNSLKJMqQ1fKsTKzo2DRC0Ysiaet8gXk4i91cH1Q9ueVWZpvqUSBK7Oq45Uve44iF1Otdkkpbnn1oTIHYZSYLbaHeTNFRW3CRw+kHKEgTaZNZ7uFbMPOviNl17RYSmZKDVc5kKDzuXafyWEyUadUx6g4KFuXaIMNF8AtXQnxLFHB9y1B5OztMNh0chcAZZu7rphi/O5OB5UZCUn3EhNANPw8lDxy6aoWQKlVPodrJz939miux7J/VysRnP4rv9kp27ThM+UA8Sli3bxmtTG9q5sVs1YCCH2y1WelZN/xWe0AaRKu5FI95y+ubcgFkTQDcGbilz1O6dc5FR7daRXUselY+dKE85AdGqeGpdK9AtH7d2+wSkHbF+3BWKin0772KX9ufPzcnPi6biKvrfdm+9NWQwHEHw4c9W28K6KYF6tMZsKY54nt9jjef/Y9S4ACSJKfHvvANAcC3Wh0PE46pcgFKf32iSMeVRGUbftqZF/O0yIm2ailPmkgKpbdk/4yyfRPYDiDj7/zVzZyJChzAsro+alg1x5xdFOqiJjM4SG6tbVegxwv5a+orS90WKKbowdgD7kfhi4HpMHir3pwexsiDfwbQZwHFDIzJWpY1pnEjQi7GQHi6HrwWblBgL8BllaE1aomqYsAAAAASUVORK5CYII=
Spacemen3.PDP1|Spacewar! v3.1 1962|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAgElEQVR42q2UQQ7AIAgEdxv//+Xtqa2hQMHqyRgdBwIQEOJFAMKBwqJ8gC4OgBppuKcGX3fi/ZQGtRYdQ7EeiWGQ/JMnw+s4EUqsOk4+BwtVwPTSRJJ2fJel4SM6vUlxGqyTaz8QFl1WmXo2O7ulR6LXtBO978RwUnX7TuG0K5FOdO4oQhDrlegAAAAASUVORK5CYII=
Spiritualized.2600|Atari 2600 core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.7800|Atari 7800 core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.Adventurevision|Adventurevision core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.Arcadia|Arcadia 2001 core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.ChannelF|Channel F core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.Coleco|Coleco Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.Creativision|Creativision core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.GB|GB Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.GBA|GBA Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.GBC|GB/GBC Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.GG|GG Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.Gamate|Gamate core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.Gameking|Game King core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.Genesis|Genesis core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.Intv|Intellivision core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.Megaduck|Megaduck core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.NES|NES core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.Odyssey2|Odyssey^2 core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.SG-1000|SG-1000 Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.SMS|SMS Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.Studio2|Studio 2 core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.SuperGB|Super Gameboy core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.Supervision|Supervision core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
Spiritualized.VideoBrain|Video Brain core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAoElEQVR42s2UQRKFIAxDmw73v3Jc6Pibkvpd6g55lNAEwPj/ZXwPWv0HIiJCjwMapGMCQRbQakIMVUulqkaV/SDoFnWYAyPCc2DOAQS6GWDsOMpS7KXSinCVcDO0cPeOr1PQ1TsI3aFVZrh7x9HgTX06taQUurbjU1BaC4ou8TJtxJvf3paWiSXNhs/NcKV86OLJw3zBNIilmfMN/sTTcwDhai9IBE79zAAAAABJRU5ErkJggg==
TheDiscordian.PacMan|Namco Pac-Man arcade hardware — hardware-compatible FPGA core.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACP0lEQVR42oVUPWgUQRT+NpmFb8DATHdbWJyghaBwjXApAqa88uzSJl3sYqmQIqWFhemMXa4Q2c4TLC5dLK/czu3cBSOzxcm8wMla7O1PIBdfscsu33zvm/e+94ISVQiIdbFRY0i5GyQinM3XozYqFkDcWiIEJYSx2ZXbFVVKFQC4dcKFEAJBuT4LhGd2LKyYuiwCdL7yWtMNCWD7akLVp4GKogBIYHWRKkdQdpNJPJ0LzGA0Rve6QSlEMnegjfrJq2SVbvh20EEFnunLWZUvgpiV8IIfRi0q8HwR05rAEaIppQAUUPCl5VKAhrbgUf8jCIgvnBDQ7s1ndnp3iBJu74ggANr+4whBAHs5a269QRmeFI4XMvXivffeI7LOey9xU5vNYyW7f6faJctAhWEYhqFS0b0/W1oXjx4qUWjqNNnHg8GqmwCEaU7Iz/0TI6zbIkwOLvvaRG1VE0DKtH8+bF0gxOlrsbZna1iWwzDNcLYnxOYxAChRz35fFb8WC9GKagmEi8XOu3hLzp8+EaVWnRUOs0Ga/tCZNZYEyVFvMO35g+2eVEzAUtlviO7rZZFduavF4jrn809fNa6d3Vk2fhJenBoAkmaF1yS0h4ZzcvheWtMJ45hAQDiXZ64u5PjMdEAQfp84AghQ2jHTtAB6204PuyAIi1mSA+gNtk39c2JGcsOZQiAHaG46unJmY5wVvpkHVo/Ac2I6JuyMVHtaVfPbRts+zvSwQiniEGtWU9FdGHesL9wywbetlP+AmvgHTc4KhMGWgREAAAAASUVORK5CYII=
TheDiscordian.heretic|Heretic on openfpgaOS|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABOElEQVR42s2UMS8EURSFvzc7NCIkGtFtqVVJNio/YFuJglo0/BCh3G63UlCIwqix2YIoRaEQDQWF2G2scRRv5s282bEUhFvMe3fmzDnn3vvy4J+GJEl2aXlZBIABkAFk0qURj4RT9SQrZYpcBtiHr/oDzg8lqbSeASFJ0l7q6VI+yLfqLwAhgEkqFXDkCshYTF7U5NTNr4zNDGtjd5zMOG9h9uUxdgTPlTj3S19ZeO1sAhAM1FgSYQK97XVeH3oL89NDTt3ust1sRoK21T1xcgloPR3nojiWdoAVnRVAbn4IaEh63yoaZ816NyzBtU6NMdsbuip4atbtpnYg6FjWfceUdvzu/uLlaWKuOuuPvLVaPFBfNJPvNPN8shJ3LcfYp6Babow31bgc1M+9GQ2CclA+2jPxH19NH5ne2X48QVkaAAAAAElFTkSuQmCC
TheDiscordian.hexen|Hexen on openfpgaOS|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABOElEQVR42s2UMS8EURSFvzc7NCIkGtFtqVVJNio/YFuJglo0/BCh3G63UlCIwqix2YIoRaEQDQWF2G2scRRv5s282bEUhFvMe3fmzDnn3vvy4J+GJEl2aXlZBIABkAFk0qURj4RT9SQrZYpcBtiHr/oDzg8lqbSeASFJ0l7q6VI+yLfqLwAhgEkqFXDkCshYTF7U5NTNr4zNDGtjd5zMOG9h9uUxdgTPlTj3S19ZeO1sAhAM1FgSYQK97XVeH3oL89NDTt3ust1sRoK21T1xcgloPR3nojiWdoAVnRVAbn4IaEh63yoaZ816NyzBtU6NMdsbuip4atbtpnYg6FjWfceUdvzu/uLlaWKuOuuPvLVaPFBfNJPvNPN8shJ3LcfYp6Babow31bgc1M+9GQ2CclA+2jPxH19NH5ne2X48QVkaAAAAAElFTkSuQmCC
ThinkElastic.Duke3D|Duke Nukem 3D on openfpgaOS|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABOElEQVR42s2UMS8EURSFvzc7NCIkGtFtqVVJNio/YFuJglo0/BCh3G63UlCIwqix2YIoRaEQDQWF2G2scRRv5s282bEUhFvMe3fmzDnn3vvy4J+GJEl2aXlZBIABkAFk0qURj4RT9SQrZYpcBtiHr/oDzg8lqbSeASFJ0l7q6VI+yLfqLwAhgEkqFXDkCshYTF7U5NTNr4zNDGtjd5zMOG9h9uUxdgTPlTj3S19ZeO1sAhAM1FgSYQK97XVeH3oL89NDTt3ust1sRoK21T1xcgloPR3nojiWdoAVnRVAbn4IaEh63yoaZ816NyzBtU6NMdsbuip4atbtpnYg6FjWfceUdvzu/uLlaWKuOuuPvLVaPFBfNJPvNPN8shJ3LcfYp6Babow31bgc1M+9GQ2CclA+2jPxH19NH5ne2X48QVkaAAAAAElFTkSuQmCC
ThinkElastic.ScummVM|ScummVM on openfpgaOS|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABOElEQVR42s2UMS8EURSFvzc7NCIkGtFtqVVJNio/YFuJglo0/BCh3G63UlCIwqix2YIoRaEQDQWF2G2scRRv5s282bEUhFvMe3fmzDnn3vvy4J+GJEl2aXlZBIABkAFk0qURj4RT9SQrZYpcBtiHr/oDzg8lqbSeASFJ0l7q6VI+yLfqLwAhgEkqFXDkCshYTF7U5NTNr4zNDGtjd5zMOG9h9uUxdgTPlTj3S19ZeO1sAhAM1FgSYQK97XVeH3oL89NDTt3ust1sRoK21T1xcgloPR3nojiWdoAVnRVAbn4IaEh63yoaZ816NyzBtU6NMdsbuip4atbtpnYg6FjWfceUdvzu/uLlaWKuOuuPvLVaPFBfNJPvNPN8shJ3LcfYp6Babow31bgc1M+9GQ2CclA+2jPxH19NH5ne2X48QVkaAAAAAElFTkSuQmCC
ThinkElastic.doom|Doom on openfpgaOS|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABOElEQVR42s2UMS8EURSFvzc7NCIkGtFtqVVJNio/YFuJglo0/BCh3G63UlCIwqix2YIoRaEQDQWF2G2scRRv5s282bEUhFvMe3fmzDnn3vvy4J+GJEl2aXlZBIABkAFk0qURj4RT9SQrZYpcBtiHr/oDzg8lqbSeASFJ0l7q6VI+yLfqLwAhgEkqFXDkCshYTF7U5NTNr4zNDGtjd5zMOG9h9uUxdgTPlTj3S19ZeO1sAhAM1FgSYQK97XVeH3oL89NDTt3ust1sRoK21T1xcgloPR3nojiWdoAVnRVAbn4IaEh63yoaZ816NyzBtU6NMdsbuip4atbtpnYg6FjWfceUdvzu/uLlaWKuOuuPvLVaPFBfNJPvNPN8shJ3LcfYp6Babow31bgc1M+9GQ2CclA+2jPxH19NH5ne2X48QVkaAAAAAElFTkSuQmCC
ThinkElastic.quake|Quake on openfpgaOS|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABOElEQVR42s2UMS8EURSFvzc7NCIkGtFtqVVJNio/YFuJglo0/BCh3G63UlCIwqix2YIoRaEQDQWF2G2scRRv5s282bEUhFvMe3fmzDnn3vvy4J+GJEl2aXlZBIABkAFk0qURj4RT9SQrZYpcBtiHr/oDzg8lqbSeASFJ0l7q6VI+yLfqLwAhgEkqFXDkCshYTF7U5NTNr4zNDGtjd5zMOG9h9uUxdgTPlTj3S19ZeO1sAhAM1FgSYQK97XVeH3oL89NDTt3ust1sRoK21T1xcgloPR3nojiWdoAVnRVAbn4IaEh63yoaZ816NyzBtU6NMdsbuip4atbtpnYg6FjWfceUdvzu/uLlaWKuOuuPvLVaPFBfNJPvNPN8shJ3LcfYp6Babow31bgc1M+9GQ2CclA+2jPxH19NH5ne2X48QVkaAAAAAElFTkSuQmCC
agg23.Arduboy|A small, portable Arduino console.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAEgklEQVR42gXBSW9bVRgA0O+7977nZzuOx9hJ3IxtmmYqndLSSiBUaIsQEoIFYgErNrBgRX8Cv4AViAUb2CEkEFJLq0qUtkEMTQlNogx1Gtux6yS24/H5vTtyDp61kDI+4cZ2A1pZHCXRaDDgKgpSI7e54y8T5aHyzJNgcb4N2hdSAxGGeWCEAI0EHY5APK/FtXKCeu1Uz/NRAvc1+FJRAEMgYIhNgVAQhpOF6AgvCMviBJjNBSopkCKTinKlgABDbuLYf0AaKdUFrXTXsThBaTwlUApDLCAGgZjGWZnMsH87xPRAMS3RENQBioRI9HwgHQE96T85DDjcrmuOntEEqAIG1KDSKIABC2ob06+Yev7o5MFmshQEQ7QCYtAISVFacCoLNEkMuiC0rfO62tY+9GwqLM4UAyAKTpbi1Q+I0NzIXMqzA+xUiJoWFbTuc4cTZMbPyLVEMQqEInIyXLIOuuwBHh0mdpNFY+LFpqyKcGcrMe+8VQFmNBLpFePL466cKr/i/7aRVYPGl3x4j0ZGYWrG1IFptAzbdSLphD9dXrgTO88eafbcH+3knJG4narNPR4FgiAxEWluTsjnfzf/MvqfaoY+DrFSMGyoU8bwcmoHSJiiE8DFodJTkJPp9huna1l5ZdJKeRYQa9a7nN5TQC8eM5HW5fqV0EzPGs71MqMrtXTy0Tjty1BNgnbl9e/JJ6SzmgiEf3i43bhV6jrNi9bPH1bJr2+u53O1HjtoZ8TXJxTQIMPIQe21HRWfCt+PDflW3fOzoecL51a8oFJ7IW8HPiVTUX+zFtp9aWfxafP6Cfm4pzU909b7Y8csE6q+2F/nHMjTdkIvWEaB2yhNrF02DW7P3DHqvR11YVwFGyWmFLC0XYjsjNaXPpPvhpU/sZiv6HYSw9+1Wcb2R6BjGQrM9ueZm8P0V+//YrdPimCUxTZevb1Yz97dODdRb1EDAvDjTSfl9tdEYn3go2+39dsvMhYehH/qm4l7y3Q+b/nK5EhreOveH7pSFrGtb3LenDvYLf+41FmUYw8nZ3vClhwBmF0et2OlblRdEvvUasyjc9dNl2bnb1/lvuW6BAQA05FmmkU7w8mN6AV4OFSK+KoP3sHVq3fn6ryYaIECYJ3ppXrBO97JzWX73PDqbKRhBem9in2mtdqivrYkQWANO73GFy8dhd2gnNFfLhz+l+2m2keTvQGGWnUVaABqCE5Elws3eGgJnYHt9XwgGled47EtV3r9+vomUPU57Y8Vy4HhophawcFE2qx9cS1V3WLRLai7lmFrYKS5iVk9PvJsxC+dbqXHCoPbV5vF3ouJB7IVcLqCJ3q0x1mFZcceTF/RDb0/VH0Wuu93kl2nThIdzmNOY6BkcbQB8KzNN1/WhzCiZ91n3WD1eNTYeZIu/9kHybagChjJ0xjrY/5C9fSqrtipWFpE2o1CYeZ3ca1fni8Jo5hWN8ngXiEMt+K7c7N9y0eHTQsOVipDT6JOTPE1MSk1NwTwBmyOWUWv40/HarzPcHFEghgfk9uRnWwbmrbQTuF/ZpyH6AcqwTgAAAAASUVORK5CYII=
agg23.GameAndWatch|Nintendo's first handheld video games|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAEgklEQVR42gXBSW9bVRgA0O+7977nZzuOx9hJ3IxtmmYqndLSSiBUaIsQEoIFYgErNrBgRX8Cv4AViAUb2CEkEFJLq0qUtkEMTQlNogx1Gtux6yS24/H5vTtyDp61kDI+4cZ2A1pZHCXRaDDgKgpSI7e54y8T5aHyzJNgcb4N2hdSAxGGeWCEAI0EHY5APK/FtXKCeu1Uz/NRAvc1+FJRAEMgYIhNgVAQhpOF6AgvCMviBJjNBSopkCKTinKlgABDbuLYf0AaKdUFrXTXsThBaTwlUApDLCAGgZjGWZnMsH87xPRAMS3RENQBioRI9HwgHQE96T85DDjcrmuOntEEqAIG1KDSKIABC2ob06+Yev7o5MFmshQEQ7QCYtAISVFacCoLNEkMuiC0rfO62tY+9GwqLM4UAyAKTpbi1Q+I0NzIXMqzA+xUiJoWFbTuc4cTZMbPyLVEMQqEInIyXLIOuuwBHh0mdpNFY+LFpqyKcGcrMe+8VQFmNBLpFePL466cKr/i/7aRVYPGl3x4j0ZGYWrG1IFptAzbdSLphD9dXrgTO88eafbcH+3knJG4narNPR4FgiAxEWluTsjnfzf/MvqfaoY+DrFSMGyoU8bwcmoHSJiiE8DFodJTkJPp9huna1l5ZdJKeRYQa9a7nN5TQC8eM5HW5fqV0EzPGs71MqMrtXTy0Tjty1BNgnbl9e/JJ6SzmgiEf3i43bhV6jrNi9bPH1bJr2+u53O1HjtoZ8TXJxTQIMPIQe21HRWfCt+PDflW3fOzoecL51a8oFJ7IW8HPiVTUX+zFtp9aWfxafP6Cfm4pzU909b7Y8csE6q+2F/nHMjTdkIvWEaB2yhNrF02DW7P3DHqvR11YVwFGyWmFLC0XYjsjNaXPpPvhpU/sZiv6HYSw9+1Wcb2R6BjGQrM9ueZm8P0V+//YrdPimCUxTZevb1Yz97dODdRb1EDAvDjTSfl9tdEYn3go2+39dsvMhYehH/qm4l7y3Q+b/nK5EhreOveH7pSFrGtb3LenDvYLf+41FmUYw8nZ3vClhwBmF0et2OlblRdEvvUasyjc9dNl2bnb1/lvuW6BAQA05FmmkU7w8mN6AV4OFSK+KoP3sHVq3fn6ryYaIECYJ3ppXrBO97JzWX73PDqbKRhBem9in2mtdqivrYkQWANO73GFy8dhd2gnNFfLhz+l+2m2keTvQGGWnUVaABqCE5Elws3eGgJnYHt9XwgGled47EtV3r9+vomUPU57Y8Vy4HhophawcFE2qx9cS1V3WLRLai7lmFrYKS5iVk9PvJsxC+dbqXHCoPbV5vF3ouJB7IVcLqCJ3q0x1mFZcceTF/RDb0/VH0Wuu93kl2nThIdzmNOY6BkcbQB8KzNN1/WhzCiZ91n3WD1eNTYeZIu/9kHybagChjJ0xjrY/5C9fSqrtipWFpE2o1CYeZ3ca1fni8Jo5hWN8ngXiEMt+K7c7N9y0eHTQsOVipDT6JOTPE1MSk1NwTwBmyOWUWv40/HarzPcHFEghgfk9uRnWwbmrbQTuF/ZpyH6AcqwTgAAAAASUVORK5CYII=
agg23.NES|Nintendo Entertainment System and Famicom. Nintendo's first home|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAEdklEQVR42gXBy24TVxgA4P+c/5zx3WPHEzuOExKbxCFAImi4FNpKlSh0UamL7pC67qKbLvoKfYK+Qzd9BEQLBBWhNpQGSACHmNycOL47tsczc279PrKmOUEWFN3UXkgrHhBJNTEk5CoEqUlgBWGfjpVHlGdeRg4vD0D7QmqgwjAPjBCgCSXhgOCULwUhhs52m4ungUJFpDQolUYNQAjXSAHTaBSX/GKat9yxhQEDZGOCUmmKgAJQGEV9YCQwaZJs0J6jRqCVHoV5QIk0nhJECkM5OpRqBvruMAgPK4yDzww1BoBosAhQkBgoTI0RAkKMT0ldjGKSStQIKCk1XBFlQAFnJqItkv3CdPa75cb7TC0ChmoF1BAjJBLJ4UIBM4Qa4oLQlt7XrYH2YWyh4AFTDIAqKNfSLaqFDozcdTwrxC5E0ZyhwI4fhANKmPFzcmvi0EabUaPYOcGbrnoL/UHuaLbGyWRVWl0r2m7nFvw77zCvgFAd68FG3HUXzDdT9SNHT8Ox9LK1frTEV0tkE5MaGLB2YKucO3tyeb1/qfzBz+/38/KUn8uH88H8uxDaBAxmSLe/FGzVzIkJVcNsfJAZnqWJzti1qWTV2aBWDEk4RK7na69BlrKDr1bbBXm7xB2PA+UXvVvZI4WlmRmTOLvVuR1dHvPp3XHu3GY7m/lrHuM51DRi1e/8RrEcVAuUrFczoyc9Udy+YT/8/rHz/Nv1QdfyYmeRovso08LwiJFEo/1lVaUXY09SeZ93PL8Q/bjyyaYXUeoo6lUBCyUdHPeZuPLi3hOzFiX/RaJtfqN5SG41vWi0M7AqRlL+ejChV7hR4PZqxa1bphdYyw+M+q6qrs2rSK/GlMJSJFaPNabdjz/Gp9b0i/t990xHIN7e3h450J0hLirEAvfLWfsEJh4v/L7zz+LVA5Gcrd5+fpVf2RkWJnotSrTEYrknIsEcx4Vn8z8d7/25ImaS883FB+P4pczGSWFgCQ04x5OblaPSXi+td3c/jldD6VHn4VHOqd/443M4yvrSR4O0eGoXLtQ7idhqr2GMtRwK/91JqYVrjz5jJ/14H5QyWMwQPx8Cv+Ds85tL3emxGR4Sft/ZW34aqfXHSReUQSe2tK/fHhf8ysxCCk4/pOLtM8LazzrOm36HqpgxQFm5aWW3gus3uzE3Ipf1ryvNV4WRM+iWxpOMaDVSoAFbQ0qK9r8HXwfRZyQ8ubO9H7LTang+VXGll9T33gMq/Pll6vA4NH0oFjfJ1ETWbP1y12lVmF2BjssN2wIjDWK7kVs8mUh98DupyYp7/MNopzf8tNZ36QQzXkxzISjm46uby+cTBIeT3bfe073esAPHAo0UdlQ6DSIIElzrDqProUZ1kB6W7SbLnkQTZKrF5uiOd5boGaoNY8gCFmf+Smv1ja5bTiorEoPewcHyuriblGs1YRTTCq25qmvrV7Pt+ZlgO9EHGTp+503vR0JLjXZ/MN80mlK081PtbNJr1Co6pJq616+fsrBnLyQ3oJ7QbhA22vofBl2CVi4CDxcAAAAASUVORK5CYII=
agg23.PC Engine|PC Engine (known as TurboGrafx-16 in the US) by NEC|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAEdklEQVR42gXBy24TVxgA4P+c/5zx3WPHEzuOExKbxCFAImi4FNpKlSh0UamL7pC67qKbLvoKfYK+Qzd9BEQLBBWhNpQGSACHmNycOL47tsczc279PrKmOUEWFN3UXkgrHhBJNTEk5CoEqUlgBWGfjpVHlGdeRg4vD0D7QmqgwjAPjBCgCSXhgOCULwUhhs52m4ungUJFpDQolUYNQAjXSAHTaBSX/GKat9yxhQEDZGOCUmmKgAJQGEV9YCQwaZJs0J6jRqCVHoV5QIk0nhJECkM5OpRqBvruMAgPK4yDzww1BoBosAhQkBgoTI0RAkKMT0ldjGKSStQIKCk1XBFlQAFnJqItkv3CdPa75cb7TC0ChmoF1BAjJBLJ4UIBM4Qa4oLQlt7XrYH2YWyh4AFTDIAqKNfSLaqFDozcdTwrxC5E0ZyhwI4fhANKmPFzcmvi0EabUaPYOcGbrnoL/UHuaLbGyWRVWl0r2m7nFvw77zCvgFAd68FG3HUXzDdT9SNHT8Ox9LK1frTEV0tkE5MaGLB2YKucO3tyeb1/qfzBz+/38/KUn8uH88H8uxDaBAxmSLe/FGzVzIkJVcNsfJAZnqWJzti1qWTV2aBWDEk4RK7na69BlrKDr1bbBXm7xB2PA+UXvVvZI4WlmRmTOLvVuR1dHvPp3XHu3GY7m/lrHuM51DRi1e/8RrEcVAuUrFczoyc9Udy+YT/8/rHz/Nv1QdfyYmeRovso08LwiJFEo/1lVaUXY09SeZ93PL8Q/bjyyaYXUeoo6lUBCyUdHPeZuPLi3hOzFiX/RaJtfqN5SG41vWi0M7AqRlL+ejChV7hR4PZqxa1bphdYyw+M+q6qrs2rSK/GlMJSJFaPNabdjz/Gp9b0i/t990xHIN7e3h450J0hLirEAvfLWfsEJh4v/L7zz+LVA5Gcrd5+fpVf2RkWJnotSrTEYrknIsEcx4Vn8z8d7/25ImaS883FB+P4pczGSWFgCQ04x5OblaPSXi+td3c/jldD6VHn4VHOqd/443M4yvrSR4O0eGoXLtQ7idhqr2GMtRwK/91JqYVrjz5jJ/14H5QyWMwQPx8Cv+Ds85tL3emxGR4Sft/ZW34aqfXHSReUQSe2tK/fHhf8ysxCCk4/pOLtM8LazzrOm36HqpgxQFm5aWW3gus3uzE3Ipf1ryvNV4WRM+iWxpOMaDVSoAFbQ0qK9r8HXwfRZyQ8ubO9H7LTang+VXGll9T33gMq/Pll6vA4NH0oFjfJ1ETWbP1y12lVmF2BjssN2wIjDWK7kVs8mUh98DupyYp7/MNopzf8tNZ36QQzXkxzISjm46uby+cTBIeT3bfe073esAPHAo0UdlQ6DSIIElzrDqProUZ1kB6W7SbLnkQTZKrF5uiOd5boGaoNY8gCFmf+Smv1ja5bTiorEoPewcHyuriblGs1YRTTCq25qmvrV7Pt+ZlgO9EHGTp+503vR0JLjXZ/MN80mlK081PtbNJr1Co6pJq616+fsrBnLyQ3oJ7QbhA22vofBl2CVi4CDxcAAAAASUVORK5CYII=
agg23.PC Engine_Analogizer|[Analogizer] PC Engine (known as TurboGrafx-16 in the US) by NEC|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
agg23.PokemonMini|A small handheld Tamagotchi-like console by Nintendo|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAEgklEQVR42gXBSW9bVRgA0O+7977nZzuOx9hJ3IxtmmYqndLSSiBUaIsQEoIFYgErNrBgRX8Cv4AViAUb2CEkEFJLq0qUtkEMTQlNogx1Gtux6yS24/H5vTtyDp61kDI+4cZ2A1pZHCXRaDDgKgpSI7e54y8T5aHyzJNgcb4N2hdSAxGGeWCEAI0EHY5APK/FtXKCeu1Uz/NRAvc1+FJRAEMgYIhNgVAQhpOF6AgvCMviBJjNBSopkCKTinKlgABDbuLYf0AaKdUFrXTXsThBaTwlUApDLCAGgZjGWZnMsH87xPRAMS3RENQBioRI9HwgHQE96T85DDjcrmuOntEEqAIG1KDSKIABC2ob06+Yev7o5MFmshQEQ7QCYtAISVFacCoLNEkMuiC0rfO62tY+9GwqLM4UAyAKTpbi1Q+I0NzIXMqzA+xUiJoWFbTuc4cTZMbPyLVEMQqEInIyXLIOuuwBHh0mdpNFY+LFpqyKcGcrMe+8VQFmNBLpFePL466cKr/i/7aRVYPGl3x4j0ZGYWrG1IFptAzbdSLphD9dXrgTO88eafbcH+3knJG4narNPR4FgiAxEWluTsjnfzf/MvqfaoY+DrFSMGyoU8bwcmoHSJiiE8DFodJTkJPp9huna1l5ZdJKeRYQa9a7nN5TQC8eM5HW5fqV0EzPGs71MqMrtXTy0Tjty1BNgnbl9e/JJ6SzmgiEf3i43bhV6jrNi9bPH1bJr2+u53O1HjtoZ8TXJxTQIMPIQe21HRWfCt+PDflW3fOzoecL51a8oFJ7IW8HPiVTUX+zFtp9aWfxafP6Cfm4pzU909b7Y8csE6q+2F/nHMjTdkIvWEaB2yhNrF02DW7P3DHqvR11YVwFGyWmFLC0XYjsjNaXPpPvhpU/sZiv6HYSw9+1Wcb2R6BjGQrM9ueZm8P0V+//YrdPimCUxTZevb1Yz97dODdRb1EDAvDjTSfl9tdEYn3go2+39dsvMhYehH/qm4l7y3Q+b/nK5EhreOveH7pSFrGtb3LenDvYLf+41FmUYw8nZ3vClhwBmF0et2OlblRdEvvUasyjc9dNl2bnb1/lvuW6BAQA05FmmkU7w8mN6AV4OFSK+KoP3sHVq3fn6ryYaIECYJ3ppXrBO97JzWX73PDqbKRhBem9in2mtdqivrYkQWANO73GFy8dhd2gnNFfLhz+l+2m2keTvQGGWnUVaABqCE5Elws3eGgJnYHt9XwgGled47EtV3r9+vomUPU57Y8Vy4HhophawcFE2qx9cS1V3WLRLai7lmFrYKS5iVk9PvJsxC+dbqXHCoPbV5vF3ouJB7IVcLqCJ3q0x1mFZcceTF/RDb0/VH0Wuu93kl2nThIdzmNOY6BkcbQB8KzNN1/WhzCiZ91n3WD1eNTYeZIu/9kHybagChjJ0xjrY/5C9fSqrtipWFpE2o1CYeZ3ca1fni8Jo5hWN8ngXiEMt+K7c7N9y0eHTQsOVipDT6JOTPE1MSk1NwTwBmyOWUWv40/HarzPcHFEghgfk9uRnWwbmrbQTuF/ZpyH6AcqwTgAAAAASUVORK5CYII=
agg23.Pong|Atari Pong arcade. 1972|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAEgklEQVR42gXBSW9bVRgA0O+7977nZzuOx9hJ3IxtmmYqndLSSiBUaIsQEoIFYgErNrBgRX8Cv4AViAUb2CEkEFJLq0qUtkEMTQlNogx1Gtux6yS24/H5vTtyDp61kDI+4cZ2A1pZHCXRaDDgKgpSI7e54y8T5aHyzJNgcb4N2hdSAxGGeWCEAI0EHY5APK/FtXKCeu1Uz/NRAvc1+FJRAEMgYIhNgVAQhpOF6AgvCMviBJjNBSopkCKTinKlgABDbuLYf0AaKdUFrXTXsThBaTwlUApDLCAGgZjGWZnMsH87xPRAMS3RENQBioRI9HwgHQE96T85DDjcrmuOntEEqAIG1KDSKIABC2ob06+Yev7o5MFmshQEQ7QCYtAISVFacCoLNEkMuiC0rfO62tY+9GwqLM4UAyAKTpbi1Q+I0NzIXMqzA+xUiJoWFbTuc4cTZMbPyLVEMQqEInIyXLIOuuwBHh0mdpNFY+LFpqyKcGcrMe+8VQFmNBLpFePL466cKr/i/7aRVYPGl3x4j0ZGYWrG1IFptAzbdSLphD9dXrgTO88eafbcH+3knJG4narNPR4FgiAxEWluTsjnfzf/MvqfaoY+DrFSMGyoU8bwcmoHSJiiE8DFodJTkJPp9huna1l5ZdJKeRYQa9a7nN5TQC8eM5HW5fqV0EzPGs71MqMrtXTy0Tjty1BNgnbl9e/JJ6SzmgiEf3i43bhV6jrNi9bPH1bJr2+u53O1HjtoZ8TXJxTQIMPIQe21HRWfCt+PDflW3fOzoecL51a8oFJ7IW8HPiVTUX+zFtp9aWfxafP6Cfm4pzU909b7Y8csE6q+2F/nHMjTdkIvWEaB2yhNrF02DW7P3DHqvR11YVwFGyWmFLC0XYjsjNaXPpPvhpU/sZiv6HYSw9+1Wcb2R6BjGQrM9ueZm8P0V+//YrdPimCUxTZevb1Yz97dODdRb1EDAvDjTSfl9tdEYn3go2+39dsvMhYehH/qm4l7y3Q+b/nK5EhreOveH7pSFrGtb3LenDvYLf+41FmUYw8nZ3vClhwBmF0et2OlblRdEvvUasyjc9dNl2bnb1/lvuW6BAQA05FmmkU7w8mN6AV4OFSK+KoP3sHVq3fn6ryYaIECYJ3ppXrBO97JzWX73PDqbKRhBem9in2mtdqivrYkQWANO73GFy8dhd2gnNFfLhz+l+2m2keTvQGGWnUVaABqCE5Elws3eGgJnYHt9XwgGled47EtV3r9+vomUPU57Y8Vy4HhophawcFE2qx9cS1V3WLRLai7lmFrYKS5iVk9PvJsxC+dbqXHCoPbV5vF3ouJB7IVcLqCJ3q0x1mFZcceTF/RDb0/VH0Wuu93kl2nThIdzmNOY6BkcbQB8KzNN1/WhzCiZ91n3WD1eNTYeZIu/9kHybagChjJ0xjrY/5C9fSqrtipWFpE2o1CYeZ3ca1fni8Jo5hWN8ngXiEMt+K7c7N9y0eHTQsOVipDT6JOTPE1MSk1NwTwBmyOWUWv40/HarzPcHFEghgfk9uRnWwbmrbQTuF/ZpyH6AcqwTgAAAAASUVORK5CYII=
agg23.SNES|Super Nintendo and Super Famicom. Nintendo's second major home|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAEgklEQVR42gXBSW9bVRgA0O+7977nZzuOx9hJ3IxtmmYqndLSSiBUaIsQEoIFYgErNrBgRX8Cv4AViAUb2CEkEFJLq0qUtkEMTQlNogx1Gtux6yS24/H5vTtyDp61kDI+4cZ2A1pZHCXRaDDgKgpSI7e54y8T5aHyzJNgcb4N2hdSAxGGeWCEAI0EHY5APK/FtXKCeu1Uz/NRAvc1+FJRAEMgYIhNgVAQhpOF6AgvCMviBJjNBSopkCKTinKlgABDbuLYf0AaKdUFrXTXsThBaTwlUApDLCAGgZjGWZnMsH87xPRAMS3RENQBioRI9HwgHQE96T85DDjcrmuOntEEqAIG1KDSKIABC2ob06+Yev7o5MFmshQEQ7QCYtAISVFacCoLNEkMuiC0rfO62tY+9GwqLM4UAyAKTpbi1Q+I0NzIXMqzA+xUiJoWFbTuc4cTZMbPyLVEMQqEInIyXLIOuuwBHh0mdpNFY+LFpqyKcGcrMe+8VQFmNBLpFePL466cKr/i/7aRVYPGl3x4j0ZGYWrG1IFptAzbdSLphD9dXrgTO88eafbcH+3knJG4narNPR4FgiAxEWluTsjnfzf/MvqfaoY+DrFSMGyoU8bwcmoHSJiiE8DFodJTkJPp9huna1l5ZdJKeRYQa9a7nN5TQC8eM5HW5fqV0EzPGs71MqMrtXTy0Tjty1BNgnbl9e/JJ6SzmgiEf3i43bhV6jrNi9bPH1bJr2+u53O1HjtoZ8TXJxTQIMPIQe21HRWfCt+PDflW3fOzoecL51a8oFJ7IW8HPiVTUX+zFtp9aWfxafP6Cfm4pzU909b7Y8csE6q+2F/nHMjTdkIvWEaB2yhNrF02DW7P3DHqvR11YVwFGyWmFLC0XYjsjNaXPpPvhpU/sZiv6HYSw9+1Wcb2R6BjGQrM9ueZm8P0V+//YrdPimCUxTZevb1Yz97dODdRb1EDAvDjTSfl9tdEYn3go2+39dsvMhYehH/qm4l7y3Q+b/nK5EhreOveH7pSFrGtb3LenDvYLf+41FmUYw8nZ3vClhwBmF0et2OlblRdEvvUasyjc9dNl2bnb1/lvuW6BAQA05FmmkU7w8mN6AV4OFSK+KoP3sHVq3fn6ryYaIECYJ3ppXrBO97JzWX73PDqbKRhBem9in2mtdqivrYkQWANO73GFy8dhd2gnNFfLhz+l+2m2keTvQGGWnUVaABqCE5Elws3eGgJnYHt9XwgGled47EtV3r9+vomUPU57Y8Vy4HhophawcFE2qx9cS1V3WLRLai7lmFrYKS5iVk9PvJsxC+dbqXHCoPbV5vF3ouJB7IVcLqCJ3q0x1mFZcceTF/RDb0/VH0Wuu93kl2nThIdzmNOY6BkcbQB8KzNN1/WhzCiZ91n3WD1eNTYeZIu/9kHybagChjJ0xjrY/5C9fSqrtipWFpE2o1CYeZ3ca1fni8Jo5hWN8ngXiEMt+K7c7N9y0eHTQsOVipDT6JOTPE1MSk1NwTwBmyOWUWv40/HarzPcHFEghgfk9uRnWwbmrbQTuF/ZpyH6AcqwTgAAAAASUVORK5CYII=
agg23.SNES_Analogizer|ANALOGIZER Super Nintendo and Super Famicom. RGBS, RGsB, YPbPr,|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
agg23.Tamagotchi_P1|The Tamagotchi that started it all|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAEgklEQVR42gXBSW9bVRgA0O+7977nZzuOx9hJ3IxtmmYqndLSSiBUaIsQEoIFYgErNrBgRX8Cv4AViAUb2CEkEFJLq0qUtkEMTQlNogx1Gtux6yS24/H5vTtyDp61kDI+4cZ2A1pZHCXRaDDgKgpSI7e54y8T5aHyzJNgcb4N2hdSAxGGeWCEAI0EHY5APK/FtXKCeu1Uz/NRAvc1+FJRAEMgYIhNgVAQhpOF6AgvCMviBJjNBSopkCKTinKlgABDbuLYf0AaKdUFrXTXsThBaTwlUApDLCAGgZjGWZnMsH87xPRAMS3RENQBioRI9HwgHQE96T85DDjcrmuOntEEqAIG1KDSKIABC2ob06+Yev7o5MFmshQEQ7QCYtAISVFacCoLNEkMuiC0rfO62tY+9GwqLM4UAyAKTpbi1Q+I0NzIXMqzA+xUiJoWFbTuc4cTZMbPyLVEMQqEInIyXLIOuuwBHh0mdpNFY+LFpqyKcGcrMe+8VQFmNBLpFePL466cKr/i/7aRVYPGl3x4j0ZGYWrG1IFptAzbdSLphD9dXrgTO88eafbcH+3knJG4narNPR4FgiAxEWluTsjnfzf/MvqfaoY+DrFSMGyoU8bwcmoHSJiiE8DFodJTkJPp9huna1l5ZdJKeRYQa9a7nN5TQC8eM5HW5fqV0EzPGs71MqMrtXTy0Tjty1BNgnbl9e/JJ6SzmgiEf3i43bhV6jrNi9bPH1bJr2+u53O1HjtoZ8TXJxTQIMPIQe21HRWfCt+PDflW3fOzoecL51a8oFJ7IW8HPiVTUX+zFtp9aWfxafP6Cfm4pzU909b7Y8csE6q+2F/nHMjTdkIvWEaB2yhNrF02DW7P3DHqvR11YVwFGyWmFLC0XYjsjNaXPpPvhpU/sZiv6HYSw9+1Wcb2R6BjGQrM9ueZm8P0V+//YrdPimCUxTZevb1Yz97dODdRb1EDAvDjTSfl9tdEYn3go2+39dsvMhYehH/qm4l7y3Q+b/nK5EhreOveH7pSFrGtb3LenDvYLf+41FmUYw8nZ3vClhwBmF0et2OlblRdEvvUasyjc9dNl2bnb1/lvuW6BAQA05FmmkU7w8mN6AV4OFSK+KoP3sHVq3fn6ryYaIECYJ3ppXrBO97JzWX73PDqbKRhBem9in2mtdqivrYkQWANO73GFy8dhd2gnNFfLhz+l+2m2keTvQGGWnUVaABqCE5Elws3eGgJnYHt9XwgGled47EtV3r9+vomUPU57Y8Vy4HhophawcFE2qx9cS1V3WLRLai7lmFrYKS5iVk9PvJsxC+dbqXHCoPbV5vF3ouJB7IVcLqCJ3q0x1mFZcceTF/RDb0/VH0Wuu93kl2nThIdzmNOY6BkcbQB8KzNN1/WhzCiZ91n3WD1eNTYeZIu/9kHybagChjJ0xjrY/5C9fSqrtipWFpE2o1CYeZ3ca1fni8Jo5hWN8ngXiEMt+K7c7N9y0eHTQsOVipDT6JOTPE1MSk1NwTwBmyOWUWv40/HarzPcHFEghgfk9uRnWwbmrbQTuF/ZpyH6AcqwTgAAAAASUVORK5CYII=
agg23.WonderSwan|WonderSwan and WonderSwan Color by Bandai|
akoaysigod.PSX|'PlayStation (PSX_MiSTer core, trimmed for the Pocket). Test build:|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAC50lEQVR42mWUT2sbVxTFT66eR6PRWLIiD0GYNnbqhQmhhBAvSjAhZJ1F9l33O/QT9NMUuiiUrrwILaWFLowxhSZxTSLMoApZmv9v7px2MZNoRN7uwe+de+65l3frP3x6rLVJvFwc7zZ3AwAMV5rESZ6kUZrEeZYmzG21+uZbygeI8v13XpQSsHQJQAARY5wp1kqUeZbhII6En4cFhAQAUJeQVrlRfPcpkrM3X3unU6MAAUCQtpQEvvPELHg4nUoMUiAEQMnVtJSCA4mQw3kl6hqopRGQiHK/Bel5cLhwLmfB/k6nJO0yTB0Aee7X7RkA2B7+eeO/uz4JwjeRQnr+fvIOgixr5+QoLorhy/CVNRDqci7DL0XpjSBr43cf/42Dkx9CxyEJUiRc7s1WjxpLEAB0D/8pnvwY9kiSSkBNftWvMrYhePHz86tewYYiiWzZX9kWBDifTf7wStRQneVWJLoJde9fpfigo6rMKnRsldR8A/mTt6KqIMmyqsrsUS8rsjxuKQkC50a0v7e0ZEWq2qFR2jxv54QRCrEmGM0um+nmhiSLDU+ugJK5D8dFRZDUzCFQrjaUuuzG1H9/jURJEHKpQmGCenbNWqUDK+l5ImgymM6gDlcb5QbhpATQqRG1lmqzrs02oO33vcCCFVlLlWVZdtw83YjAxdlxhookoaroANhZlNGGkmxdLI7nTeYEK+BOMNqP16sCwBmMX5/4P0NAsgKAo3tL0V9udj5ClKnecc8mz86nTXzDxzenBtiOdigflea/i739170HR9fzRJ3hXu9i5sEA+cZYBqsXk/zsdBLsbrFIr0LjEoRN2lDfPjx6iy9m1zMRVYoLECqariGB1x/N06LjLwwgBqAAhNC2IzDee1dU5tJEUE9M0CpHic3leNx7bR0IIVJvsEoyQ6s7Kn4zWqBT1U87jnHZrY6/gqw97T7/adA37rY78vqj292xN3R8dMU3NXSr/g515bryybfIxvL/+1LGcPboAvoAAAAASUVORK5CYII=
akoaysigod.Saturn|Sega Saturn (port of the Saturn_MiSTer core)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACd0lEQVR42nWUTUhUURTHz7lf782X6NiU4mgfOApqRiWUi3DXwmU7IQjahlDgulxFuzZtklq4CNu0qE0Q4SKrTSYRKEZlGZU2NpravJn3ce9pEfoc35u7ulx+nPM/59z/QYL/h9BdWMt3CcMgcsTOxTx4XHLY0Gg+hsKdSDMj6fb1QHVd745Suw9fq4mPv49uvhxfZVQXOn9hS7EA8O1lB6kedGhiTKVmeUN+5RfUhTQMJ/MNB5pkpVi/Om7ajnk9LevvCycB60UC2GhZqnx+U26c0fvzhdCr6T9UXHSbv12aRKI6mlZPLEgvl3Y+HJ+6zQzFQpiZ+wS4Rct8M5i8w2soPr4DLZ6yZ/VGyc5Jt/F1cNYgxmjqvztwE9BWUktovlcTa7cFukOOnAaBMqFRs4P3aVQz3J8OsGN2yQcrZZMRXCRf+IMQgdA0H3niCDtDWkku0JoxZ6KaEFqFpVAggu8zBdmJ51HIwJzO2QIN05ZwlaRUJiIcEN7ZCnhguE56AXHdVIhEIladtxE4B8OgwjVu57NRCL78FMQYESnmE4HTCTHQdBmIYQBA2yabrmJftJkI8xJAGELwtfLQTXVFIVZdtomkzylA4H+N09oeM7uVNQmghJEmYCi102mZKLRYFkRkJSHpEyM36Av/Z9gnkkKRNopMqmLpquiNMQINJ6fWtb/hKo+ly+A3dYZ+CI1IWHr6SEDREwSMbxUeAmF0wCZ78aoFrbbPmCHdAxpjLMUgGLrR4jUwTzMyvfG+AxRB4da5RLvSASS69yipXTNC29cGKzmLVRoP7/GxqPUq1/pK2zOz4vVnTLiCImuGiH3/UcwMpCGs7h8u1Ay8TpcRWwAAAABJRU5ErkJggg==
alfatreze.SpectrumDeck|ZX Spectrum core with Cover UI & PicoRV32 Companion|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABg0lEQVR42q2U0XXbMAxFr306AEeAJog8QdQJ2k4QbhB1AicTxJ3AzgRNJ5AyQb0B2QmkDV4+KDuklKP2o/jQ0QEfgYcHEBvxd9v+A4ZP17+xfx0jWH3TLFBKFlp3ddlJkg5mZtZKUgINbXmzCdIDAF6StgBxdyhB/ec4Jx5LF0D8NpbExyUGzgVKateq94l4SBVpbj4n/gjAflXMeAIwD893cGFnZVt6AO7gVw+xqqqqqnYvs0ivKTWcLpK7+9ZB3+fiTvRC+oAfJHVNUZ0BBMlPoE5S8KUE2wh8Ncij99as6DZFkhQaZg3O7U+McQT7Wa9EAqAO0jGLVMjmfMpy/jGVPenkCtDxvEuzXCo+S12nyLfvHQK2tzNmXQNu7+E5cw6lbpKGIEnBMuIu1y0+As4WI63u2sXj8Qk7/ZaG7vrAGknaiO+HtYFrvwDSYB8d3nflCw4foGwIs2e+RFmQmtkuGPxM0lBevSyMDOb2lyVSm5mZbZStnjji3E29mLjNf9t0b8DICpjfHFzuAAAAAElFTkSuQmCC
alfatreze.TAU|Music player. Sync music with Tau Omega or the repo's tools|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABg0lEQVR42q2U0XXbMAxFr306AEeAJog8QdQJ2k4QbhB1AicTxJ3AzgRNJ5AyQb0B2QmkDV4+KDuklKP2o/jQ0QEfgYcHEBvxd9v+A4ZP17+xfx0jWH3TLFBKFlp3ddlJkg5mZtZKUgINbXmzCdIDAF6StgBxdyhB/ec4Jx5LF0D8NpbExyUGzgVKateq94l4SBVpbj4n/gjAflXMeAIwD893cGFnZVt6AO7gVw+xqqqqqnYvs0ivKTWcLpK7+9ZB3+fiTvRC+oAfJHVNUZ0BBMlPoE5S8KUE2wh8Ncij99as6DZFkhQaZg3O7U+McQT7Wa9EAqAO0jGLVMjmfMpy/jGVPenkCtDxvEuzXCo+S12nyLfvHQK2tzNmXQNu7+E5cw6lbpKGIEnBMuIu1y0+As4WI63u2sXj8Qk7/ZaG7vrAGknaiO+HtYFrvwDSYB8d3nflCw4foGwIs2e+RFmQmtkuGPxM0lBevSyMDOb2lyVSm5mZbZStnjji3E29mLjNf9t0b8DICpjfHFzuAAAAAElFTkSuQmCC
alfatreze.Tau Gallery|Photo gallery: fast previews, zoom and pan for big images|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABg0lEQVR42q2U0XXbMAxFr306AEeAJog8QdQJ2k4QbhB1AicTxJ3AzgRNJ5AyQb0B2QmkDV4+KDuklKP2o/jQ0QEfgYcHEBvxd9v+A4ZP17+xfx0jWH3TLFBKFlp3ddlJkg5mZtZKUgINbXmzCdIDAF6StgBxdyhB/ec4Jx5LF0D8NpbExyUGzgVKateq94l4SBVpbj4n/gjAflXMeAIwD893cGFnZVt6AO7gVw+xqqqqqnYvs0ivKTWcLpK7+9ZB3+fiTvRC+oAfJHVNUZ0BBMlPoE5S8KUE2wh8Ncij99as6DZFkhQaZg3O7U+McQT7Wa9EAqAO0jGLVMjmfMpy/jGVPenkCtDxvEuzXCo+S12nyLfvHQK2tzNmXQNu7+E5cw6lbpKGIEnBMuIu1y0+As4WI63u2sXj8Qk7/ZaG7vrAGknaiO+HtYFrvwDSYB8d3nflCw4foGwIs2e+RFmQmtkuGPxM0lBevSyMDOb2lyVSm5mZbZStnjji3E29mLjNf9t0b8DICpjfHFzuAAAAAElFTkSuQmCC
antongale.exerion|Exerion Compatible Gateware IP Core|
antongale.performan|Toaplan Performan gateware IP Core|
antongale.slapfight|Toaplan Slap Fight gateware IP Core|
antongale.slapfight_Analogizer|[Analogizer] Toaplan Slap Fight gateware IP Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
antongale.taitosj|Taito System SJ gateware IP Core|
armyofgnomes.32X|'Sega 32X (Genesis + 32X). Work in progress: Genesis and most tested|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABI0lEQVR42u2SzytEcRTFz0hmTF7sNMmPZFbKwkIRxX+glAULGetZyM9JykpSNpaT7ZQyWZAV2UzYyM/F1GyeWFB+NCOT8ubNx+L7YuZPoDmrc889ndu9XamCP4yGxYuP/M1yjdSycv35cjIqqd/lQFK3w2mVJGl2ut2KwZaUiIatBYhJ2oCI/LfkwyVxj2Q9ZvMmKZAm17wG0dKZT9x7LAMBST0FLgsc+34t9UsUI4YOQFqStAq8t/5Y2gDitZKk0AOMSJKaXEiULTjhkPJJCp7DjNGSgNtXdockdEm+XZg3whgkc2SCpaYd6JTWIW7q0Ct23SRsev3UcMga/+JQmoKjaiPuUxyU9igOmbp3+87Jns35pSsMOuRlND5jW5Wf/Pf4BgZXjVfnKFIXAAAAAElFTkSuQmCC
atrac17.combatribes|The Combatribes Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
atrac17.pipibibs|Whoopee!|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
atrac17.tekipaki|Teki Paki|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
atrac17.truxton2|Truxton II|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
auricom79.OpenIce|NHL Open Ice - experimental Pocket port.|
bazset.Asuka|Asuka & Asuka|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.BRapBoys|B.Rap Boys (Kaneko, 1992)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.BerlinWall|BAZSET The Berlin Wall - Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.BloodWarrior|Blood Warrior (Kaneko, 1994)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.BonksAdventure|Bonk's Adventure (Kaneko, 1994)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.BonzeAdventure|Bonze Adventure|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.CPS3|Capcom CPS 3|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.ChacknPop|Chack'n Pop (Taito, 1983)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.DiamondRun|Diamond Run arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.DoCastleFamily|Universal Do! Castle Hardware|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.Dooyong|Dooyong Arcade - 25 game variants|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.Dyger|Dyger|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.GalaxianHardware|Galaxian Hardware - 23 Game Sets|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.Gorf|Gorf (Midway, 1981) - speech disabled|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.IkkiSunsoft|Sunsoft Arcade Collection|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.IremM62|Irem M62 arcade hardware|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.Krull|Krull (Gottlieb, 1983)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.Kyugo|Kyugo Arcade Collection|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.MeikyuJima|Meikyu Jima (Japan) - BAZSET arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.MrDo|Mr. Do! (Universal, 1982)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.MugSmashers|BAZSET Mug Smashers - Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.MysteriousStones|Mysterious Stones (Technos, 1984)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.Nintendo8080|Nintendo 8080 Arcade Collection|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.PackNBangBang|Pack n Bang Bang arcade hardware|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.Qix|Qix (Taito, 1981)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.Rally2|Mille Miglia 2 - Great 1000 Miles Rally (Kaneko, 1995)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.SegaSystem12|BAZSET Sega System 1 / 2 - Arcade Multi|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.SegaSystemE|Sega System E arcade hardware|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.Seicross|Seicross arcade hardware - three games|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.Seta68K|Seta 68K Arcade Collection|
bazset.SolomonsKey|Solomon's Key (Tecmo, 1986)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.TaitoF2|Taito F2 Arcade Collection|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.TaitoLSystem|Taito L System Arcade Multi|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.TurtleShip|BAZSET Turtle Ship - Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.UPLArcade|UPL Arcade Collection|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.Wizard of Wor|Wizard of Wor|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.ZeroTeamUSA|Zero Team USA|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.gp2test|Gals Panic II|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bazset.toki_bazset|Toki (TAD Corporation, 1989)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADDElEQVR42t2UWUhUcRjFv///3lFnnDEnxVLnupZrliuGKWUkVlqCLVQWSGUZVET10kZBJGmFLVIvZYFRQZQGGVmZ2TiUoa1iLkmO5TKDU7M4zDhz7//rYSSCHuq1zuv5PXxwzvkIwp9F4R+FeABAgs0TBGHF5fP1haeah/dtbNidfvqBizLFYh4JAEEARjb0R0voXXHU9/VCneDTl92SYaioNnB0MKiBUABAZGgIMSMift3+ED6GH68O6yWPtnQgIrqCB1BCJAhIRvJ1CualL7F7D83Sq6kp/FPEd64uxQ0s/U4Mo56bUJJ49qHKN/dNtFMjsViX4EjVHaiK8XGIiJ7DkSqp9/AJr9GZQ6UyQCCMUOv9eP2N0f1xVEkYAAWk7jajbORVdljPsvlCZFRUZHRU+NyUsaCc/l4y3ubgEHgE+3J+gyyjaCufoXRSCsAogjzAX6crLuQ3XTv5OAB4pB8stxorjXVrRwbro74RJvo6iagaGJ4d3+iMCy4p1xUBBRA1rU1Mvu3pxH7+rE2uDG3gfdX3ElYWWpPn0KZ6gQFQACLC4oC2vNjNt+cWd2gLVFn5z8aDs7taRj+L4ZYEO5nKjn5Tpg7wGjmXYCjvquy8n6mZtMUlITX1LV1n5aYgVDs/CmqOU03sTWtMjwh5n5Lspe/zd6vU3M+AKXczK+Kc4XqnERTd00WtMvbKS4t/oPFzqzNPoh6IGlYLlrH2wHYhM8TBANLsUuiSzhf2aEWBZgE3yQB4gvFiadphsNa6AnKSvssAJA6Yt8z4djCnTHXsnSkVCSXg31JwSnpVe3WVo2PMbjabbRazbbTHlnm19S5cyNUKAAQBCcyvnne5uT/Rz4+jEgXGMdHEa5MTdxo3vgFGPaUDo8IP3BeOFJqUFtUk+kz4WYOerD/jBXZLMHpK55GI4sHMEnn5jCVLZ+xQrE8ps6LIpjwPxBiihKY9z0EfWXkx7AvV7uhGERE9GPk5c0TbLrMcJzkgBKmrJpSQ3ydFcNoa+SXx0KKYKndNYJ6A5Bfrf34YfwX9AGD2en9W/w95AAAAAElFTkSuQmCC
bertrandom.SkyRoads|SkyRoads from its decompilation, on a RISC-V CPU in the FPGA|
bertrandom.Traders|Traders (1992, Linel) recompiled, on a RISC-V CPU in the FPGA|
boogermann.bankpanic|Bank Panic/Combat Hawk Compatible Gateware IP Core for FPGA|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
boogermann.congo|Congo Bongo|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
boogermann.digdug|Namco Dig Dug Compatible Gateware IP Core for FPGA|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
boogermann.galaga|Namco Galaga Compatible Gateware IP Core for FPGA|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
boogermann.gberet|Green Beret/Rush n' Attack Compatible Gateware IP Core for FPGA|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
boogermann.irem_m72|Irem M72 Compatible Gateware IP Core|
boogermann.msx|MSX is a standardized home computer architecture, announced by|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
boogermann.pooyan|Pooyan is a fixed shooter arcade game released by Konami in Japan|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
boogermann.supervision|Watara Supervision Compatible Gateware IP Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
boogermann.xevious|Xevious is a shoot 'em up video game franchise published by Bandai|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
budude2.GB|Game Boy|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAD4UlEQVR42jWTzW9UZRSHf+e8751757szbad0CjgqQVqxxo0mJKQhYUGQhS6IiS4kcWs0xpjoypULwsJ/gLhxYVy4NMSIsDC44EOjiKlCsECllJb57J25c9/7nuOC6Vmc1fM7yXlyDr13hRWjc6dOPjSZZ6u8MOZma3bfynSC3aJFKMG3uvW1NJcvsdgUAnHa+nJOJ4zQIVIoAPXRDPlJkgTZ3q/M7iAzC0pPuBiUNVi8iIiqd8S8uXEiAxkbUkqLwJkz219cJ2pkJgx9mA2NSd2gbLpfv+Tj7s79OwML+E6jcc0gio+tRKEqJ2Skd/tCWj379oMnsYg1ZhYUr/+4vQOe/zBnKNS0ELAtvbB0Q3qDoZjAEJlZUOfGzYQdf5LPiFe3xtsmVHWl5F+zP09QGGJATS5HhLkZR0ThfGUuxwD8szkFmC0z20SJoGx9LTMknd6o2nZ7KiAsKKkFhEH2bNKJ40H78XpYMOTLyzajTCKQ1FxAAMRlmT39VFj6+0cXA+jqgSPF0cXunmpWOUQyshoU6s9P29HEavPOX+OaDS4nL/62XrxboJ/fD/3y/rnZqbz1dqJeQ/duuGFa539au3qOO/VW79vNmaNLHlnmwBPI3NRR+96RIU5+sDKg1aV+7o36qV98mmYesAAgTI82Vzxsz7BPqiZq9cPUf8q/eoABcD4f5SyT5kvfxfPXNm4dpJkf/hlduHxrue4KRggc5elSFObL+bB0Pn/1PyP88nHnv78vJr+yONypHYG6/u02fQxQLspHnVfmvbO2E7EfzmWwacJrS+g82hr0rC2DBS7t9zerJHKrSWTXfAUEw+1voCYIymBAAGNNLSbm1K92O9cX7xkTEHhYKJVLATPbXQcYJo+nywfwQA7T4U7imzC9CAzGRAEAwBklifSQ90YqlAihvVcAAJkFIAxhpOY5T1tbwqjtH1erSgMPFu+yXMEKT7BEvdAlk0N8//XDAuBBcQc8t6/emrKcgpwK6VgM85sbgRu+NiWkiC4eXViYrhWRedpMScWLyN91JaLeYyruIQU0ufI5vBcVsK0QCAygcLXpoZUKc6YAsH5QEwBggFXE+7Ebu32xgAiQDCCAqtN+d3GedEa6tE0gS8z2qZemnzx5ZA0MgxTA8p+N9F6FQ3a9WkW13wRbJk2edOyTrJ9Kwj4gO9Tgma2eoWC6pCCjQ7e90+ve7Wf0GbxASdjElVMCBpjUQ+mPtvgdtRQEZEMwKUSCdivMjIrCE0iBpF/0laf3bxlQCLvuq6dvrjcUBAAKwiB1UwIWBswxQJRj/85xadyOiwRAwSwPl94argY5YQj9D2uA751RpIQ7AAAAAElFTkSuQmCC
budude2.GBC|Game Boy and Game Boy Color|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAD4UlEQVR42jWTzW9UZRSHf+e8751757szbad0CjgqQVqxxo0mJKQhYUGQhS6IiS4kcWs0xpjoypULwsJ/gLhxYVy4NMSIsDC44EOjiKlCsECllJb57J25c9/7nuOC6Vmc1fM7yXlyDr13hRWjc6dOPjSZZ6u8MOZma3bfynSC3aJFKMG3uvW1NJcvsdgUAnHa+nJOJ4zQIVIoAPXRDPlJkgTZ3q/M7iAzC0pPuBiUNVi8iIiqd8S8uXEiAxkbUkqLwJkz219cJ2pkJgx9mA2NSd2gbLpfv+Tj7s79OwML+E6jcc0gio+tRKEqJ2Skd/tCWj379oMnsYg1ZhYUr/+4vQOe/zBnKNS0ELAtvbB0Q3qDoZjAEJlZUOfGzYQdf5LPiFe3xtsmVHWl5F+zP09QGGJATS5HhLkZR0ThfGUuxwD8szkFmC0z20SJoGx9LTMknd6o2nZ7KiAsKKkFhEH2bNKJ40H78XpYMOTLyzajTCKQ1FxAAMRlmT39VFj6+0cXA+jqgSPF0cXunmpWOUQyshoU6s9P29HEavPOX+OaDS4nL/62XrxboJ/fD/3y/rnZqbz1dqJeQ/duuGFa539au3qOO/VW79vNmaNLHlnmwBPI3NRR+96RIU5+sDKg1aV+7o36qV98mmYesAAgTI82Vzxsz7BPqiZq9cPUf8q/eoABcD4f5SyT5kvfxfPXNm4dpJkf/hlduHxrue4KRggc5elSFObL+bB0Pn/1PyP88nHnv78vJr+yONypHYG6/u02fQxQLspHnVfmvbO2E7EfzmWwacJrS+g82hr0rC2DBS7t9zerJHKrSWTXfAUEw+1voCYIymBAAGNNLSbm1K92O9cX7xkTEHhYKJVLATPbXQcYJo+nywfwQA7T4U7imzC9CAzGRAEAwBklifSQ90YqlAihvVcAAJkFIAxhpOY5T1tbwqjtH1erSgMPFu+yXMEKT7BEvdAlk0N8//XDAuBBcQc8t6/emrKcgpwK6VgM85sbgRu+NiWkiC4eXViYrhWRedpMScWLyN91JaLeYyruIQU0ufI5vBcVsK0QCAygcLXpoZUKc6YAsH5QEwBggFXE+7Ebu32xgAiQDCCAqtN+d3GedEa6tE0gS8z2qZemnzx5ZA0MgxTA8p+N9F6FQ3a9WkW13wRbJk2edOyTrJ9Kwj4gO9Tgma2eoWC6pCCjQ7e90+ve7Wf0GbxASdjElVMCBpjUQ+mPtvgdtRQEZEMwKUSCdivMjIrCE0iBpF/0laf3bxlQCLvuq6dvrjcUBAAKwiB1UwIWBswxQJRj/85xadyOiwRAwSwPl94argY5YQj9D2uA751RpIQ7AAAAAElFTkSuQmCC
budude2.GBC_Analogizer|[Analogizer] Game Boy Color|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
budude2.GB_Analogizer|[Analogizer] Game Boy|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
budude2.Lynx|Atari Lynx|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAD4UlEQVR42jWTzW9UZRSHf+e8751757szbad0CjgqQVqxxo0mJKQhYUGQhS6IiS4kcWs0xpjoypULwsJ/gLhxYVy4NMSIsDC44EOjiKlCsECllJb57J25c9/7nuOC6Vmc1fM7yXlyDr13hRWjc6dOPjSZZ6u8MOZma3bfynSC3aJFKMG3uvW1NJcvsdgUAnHa+nJOJ4zQIVIoAPXRDPlJkgTZ3q/M7iAzC0pPuBiUNVi8iIiqd8S8uXEiAxkbUkqLwJkz219cJ2pkJgx9mA2NSd2gbLpfv+Tj7s79OwML+E6jcc0gio+tRKEqJ2Skd/tCWj379oMnsYg1ZhYUr/+4vQOe/zBnKNS0ELAtvbB0Q3qDoZjAEJlZUOfGzYQdf5LPiFe3xtsmVHWl5F+zP09QGGJATS5HhLkZR0ThfGUuxwD8szkFmC0z20SJoGx9LTMknd6o2nZ7KiAsKKkFhEH2bNKJ40H78XpYMOTLyzajTCKQ1FxAAMRlmT39VFj6+0cXA+jqgSPF0cXunmpWOUQyshoU6s9P29HEavPOX+OaDS4nL/62XrxboJ/fD/3y/rnZqbz1dqJeQ/duuGFa539au3qOO/VW79vNmaNLHlnmwBPI3NRR+96RIU5+sDKg1aV+7o36qV98mmYesAAgTI82Vzxsz7BPqiZq9cPUf8q/eoABcD4f5SyT5kvfxfPXNm4dpJkf/hlduHxrue4KRggc5elSFObL+bB0Pn/1PyP88nHnv78vJr+yONypHYG6/u02fQxQLspHnVfmvbO2E7EfzmWwacJrS+g82hr0rC2DBS7t9zerJHKrSWTXfAUEw+1voCYIymBAAGNNLSbm1K92O9cX7xkTEHhYKJVLATPbXQcYJo+nywfwQA7T4U7imzC9CAzGRAEAwBklifSQ90YqlAihvVcAAJkFIAxhpOY5T1tbwqjtH1erSgMPFu+yXMEKT7BEvdAlk0N8//XDAuBBcQc8t6/emrKcgpwK6VgM85sbgRu+NiWkiC4eXViYrhWRedpMScWLyN91JaLeYyruIQU0ufI5vBcVsK0QCAygcLXpoZUKc6YAsH5QEwBggFXE+7Ebu32xgAiQDCCAqtN+d3GedEa6tE0gS8z2qZemnzx5ZA0MgxTA8p+N9F6FQ3a9WkW13wRbJk2edOyTrJ9Kwj4gO9Tgma2eoWC6pCCjQ7e90+ve7Wf0GbxASdjElVMCBpjUQ+mPtvgdtRQEZEMwKUSCdivMjIrCE0iBpF/0laf3bxlQCLvuq6dvrjcUBAAKwiB1UwIWBswxQJRj/85xadyOiwRAwSwPl94argY5YQj9D2uA751RpIQ7AAAAAElFTkSuQmCC
budude2.Lynx_Analogizer|[Analogizer] Atari Lynx|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
cjchand.Mattel Football II|Mattel Electronic Football II (1978) for the Analogue Pocket.|
cjchand.Mattel Football|Mattel Electronic Football (1977) for the Analogue Pocket.|
coc.bublbobl|Bubble Bobble|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.captaven|DECO-32 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.cbuster|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.cninja|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.darkmist|The Lost Castle In Darkmist|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.darkseal|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.dblewing|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.demonwld|Demon's World - Toaplan V1|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.dietgo|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.edrandy|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.fshark|Toaplan Twin Cobra Hardware|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.gijoe|Konami Xexex Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.kikikai|KiKi KaiKai|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.lkage|The Legend of Kage|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.maniach|Mania Challenge|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.matmania|Mat Mania / Exciting Hour|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.mutantf|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.nitrobal|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.oscar|Psycho-Nics Oscar FPGA Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACQklEQVR42j2Ty5IbVwxDD3Bva8aPVOX/PzG7lD22R2oCWaiV/SmSeFAHPh69/bo92OL2J8fI616tPvb6PAHskk0EXcraYioEADIXpHUv9M179TyoZ51Vi3rBxvkj0cranIfEd5VUktonFJB3dXvUIvcVRIzZq3mtC7CqI4rdUfNjUoVdcU1C7qzv+oNzQpFXJNQPpDyhqch9U9ypWkmipTvXSdiV0CdyqBoVUYpvOl43RavMb9r3Fm3wU/leXl5P6NQ6nBMWLjy6qAp1pLkgLd63K84PSttvMRRN5nypU2Bac4gR6N/Jqdhl5hULIB7CFYi0dvVFzaz6UtemCBNKSulbOVRlxZdPetdUJGKqSjct92Mo01d2rD7xDS15OxCsVoH/Y/mY2rDuWuawnHu3lB355TgmKrk7ijAwdfyX08mrT9oFS9mSIuORUp2YlzrKlNDu08foPmpof07tuSChitpGPNoJtMoSifQXgG8lSLS9UaOqFEuW2wPAd7XdWO03TJ2npNCrFWA6ati789byVUFHWau6XgC8jmGf6pvyk1piMfYNROG8IGkhyfk0/dEo5e9HklTP3c46NLKKxhwmEfknlMHP8Hx+/urUM6yRHwoNrIDe3Wd4rk5BFJ2RSjdW7DdxczpP6BTul4KaAU7C7c2r/E6lq74mImd3szaU5lgVawU/1W0Oyoee/RlpVaLzyAq9fJpE26ge6ZEQ1nrAgPfXq3SLuvaOCD3WsKWOT5jRvD4YKCGOvA5pp82BGn49q/IfDWm1eY0ZwUQAAAAASUVORK5CYII=
coc.robocop2|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.rohga|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.snowbros|Toaplan Snow Bros. Hardware|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.supbtime|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.thndzone|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.tumblep|Tumble Pop FPGA Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.twincobr|Toaplan Twin Cobra Hardware|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.vaportra|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.wardner|Toaplan Twin Cobra Hardware|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.wizdfire|DECO-16 Platform|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
coc.zerowing|Zero Wing - Toaplan V1|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
danifunker.MacLC|Apple Macintosh LC. 68020, 512x384, 256 colours.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
danimanx.KillerInstinct|Killer Instinct / Killer Instinct 2 arcade (Midway KI hardware),|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADuElEQVR42lXUvY9UZRgF8PM873vnzucusLsssCu6S1QSoJCE+EGDoYCQWGligv+BnaWdhcY/BEPUwtiICYUWJmJijIixEsIGyA4zsx+zc2fuvXPv+z7HAiw49cmvOMVBnE3qvMjHTwfTfX5x6qvL1wcMfDEqMIIi6qjFrQsfXfrlm+jwYhSsAs2oCJik1/HJlZs/If5vAADoAaPz6mtR79+9hFtvfbbGFyiap4ntP2B0UpW2/rf8Wr1xMG+2BBow95v6TJKQJSuRiFVT1hlaydQnajHSYINjXUCch6bEMkEzE3HTs5cLl3qJFqCJZF0KRGHiLFiMwayal3h4YxzzorZoIdRJBgDwcMqEigiKBRBGiQYAImjuUwB4qKvVOYsGgojHr+a10AAhkDJbAKhCgyoshBCCsfPoy31nMQAi0KS3C7LwVplKYIyBpPdo71Y2r2MKkiaN/uFDJt7opLKOh81rC77svK6+pjcAMQ+iowUkHqRIu6OIhVLR2N57//hJAeX53kZXqDpCHYBZNGP019aHIPCsYyEYQ9+DJt4JqhKMUXDv6Wjafu4QAobhHz4KJXFgToZkAXb24uq4a4AARoowPvnR1yZJIlJWEnz/7uHYOXjQ37walUIaVTn84WcfgjoRy8yJ2uerJzJz4w+uCoUkaNDBvRWliZBFQSB0bhwfnr3w6ttXHqtZjISqhdX12kMosDL1Abl/59Tv38VPj2A0PmSAQCgSXrnjRbxWhTZY6T/rd8P527+xlfe2QQMAw8x84uFSCaKxln57IyRy7rWNCRrysGmJOp9u7530qbq2UwA2r4vTraVDnb/28rbFLmsHiOPwTJ6bNpyaV5nns8VmHerkzV10HZFOLYTot5Y1G5eqwtoUM9atinBxfJChQ3MyM6LeWd56vKcqFmMM01pQRAhd1VlEqx2tUc2i7Oj80fZ2Q0XIcnIAisCr8MNLQ7DTFNBmYac35faTroqI2MEUraPdRJyTr7+fZZGJHw7TOt89qv/eDkseiNZq1K7ZDdHNB42LzXpih4mum0ix1tu5lW4e9YShvVgmikYI06IxmiyvFebdRrPMdmP/zv57i+ohpFfrqXoJ6er8z1GbNp3ngyNSFjen+6fPp8GDURCTbk4vUZjTJktVaBZFP2z5c98OP156ueVhBmDB49nNNM7dP1IECZLOO2t7dqx7ZmONHpKUxeAEJUSKxNmDl3riRqO81cxObj7dqlZXEnqIsm47QyDI/P5gfK2HNMuquhzXx8qDlWkX/wHfIG82Ux1q9wAAAABJRU5ErkJggg==
danimanx.SpaceFish|Taito F3 System arcade multigame core (Darius Gaiden, Ray Force,|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAEZklEQVR42j2QS2xUVRyH/+d13zN3Hi2d0js2MEUZWmwBCTEFiRESXsGoSTUxYaeJiQv3row7d0ZjTHwtTMSVkQQhYDAIGkp5VcW2FOm0I6XTx7yn93nuOS6k7H/5vi8/9AtKyk9vfrNUQc2ys5wp7eCgPZ98/8KH5ipW0l1ZyzI0jMHXaN3nViiZTIYGBuR2lRtD/sJchUgAAAAKmtZ6YTj6t4u7QiQDiyOgpw8YZdQjV9H/G8AxomvZk5F0NV/KWKUCJNvPpMIWOXm8Aaq5WC7pS22zyUPEsRQEZGIidyC/V/4sHqMwlm3eHyk2pjqNKEgJkrQOlD55+NPZFbzRFBEcr2MmRRipTOfAJAqz13PVlhZt2ACHKsJMaRokSx+NP6hLCUAmd7daPSaJnzQxBAKzBA7W0Z3a1K7RAAF69pz93iw2B6LHTRS7mADnYeCJo47KQwQA88evffHyXJdMbeh86bPGlCZUse7N36pbACCc+5GVLJq1J2dKFQl/sS+GuVv3fK9neF+a486ARlcWu7ufXGAGhs6UkBjen+1IX56kENfvWnl366CxiDZIPFAF6UfJ5mjP6XCsWwER4jO/O8PLnTAXcS5AAmBf7Ugr44LppbftTVFd00CoUzMXchllKfS9SAIApbStcz9RvhsTu3W5WtimUBod0t+cb2TWXLLuJoQEyliqo6A4uBhGUSDk7JU9L9a9zTPTBzW5aTWmia6IS0pchdMocg5fcaUmkZ0dUaF6cawk03wybsTpdZVLGkYx5Yygw8+tnuclfmTEbQg/e/XOEeQslvpwwkhIQaUqfSKpCyq2b9ahJsKE8d3KVxXnbtp0FzBOOnFMAwVACMlZzAKJU9H9JOULez6b77zybQWiUj6IpaRmTL1139SCMPBUUbAmd/W2pq+iBfH0jTIWIuACEGWuwEQD6sWhqINm8bI+RwqrcPsMxgIUnSAEuOUHKBJrHW4ajmaPAHHPFZTQzuQ0IRAkezMGQhibiZD4n09A6EV+VCW6XR0/WMuGT30wQGjfUCqhYExNwZls+ziwW6U4rOVDP9c0Go4ybb81+1e20KtTislrOOKCFQcbqlJejnvtqvmoNnSvolpnmRn17ezqThgqnpG6lGwgMglrBaRSx15pDTKz2v5jMlVQFDtBMVBcoW6u5VrKarMBoJUTy53UBOm6dB2i2yc3KTqjCMjxa5KmIQiMmtb7du5UW9z2/AeHc4q1fYTOmHlbVxmlu22R8mKk1EYtSoG/3mbnm2mV7jdIPPb9TJEBAJB3JiqFFfXX35xra6UL5R+L7VMveVuOWv9M8/F8cWKzg1VGiTFVqPVPXBreugxii1zKf02axxbDRdGALR8XK8Y2rDJKeseoWR5/91VtcDBh3+8Znuq9ES5cH5o+8ehh7vJAvAOrjOLtmf5M4aNDP5y1v5R/LNnNHnu0caKQ33Fpq7/P2bXEkQTAO5OhlytdzrzRPDI75TwzHjh/x1BtuzK5uebqxRABwH+hOzecEyCo3gAAAABJRU5ErkJggg==
danimanx.TengaiPoketto|Psikyo 68k arcade core (Tengai, Strikers 1945, Gunbird, Samurai|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAEFElEQVR42oWUXUxbZRjHn/e855RyemhPT1sKZeWjwIBRlm18jIG6DwnTBSFLSHQh7sLdmE3nxVy8MsYLoxdGb5a4C+90WaLjQreYiGzYMEZgQFgA2YCW9YOWYim0h/acntOe1wtANqPuuXvy/J//89z8/lB8iWjkBUUZV7OIwP8XlaulNfQikRKG/9bsnKDYQBrlyL8Pd9ep/eYAUHtemrY7JApo6W01PiKOJ5PA7zpQCAgQiQbR8+fA0LDNRhAAPsJsPbzl7d72QmhqMKRPx70MPREpUoSatTIaAChZ0ooLM7ntN9T3vlJBzSXwatyhTzaILeABAkDVKLmIyGxfu6zD79bUGrxRroh1ukWfd7RyQUQE8E1xisuZeyhAGkpxR7P77L5xbGRZpkgN9vlHmEILIDp7tvTWCgUAQEHv6Sc2e1Iz0DSVl13jOxl7ecmg3UTw1wm2VQ+nEQIA6cdxbTkn60Ihg9+TMVtig1nnul4AXHiMz1Q06CGtafTG99eVVMXGh84W/Xy8JF/2GUp+nsT1gKsHmx2Cmc3XMyR64Xdr7jgba+orSv5mcNkY4hitb/fXMjQvfnlOcojr4Xvs8oJF8d84V9m6OT+yQDeYJrHVZHMtLjXQUy3sT86hzzS4WvurIWEWeLZtuv+B7JD7fbg3Jszw/EoDzc4cbZrT8fFrZ88boS0dRG3fWTovcrqnf7itKUUXHCsNrOA3KoNhl2GmqefO3bfW8ajvqufjkjP3vUuac/VpGUrKU3NrLL3/5qtb2aZ3DNk7bhOMqV3k81OWgfDMayavp5VRtySPr+B1OtUt2DOUy9Avls7pU/qT102Ll4rKPxVDomUzHTdFYukPXsIKUQaWl6bdA4+LJeO8C6Z07am6/GBBasubaRwJxBMNnxTgPkPJipQg9a5f/IgWIUClbPvC+beLtZxKm+2y0dLTCNgnlRoXI5lwect8aINWCX0wXVNvrqoGyA81o5fN7Mk8wAWz6ePxQDzyiHkFheQcJIQrJZzZmdRswx0HdSPZExwA/sIetlYEtbWVyQVncSwqyv4J9wFJJI5HZRXSba7ZRBCgiWwkzkdD4upWGsrLeUW2Vhw23VPLIphjYs5qPUEA6KFCkEplFQQUp1IczfCW2ffV0lWmq9nkEHbI2kGMZHAC4TQUcNKm8ORBULDUNdKI7PBxF0nYOqtQh6LuYkmTw1FjDSfT3HrEvccqAoALHR8FoMt66u3BqCJUlarD441nHh96BmgMAHLTm+bIfNWxanWtqGDxh2uTLb2iOZ/sYY3rhPXYkO1w46KFtNu839wYQ90XO6lNG/VsjJRZdRj4waVvLx+4/3ecKeHnQgwnGV7Iu3Keb+zYjLVqCAEAQWidw/+MITRNstnnQjEmPtv9BX3zEXvKcGmiAAAAAElFTkSuQmCC
danmorelle.Astrocade|Bally Astrocade. Port of the MiSTer Astrocade core.|
danmorelle.Atari5200|Atari 5200 SuperSystem. Port of the MiSTer Atari 5200 core.|
danmorelle.VC4000|Interton VC 4000 and compatible consoles. Port of the MiSTer VC4000|
dave18.ZXSpectrum|Port of MiSTer ZX Spectrum Core|
dave18.memtest|Port of MiSTer SDRAM Memory Tester|
defgenx.AtariST|Atari ST/STE/Mega STE, port of the MiSTery core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
defgenx.C64|Commodore 64, port of the C64_MiSTer core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
defgenx.Saturn|Sega Saturn, port of the Saturn_MiSTer core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAFElEQVR42mNgGAWjYBSMglFALAAABTQAARv3gGQAAAAASUVORK5CYII=
defgenx.VIC20|Commodore VIC-20, port of the VIC20_MiSTer core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
desaster.PCXT|IBM PC/XT for Analogue Pocket|
desaster.Vector06C|Vector-06C for Analogue Pocket|
drizzt.GG|Sega Game Gear|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAM0lEQVR42mP8z0AYMDEMUUUsDAwMDIx4FPynv5sY4SHOCHMBBmfohvioolFFyGl8OPoOABsvBkVKu4eFAAAAAElFTkSuQmCC
drizzt.MegaDrive|Sega Mega Drive / Genesis (Nuked-MD)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAM0lEQVR42mP8z0AYMDEMUUUsDAwMDIx4FPynv5sY4SHOCHMBBmfohvioolFFyGl8OPoOABsvBkVKu4eFAAAAAElFTkSuQmCC
drizzt.SG-1000|Sega SG-1000|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAM0lEQVR42mP8z0AYMDEMUUUsDAwMDIx4FPynv5sY4SHOCHMBBmfohvioolFFyGl8OPoOABsvBkVKu4eFAAAAAElFTkSuQmCC
drizzt.SMS|Sega Master System|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAM0lEQVR42mP8z0AYMDEMUUUsDAwMDIx4FPynv5sY4SHOCHMBBmfohvioolFFyGl8OPoOABsvBkVKu4eFAAAAAElFTkSuQmCC
ericlewis.Asteroids|Atari's Asteroids released in 1979.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
ericlewis.Dominos|Atari's 1977 Dominos.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
ericlewis.DonkeyKong|Nintendo's Donkey Kong released in 1981.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
ericlewis.Genesis|Sega Genesis, known as the Mega Drive outside North America, is|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
ericlewis.Genesis_Analogizer|[Analogizer] Sega Genesis Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
ericlewis.LunarLander|Atari's 1979 Lunar Lander.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
ericlewis.QBert|Q*Bert arcade core for Analogue Pocket ported from MiSTer - originally|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
ericlewis.RadarScope|Nintendo's Radar Scope released in 1980.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
ericlewis.SpaceRace|Race in space!|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
ericlewis.SuperBreakout|Atari's Super Breakout released in 1978.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
fbmrqs.PocketDreamConsole|Pocket Dream Console FPGA core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAQ0lEQVR42mP8z0AYMDEMUUUsDAwMDIx4FPwnwSRGBkhYMcJ1IlgQ2SEbTsNbEQtyfMNiEcEaDScoYPxPrdzCOKxLFQARsQ1Hful0+gAAAABJRU5ErkJggg==
finn2k1.MCatAdv|Magical Cat Adventure / Catt (Wintechno LINDA). Three ROM sets;|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAc0lEQVR42s2UUQrAMAhDk9H7Xzn7cmzqajdot36IQnhGkVKo34alomYJAQBKq2ckQAYIxVfTnafqiHirnuNJ1keu4ZVE+mTqnhSSICIAKdlp82gGzlvjiqDYDiqvID+DxZdJOUs6Yo9EVtMp3QJ/+PUMiXZ6OxVcPtj/OwAAAABJRU5ErkJggg==
finn2k1.RallyBike|Toaplan Rally Bike (TP-012) arcade core ported from MiSTer.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADlklEQVR42o1UTUycVRQ9733vm29+mB8GyAwtM6glpElbqI3VmDQp1SK1Cxc2/tRANF3YxO7qxtRY/xY2LnTjpomYWJpgDCGpaKWKoVBTiTVBi2GkGDEQlKkNDMP8f/PecQFd1FDTs7y5Offcm3uOiAKSZSOwGSgdYQAFyIKVtLlpk3AXtN9AQeZ2dWX0XZisyKWpGqNkYecTfUsADCwCAAVAQUgaCcS7Oe1XtA71pcNG0EHWoZESoAAto+loyvT5nhnKciKzFKyK7LNvvXo8H/ukMXcynmk5kTdvRvcdy6IaXMokypK2BoHqlhtfPS4fubWvtNVLX1zlxl976qJNENqmBAUAyHzbqY8qB6cPhNey2s2vWQNy6mcfAQhCbeyh6/sDXdJXsDtV55Zg8jAv/X1T3b6L5YkmJx1CmH+u1noHh+a8fzTFbhTvUym1uKwAUdkzv7LBRO9ly9svPLHUFC4I34/aCo1a3ttMCpCWJcCAYUii6vEJ0vgktH9dqyUBBVEsGA3p8WrmXJ+9VvXZZLaKYMkVhCwXBZRwt3c5GqX5+WBld8PM4kPR6bQ3u7dWje5s1IQotv4gEE6skCSXj/s9Q3wFo3zRUT0VviM+J0nSTYQURDE0+Jtn25EPx2fKxkXJiPKRj+1TZ6y8+eaan5VWX0YBkGdHgOu7YikpBYS89fA5z7vvNaaN/OxTAEf9RgECHdLX+sBEShGAxKMv+HtPxzQsdMmgKbdNCoSTaZJk9ahyBvgyvqUmr8cjMdm3rmlha0QBBgMpVf98b/5LC0IA8oM9HadPNAqNc8N1prg7uIpw8i8+iTq8wX4M8hgu8iz2F9xDNnp5EgBeag8ogLrp6cZqF/xNPl3f5NU/tSyMHn7/mYLSO7r93y/XGSCcyJDMk7qn/SrPtE/y7b0dXSv8bsfXrKxRl1dbgop2yoSW7dLvs2PzI9Urv4ysjV+LZF5/rlS5OaZUubZiWRCBlgcHO77wo/BYZhauYxe1V1Hmqe/ffiGAfOevB6dmJVhTDLdptjT/aTs1ynhrLEPtD4QXA21Vsy25GjJQAHF5f7NuGHM9BgAJAAbCGjvQrBvGy+v/RCs3lJQTrucOF1PlhpJywtgEFAAqPUfH8x+nU3GOjl0EoCAIwtkYc0fXepUCSrgWBDbPCwICliuUsxCJp0MGm0Nm45EFRwk93H1+CXdDvHtYCxG9h+gRUciClfj/EBP3Eof/Auhcyup6qLa5AAAAAElFTkSuQmCC
finn2k1.SEGASYS1|Sega System 1/2 arcade core ported from MiSTer (blackwine System|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAC+ElEQVR42o2UT0yURxjGn3dmPld295vdJU1AEykQ0XQpphBMaogxXsSGHuDQpEZQEw4c2kZtrdFTa4wKJSGBmBjTSwFjY01PNEqTxtDWP1FjazTBGOgFigG0lH+77PLtzOuBXVhlMc7pzcxvnnnfd2Ye0oDgpCXkGix8ZAEFiLgscjgnRN6o8VsoiPmKvdNmDSUZ7n8ctErE36/tGcdao7CJB/2K5Uc9EyELEkyWCDCCmCwLsgyIid4DT1kli6bHdQrkJUTKXfBAOraoTEAkFoIEWHd8etOIYseAARP4/L2/vm+q4Nh3W5uDt68mog1dCclgGIcFmADI+foPW8tLa0YvXQud+fv8zuJkffOOuAAAYoil/GzewNzXd/5JRuuLy2d+UFemijYe/ljZdPYq05FAhzg9G39yb6ogiJKj7YltL6rKhvxLWFpJLFSeKzbzga3le4YnOzGT+uRy352Di/SKktE/vvjg4oBXIuKpEw2bzw7SjbmxiqBJn+OLtsiw1loLyJADwHUB5QodCUitdVi2RH1qubeawBrMhiJgG7ZGua8nDli5mDRyvQM2AC0YH5YvfQWi/wsr3ZnhyRADMrkhPJIQmaWVIH7s/p/Xbt37IibgxPJ+fbBlBcooyenGdgyPRN/tmvwp8l9B9+aV7VlK2GculNVVP8Fn5B26W2uy38tyTiS5pOzZ2KeVYwHuiHTXvcM5lOzPau/Dvja3+zchfz/wlZOtlIFMqKd1zr/7+M0/ypKisTdCuSAY7+T2I1f/xc6L1jpBi1yQ9e9qfN7ZWNWeqtmSIINcEKXy+3v3wXn+ixA++/pvSFfH64du1H4TeLTxmBgaymMg5XGOFqgv+0rbAMweiWkLyofiVZDNG961vzoyO3hl0DUkYqfWPVu3+oKtf6qNpGGfNmAZ+xaBbIjSsXXymYmsAQDKh0nPM0GRJ7HUOU5lFZSJCdIj5RsNF05ou4YViNnC8KhPkbne1Psmw7huiPRbWA9piLjc9GYTo7exw5duyzmlW42OYgAAAABJRU5ErkJggg==
finn2k1.SEGASYSC|Sega System C / C2 arcade (Genesis-derived). Early playable build.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADNUlEQVR42o1UXWhcRRg939y52Z+7e3N3LU2wpEnThrRrUtsiWKtSMfhDKaQoFYWoEF8qebCCiEWfxFaqokLxQUxQSUIVf160NIFiiW21pbaxCg3aFjGLkkgI27ubu3f33pnPh+wu7tqUzuPM4cw5Z7455ACCS5pwo8UiQhqQgPCMtSbfEERBVsU1JESh95GcWoHJcCZ/TWgpvJ6HR+ew0mod4Mtxycajo/PNGiSYNBGgBDFpFqQZEPNjT//GsrQ2N2eHoMAXYbIYgOylslSW8IsJAnRyLtc2K9lUYEBZQ5suDg/08tLb3YOJH770M3uO+AaDoUwWYAJguP3bD9/ReW92/HjzG9Mf3N9R7B/c7gkAIIZY1qetqfxLP14rZfrbM9c/lp8vdty+f7fUFfWymoj1nnjd9WbOL7YkRMf+d/zeha1dV+LLsAqTKG451K4KVnfmoav/vA833Hv027PPlKmOSdmfLWz9cCpYJ7zwwJ4Nb16mk9f/6kmoyjWx9feNJDWAQmgmvDJgw+Wm2FLCKPsWIPLPnb4ma9naxGyTZkVpMDtayWSjcEALlPJoihErGGGRIkLhfyDDC7vWYPZq3NS0uLoznPUSVSZRw+Q7vzg/OXluxCoL/8C5ixe+eyBvVA9jPfvMtOOkY5m/denUtNYnksbzWv/p6nwmnnLS5r6emKiN1+HW33f03T2EB59SL2O4a+estcsz6jQJb1MfH7ywujy8qnzJPrL+I2P6SptoEE6ljdHStBVS8qCOxt5FSvduo7NNuh6kHV4qgplTUoW3STc9kho/46g6d0xlikYAkFpwCbmWY3d9/4LVEAGbf3C8w4vIwqfj9wTFNce3TDwe1r5QdZ7iP8/gRWtu4bHdT2wr2F91H92VC3xqSNwovPZ13+ljLU/SL5/g1Tv99gkTY6PNqg6kmr959tDmzcBPg+7GIUR3ALgUinoQlDM+tXNdMHMyiNNbTApaTEVV4wOr1OIYw0hGdfaV5Z1orJYTVT0oM01grWGuqrjRy+lAUmCg4oIr7Bz+pzJgBCQjWad13tYrVIFwW51sRJKaGBi7WWFMKCLnFqqHHAjPaLt5idGt1OG/QfdqgqIf26sAAAAASUVORK5CYII=
florianalber.GBAPlus|GBA Plus: K3V GBA fork with rewind and 2x fast forward|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAb0lEQVR42t2SwQ6AIAxDX4n//8v1YDAj7ODmxbgDMNI061r4XgkcGqeQ8YTpiI0neeiAIpNuHm8TjoY6En0P1W0gab3r6q7NaHm7uScwRomD40UKtPzWvZuK4tmbKfevk0zSFNBMQRukfCLVmf5dJxA1Gzx96U1dAAAAAElFTkSuQmCC
frazilpop.Cave 68000|Eight Cave 68000 arcade games, DonPachi to Guwange|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAf0lEQVR42s1TWw7AIAizhvtfufvZIuMRGcmW+SOYUqAIOPZnFjBDtANlM2FCFgDqV47QkyQDNdVcoaZPBfOF87oeSjBtDledByEQo6N4nKxTOOCtHhNXd8yZTpQdkRgxgb2YBZ0ijboDfhskybLcPxBTECNQthH/lKAEAj9NdwCwyBtQDU3lfwAAAABJRU5ErkJggg==
frazilpop.Genesis|Sega Genesis / Mega Drive core with save states|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAf0lEQVR42s1TWw7AIAizhvtfufvZIuMRGcmW+SOYUqAIOPZnFjBDtANlM2FCFgDqV47QkyQDNdVcoaZPBfOF87oeSjBtDledByEQo6N4nKxTOOCtHhNXd8yZTpQdkRgxgb2YBZ0ijboDfhskybLcPxBTECNQthH/lKAEAj9NdwCwyBtQDU3lfwAAAABJRU5ErkJggg==
frazilpop.Great 1000 Miles Rally|Great 1000 Miles Rally and Mille Miglia 2 (Kaneko gtmr board)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAf0lEQVR42s1TWw7AIAizhvtfufvZIuMRGcmW+SOYUqAIOPZnFjBDtANlM2FCFgDqV47QkyQDNdVcoaZPBfOF87oeSjBtDledByEQo6N4nKxTOOCtHhNXd8yZTpQdkRgxgb2YBZ0ijboDfhskybLcPxBTECNQthH/lKAEAj9NdwCwyBtQDU3lfwAAAABJRU5ErkJggg==
frazilpop.PCEngineCD|PC Engine CD for the Analogue Pocket with save states|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAf0lEQVR42s1TWw7AIAizhvtfufvZIuMRGcmW+SOYUqAIOPZnFjBDtANlM2FCFgDqV47QkyQDNdVcoaZPBfOF87oeSjBtDledByEQo6N4nKxTOOCtHhNXd8yZTpQdkRgxgb2YBZ0ijboDfhskybLcPxBTECNQthH/lKAEAj9NdwCwyBtQDU3lfwAAAABJRU5ErkJggg==
frazilpop.Snow Board Championship|Gaelco's Snow Board Championship|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAf0lEQVR42s1TWw7AIAizhvtfufvZIuMRGcmW+SOYUqAIOPZnFjBDtANlM2FCFgDqV47QkyQDNdVcoaZPBfOF87oeSjBtDledByEQo6N4nKxTOOCtHhNXd8yZTpQdkRgxgb2YBZ0ijboDfhskybLcPxBTECNQthH/lKAEAj9NdwCwyBtQDU3lfwAAAABJRU5ErkJggg==
frazilpop.Toaplan V2|Toaplan Version 2 arcade board – Batsugun, Dogyuun and more.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAf0lEQVR42s1TWw7AIAizhvtfufvZIuMRGcmW+SOYUqAIOPZnFjBDtANlM2FCFgDqV47QkyQDNdVcoaZPBfOF87oeSjBtDledByEQo6N4nKxTOOCtHhNXd8yZTpQdkRgxgb2YBZ0ijboDfhskybLcPxBTECNQthH/lKAEAj9NdwCwyBtQDU3lfwAAAABJRU5ErkJggg==
frazilpop.World Rally 2|Gaelco's World Rally 2|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAf0lEQVR42s1TWw7AIAizhvtfufvZIuMRGcmW+SOYUqAIOPZnFjBDtANlM2FCFgDqV47QkyQDNdVcoaZPBfOF87oeSjBtDledByEQo6N4nKxTOOCtHhNXd8yZTpQdkRgxgb2YBZ0ijboDfhskybLcPxBTECNQthH/lKAEAj9NdwCwyBtQDU3lfwAAAABJRU5ErkJggg==
frazilpop.World Rally|Gaelco's World Rally Championship|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAf0lEQVR42s1TWw7AIAizhvtfufvZIuMRGcmW+SOYUqAIOPZnFjBDtANlM2FCFgDqV47QkyQDNdVcoaZPBfOF87oeSjBtDledByEQo6N4nKxTOOCtHhNXd8yZTpQdkRgxgb2YBZ0ijboDfhskybLcPxBTECNQthH/lKAEAj9NdwCwyBtQDU3lfwAAAABJRU5ErkJggg==
frazilpop.X68000|Sharp X68000 core for the Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAf0lEQVR42s1TWw7AIAizhvtfufvZIuMRGcmW+SOYUqAIOPZnFjBDtANlM2FCFgDqV47QkyQDNdVcoaZPBfOF87oeSjBtDledByEQo6N4nKxTOOCtHhNXd8yZTpQdkRgxgb2YBZ0ijboDfhskybLcPxBTECNQthH/lKAEAj9NdwCwyBtQDU3lfwAAAABJRU5ErkJggg==
fugudaro.BrickBoy|Game Boy (BrickBoy DMG)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADH0lEQVR42q1Ub2jVVRh+zjm/3+5d264fzHJaGQPND3fejTGCdSP1g4pgY4xlKGUQJEXswyKSanCFsg9iMrAWMRJDgzTGpkkDaVomWq3o5p/YhnNITHPZXZnb7u93zvv04d673RtJfej59h6e933ec87zvor4d2j8XySvNLQAAKNKT9V8Tw6qUFhKJeYqiXgAjswACo8vAGyxBufw7aH6utxZTe0rYyxCnuTchScAIFpe5pfdgwgWvnQ7K6UkyzSgjAEAxPbrnqXAQdoCyaQAOLP7GShRUrc9Ofqnlkt6OFg5lqn3inoSN3kXoJQX7ft+7I38vRYuACkkRQiSwsTKpgYA9xFLstBm2W4FoDx5nWJJOpBkpuLs9C/LPFXtBtMjngZ8QCkfQ2GW7sdxKjIbfXni2klwxSgSz0r3sKJxuVduO4zebypuNXuio3ZoZu3isgPRj05MtQNb+6YH0+2exdMY/jATe73y+l7w58H25vIrJD4nOXJ+hNDbqGEGyH2IcdUa16H3vz97NPHZ9sZkb9KGdnl8+exx70CLXnuqqjVc4ZsXmt7WyhttjcSvPnbpRrQl97NZf2PPd12ov3/NJ/4tOzWwvnux70ViqYFj7nlAlBKIt3pD51Mt5kTm3i0hI4yU/RqFaO9mOrnOuNBqBa0VHn3IzET2bDxzZt0HanJR5btLuNM3jU/Gb6yOaKNhdcfFR+yGWuWLjA/1N7YOTd6M1yQeXroXqa7Td/fTkgzY3MEgdNNTJPlbQ0UsE+/7esv4vncgX3b/tMOFc94JuKOWoZAM5OCDAS+mzhMkf9jFeZJl705avneNlOpjDEiGoA0upy7MCksgjWlm2bWKzoVCkFlua+LteUJeOwiPtx21knems6defI2utJQNLWveypsTJC3Pbu4JbDFNQvLN52ZDmfd4lqdBUqTQmZBf7apmIUYub/Jw3RejJIMgCIIg5MS5RYk/QlcyLUK3p2rTxNWC2kRn1aEi8fyYU4Gftun6BtEQ/fvHna8qUepvY67ovPWXTX+/cdDywJVK5cw/Loz/tnoIkVymgbrD6rkz/gJrY2Z5dRbIxgAAAABJRU5ErkJggg==
groucho.ColorTVGame|Nintendo Color TV-Game 6, 15, Racing 112 and Block Kuzushi, based|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
groucho.GB|Game Boy|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
groucho.GBC|Game Boy Color|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
groucho.NES|NES/FDS with MiSTer mappers, composite blend and save states|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
interface2037.AmbientPocket|Generative ambient music: DRIFT, TIDES, HUSH and MOTHER.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAA0UlEQVR42q1U0Q7EIAgrF392fBD73O7hUFHnxiW3F5OllpaCQiS+BIjlHSYoAOSt1CcjKQUqzukleQLAUQX4b6GwaeIJNYUB0K5JCHZ3NAAGAPY9XDi7JvLs16HGwSEDjzPB0LgINk22mtJZEyuqH16QYJlum05EoZmUp/DLDcVClYrF3XE3JdHdbK42fu54ZlR07aYdI0i4k/Sru1x2j1MQQLTovc3T0AKRw2LQsixCs6jOozfbUi0TsLAt4/hy/1B0TbIPGP9ecyZAksguUe4CgaJq+5kIabcAAAAASUVORK5CYII=
interface2037.PocketIR|PocketIR: universal TV/AV IR remote using the Pocket IR LED.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAkElEQVR42s2T2wnDMAxFT0oGyCL+7waa2Rv4v4tohH60gVi9TkQINAIjP46ki7DgfjZ9fZGvrx5qEnp2J81016WN1LQC8MgIPwG5J6AFT5TTVNQkqQg5yyEkGWbBOPTsHBQRgWs7vi1XwbZLZjID7OPNxpnCRmlaww2oNmhBxai/if77M/dtf6RSw5ka8zvaG1kHH9VCGN5sAAAAAElFTkSuQmCC
jakesjews.GameCom|Tiger Game.com. MiSTer core by Kitrinx; Pocket port.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAATklEQVR42u2SwQoAIAhDt+j/f9kuChGCQqNT7zjGHCrwkUEAsMIwmklWWnpJdhZ0dr2V5CYyGcLQ+53oLa46zciwZD+hP96T8Hayf/oIWbQvDyJeI1c7AAAAAElFTkSuQmCC
janisc.NGPC|Neo Geo Pocket and Neo Geo Pocket Color. SNK's 1998-1999 handhelds.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABeElEQVR42q2TL0/DQBiHH8oMuEtOjYQuQ+4kExMncJM4sgRPM77DBAaHXPoN9hVOgahYlhnEWZKWhKklRZHgEF27619FzeUuT59739/bwn89J+7m4rB+VaCey4zwIalTvTKzBmBUoVxTzkyqLs/drPt9YEKya69pEbAAeKp255huCAHfh107BCwgqTMlKAwhi6AjpyAIBzEEEN61mvzwmcH7AMIOUwJMH0huu2Z3HximYIjfOhJnChioMJUIjAGIO7qTmYmYX7kvQacFcq5fv6/BxBhx5v00maTGauNo9/WapMYqGG4AIwAhZUPhVhHNYbMZAgqlhaxcJyGNgBWw1IAAZdmXTdpqzRxgdtBilZYNOY1XMFsS2ZzLKTfxS64ATRRlTMtYYAzoYieysrzmf9amTbNLG9GGwj/hsdHrld85VhM5h142lKyXlw/3Hgtksfdc0XaWMymgivPsOnXsH6xNUyHqn4pV0fFIVRMom7bj7SGlwiQk8AexhWidfi69UgAAAABJRU5ErkJggg==
jeremy.MegaCD|Sega CD / Mega CD, the CD-ROM add-on for the Sega Genesis / Mega|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
jotego.jt1942|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jt1943|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jt88game|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtajax|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtaliens|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtarblst|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtbiocom|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtblkout|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtbtiger|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtbubl|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtcal50|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtcastle|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtcircus|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtcommnd|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtcomsc|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtcontra|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtcop|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtcps1|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtcps15|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtcps2|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtdd|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtdd2|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtddrbl|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtexed|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtflane|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtflstory|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtfround|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtgae1|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtgaiden|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtgals|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtgng|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtgrad3|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtgunsmk|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtharier|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtkarnov|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtkchamp|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtkicker|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtkiwi|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtktiger|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtkunio|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtlabrun|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtmeikyu|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtmidres|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtmikie|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtmx5k|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtmzone|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtngp|Handheld|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtngpc|Handheld|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtninja|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtoutrun|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtpaclan|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtpang|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtparoda|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtpinpon|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtpktgal|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtpole|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtprmr|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtrastan|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtriders|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtroadf|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtroc|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtroller|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtrumble|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtrungun|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jts16|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jts16b|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jts18|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtsarms|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtsbaskt|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtsectnz|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtsf|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtshanon|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtshouse|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtsimson|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtskykid|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtslyspy|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtsuratk|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jttaitox|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtthundr|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jttmnt|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jttoki|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jttora|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jttrack|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jttrojan|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jttwin16|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtvigil|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtvlfied|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtwardnr|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtwc|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtwwfss|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtxmen|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
jotego.jtyiear|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAB0UlEQVR42u2Tv2tTURTHP+f9yHsJCpKC1J+obdOlUawWSsWhokVQBysu4uomOkj/BAcHRwcHoYuLRXQRN9uCQjBUbdTW0CqIghgxaCmJL3n3HhebvAhFcO6ZLofPufec8/1eUf4dDhvQf0BD6XRmmL8XLB2JKGslmu7e63dCXvtYeZ6ZtkK6GB30pVXmjXXcdPkOiIoTGSfVzu5Z7OhpBlAwXuC3mXhiPgmVPyACKiLy5zURJ975OdnTvUgDAYkUJFAhjkU5EsRJ6NSB4NZjz+m7XakF0dUfYq5cWJJmz5ueJDSYnysrjUtbV7OZ5e8ujYvNba7UGFyDVABv81KI6VsY7uIJDvlvK2dRPQZ4kw9dTd8FkNlQpd/SBY98Nac1uzaVd3MZRn66m4Ap0FEyUH2hmP3sbmlXgThXXAVuFJTmWGoXPIuALbqvJYsFb7KQ1+B1CdztA3NHYRY4bqWljdf7CqG04Crg1AtPAx9mwIymgrZVJlRVA0dBpPZy5d1J+PgWifu1tw2NX2s2rLHWml9DX7yp8yHcx1gNtTthleuHHoQNVT83sqNUHO8Fvh7O1U8EdUmarl6uVlPWTcmn8FwIYN4vmnD+zMA6ztz4wevFb34YrZx9Mh3xAAAAAElFTkSuQmCC
kroy.CartTools|Cartridge Tools|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAFD0lEQVR42gXBeUxbdRwA8O87ere0fZReFApUrkG5wQ02xuSaDLbEORazZYvI5pLpMmOyxJjM4w+NiU6JGucfLlOjmTjnDgVxTIdsMJyMwTZaYC2UHrSU0pYe9L3X/p6fDwYAABiR5PUcqwZwvXVWtzHfGFwUOAuXsvvsUVRVXJSDAQAQKcjelq9WaRHjv3vXo2g/Y8TviUPa2bHtZTpBCGEAGIagtz4wcZnEWAkkUgDKQ9a+AteyNkBRGRx7wQJAAuyxchMj78pxHBMrxXK+gARcdf2v8FD0H6+b47hHGIC6Z/+s7+I8zgCGZUjtSjVaUKt5Tw+dFA3b9ChhYBCBH7li6h+46EUpCmOliYR000ck1bxw5q3Mhqsd+hV3s3qC+O6sVJKzSzCNCCKBICnkq2CTALSSoB+8FssNZ/qax8J4ZRIisS8/YxAuUuCcIgsVCiR0cBVHGFxGAckcCs4fIyUPFzbikzgHHJ3gWG5OuS4V6IPsCsEin3YoPZp27dkIuXFt4qaURgBsCABCVBa33HR60P5bhIxj+yKOGEHiT/CC3JavRCwGAICBBJjVhKgp91Sb4qU02PYEX9GuU540Unh01WcKIg4A55S5U+GOlz+maH0nW6d19/s5iev0+N47GOeYtb69SSYBAEyBEHy9Uey7VQqquWQqUfPUIuyoTCKiS5JRsRNFwiArJRzYq1vod7jugqq1MWusXd2yg0yNlkhjZBkvsWiUBDGyuGlwtcxq2Ppvw4d7HM+JyUG/26k3NOyPW2k8CMLwWnkIYxvSUa+M276lax978OR5Nl7o4j+0Tn3fpOwKEPK6WVbe2TLC775Sr91dVDY6RDCmSk10pmjCElzctByjnALC3WjMd2my13iPnMvT//mNGQXk+dwDz5go2802NlDdnmWwKYhhhR5S3lhB+M4r7K6Fu6768gr5+uQPP9sG9K1ikSxzKTRVS5y36xPrFnzGzjGboxmt3Z30mM3qzWvrGStfc0scmmQBpsA4h48KDS8lA0GlY1/7pGk3wHCORmYX3c6bc9Ellsflx9WkNxhl/3DpTpwpzH+9THU5DY2MpG/kZ4oH8+iVeO9Z3VZEIOK45MafRbsjBqqG1xT7wO//1SisiUy7xPeBHdbd29nJ59VhGPPm8gtdV6UV+SOEZ7xR/Plhs2H1gXbOrwZjn/9E9gXsSImAaBr6hB+pr3KpSf65wvKZymJYsg1e75DkJOwD3zYyib5TwgChkrV7iijkU6T338o3ePLHyVy+vNRMcLFvOp6fFWYQxxUaImwuKfKl41ILzR3gS+XqS9ssyBzwySF+/41YJbG8xcQAZjwc0kW0TNBnThNMVxVaJH8bO7x0ODf+O7VTHflUrj+qAwzvjy6FgJPhvBSsRfc+KkNyESZ+kLIE3jdY7wfiWFipINNn3pu9TZtRzNOmXJxwVqFIwDz80wrT06qJTaWa6fLYtIv4hb+RWRRNU2qjftJkpuyqVGBgWjOrPCUrvOHpRO50Kq+UFCmkOmiN6gJqYQXQZNuPxGNjL59ZiFQnlnbwHprkUeck2cK9eAmk95zKhjkOCcTJraN1Mp9Yd8QTeRJSrpK1mCDsJ5Nw3Y95iCwdEGsZsfD8XoXro4O1jEeuW8LHxU6bSDxVS2Akw1UbjE41yBxRp4FiVzbPceJ5W3exyNZIg4bxOqQ4x8HtLDEfbcL6DFmjlnlVm3nXvmh2Czjke7pKQWatSfA/pEVmFgVMBmIAAAAASUVORK5CYII=
littleinstinct.KillerInstinct|Killer Instinct / Killer Instinct 2 arcade (Midway KI hardware),|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADuElEQVR42lXUvY9UZRgF8PM873vnzucusLsssCu6S1QSoJCE+EGDoYCQWGligv+BnaWdhcY/BEPUwtiICYUWJmJijIixEsIGyA4zsx+zc2fuvXPv+z7HAiw49cmvOMVBnE3qvMjHTwfTfX5x6qvL1wcMfDEqMIIi6qjFrQsfXfrlm+jwYhSsAs2oCJik1/HJlZs/If5vAADoAaPz6mtR79+9hFtvfbbGFyiap4ntP2B0UpW2/rf8Wr1xMG+2BBow95v6TJKQJSuRiFVT1hlaydQnajHSYINjXUCch6bEMkEzE3HTs5cLl3qJFqCJZF0KRGHiLFiMwayal3h4YxzzorZoIdRJBgDwcMqEigiKBRBGiQYAImjuUwB4qKvVOYsGgojHr+a10AAhkDJbAKhCgyoshBCCsfPoy31nMQAi0KS3C7LwVplKYIyBpPdo71Y2r2MKkiaN/uFDJt7opLKOh81rC77svK6+pjcAMQ+iowUkHqRIu6OIhVLR2N57//hJAeX53kZXqDpCHYBZNGP019aHIPCsYyEYQ9+DJt4JqhKMUXDv6Wjafu4QAobhHz4KJXFgToZkAXb24uq4a4AARoowPvnR1yZJIlJWEnz/7uHYOXjQ37walUIaVTn84WcfgjoRy8yJ2uerJzJz4w+uCoUkaNDBvRWliZBFQSB0bhwfnr3w6ttXHqtZjISqhdX12kMosDL1Abl/59Tv38VPj2A0PmSAQCgSXrnjRbxWhTZY6T/rd8P527+xlfe2QQMAw8x84uFSCaKxln57IyRy7rWNCRrysGmJOp9u7530qbq2UwA2r4vTraVDnb/28rbFLmsHiOPwTJ6bNpyaV5nns8VmHerkzV10HZFOLYTot5Y1G5eqwtoUM9atinBxfJChQ3MyM6LeWd56vKcqFmMM01pQRAhd1VlEqx2tUc2i7Oj80fZ2Q0XIcnIAisCr8MNLQ7DTFNBmYac35faTroqI2MEUraPdRJyTr7+fZZGJHw7TOt89qv/eDkseiNZq1K7ZDdHNB42LzXpih4mum0ix1tu5lW4e9YShvVgmikYI06IxmiyvFebdRrPMdmP/zv57i+ohpFfrqXoJ6er8z1GbNp3ngyNSFjen+6fPp8GDURCTbk4vUZjTJktVaBZFP2z5c98OP156ueVhBmDB49nNNM7dP1IECZLOO2t7dqx7ZmONHpKUxeAEJUSKxNmDl3riRqO81cxObj7dqlZXEnqIsm47QyDI/P5gfK2HNMuquhzXx8qDlWkX/wHfIG82Ux1q9wAAAABJRU5ErkJggg==
markus-zzz.MyC64|My experimental Commodore 64 emulator|
maxhoov.CDi|Philips CD-i Mono I base hardware|
maxhoov.VirtualBoy|Experimental Virtual Boy port; tested on Pocket firmware 2.7.|
mcbeefy34.Tempest|Atari's Tempest (1980), a colour vector arcade game.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAA0klEQVR42rWUQRLDIAwDJYb/f3l7aOLYGNpeyiFhbCEjhJH+OGgR7xE+g5BkYVETc0HE0ozzU+SOYS3Bedqc5CoBsibSBCRpxLqmnCAfDzsLu0vJyPJ8S26UrdJKVXXqLIGfElm+d/aNrZXpiCwqiIPvvqtRkvkyoJlNYi3MwnQRxMZzcCw+Qsd4NufZG0lVd5PVbPybg1dy7K5G8hH5DfKmiw62sFxgE2cyTpgscXd4TmpdyvGh3917k8buutIXiJJyK2C8PAW9cdm38/f36afxAn9pZRIuy8DCAAAAAElFTkSuQmCC
mee55237.GameTank|GameTank for the Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
mee55237.Minicube64|Minicube64 for the Analogue Pocket|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
mhlin.PocketPlayer|'Music player: browse and play a library of up to 512 tracks from|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABvUlEQVR42rWUPUsDQRCG38tFSZlgFQmyS1QUEbQREptcYuNPOCTFBTtLKz+akKidraA2xh9gp4h4q2Ijgq0QXG/AwkIELTXGWCRZ74x3pnGruZmHmfdmZ0drID9Vc+B3ssNXBWiN40XB4X+c0s2l1v8KFsBAs0sTeqjOAZqYPIv6UOebsVCCg4y5o7rF6XeIeDXctD63cr0WCXdQiWB2uG2dItdreRQTNTlCE6qAgFPk5r+LZB4u4LQUaGMAnLXKYeqnJKbP5yoCAFlhAOB2ZTzxmCJ3M4iwxPSNPWpnApAsZxO38Y4fHJkR7UwApJkuFz6uVTSzstxSDSCs3NJMlrOq2MJQS5njgYA7M9U2U9auK+CGNNyrTNI9GCG/e0UXEP4Xor8hwawgLASAjNUtaQRgrT4NINkzA0GBEJhErWfQUH7rveqFmGMzAiRq06rPVfkzk1i/iMQFIJeUf7ujHLfXsqMjceEZug5N92a62MQChUszXSxEn5Sfi5MT0Tkq0kwWR9VXZBb56+Ud12v59SYZMyjfMAAYXsj7vhvgAED7+vtzzAeKxmIAwERE73t7iQaunoNSvbsl1s06/ALnZpbAaNrGkAAAAABJRU5ErkJggg==
mincer_ray.GBA|Game Boy Advance|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAFD0lEQVR42gXBeUxbdRwA8O87ere0fZReFApUrkG5wQ02xuSaDLbEORazZYvI5pLpMmOyxJjM4w+NiU6JGucfLlOjmTjnDgVxTIdsMJyMwTZaYC2UHrSU0pYe9L3X/p6fDwYAABiR5PUcqwZwvXVWtzHfGFwUOAuXsvvsUVRVXJSDAQAQKcjelq9WaRHjv3vXo2g/Y8TviUPa2bHtZTpBCGEAGIagtz4wcZnEWAkkUgDKQ9a+AteyNkBRGRx7wQJAAuyxchMj78pxHBMrxXK+gARcdf2v8FD0H6+b47hHGIC6Z/+s7+I8zgCGZUjtSjVaUKt5Tw+dFA3b9ChhYBCBH7li6h+46EUpCmOliYR000ck1bxw5q3Mhqsd+hV3s3qC+O6sVJKzSzCNCCKBICnkq2CTALSSoB+8FssNZ/qax8J4ZRIisS8/YxAuUuCcIgsVCiR0cBVHGFxGAckcCs4fIyUPFzbikzgHHJ3gWG5OuS4V6IPsCsEin3YoPZp27dkIuXFt4qaURgBsCABCVBa33HR60P5bhIxj+yKOGEHiT/CC3JavRCwGAICBBJjVhKgp91Sb4qU02PYEX9GuU540Unh01WcKIg4A55S5U+GOlz+maH0nW6d19/s5iev0+N47GOeYtb69SSYBAEyBEHy9Uey7VQqquWQqUfPUIuyoTCKiS5JRsRNFwiArJRzYq1vod7jugqq1MWusXd2yg0yNlkhjZBkvsWiUBDGyuGlwtcxq2Ppvw4d7HM+JyUG/26k3NOyPW2k8CMLwWnkIYxvSUa+M276lax978OR5Nl7o4j+0Tn3fpOwKEPK6WVbe2TLC775Sr91dVDY6RDCmSk10pmjCElzctByjnALC3WjMd2my13iPnMvT//mNGQXk+dwDz5go2802NlDdnmWwKYhhhR5S3lhB+M4r7K6Fu6768gr5+uQPP9sG9K1ikSxzKTRVS5y36xPrFnzGzjGboxmt3Z30mM3qzWvrGStfc0scmmQBpsA4h48KDS8lA0GlY1/7pGk3wHCORmYX3c6bc9Ellsflx9WkNxhl/3DpTpwpzH+9THU5DY2MpG/kZ4oH8+iVeO9Z3VZEIOK45MafRbsjBqqG1xT7wO//1SisiUy7xPeBHdbd29nJ59VhGPPm8gtdV6UV+SOEZ7xR/Plhs2H1gXbOrwZjn/9E9gXsSImAaBr6hB+pr3KpSf65wvKZymJYsg1e75DkJOwD3zYyib5TwgChkrV7iijkU6T338o3ePLHyVy+vNRMcLFvOp6fFWYQxxUaImwuKfKl41ILzR3gS+XqS9ssyBzwySF+/41YJbG8xcQAZjwc0kW0TNBnThNMVxVaJH8bO7x0ODf+O7VTHflUrj+qAwzvjy6FgJPhvBSsRfc+KkNyESZ+kLIE3jdY7wfiWFipINNn3pu9TZtRzNOmXJxwVqFIwDz80wrT06qJTaWa6fLYtIv4hb+RWRRNU2qjftJkpuyqVGBgWjOrPCUrvOHpRO50Kq+UFCmkOmiN6gJqYQXQZNuPxGNjL59ZiFQnlnbwHprkUeck2cK9eAmk95zKhjkOCcTJraN1Mp9Yd8QTeRJSrpK1mCDsJ5Nw3Y95iCwdEGsZsfD8XoXro4O1jEeuW8LHxU6bSDxVS2Akw1UbjE41yBxRp4FiVzbPceJ5W3exyNZIg4bxOqQ4x8HtLDEfbcL6DFmjlnlVm3nXvmh2Czjke7pKQWatSfA/pEVmFgVMBmIAAAAASUVORK5CYII=
mmmax4.asterix|Asterix (Konami, 1992), World EAD Pocket core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAHElEQVR42mP8z0AYMDGMKhpVNKpoVNGoIgYGBgDunAFHPNHWlgAAAABJRU5ErkJggg==
mmmax4.moobucky|Moo Mesa / Bucky O'Hare World EAB|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
mmmax4.pregx|Konami pre-GX: Gaiapolis / Mystic Warriors|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAA30lEQVR42u2UsWoCQRRFj6toF6O727iVLCQoCEqKJEVaBQshpSnyAf5AfsGvsbCwVcuUwcLCL7BJbSBwU2RmCYRhtthKvM0U73Dv473HlIRfAecMVcy7eQdunjksgEmH5R7oj0xVv3oB6ElrgJX0ADA2RRtnZxoDhO6eqsmtgZqQJrU/lHGcwr0kfQfApyQN/8dZlZtQvvaNIIKw5INiiMgBxXmgsDAnf09RkY1HrlPJ1J7T80L1tzyXKeF1Om711PI57U5fH664bPENaLjiXlO6AAyuSAGYPXJnHS4fxg9OGEUW6x+sKQAAAABJRU5ErkJggg==
mmnbass.Jaguar|Atari Jaguar. Ported from Jaguar_MiSTer (Torlus / ElectronAsh /|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAaElEQVR42u2SSxLAIAhDH4z3v3K6qCJq2+m2HbOKH5LAABtfhQGgxoJUfp58KFGi6le+iiskm6Y/JrELO/VA7aMBlKVeaI7ub0ZQ0NCzplQCcE0P3UbJUCRiEV9Jz6uZcdOm2V7L3+MAnG4bF7a3EtoAAAAASUVORK5CYII=
mmnbass.System32|'Sega System 32 arcade hardware for Analogue Pocket. Initial release|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAdklEQVR42s2UwQ6AIAxD9wz//8v1oGxoJDD1wC5rSNOsZYBsXNsEx4oZA4rmlFYkldPAUTiIUxJKiqjwbKinSs30VLxwR/iwFvpwiZmqDy7Q20d3TX6JxD2ZG1RCCa2346VdzN4yhBI89/y1qNMribVeML/9dDtNYxxe9qbtzQAAAABJRU5ErkJggg==
ndease.angband|Angband on openfpgaOS|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAVklEQVR42u3T0Q4AEAgF0Jv5/1/OgxmTVHjUU6yduQYx7Er4Q8+G8rxBAPhEIhYOhBWXaOj5It3s9JyxM62c1kckzalrv7RzIvdkOd50MJ2z9/R/sFIFwx0TQpJjfk8AAAAASUVORK5CYII=
ndease.nethack|NetHack on openfpgaOS|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAb0lEQVR42q2USQ7AIAwD7Yr/f9k9gCo2FTDhHEZjE0FhfZ6NGSQA4M+AdklxQ2k0GC3PSfoIalinpHxbxalmeelYZYwv03Fi8bnrKXdD14lqXr3fAl2kw6XTnCGLNLJkOvUs2ekwbd4nwd9xhv10L0OPG0vsxPeQAAAAAElFTkSuQmCC
negenii.OpenJazz|Jazz Jackrabbit via OpenJazz on openfpgaOS|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABoUlEQVR42q2UO2sbQRSFv7taS7uKHjFGYIKEkb2BgKuQ1iFgXKZJrzo4hXqncenCrRr9jvTpLIRIIBASTAqD4yQythUlesBqbUmTQruStbt6FDnVneHjzplzhxHFYmlLMOhA03oa2N97e3+llGqjAtrv9ieLmcepu8FiT4n+hNK94huoLpg6ODGARHcQFx/UAMMBB6Az6mW304sjMMw/vk4A3PQgvuatZOVBKyV+qLEa/8L38wJ0T4oATrWS8kOtx5mvqv6+AIkjC3nCz5wEj/sc8Ua53rxndxqylxhwDKWUkQ8d8FjZg4+wexiAREEnpaACRs8d2xlApFQL9+RqCKA+hXi6KlfGdealFW58xYrWHbe+/W1rehgU3+i8u/FSrf618mGQmGvb1x/UrDfu3slOaqf1ZwLqGF6/4gcg7eRUBL3r6K3du3j4HPqwmRu1byenOg0dzTG1ywHICwCKpaAnjQiwu1muzfGkmcZA10QepedA0Wy6BbDF3AHHcm4YM6Gdyd4v3vgi9CII1yiCpX6VpSEbkSmzMtbo1ct/++n+AQ6rll5Z7JalAAAAAElFTkSuQmCC
negenii.Prehistorik2|Prehistorik 2 on openfpgaOS|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABoUlEQVR42q2UO2sbQRSFv7taS7uKHjFGYIKEkb2BgKuQ1iFgXKZJrzo4hXqncenCrRr9jvTpLIRIIBASTAqD4yQythUlesBqbUmTQruStbt6FDnVneHjzplzhxHFYmlLMOhA03oa2N97e3+llGqjAtrv9ieLmcepu8FiT4n+hNK94huoLpg6ODGARHcQFx/UAMMBB6Az6mW304sjMMw/vk4A3PQgvuatZOVBKyV+qLEa/8L38wJ0T4oATrWS8kOtx5mvqv6+AIkjC3nCz5wEj/sc8Ua53rxndxqylxhwDKWUkQ8d8FjZg4+wexiAREEnpaACRs8d2xlApFQL9+RqCKA+hXi6KlfGdealFW58xYrWHbe+/W1rehgU3+i8u/FSrf618mGQmGvb1x/UrDfu3slOaqf1ZwLqGF6/4gcg7eRUBL3r6K3du3j4HPqwmRu1byenOg0dzTG1ywHICwCKpaAnjQiwu1muzfGkmcZA10QepedA0Wy6BbDF3AHHcm4YM6Gdyd4v3vgi9CII1yiCpX6VpSEbkSmzMtbo1ct/++n+AQ6rll5Z7JalAAAAAElFTkSuQmCC
neoge.MP3Player|Pure-HDL MP3 player. Playback with seek, repeat and ID3 tag display.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAC60lEQVR42s2Uy25bVRSG/7Uvx+fYjmO7pk7SlDYVUFEjJFSJAQKJARIDXoMBr8Q7MGbAoENEVXWCgkBIKVJUJ05897nuvc/ei0FsJYyYIdZoDT4taUn/9xPj30fg/wep3RJuP2DaHqB/QvU0DQAYtKMYFHV7dAfi878ulROBRYD0EEGGIIV+PDwWt1A+m57oC20QF6JRCWkbbIeymkhxfAtZm6D23nKwVFsh6kB1IO3t5FDuoJD5zCOXPgQHbQVcLcOVQu1M2d5C7vTPlq+0qwYSDIDBvDSt1b2y5LOPJKCAcPoilhst8k+6ABhA4HDwk/ZznWXUfkJQwNXr1uOz8bBVkyGAGWwJuO5TVEUqPeveg4I93bx79cuzBcq8JkLmhDDrI7GctfSCm53Vr59rhembJr88sG9FmRmirNG0VfFbo5EvmeKVLsJ4dqgwvnownR29Gp3rVBHP9/6YLk+Wi6SqkunBPMmH+WSo8Nb5S+0qO99bRoT19HVPl5ulsYVNu4s93jdzo3gR3JoKrMhkkniVi71qVaTOuU1e5EUwRZ4pEhbGplUGu5FUXbtynlyawluXLbtpBZOGSqG3atiC9Jywli6304qNSTaxW5d+VmX9cqOFwsla7F8shfO0ofLa2FaZhriog63eOe+nj2a63RR40roY1Xlq2ygKH/Ja7A36SVV42Zx7TX582FYCnW9e7T+1UlhvyqrV76gQJbAVexknl8nYPezGAviq9aOWPm7ozDkfxZJ98C5jEZo1z998eL+viIHfv6Moa0pTLh0DxMSASDpNGYJ5/uUHTzUxgJ+/n/gmslCawAAzMQnVSWStRx+//17vJnTPv/gBNUHGCh5gpkACgn0Qo9GD7ta7xmcxirx2HkxEJIgAcsaIwf3jAe3kfPZtLEmQ1NHNxI2ooYTc/3TQvuPd150XabiJrgCBQESy8/DRUQQAtBXXTyeFBwMQTAQQgaLWoCfuQkDwYbfuNBfbpqD/tsT+Bj0goZJQPRmDAAAAAElFTkSuQmCC
nlhomme.Bosconian|Namco Bosconian - Star Destroyer (1981). GPLv2.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABb0lEQVR42mP8z4AH/GdkYGBgYGDCq+b6LwYGBgYGRrwmfePCquj/PyZGDLXo1v388hfTQKJMwu8mHNaRr4gFXeDkUZ+r2mrYFf2Bsg72XHupwc7w7TsvKyOGIih9cFsQ924vqeUHeZNUEZYwN6AY/EtS8Mzlh4/ObH70TVUIl5ukj/4wu3D7KQP3hweS/xmx+u7/r003vCRlAoWe8Tt4cTJiN4nxh6oj70lTqxcM7/RiXn5Sw2bSXwZeY4nDh1h4gky/HT+2/SzWwGRmYGR8v0Poz75jpxlOF97QxxmYly6Inn7iGP1+P/cafgUuqFPRFb379Mkg2ePn+uz3X41+cH3lYsSSCk5uVZQ0kHg/ncN4m6MHAwNUEcN/FHD1wL////+dXvbu5vY//+CiaCb9Z2RgYPj/mYONgeEvM4FE95+RiPTESIuU+Qd3RviPYiMWk97/ZmBgZMRv3f8Dt/8TznfveVkIKfr/m22gczBRigAr/Ztha+ARsQAAAABJRU5ErkJggg==
nulliocaesar.ATetris|Atari Tetris (1988) arcade core, ported from MiSTer|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAARklEQVR42mNgGAXEAEYGBob/cA42FgMDAwsDAwPDAgg/ATuLgYGJGOuGrCKiwonoEEcAHPpZUPUgh/MwCEwmqoXTKKAiAAC7PgwlwQ8NwAAAAABJRU5ErkJggg==
nullobject.tecmo|Tecmo arcade core.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAjklEQVR42mNgGHyAEcH8j1OKiWRj///HZBFt0mBUxILmv0Ho8AOMQj8YMhg/EDDp/SoirOOfSYSimGOXCSvSsZ5JhO8ylnwjrCiUZRNhRewJH4kIzHRGPBkBNXoZcZn0BSsTTdEVrEw0RcsQzBU4Y5vt0n8ouMyBO03IXIaqkcGXcjjyj3/+fLyAg2HQAwBXqy8XtNgbKQAAAABJRU5ErkJggg==
nullobject.tecmo_Analogizer|[Analogizer] Tecmo arcade core.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
obsidian.AsteroidsDeluxe|Asteroids Deluxe by Atari.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.Bagman|Valadon Automation's Bagman.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.Defender|Williams 6809 HW Rev 1a|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.DonkeyKong3|Donkey Kong 3 released in 1983.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.DonkeyKongJr|Donkey Kong Jr. released in 1982.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.Druaga|Tower of Druaga released in 1984|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.Gaplus|Gaplus/Galaga3|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.Gauntlet|Atari's Gauntlet|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.Gauntlet_Analogizer|[Analogizer] Atari's Gauntlet|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
obsidian.Gyruss|Konami's Gyruss released in 1983.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.Joust2|Williams 6809 HW Rev 2|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.MarioBros|Mario Bros. released in 1983.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.PocketTyrian|OpenTyrian on VexRiscv RISC-V CPU|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.Robotron|Williams 6809 HW Rev 1b|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.SpaceInvaders|Space Invaders arcade Machine|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.Starforce|Tehkan's Starforce, released in 1984|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.System1|Atari System 1|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
obsidian.System1_Analogizer|Atari System 1|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
obsidian.Vectrex|GCE Vectrex|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABGUlEQVR42s2Ty3HDMAxEHzIuhK5EVCdyJ3QnVCdAJ+pkc6DE0ceZ+OCZhBcOhSXwBCxN/L6++LDoeR9nCDMbn8D8uD+CMIsWliQlgKrGV+Qt4mtUSJKDCkjgFVRB4NpEnSl1grLuC7Ar5+ttAWRJUNpnP5brIiZJdUV8LWq7pPSKab/CjEw99mmAWE7CZfcruz6VlWljq0cmqaRcJQdS9n7eRPaOC24A9nNcAPYnfvqUKMzu45NmxdnMZsKMMDtmWryMDMd5DIex7F2gTCFLbSxtHrcLgJNwAqZ0Ad/NPHX5qZz7Vg7UjXA23ean6PnKpU/DjspgBvJFFKeMcbi3MgFJDppAE1kk5evjnCoDhJNJeABTr/8PnfkN1Y322G/i2DkAAAAASUVORK5CYII=
opengateware.deco32|DECO32 Compatible Gateware IP Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
opengateware.irem_m92|Irem M-92 Arcade Compatible Gateware IP Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
opengateware.irem_m92_Analogizer|[Analogizer] Irem M-92 Arcade Compatible Gateware IP Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAUlEQVR42mP8z0AYMDEMH0WbMIX+o4FQBgYGUzQxdEUWDAwMDAwsW/ApssZqASqvBO4Kc5yK1iK5tRCXIgFkH63GrigAxduiWBV1QmXZoLQ/NkVwj8EYnZiKJKBSM/8vRw8HOCMJKhH+////OChbF03RfKi42P//////54by0lEVodkA425BVqQIFZwCVdQI5XMjKcqCigXDvaEHFXH9////f8b/DAwMW3whIkJvGZJ+/vr56+evn//PQVVNzYI6AuGgSKwJjuH///9aUG7z/+lY0q7y//8M//8XQ3me/7Fn1NL/DHAZvv//BbHng/+wmGLlXfc/CEdmYWQcaWUBmYoA4WV+jQeiXf4AAAAASUVORK5CYII=
opengateware.segasystem1|Sega System 1/2 Compatible Gateware IP Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
opengateware.system_c|Sega System C/C2 Compatible Gateware IP Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABIklEQVR42o2TO5LDMAxDHzzemdTSEXL/g22hrdNhC+pnS8lEBcemYBIEYbyclPy8Zk5uJ0PJJZc5J98gJTIX1AzKUAAEJMoKysDvj2XEi8frkSi5AytZ25j44gXYKUXathxV/oyMHM0cPeSgdpIHERkFoAKpt8nubTF2Y2Cwo23tAaI9ocq2zyV3EdRaLLMfI2O3GvdzzHnzBuT5xvtSx/V1QWkD2vL+DHrTbl/rHEW1G0+AT3Bdq4O5Z0DY6oiR5J1I1QTBqdX6TNx6o3YuCuJdxxspWViWmwSbfch92mPsowItzTBZ3QUad7Zqs5gwoQSlup6r/+pfSvlmc/irBZ+z47eh6SR8DfTQXLAu39MXXSdp9YckUBQcldagodYXEvwDcgrF2FMrYrAAAAAASUVORK5CYII=
plasticbugs.atarisy2|'Atari System 2 arcade core: Super Sprint, Championship Sprint,|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.bbcmicro|BBC Microcomputer Model B (Acorn, 1980)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.cadash|Cadash (Taito, 1989) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.cloak|Cloak & Dagger (Atari, 1983) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.gaia|Gaiapolis (Konami, 1993) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.masterw|Master of Weapon (Taito, 1989) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.moomesa|Wild West C.O.W.-Boys of Moo Mesa (Konami, 1992) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.msx2|MSX2 core by plasticbugs, based on boogermann's MSX core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.namcocollection|Namco Classic Collection Vol.1 and Vol.2 (Namco ND-1, 1995-96)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.nbajam|NBA Jam (Midway, 1993) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.ngage|'Nokia N-Gage (2003): an ARMv4T running the phone firmware above|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.pleiads|Pleiads / Phoenix (Phoenix hardware) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.poleposition|Pole Position (Namco, 1982) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAsUlEQVR42u2SsRXDIAxETxpLI3geSlO5zTweQWuRIhjQ4cROlyIU5j38uRM6ScH1UvyhH4RkvUOVuOBmzodkJ35dU2VcPkBNhyg994rUt33KY9GeR4s243mJ1/dthubHW2G7kwb14g+op5MS+KzadSED4GSokbGwHYbKj/cu1Bohhau2AaqGGoUMVj+jlJSgY9100NKYxusv5yPrchXvDgG3OuFB8byZV5KaoUnp5tA9AWJPU0vkus4CAAAAAElFTkSuQmCC
plasticbugs.punchout|Punch-Out!! (Nintendo, 1984) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.smashtv|Smash T.V. (Williams, 1990) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.stunrun|S.T.U.N. Runner (Atari Games, 1989) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.timepilot|Time Pilot (Konami, 1982) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.timepilot84|Time Pilot '84 (Konami, 1984) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.toobin|Toobin' (Atari Games, 1988) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
plasticbugs.xenophobe|Xenophobe (Bally Midway MCR-68000) arcade core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACK0lEQVR42oWUX0hTcRTHP1e8RLu37l2uPbS9iKAEtgU9JYJ7Edsi7EHXn4fYS9AfC1/Nl4IMGcZAsmAUjAaSW5BjOYNe1IryocDoxYcJ1gYRiaP2U3KN9VA6d3e3zts5vy/f7znfc/hJJf4fDcaCrqMYa5KByefmweV0rC7IB25gLVxfTgWIV9YaK7I2dwsAl2rJKXJho7XFc0eCLeQckkUYQXt6gbi278jfdH7Dcn0pZSrXD9pBAI7qc+laPbH0DaCEdFzNp6p7UrpUXiZPDdoA8B7bEiZMAp1J3kf/pclOc59yfoBAgEAAKnZTZSZ2BTsg1wNFgiISrHMFOYCB7YlqrEUHuDeAHqpzKn5t4YPzNiisBg/8zJkzJbjS7n0zC5yR+77WYHq9/Inp9bNA9LwaFmaNK5Hxtnz+9OZnmEJFjtyoBinBwdVDKysfG/3RqRBgTTmqQEpwNLd8uMmFzERIkM0T45YRNJ79wuYFLesCIUBTfzNsCxpAi45HgOoAUfZWMVgQxsfeSgsneHy1ygLr2KSL6YAN+L5gnx2Zj5mZudjTzrWoUnz3lO5iYaZ8mZS24+251uZ0ul/Xnc6hi9ory8Odl1JZbjT9RGrocEJMYmyto6c8wS7HX/QWmyCTyUiE6PshhNnumudwF+LPsieB4eedFYPuCHclk/stJc1r0fSbllJFlOVOJBJDAlSRW/8l1zpfjxAeGMkD9+/W/Z+s3fkU+NQZsbv6B7LF1zICxRrqAAAAAElFTkSuQmCC
pram0d.bakraid|Battle Bakraid Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABNElEQVR42u2TMUhCURiFv/uSIMqlQioKIUFc2oraoiUwaYo3mhQtBW0NtUdSe41RQwRObvUWcXAShJoiKAgkpCHIhIoiT8N7vkEjGloCz3bP/S73//97rhFNMs0GsviF2tAfQoEf9oZC6NJfheb37yQ5AMFCetKz9ySNAAJyetomeCE5kNeLLc0B0C9JCz6ke0h6kHqkkgUwKz0oa/nQB/DmQUZSF8CBCktSxI/KO0QbLfTB2SswuMppCab8EVRgowOAejUFuwDjULqpseweztUft7CrXnfoegbAnEi97Egx3PAOJzM1dwT5z02VwwBh6Qji0kqjcFcO5FUpK9MN2A232Nma8YE17HULK8WxMcYkmIh983bnh6TjjCZwAK5gmpbrRER6ji5KYwCBom5l2v/u30JfhCWp1ZTYvMQAAAAASUVORK5CYII=
pram0d.batrider|Batrider Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABNElEQVR42u2TMUhCURiFv/uSIMqlQioKIUFc2oraoiUwaYo3mhQtBW0NtUdSe41RQwRObvUWcXAShJoiKAgkpCHIhIoiT8N7vkEjGloCz3bP/S73//97rhFNMs0GsviF2tAfQoEf9oZC6NJfheb37yQ5AMFCetKz9ySNAAJyetomeCE5kNeLLc0B0C9JCz6ke0h6kHqkkgUwKz0oa/nQB/DmQUZSF8CBCktSxI/KO0QbLfTB2SswuMppCab8EVRgowOAejUFuwDjULqpseweztUft7CrXnfoegbAnEi97Egx3PAOJzM1dwT5z02VwwBh6Qji0kqjcFcO5FUpK9MN2A232Nma8YE17HULK8WxMcYkmIh983bnh6TjjCZwAK5gmpbrRER6ji5KYwCBom5l2v/u30JfhCWp1ZTYvMQAAAAASUVORK5CYII=
pram0d.doubledragoniii|Double Dragon 3 Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABNElEQVR42u2TMUhCURiFv/uSIMqlQioKIUFc2oraoiUwaYo3mhQtBW0NtUdSe41RQwRObvUWcXAShJoiKAgkpCHIhIoiT8N7vkEjGloCz3bP/S73//97rhFNMs0GsviF2tAfQoEf9oZC6NJfheb37yQ5AMFCetKz9ySNAAJyetomeCE5kNeLLc0B0C9JCz6ke0h6kHqkkgUwKz0oa/nQB/DmQUZSF8CBCktSxI/KO0QbLfTB2SswuMppCab8EVRgowOAejUFuwDjULqpseweztUft7CrXnfoegbAnEi97Egx3PAOJzM1dwT5z02VwwBh6Qji0kqjcFcO5FUpK9MN2A232Nma8YE17HULK8WxMcYkmIh983bnh6TjjCZwAK5gmpbrRER6ji5KYwCBom5l2v/u30JfhCWp1ZTYvMQAAAAASUVORK5CYII=
pram0d.garegga|Battle Garegga Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABNElEQVR42u2TMUhCURiFv/uSIMqlQioKIUFc2oraoiUwaYo3mhQtBW0NtUdSe41RQwRObvUWcXAShJoiKAgkpCHIhIoiT8N7vkEjGloCz3bP/S73//97rhFNMs0GsviF2tAfQoEf9oZC6NJfheb37yQ5AMFCetKz9ySNAAJyetomeCE5kNeLLc0B0C9JCz6ke0h6kHqkkgUwKz0oa/nQB/DmQUZSF8CBCktSxI/KO0QbLfTB2SswuMppCab8EVRgowOAejUFuwDjULqpseweztUft7CrXnfoegbAnEi97Egx3PAOJzM1dwT5z02VwwBh6Qji0kqjcFcO5FUpK9MN2A232Nma8YE17HULK8WxMcYkmIh983bnh6TjjCZwAK5gmpbrRER6ji5KYwCBom5l2v/u30JfhCWp1ZTYvMQAAAAASUVORK5CYII=
pram0d.hiimpact|High Impact Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
pram0d.kingdmgp|Kingdom Grandprix Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABNElEQVR42u2TMUhCURiFv/uSIMqlQioKIUFc2oraoiUwaYo3mhQtBW0NtUdSe41RQwRObvUWcXAShJoiKAgkpCHIhIoiT8N7vkEjGloCz3bP/S73//97rhFNMs0GsviF2tAfQoEf9oZC6NJfheb37yQ5AMFCetKz9ySNAAJyetomeCE5kNeLLc0B0C9JCz6ke0h6kHqkkgUwKz0oa/nQB/DmQUZSF8CBCktSxI/KO0QbLfTB2SswuMppCab8EVRgowOAejUFuwDjULqpseweztUft7CrXnfoegbAnEi97Egx3PAOJzM1dwT5z02VwwBh6Qji0kqjcFcO5FUpK9MN2A232Nma8YE17HULK8WxMcYkmIh983bnh6TjjCZwAK5gmpbrRER6ji5KYwCBom5l2v/u30JfhCWp1ZTYvMQAAAAASUVORK5CYII=
pram0d.mortalkombat|Midway Y-Unit Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
pram0d.narc|Midway Z-Unit Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
pram0d.smashtv|Midway Y-Unit Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
pram0d.snowbros2|Snow Bros. 2 Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABNElEQVR42u2TMUhCURiFv/uSIMqlQioKIUFc2oraoiUwaYo3mhQtBW0NtUdSe41RQwRObvUWcXAShJoiKAgkpCHIhIoiT8N7vkEjGloCz3bP/S73//97rhFNMs0GsviF2tAfQoEf9oZC6NJfheb37yQ5AMFCetKz9ySNAAJyetomeCE5kNeLLc0B0C9JCz6ke0h6kHqkkgUwKz0oa/nQB/DmQUZSF8CBCktSxI/KO0QbLfTB2SswuMppCab8EVRgowOAejUFuwDjULqpseweztUft7CrXnfoegbAnEi97Egx3PAOJzM1dwT5z02VwwBh6Qji0kqjcFcO5FUpK9MN2A232Nma8YE17HULK8WxMcYkmIh983bnh6TjjCZwAK5gmpbrRER6ji5KYwCBom5l2v/u30JfhCWp1ZTYvMQAAAAASUVORK5CYII=
pram0d.sstriker|Sorcer Striker Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABNElEQVR42u2TMUhCURiFv/uSIMqlQioKIUFc2oraoiUwaYo3mhQtBW0NtUdSe41RQwRObvUWcXAShJoiKAgkpCHIhIoiT8N7vkEjGloCz3bP/S73//97rhFNMs0GsviF2tAfQoEf9oZC6NJfheb37yQ5AMFCetKz9ySNAAJyetomeCE5kNeLLc0B0C9JCz6ke0h6kHqkkgUwKz0oa/nQB/DmQUZSF8CBCktSxI/KO0QbLfTB2SswuMppCab8EVRgowOAejUFuwDjULqpseweztUft7CrXnfoegbAnEi97Egx3PAOJzM1dwT5z02VwwBh6Qji0kqjcFcO5FUpK9MN2A232Nma8YE17HULK8WxMcYkmIh983bnh6TjjCZwAK5gmpbrRER6ji5KYwCBom5l2v/u30JfhCWp1ZTYvMQAAAAASUVORK5CYII=
pram0d.strikeforce|Midway Y-Unit Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
pram0d.superhiimpact|Midway Y-Unit Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
pram0d.terminator2|Midway Y-Unit Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
pram0d.tmnt2|TMNT: Turtles In Time|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
pram0d.totalcarnage|Midway Y-Unit Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
pram0d.trog|Midway Y-Unit Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAErUlEQVR42i3K209bdRwA8O/v0nNOb6ctg5ZxK/eO3QgXmSgQN7MsJhMV5xbjjA8+7EUTY/wDfDXGpyX+AXtQp84Zh3OOETUZsDkGjCKU0hZaKO1KgXJaTk/POb/f8WWf5w/60YaxwDEQAKLrdlveYJJXL9ooB6DcxJxTkwLGYHI7EGpqnqWVrT0LETnQfFwDgeuYmpybGP1sw5hTTBU3UyaiUFNVg3b2cyw44iJcxBw4B0A/SZhyDEr0pPKd1vRKZ0c9pNdXH63z0YannQGdU50BuUIJI8Dpvd0HZs+5D5tlALmpF7PdFQj3AEOcIwsTzDloavIiaMf8ffDC6eo2I/dWXgXMERAMHPCz8njWv+ojlT3+Iu3oyL9ZnbuvpSiAhQFw8qGosfA21/eWMmkAgLViLG+Yu/NSGU+vYkDoliDcaew3peuLXoZ9rppPT0Dq6211j2Gl/RMd1hLnK5gyKHkqGigHUAAxay2x69I3kwSDBrCfcQuKT7UBtYRHdfS2e6AAUqjLV5xe/FKarRvyKpHIoVKOpnq84ZcMCubxf85WIHbofNkxh+mgWiwN1CxUeFvgYXFT0eRHZxiQyyDqKycuTGVOl+LBkLo0DPbQH45TwnK5OS+85/ovEKxgclnNJJZj7pjHu/X6lfd3t5IfdX9fPv95A1r1eg5943lTZk4szD/MfDE4ng2kG97ogyFPJpPdrB7A3W83pQLK3eNfKbMLNoxZS3EqJeOiw+aC4r1Ezebq0cSDHfAKziJz5O6U64CTMbzmiVauPttvSRq532ZQn0Ds+/Gt3ZmwP80/mI/XloK15PJdcf/j3L+l3bZyPLaEXhOCVYXQ+noyimoXbVueKwv2eDdGTSlbkSNfZWLXVmkl4ptjF0dF3GiQgwnVRa2StBHAVB/q8v56VookytvbVHLKoXUIhbV5pgOQ0Ek8cc7yGuRdS5zqPLjZ3J7ViNP3nG7OLc8/XTqCdcv9mv8XR2ukwxLJmDg7n5Cq9b6ubaH7aCKdVLJzUbW/TvGOheIuMp3T20TMcBEHMyPue4+HStBQSyt5pUxq60mxd+138UKynh64OOVGz/Zqw93s6F6La733UtpnIevA7wxLoeee8SiJVY1oFUq48+q6nYYbKGuJbDR/VgMAxZupdBNxHVtpk5VOVaXkEsb48M9Cv/hEDURWdKVOhuIPM3/DQHklWBN+0u5EBFOGEZiHc55Ws7XgKmQeNtXDk6kNy+5sSG6UZmlF4JiTdxBCCfFVn1FSd12lbU5obnI57Wu158AGAxZtNyygnHDk6PIbGwNVBTVen/9rh4YLdVZvUNIXOqDvQOPAMAcwOv23y/FVTZLdHSg/M51jbd4g3VqKV26JpyqGARhjjBmcypwp3bCoR3NLVbLoYBj45NZwYlguA7MA3ZA4sThYusptvshkV+ia9G1kcfBMxrCLIuaWSQVMTQ4WAkCyLN+XR9JR4xoIqcbhxzujXDUr1KSUmugm5cwiBCh35HMijWUZEzxHieUPcE3nmBCBm9SJTA4mA4Zqjsh0c9Dx7LC/FGuUqMY4Jk4OwC1qokNsGabELSmrcpdSCMBz3mQeupkBLgQmA6D/A8tVZTZnmGDIAAAAAElFTkSuQmCC
pram0d.wrestlefest|Wrestlefest Analogue Pocket Core|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABNElEQVR42u2TMUhCURiFv/uSIMqlQioKIUFc2oraoiUwaYo3mhQtBW0NtUdSe41RQwRObvUWcXAShJoiKAgkpCHIhIoiT8N7vkEjGloCz3bP/S73//97rhFNMs0GsviF2tAfQoEf9oZC6NJfheb37yQ5AMFCetKz9ySNAAJyetomeCE5kNeLLc0B0C9JCz6ke0h6kHqkkgUwKz0oa/nQB/DmQUZSF8CBCktSxI/KO0QbLfTB2SswuMppCab8EVRgowOAejUFuwDjULqpseweztUft7CrXnfoegbAnEi97Egx3PAOJzM1dwT5z02VwwBh6Qji0kqjcFcO5FUpK9MN2A232Nma8YE17HULK8WxMcYkmIh983bnh6TjjCZwAK5gmpbrRER6ji5KYwCBom5l2v/u30JfhCWp1ZTYvMQAAAAASUVORK5CYII=
rolandking.Athena|Athena 1986|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACbUlEQVR42s2US2xNcRDGfzPnaF3tbdp7m6pXkJuQ20aCbrCQNOLRTS1FQlgQERKxsSJsWRHiVat6JGxYSIQQEWEh2JBIcRG01aj29qq0adzzWZxTry5YiVlM5vHN/L9/ZjIm/izOvwUNlYYAKHHi1s+Jm8f5/N0Z+DggSdI20otOKZGTC6vZPu6Ij+NWHgh2x/YuB5omgl7XEUB4RpJOBeBkuoeTpAfJs49GWbF90tfTAB3lih2tjD6sGk6If+kHeI+MzPH1FAAKrD9Wh2k0FYNMdLwuT93QwLQPzU/Pb46mjlHRF5xd1/RsWg860hvO3QJ760Ig266N0FKfVFLfApvUXg+EmX1cqccNyGtVAJiZmQHBGuUBc7KXUWeI4Uy+rRnU5OJWuRpm6VYKxwjPiidqxjGqHl+sJKclBAFLlaPy0oMqDKdZ8pBGAEae1UQUlvdTLtO/vECU7hpBQCOEMAbIorsnMn1+N1g7n66rLzzKrNkWeQSMgVfQgxvGNVbibG0aHctvwVnN9Zh3Dy/RwfjTxjLlIXegs3N/DhZoGYYBHFJIqW1e942Sye7XpvHC0dboziePirVDJlN69YznJXgnSedSGE6swLFYpTolqZt4zu04mAHmbsS2s1aSNJysb5tH7iZAUSRA5h55GwBf406fC1mS8mR6BpB9MyJJgyEA1dUVzJv+9hUexQsUMWdOb1flbIBBTzhp8QZJe9LjxFM7JW1cLEkqFhNQX1GSdK0BB6f2giRpoPcX0LjcyxIEpK/8iBQHB38H6dIUmHRS5Z9jE0A6nM0e/C1UtAlXpSdseD/z15D9j6fnb0DfAD02lw/oE4KWAAAAAElFTkSuQmCC
rolandking.Jailbreak|Jailbreak Arcade Game 1986|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAACbUlEQVR42s2US2xNcRDGfzPnaF3tbdp7m6pXkJuQ20aCbrCQNOLRTS1FQlgQERKxsSJsWRHiVat6JGxYSIQQEWEh2JBIcRG01aj29qq0adzzWZxTry5YiVlM5vHN/L9/ZjIm/izOvwUNlYYAKHHi1s+Jm8f5/N0Z+DggSdI20otOKZGTC6vZPu6Ij+NWHgh2x/YuB5omgl7XEUB4RpJOBeBkuoeTpAfJs49GWbF90tfTAB3lih2tjD6sGk6If+kHeI+MzPH1FAAKrD9Wh2k0FYNMdLwuT93QwLQPzU/Pb46mjlHRF5xd1/RsWg860hvO3QJ760Ig266N0FKfVFLfApvUXg+EmX1cqccNyGtVAJiZmQHBGuUBc7KXUWeI4Uy+rRnU5OJWuRpm6VYKxwjPiidqxjGqHl+sJKclBAFLlaPy0oMqDKdZ8pBGAEae1UQUlvdTLtO/vECU7hpBQCOEMAbIorsnMn1+N1g7n66rLzzKrNkWeQSMgVfQgxvGNVbibG0aHctvwVnN9Zh3Dy/RwfjTxjLlIXegs3N/DhZoGYYBHFJIqW1e942Sye7XpvHC0dboziePirVDJlN69YznJXgnSedSGE6swLFYpTolqZt4zu04mAHmbsS2s1aSNJysb5tH7iZAUSRA5h55GwBf406fC1mS8mR6BpB9MyJJgyEA1dUVzJv+9hUexQsUMWdOb1flbIBBTzhp8QZJe9LjxFM7JW1cLEkqFhNQX1GSdK0BB6f2giRpoPcX0LjcyxIEpK/8iBQHB38H6dIUmHRS5Z9jE0A6nM0e/C1UtAlXpSdseD/z15D9j6fnb0DfAD02lw/oE4KWAAAAAElFTkSuQmCC
silverspork.GBAPlayYan|Play-Yan and Play-Yan Micro core (APF, MP3+ID3, video+audio, scrubbing,|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAFD0lEQVR42gXBeUxbdRwA8O87ere0fZReFApUrkG5wQ02xuSaDLbEORazZYvI5pLpMmOyxJjM4w+NiU6JGucfLlOjmTjnDgVxTIdsMJyMwTZaYC2UHrSU0pYe9L3X/p6fDwYAABiR5PUcqwZwvXVWtzHfGFwUOAuXsvvsUVRVXJSDAQAQKcjelq9WaRHjv3vXo2g/Y8TviUPa2bHtZTpBCGEAGIagtz4wcZnEWAkkUgDKQ9a+AteyNkBRGRx7wQJAAuyxchMj78pxHBMrxXK+gARcdf2v8FD0H6+b47hHGIC6Z/+s7+I8zgCGZUjtSjVaUKt5Tw+dFA3b9ChhYBCBH7li6h+46EUpCmOliYR000ck1bxw5q3Mhqsd+hV3s3qC+O6sVJKzSzCNCCKBICnkq2CTALSSoB+8FssNZ/qax8J4ZRIisS8/YxAuUuCcIgsVCiR0cBVHGFxGAckcCs4fIyUPFzbikzgHHJ3gWG5OuS4V6IPsCsEin3YoPZp27dkIuXFt4qaURgBsCABCVBa33HR60P5bhIxj+yKOGEHiT/CC3JavRCwGAICBBJjVhKgp91Sb4qU02PYEX9GuU540Unh01WcKIg4A55S5U+GOlz+maH0nW6d19/s5iev0+N47GOeYtb69SSYBAEyBEHy9Uey7VQqquWQqUfPUIuyoTCKiS5JRsRNFwiArJRzYq1vod7jugqq1MWusXd2yg0yNlkhjZBkvsWiUBDGyuGlwtcxq2Ppvw4d7HM+JyUG/26k3NOyPW2k8CMLwWnkIYxvSUa+M276lax978OR5Nl7o4j+0Tn3fpOwKEPK6WVbe2TLC775Sr91dVDY6RDCmSk10pmjCElzctByjnALC3WjMd2my13iPnMvT//mNGQXk+dwDz5go2802NlDdnmWwKYhhhR5S3lhB+M4r7K6Fu6768gr5+uQPP9sG9K1ikSxzKTRVS5y36xPrFnzGzjGboxmt3Z30mM3qzWvrGStfc0scmmQBpsA4h48KDS8lA0GlY1/7pGk3wHCORmYX3c6bc9Ellsflx9WkNxhl/3DpTpwpzH+9THU5DY2MpG/kZ4oH8+iVeO9Z3VZEIOK45MafRbsjBqqG1xT7wO//1SisiUy7xPeBHdbd29nJ59VhGPPm8gtdV6UV+SOEZ7xR/Plhs2H1gXbOrwZjn/9E9gXsSImAaBr6hB+pr3KpSf65wvKZymJYsg1e75DkJOwD3zYyib5TwgChkrV7iijkU6T338o3ePLHyVy+vNRMcLFvOp6fFWYQxxUaImwuKfKl41ILzR3gS+XqS9ssyBzwySF+/41YJbG8xcQAZjwc0kW0TNBnThNMVxVaJH8bO7x0ODf+O7VTHflUrj+qAwzvjy6FgJPhvBSsRfc+KkNyESZ+kLIE3jdY7wfiWFipINNn3pu9TZtRzNOmXJxwVqFIwDz80wrT06qJTaWa6fLYtIv4hb+RWRRNU2qjftJkpuyqVGBgWjOrPCUrvOHpRO50Kq+UFCmkOmiN6gJqYQXQZNuPxGNjL59ZiFQnlnbwHprkUeck2cK9eAmk95zKhjkOCcTJraN1Mp9Yd8QTeRJSrpK1mCDsJ5Nw3Y95iCwdEGsZsfD8XoXro4O1jEeuW8LHxU6bSDxVS2Akw1UbjE41yBxRp4FiVzbPceJ5W3exyNZIg4bxOqQ4x8HtLDEfbcL6DFmjlnlVm3nXvmh2Czjke7pKQWatSfA/pEVmFgVMBmIAAAAASUVORK5CYII=
silverspork.PowderToy|The Powder Toy — Hardware Physics Sandbox (60 FPS)|
somhi.flappybird|Flappy Bird is an arcade-style game launched in May 2013 and gained|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
spoonelli.eprom|Atari 'Escape' hardware (dual 68000, JSA-I audio). Escape from|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
spoonelli.guts|Atari's unreleased Guts n' Glory prototype on the 'Escape' hardware|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
spoonelli.klaxp|Atari's unreleased Klax prototypes on the 'Escape' hardware (68010,|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
stilvoid.PocketCPC|Amstrad CPC core for Analogue Pocket|
syltendo.gradius|Arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADD0lEQVR42nWT32scVRTHv+feO3eyO7vNrtlNkzbpUrZBRVChhELBB8FiNfhg/QmCYKm+5Y8RKyKCPokv0gdRsSh9UwRbCNrYxOKuBtk1ydZN98fMzsyde3zY2SRj6n055+HD93zP995LVwEA5PWJSRBbPOAIAKB4djmfOOj9MxSS/wey+kS3Jne2pxecrfv6KKXG6Maw1D51ftt/VF//ayF+IEQmchuL595rsHPx9W8aNSSUgeTzAECCexfev1vU8mbxUryed7OUGBcazLcbJWtR/KFzbmW3mzU2gZKpARhgEUTD2mtoafARiPX9WQGCjKpFBN6rc83DWaSQ9XZyT+8aOxTPEcvIrJxtRoqzxkGkNl72tp35Nx8bSZYirB9fEzmb2qer6Ty1F7zidUtyJFiMWj6ddK5NT3FGCWQ9+v7YGd9IFqONnjXtQn2tlEqJyVyKvdqN7/LKgtqhI8TUH+XqUCILgYyob16zmq0vARAHlZD4PxCIzan+Z/dyVjDAgNyPXWQuKZotfH7nWNkAlLj51mQ9lYEo9twb956KWwz95LpfCQUdhUBGnL7duXCi7xTu/LiYeMYczungsN4JT5ejre6CebgY/SKOKgGgqGLaWyJfS+CxO/YkAfBkjXHDapaYE+E0vUgRwKqXgQAaFxCY9pgkAFaljB/FiYCVZAgAaMyD/jyECN118jEcPy6HLA7ekwr2W+vQF18Wr9Sx+VH/hWc5PshZ7be20Pn0WzNaXMX1W1MfNt6YCcTBl2IAxKD8zx//qpWqADNK4avm5cdHTGACWK4SEYFIfP3BlmvUiy8Je4bvxvrvW+7S2DtIrjKByeZ+etd3w/l3LskE+uxcY8/115ZqcZobCCCA+oEIl99a8iGQJM/UPrnJppcuSHI1tV3thxffPj4kImaE1WXqnV8RGKdMmwQmJlZ6MB0nAhxqmQgLd6/IgQCDwPRbeq3husJML0Hhkd/b5URWmzOdk3Nx+ujSXNkZdLbdYqXxhDID93ZUb+3qsmDKKIEChCDZeyhnAt8xVidxdaLwL3vYV67rhukMAAAAAElFTkSuQmCC
syltendo.quarth|Block Hole / Quarth for the Analogue Pocket — Konami GX973 arcade|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADD0lEQVR42nWT32scVRTHv+feO3eyO7vNrtlNkzbpUrZBRVChhELBB8FiNfhg/QmCYKm+5Y8RKyKCPokv0gdRsSh9UwRbCNrYxOKuBtk1ydZN98fMzsyde3zY2SRj6n055+HD93zP995LVwEA5PWJSRBbPOAIAKB4djmfOOj9MxSS/wey+kS3Jne2pxecrfv6KKXG6Maw1D51ftt/VF//ayF+IEQmchuL595rsHPx9W8aNSSUgeTzAECCexfev1vU8mbxUryed7OUGBcazLcbJWtR/KFzbmW3mzU2gZKpARhgEUTD2mtoafARiPX9WQGCjKpFBN6rc83DWaSQ9XZyT+8aOxTPEcvIrJxtRoqzxkGkNl72tp35Nx8bSZYirB9fEzmb2qer6Ty1F7zidUtyJFiMWj6ddK5NT3FGCWQ9+v7YGd9IFqONnjXtQn2tlEqJyVyKvdqN7/LKgtqhI8TUH+XqUCILgYyob16zmq0vARAHlZD4PxCIzan+Z/dyVjDAgNyPXWQuKZotfH7nWNkAlLj51mQ9lYEo9twb956KWwz95LpfCQUdhUBGnL7duXCi7xTu/LiYeMYczungsN4JT5ejre6CebgY/SKOKgGgqGLaWyJfS+CxO/YkAfBkjXHDapaYE+E0vUgRwKqXgQAaFxCY9pgkAFaljB/FiYCVZAgAaMyD/jyECN118jEcPy6HLA7ekwr2W+vQF18Wr9Sx+VH/hWc5PshZ7be20Pn0WzNaXMX1W1MfNt6YCcTBl2IAxKD8zx//qpWqADNK4avm5cdHTGACWK4SEYFIfP3BlmvUiy8Je4bvxvrvW+7S2DtIrjKByeZ+etd3w/l3LskE+uxcY8/115ZqcZobCCCA+oEIl99a8iGQJM/UPrnJppcuSHI1tV3thxffPj4kImaE1WXqnV8RGKdMmwQmJlZ6MB0nAhxqmQgLd6/IgQCDwPRbeq3husJML0Hhkd/b5URWmzOdk3Nx+ujSXNkZdLbdYqXxhDID93ZUb+3qsmDKKIEChCDZeyhnAt8xVidxdaLwL3vYV67rhukMAAAAAElFTkSuQmCC
tamaemu.TamagotchiColor|Colour Tamagotchi (Epson S1C33). Hardware port of tamaemu|
thinkelastic.Diablo|Diablo on openfpgaOS|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABOElEQVR42s2UMS8EURSFvzc7NCIkGtFtqVVJNio/YFuJglo0/BCh3G63UlCIwqix2YIoRaEQDQWF2G2scRRv5s282bEUhFvMe3fmzDnn3vvy4J+GJEl2aXlZBIABkAFk0qURj4RT9SQrZYpcBtiHr/oDzg8lqbSeASFJ0l7q6VI+yLfqLwAhgEkqFXDkCshYTF7U5NTNr4zNDGtjd5zMOG9h9uUxdgTPlTj3S19ZeO1sAhAM1FgSYQK97XVeH3oL89NDTt3ust1sRoK21T1xcgloPR3nojiWdoAVnRVAbn4IaEh63yoaZ816NyzBtU6NMdsbuip4atbtpnYg6FjWfceUdvzu/uLlaWKuOuuPvLVaPFBfNJPvNPN8shJ3LcfYp6Babow31bgc1M+9GQ2CclA+2jPxH19NH5ne2X48QVkaAAAAAElFTkSuQmCC
thinkelastic.Wolfenstein|ECWolf on openfpgaOS|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABOElEQVR42s2UMS8EURSFvzc7NCIkGtFtqVVJNio/YFuJglo0/BCh3G63UlCIwqix2YIoRaEQDQWF2G2scRRv5s282bEUhFvMe3fmzDnn3vvy4J+GJEl2aXlZBIABkAFk0qURj4RT9SQrZYpcBtiHr/oDzg8lqbSeASFJ0l7q6VI+yLfqLwAhgEkqFXDkCshYTF7U5NTNr4zNDGtjd5zMOG9h9uUxdgTPlTj3S19ZeO1sAhAM1FgSYQK97XVeH3oL89NDTt3ust1sRoK21T1xcgloPR3nojiWdoAVnRVAbn4IaEh63yoaZ816NyzBtU6NMdsbuip4atbtpnYg6FjWfceUdvzu/uLlaWKuOuuPvLVaPFBfNJPvNPN8shJ3LcfYp6Babow31bgc1M+9GQ2CclA+2jPxH19NH5ne2X48QVkaAAAAAElFTkSuQmCC
thinkelastic.halflife|Half-Life on openfpgaOS|
timboettiger.Pro Action Replay|Super Nintendo with Pro Action Replay MK3 hardware emulation.|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABAklEQVR42rVUQZLEIAhsLL+Vn8w5vgnP85M8rOcAanB1UnsYykoJYqdtUCGeLeFHSVVERKTGqARO0mfcIlWAJKlA3SIJ6IslQKUItHbuSAb0Bl4TVJ73Hgcuc88V0mA0s0prRjEwkByoAIBGqDTtK7fvgKJb89XEjGtTkjbJ70nyj37y6q9aoEPGkHIyOIURCY5ZdnXrN0556PEGgFfXzbTS0xU3rQ8AuJrUoUdzB7p6ZfWeAyFyYFT8DxUgxAbqmXrRihVWeVpybaMgOVCxFUVZnDP1mH7JWtw0EgDVB8A0cvalzsT61j4/GHo7HBSbfpJANj2dAty/T62DlX+eno19AP6NwqoFULNQAAAAAElFTkSuQmCC
toby01019.C64|C64: disk autostart, activity, EasyFlash and Dock keyboard|
tortuga.Dreamcast|'Sega Dreamcast on the Analogue Pocket: SH-4, PowerVR2 and AICA|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADJklEQVR42r1Uz29bRRD+Znffc2zLSU2KaEIDKapQI5SUQNpAaEtFkYgQSFBV/LghJM5IHDgCJ/gDkDi2PfeGol7ooUJQfhSkWo6SOBHGTeo6dl/sxH6238/d4WCbpqISF8QcVquZTzOz38x+xPh3E/hfQeohPRGghRH7MzGA3gFmAEyNe5GMpGGYfkj8DejnYNHa6na++fSWjCCp51MggEEMJgBg8st2OrF0w5r6LpydsJjARGaQh3oXseYdyKZXryw2L4kj788yAeiDBsaifUtlxyz8kWvr+WfShgBA9YOEfr2SL9Rww2kFh84PXAMQwEQACzcYz6SczWQqMcOxpD4nD5aL2CZ4ydsl1V4YMQSAQfsZZyAUCULTN5NPx+j0qRODsXCP18gS2neYST8+bXUBNiSkB1aDQQDGEyGbnDUdkQy7d5NHIRBt3xg7a9T9vuskZbS8m/ZsU6k6lSzQKRTLy1/df53gpptVXr49FJXSvJfsJF6CWCqO5o4eMkL0y3lu3bJbOT+hw0rVTVL5uVEOit5y7QRMLxNHgfT87O5qGHdYHLCjZC0zb+hO83bj2POGjQIL6CioqVQ73/J5SKQso1xxIRlZG4WnPjydhoCCCKo71cITi7/n41QqATtDujb+gh1bzpVPzgJ+YyWtcCdfcZrZU9fWTkcFKXW622icOMmh3f0iO3ltq7hRU1+S0bFe9w7mrXMZ7PzoTNqbzutTWmLnYn5ou+KNzL76yiPUG1D+0XHEIrg4s0CXZ+aA9eu/Om40fnJhegSIFBiM6Dg0gHo8J3Hu5uHNqxv1xsipraljmeEYQsjPASKpWQpBw3vrj1V+u+yWb1bcM5+9631f3rafZEEKALNUCFq7jT8vTXevNlrX3zkiPn4Z+r1SMbM2OWaIjIFEkPt52+34sXPwo5Vvu7Q494bSgKwvbXUnPkgxMXDvp19qxF6gTZiaWam+/ebhNLQAWMAvFyaOa/JWf8i7SgR7vtBefeTFM6+NAqa3PMyy95G+LpkUtyMdctgN5996Fohp37oaCID8BJhBADMRAVrQP8XhAcHQ9FCVof9M6f4CQKeQ3686Hr0AAAAASUVORK5CYII=
tortuga.DreamcastVMU|'The Dreamcast Visual Memory Unit (VMU) of a game: its LCD, buttons,|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADJklEQVR42r1Uz29bRRD+Znffc2zLSU2KaEIDKapQI5SUQNpAaEtFkYgQSFBV/LghJM5IHDgCJ/gDkDi2PfeGol7ooUJQfhSkWo6SOBHGTeo6dl/sxH6238/d4WCbpqISF8QcVquZTzOz38x+xPh3E/hfQeohPRGghRH7MzGA3gFmAEyNe5GMpGGYfkj8DejnYNHa6na++fSWjCCp51MggEEMJgBg8st2OrF0w5r6LpydsJjARGaQh3oXseYdyKZXryw2L4kj788yAeiDBsaifUtlxyz8kWvr+WfShgBA9YOEfr2SL9Rww2kFh84PXAMQwEQACzcYz6SczWQqMcOxpD4nD5aL2CZ4ydsl1V4YMQSAQfsZZyAUCULTN5NPx+j0qRODsXCP18gS2neYST8+bXUBNiSkB1aDQQDGEyGbnDUdkQy7d5NHIRBt3xg7a9T9vuskZbS8m/ZsU6k6lSzQKRTLy1/df53gpptVXr49FJXSvJfsJF6CWCqO5o4eMkL0y3lu3bJbOT+hw0rVTVL5uVEOit5y7QRMLxNHgfT87O5qGHdYHLCjZC0zb+hO83bj2POGjQIL6CioqVQ73/J5SKQso1xxIRlZG4WnPjydhoCCCKo71cITi7/n41QqATtDujb+gh1bzpVPzgJ+YyWtcCdfcZrZU9fWTkcFKXW622icOMmh3f0iO3ltq7hRU1+S0bFe9w7mrXMZ7PzoTNqbzutTWmLnYn5ou+KNzL76yiPUG1D+0XHEIrg4s0CXZ+aA9eu/Om40fnJhegSIFBiM6Dg0gHo8J3Hu5uHNqxv1xsipraljmeEYQsjPASKpWQpBw3vrj1V+u+yWb1bcM5+9631f3rafZEEKALNUCFq7jT8vTXevNlrX3zkiPn4Z+r1SMbM2OWaIjIFEkPt52+34sXPwo5Vvu7Q494bSgKwvbXUnPkgxMXDvp19qxF6gTZiaWam+/ebhNLQAWMAvFyaOa/JWf8i7SgR7vtBefeTFM6+NAqa3PMyy95G+LpkUtyMdctgN5996Fohp37oaCID8BJhBADMRAVrQP8XhAcHQ9FCVof9M6f4CQKeQ3686Hr0AAAAASUVORK5CYII=
tortuga.Mirlo64 Enhanced|'MIRLO 64 Enhanced: the Nintendo 64 core with the RSP and the RDP|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADJklEQVR42r1Uz29bRRD+Znffc2zLSU2KaEIDKapQI5SUQNpAaEtFkYgQSFBV/LghJM5IHDgCJ/gDkDi2PfeGol7ooUJQfhSkWo6SOBHGTeo6dl/sxH6238/d4WCbpqISF8QcVquZTzOz38x+xPh3E/hfQeohPRGghRH7MzGA3gFmAEyNe5GMpGGYfkj8DejnYNHa6na++fSWjCCp51MggEEMJgBg8st2OrF0w5r6LpydsJjARGaQh3oXseYdyKZXryw2L4kj788yAeiDBsaifUtlxyz8kWvr+WfShgBA9YOEfr2SL9Rww2kFh84PXAMQwEQACzcYz6SczWQqMcOxpD4nD5aL2CZ4ydsl1V4YMQSAQfsZZyAUCULTN5NPx+j0qRODsXCP18gS2neYST8+bXUBNiSkB1aDQQDGEyGbnDUdkQy7d5NHIRBt3xg7a9T9vuskZbS8m/ZsU6k6lSzQKRTLy1/df53gpptVXr49FJXSvJfsJF6CWCqO5o4eMkL0y3lu3bJbOT+hw0rVTVL5uVEOit5y7QRMLxNHgfT87O5qGHdYHLCjZC0zb+hO83bj2POGjQIL6CioqVQ73/J5SKQso1xxIRlZG4WnPjydhoCCCKo71cITi7/n41QqATtDujb+gh1bzpVPzgJ+YyWtcCdfcZrZU9fWTkcFKXW622icOMmh3f0iO3ltq7hRU1+S0bFe9w7mrXMZ7PzoTNqbzutTWmLnYn5ou+KNzL76yiPUG1D+0XHEIrg4s0CXZ+aA9eu/Om40fnJhegSIFBiM6Dg0gHo8J3Hu5uHNqxv1xsipraljmeEYQsjPASKpWQpBw3vrj1V+u+yWb1bcM5+9631f3rafZEEKALNUCFq7jT8vTXevNlrX3zkiPn4Z+r1SMbM2OWaIjIFEkPt52+34sXPwo5Vvu7Q494bSgKwvbXUnPkgxMXDvp19qxF6gTZiaWam+/ebhNLQAWMAvFyaOa/JWf8i7SgR7vtBefeTFM6+NAqa3PMyy95G+LpkUtyMdctgN5996Fohp37oaCID8BJhBADMRAVrQP8XhAcHQ9FCVof9M6f4CQKeQ3686Hr0AAAAASUVORK5CYII=
tortuga.Mirlo64|'MIRLO64: Nintendo 64 games on the Analogue Pocket, on an original|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAADJklEQVR42r1Uz29bRRD+Znffc2zLSU2KaEIDKapQI5SUQNpAaEtFkYgQSFBV/LghJM5IHDgCJ/gDkDi2PfeGol7ooUJQfhSkWo6SOBHGTeo6dl/sxH6238/d4WCbpqISF8QcVquZTzOz38x+xPh3E/hfQeohPRGghRH7MzGA3gFmAEyNe5GMpGGYfkj8DejnYNHa6na++fSWjCCp51MggEEMJgBg8st2OrF0w5r6LpydsJjARGaQh3oXseYdyKZXryw2L4kj788yAeiDBsaifUtlxyz8kWvr+WfShgBA9YOEfr2SL9Rww2kFh84PXAMQwEQACzcYz6SczWQqMcOxpD4nD5aL2CZ4ydsl1V4YMQSAQfsZZyAUCULTN5NPx+j0qRODsXCP18gS2neYST8+bXUBNiSkB1aDQQDGEyGbnDUdkQy7d5NHIRBt3xg7a9T9vuskZbS8m/ZsU6k6lSzQKRTLy1/df53gpptVXr49FJXSvJfsJF6CWCqO5o4eMkL0y3lu3bJbOT+hw0rVTVL5uVEOit5y7QRMLxNHgfT87O5qGHdYHLCjZC0zb+hO83bj2POGjQIL6CioqVQ73/J5SKQso1xxIRlZG4WnPjydhoCCCKo71cITi7/n41QqATtDujb+gh1bzpVPzgJ+YyWtcCdfcZrZU9fWTkcFKXW622icOMmh3f0iO3ltq7hRU1+S0bFe9w7mrXMZ7PzoTNqbzutTWmLnYn5ou+KNzL76yiPUG1D+0XHEIrg4s0CXZ+aA9eu/Om40fnJhegSIFBiM6Dg0gHo8J3Hu5uHNqxv1xsipraljmeEYQsjPASKpWQpBw3vrj1V+u+yWb1bcM5+9631f3rafZEEKALNUCFq7jT8vTXevNlrX3zkiPn4Z+r1SMbM2OWaIjIFEkPt52+34sXPwo5Vvu7Q494bSgKwvbXUnPkgxMXDvp19qxF6gTZiaWam+/ebhNLQAWMAvFyaOa/JWf8i7SgR7vtBefeTFM6+NAqa3PMyy95G+LpkUtyMdctgN5996Fohp37oaCID8BJhBADMRAVrQP8XhAcHQ9FCVof9M6f4CQKeQ3686Hr0AAAAASUVORK5CYII=
tsalvo.varvara|Computer system running on Uxn|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAAMElEQVR42mNgGAXEAEZkzn+owH80CSZiTBreigZ13KHHFzKfzuGEkZ6wSYzG3aAEAHZiBR4tUNhnAAAAAElFTkSuQmCC
uniplexed.MillieX68000|Sharp X68000, from the MiSTer X68000 RTL|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABS0lEQVR42o2Uu3nDMAyEf/DzHOYYqriIN3AKN6k4Aau08QZaRJXGYBZBCj5ESHJiVhR1wh3uIIry/7qYJ+k7862zmAw5Qx7ggGgvoUju517rWacTSETZMyeioLWSkABiNihfDtGqKQFgMfUxVeGV5rZv/NZ5XS/0YqXNgvVYCG6wHn16x3Hf5XrbR6007bJou2kAVUmyC7GJaprmMy3zWcCvhUunbqLzIHoCUSckY5MvvW2aEuL+9rt4ftCUD0k34dPoJwNheeOILSGA7MkZP9RaiTglGjbvvTd8ERVFIMVNyReflltBVdXE9niYBBVV0SGuvBsJ6i9z2SBX0/b1ZyEAC6HNk5AhhKVjAswgJWS3YSifVsxy/M2Lmo5qmPv9ZFQqqtd5Ps/maSGMXKeVCBAClfWbNybzw149/c4JnXaYhOq4DGaP3fsS1y/8cmiBhYJBowAAAABJRU5ErkJggg==
uniplexed.NeoMillie|Neo Geo MVS and AES cartridges, from the MiSTer Neo Geo RTL|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABVklEQVR42o2UvXXDMAyEP+hlDnMMVSq8gWoP4SYVJ2DlxnXaeA0VqjwGtQhSkOCPZCdhoUdSx7vjQZAof4+PbiVl1p0dekyEGCE2cEC0UCgSy77TvFfkBAJe9soBL2hmEgKAjx3KpU00ewoA9Ji8DNl4lrnsL34pukMhejNCjeB5JIILPI85/SdxV+y6/h6ZadzVwmZjA8qWZFdEM2WeHq+8PF4V+L1xKdJmOjamRxAdhNDF5NLdqqeADL/nnTI/eIqHSpvxsc2TRjC9GfBWIYDoiBHXcD3xDIrv1JxzrtPzqCgCwVcnNz57SU2NIKClJFfuaXIGYDGQlSv2n8R5+eZr0fqpCJy6a5+2F30XYWIt+xNb0lusWxKGlemAATEma13jmtiq+KZ9WTLXxHaa572n+hOYWJlY3bVC7roDmalG7SBXx8w825N3TO0Bk2vCbtNyqbd+AKAQcHJf+D0WAAAAAElFTkSuQmCC
uniplexed.NeoMillieCD|Neo Geo CD at 1x, and CDZ at 2x, from the MiSTer Neo Geo RTL|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAABXklEQVR42o2Uu3mEMBCE/+W7OlAZROoBp1fEJU6sCuTEyRXh2D0QkbiHpZF1oAcS3NkmAt0wMzuznBh/X5fuSepd9+7QYxRUQRs4IFYpDNF67iyfVTmBSJCjciQIlpmECBC0Q7l0iGVPEYAekx9jNp5lrsfBr1V3qERPrrhHsJ6J4ArrOaf/JO6qXdfPkZmmQxflbmpA2ZIcSiymiqfPR14+HxX83LhU6WJaG9MTiA1C7GJyabbdU0SG3/NOmZ886anpYnxq86QRTL8MhNIQgDpUcQ3XSmAwQqfmnHOdXsDEEIhhd/LBa69tYGbW1Xa7dQ0aZmJNXdpvRAVedsjYbs3IBjAiVkGCgvdLg7sBfDU5CQos+MeZJ0/l0/UkLr/N3xmw2XFVMpeHcQZg3pAjU+LyLG5kBrjHt/dg/V8PHjzg2bjnVtbnm1kinV6mk1wZb9n3ACugJuwyYcrdAH4AbRBw3/20KfQAAAAASUVORK5CYII=
zenibako.Butterscotch|GameMaker runner: Undertale, Deltarune ch. 1 (own data needed)|iVBORw0KGgoAAAANSUhEUgAAACQAAAAkCAAAAADEa8dEAAAATUlEQVR42mNgoCtghNL/UXhoXCZiTGIi2rr/qAL/0eWpad1/wkqoZ93wVoQRd9jkqWwdLhtplDKx2shIs8DEtJGRlnGHZiMj7ZIKnQEA6SYKNQLvFZwAAAAASUVORK5CYII=
zenibako.pico8|PICO-8 player on openfpgaOS|
zenibako.vvvvvv|VVVVVV on openfpgaOS. Bring your own data.zip.|
@P|2600|Atari VCS (2600)
@P|32x|32X
@P|5200|Atari 5200
@P|7800|Atari 7800 ProSystem
@P|alpha96v|Alpha Denshi 68K96V
@P|alphamission|ASO - Armored Scrum Object
@P|ambient|Ambient Pocket
@P|amiga|Amiga
@P|amstrad|Amstrad CPC
@P|analogizertool|Analogizer Toolbox
@P|angband|Angband
@P|apple2e|Apple IIe
@P|arcadia|Arcadia 2001
@P|arduboy|Arduboy
@P|astdelux|Asteroids Deluxe
@P|asterix|Asterix
@P|asteroids|Asteroids
@P|astrocade|Astrocade
@P|asuka|Asuka Shoot 'em Up Collection
@P|atari_g1|Pit-Fighter
@P|atari_g42|Atari-G42
@P|atarist|Atari ST
@P|atarisy2|Atari System 2
@P|atetris|Tetris (Atari)
@P|athena|Athena
@P|avision|Adventure Vision
@P|bagman|Bagman
@P|bakraid|Battle Bakraid
@P|bankpanic|Bank Panic
@P|batrider|Batrider
@P|bbcmicro|BBC Micro
@P|berlwall|The Berlin Wall
@P|berzerk|Berzerk
@P|bloodwar|Blood Warrior
@P|bombjack|Bomb Jack
@P|bonkadv|Bonk's Adventure
@P|bonzeadv|Bonze Adventure
@P|bosconian|Bosconian
@P|brapboys|B.Rap Boys
@P|bublbobl|Bubble Bobble
@P|butterscotch|Butterscotch
@P|c64|C64
@P|cadash|Cadash
@P|cairblad|Change Air Blade
@P|captaven|Captain America & The Avengers
@P|capzn1|Capcom ZN-1
@P|carttools|Cartridge Tools
@P|cave|Mazinger Z
@P|cave68000|Cave 68000
@P|cbuster|Crude Buster
@P|cdi|CD-i
@P|chaknpop|Chack'n Pop
@P|channel_f|Channel F
@P|chiskit|ChisKit
@P|cloak|Cloak & Dagger
@P|cninja|Caveman Ninja
@P|coleco|ColecoVision
@P|colortvgame|Color TV-Game
@P|combatribes|The Combatribes
@P|congo|Congo Bongo
@P|cps3|Capcom CPS 3
@P|cps3jojo|JoJo's Venture
@P|cps3jojoba|JoJo - Heritage for the Future
@P|cps3multi|Capcom CPS 3
@P|cps3re|Red Earth
@P|cps3sf1|Street Fighter III: New Gen
@P|cps3sf2|Street Fighter III: 2nd Impact
@P|cps3sf3|Street Fighter III: 3rd Strike
@P|creativision|CreatiVision
@P|darkmist|The Lost Castle In Darkmist
@P|darkseal|Dark Seal
@P|dblewing|Double Wings
@P|deco32|Data East 32-bit ARM
@P|defender|Defender
@P|demonwld|Demon's World
@P|diablo|Diablo
@P|diamrun|Diamond Run
@P|dietgo|Diet Go Go
@P|digdug|Dig Dug
@P|dkong3|Donkey Kong 3
@P|dkongjr|Donkey Kong Jr.
@P|docastlefamily|Universal Do! Castle Hardware
@P|dominos|Dominos
@P|donkeykong|Donkey Kong
@P|doom|Doom
@P|dooyong|Dooyong Arcade
@P|doubledragoniii|Double Dragon 3
@P|dragon32|Dragon 32
@P|dreamcast|Dreamcast
@P|drifto94|Drift Out '94
@P|druaga|Tower of Druaga
@P|dstroy|Dstroy
@P|duke3d|Duke Nukem 3D
@P|dyger|Dyger
@P|dynagear|Dyna Gear
@P|edrandy|The Cliffhanger - Edward Randy
@P|eprom|Esc Robot Monst
@P|exerion|Exerion
@P|flappybird|Flappy Bird
@P|fshark|Flying Shark
@P|gaia|Gaiapolis
@P|galaga|Galaga
@P|galaxianhw|Galaxian Hardware
@P|gamate|Gamate
@P|game_king|GameKing
@P|gameandwatch|Game and Watch
@P|gamecom|Game.com
@P|gametank|GameTank
@P|gaplus|Gaplus
@P|garegga|Battle Garegga
@P|gauntlet|Gauntlet
@P|gb|Game Boy
@P|gba|Game Boy Advance
@P|gba_playyan|Game Boy Advance Play-Yan
@P|gbc|Game Boy Color
@P|gberet|Green Beret
@P|gbprinter|Game Boy Printer
@P|genesis|Genesis
@P|gg|Game Gear
@P|gijoe|G.I. Joe: A Real American Hero
@P|gorf|Gorf
@P|gp2_bazset|Gals Panic II (Test)
@P|gradius|Gradius
@P|gtmr2|Great 1000 Miles Rally 2
@P|guts|Guts n' Glory
@P|gyruss|Gyruss
@P|halflife|Half-Life
@P|heretic|Heretic
@P|hexen|Hexen
@P|hiimpact|High Impact Football
@P|igspgm|IGS PolyGame Master
@P|ikkisunsoft|Sunsoft Arcade Collection
@P|intv|Intellivision
@P|irem_m72|Irem M72
@P|irem_m92|Irem M92
@P|iremm62|Irem M62
@P|jaguar|Atari Jaguar
@P|jailbreak|Jailbreak
@P|joust2|Joust 2
@P|jt1942|jt1942
@P|jt1943|jt1943
@P|jt88game|jt88game
@P|jtajax|jtajax
@P|jtaliens|jtaliens
@P|jtarblst|jtarblst
@P|jtbiocom|jtbiocom
@P|jtblkout|jtblkout
@P|jtbtiger|jtbtiger
@P|jtbubl|jtbubl
@P|jtcal50|jtcal50
@P|jtcastle|jtcastle
@P|jtcircus|jtcircus
@P|jtcommnd|jtcommnd
@P|jtcomsc|jtcomsc
@P|jtcontra|jtcontra
@P|jtcop|jtcop
@P|jtcps1|jtcps1
@P|jtcps15|jtcps15
@P|jtcps2|jtcps2
@P|jtdd|jtdd
@P|jtdd2|jtdd2
@P|jtddrbl|jtddrbl
@P|jtexed|jtexed
@P|jtflane|jtflane
@P|jtflstory|jtflstory
@P|jtfround|jtfround
@P|jtgae1|jtgae1
@P|jtgaiden|jtgaiden
@P|jtgals|jtgals
@P|jtgng|jtgng
@P|jtgrad3|jtgrad3
@P|jtgunsmk|jtgunsmk
@P|jtharier|jtharier
@P|jtkarnov|jtkarnov
@P|jtkchamp|jtkchamp
@P|jtkicker|jtkicker
@P|jtkiwi|jtkiwi
@P|jtktiger|jtktiger
@P|jtkunio|jtkunio
@P|jtlabrun|jtlabrun
@P|jtmeikyu|jtmeikyu
@P|jtmidres|jtmidres
@P|jtmikie|jtmikie
@P|jtmx5k|jtmx5k
@P|jtmzone|jtmzone
@P|jtngp|jtngp
@P|jtngpc|jtngpc
@P|jtninja|jtninja
@P|jtoutrun|jtoutrun
@P|jtpaclan|jtpaclan
@P|jtpang|jtpang
@P|jtparoda|jtparoda
@P|jtpinpon|jtpinpon
@P|jtpktgal|jtpktgal
@P|jtpole|jtpole
@P|jtprmr|jtprmr
@P|jtrastan|jtrastan
@P|jtriders|jtriders
@P|jtroadf|jtroadf
@P|jtroc|jtroc
@P|jtroller|jtroller
@P|jtrumble|jtrumble
@P|jtrungun|jtrungun
@P|jts16|jts16
@P|jts16b|jts16b
@P|jts18|jts18
@P|jtsarms|jtsarms
@P|jtsbaskt|jtsbaskt
@P|jtsectnz|jtsectnz
@P|jtsf|jtsf
@P|jtshanon|jtshanon
@P|jtshouse|jtshouse
@P|jtsimson|jtsimson
@P|jtskykid|jtskykid
@P|jtslyspy|jtslyspy
@P|jtsuratk|jtsuratk
@P|jttaitox|jttaitox
@P|jtthundr|jtthundr
@P|jttmnt|jttmnt
@P|jttoki|jttoki
@P|jttora|jttora
@P|jttrack|jttrack
@P|jttrojan|jttrojan
@P|jttwin16|jttwin16
@P|jtvigil|jtvigil
@P|jtvlfied|jtvlfied
@P|jtwardnr|jtwardnr
@P|jtwc|jtwc
@P|jtwwfss|jtwwfss
@P|jtxmen|jtxmen
@P|jtyiear|jtyiear
@P|kaneko16|Great 1000 Miles Rally
@P|keen|Commander Keen
@P|kikikai|KiKi KaiKai
@P|killerinstinct|Killer Instinct
@P|kingdmgp|Kingdom Grandprix
@P|klaxp|Klax (proto)
@P|krull|Krull
@P|kyugo|Kyugo Arcade Collection
@P|lkage|The Legend of Kage
@P|lotus2|PocketLotus2
@P|lunarlander|Lunar Lander
@P|lynx|Lynx
@P|maclc|Macintosh LC
@P|maniach|Mania Challenge
@P|mario|Mario Bros
@P|masterw|Master of Weapon
@P|matmania|Mat Mania / Exciting Hour
@P|mattel_fb_ii|Mattel Football II
@P|mattel_football|Mattel Football
@P|mcatadv|Magical Cat Adventure
@P|mega_duck|Mega Duck
@P|megacd|MegaCD
@P|meikyujima|Meikyu Jima
@P|memtest|Mem Tester
@P|midway_mcr2|Tron
@P|minicube64|Minicube64
@P|mirax|Mirax
@P|mirlo|Mirlo
@P|mk|Mortal Kombat
@P|mk2|Mortal Kombat II
@P|modplayer|ModPlayer
@P|moobucky|moobucky
@P|moomesa|Wild West C.O.W.-Boys of Moo Mesa
@P|mortalkombat|Mortal Kombat
@P|mp3player|MP3 Player
@P|mpatrol|Moon Patrol
@P|mrdo|Mr. Do!
@P|mslider|Monster Slider
@P|msx|MSX
@P|msx2|MSX2
@P|mugsmash|Mug Smashers
@P|mutantf|Death Brade: Mutant Fighter
@P|mystston|Mysterious Stones
@P|n64|Nintendo 64
@P|namco_system11|Namco System 11
@P|namcocollection|Namco Classic Collection
@P|namcos2|Namco System 2
@P|narc|NARC
@P|nbahangt|NBA Hangtime
@P|nbajam|NBA Jam
@P|nbajamte|NBA Jam Tournament Edition
@P|nds|Nintendo DS
@P|nes|NES
@P|nethack|NetHack
@P|ng|Neo Geo
@P|ngage|N-Gage
@P|ngcd|Neo Geo CD
@P|ngpc|Neo Geo Pocket Color
@P|nibbler|Nibbler
@P|nintendo8080|Nintendo 8080 Arcade Collection
@P|nitrobal|Nitro Ball
@P|nmk16|Macross Ver.26
@P|nmk16_m2|Macross II
@P|odyssey2|Odyssey 2
@P|openice|NHL Open Ice
@P|openjazz|OpenJazz
@P|oscar|Psycho-Nics Oscar
@P|packbang|Pack'n Bang Bang
@P|pacman|Pac-Man
@P|paprium|Paprium
@P|pce|PC Engine
@P|pcecd|PC Engine CD
@P|pcxt|IBM PC/XT
@P|pdc|Pocket Dream Console
@P|pdp1|PDP-1: Spacewar!
@P|performan|Performan
@P|pico8|PICO-8
@P|pipibibs|Whoopee!
@P|playstation|PlayStation
@P|pleiads|Pleiads
@P|pocketdoom|PocketDoom
@P|pocketir|PocketIR
@P|pocketmp3|MP3 Player
@P|pocketplayer|PocketPlayer
@P|pocketquake|PocketQuake
@P|pocketvgm|PocketVGM
@P|pocketwide_nes|PocketWIDE NES
@P|poke_mini|Pokemon Mini
@P|poleposition|Pole Position
@P|pong|Pong
@P|pooyan|Pooyan
@P|popeye|Popeye
@P|powdertoy|Powder Toy
@P|pregx|Konami pre-GX
@P|prehistorik2|Prehistorik 2
@P|psikyo|Psikyo 68k
@P|psx|PlayStation
@P|punchout|Punch-Out!!
@P|qbert|Q*Bert
@P|qix|Qix
@P|quake|Quake
@P|quarth|Quarth
@P|radarscope|Radar Scope
@P|radio86rk|Radio-86RK
@P|rallybike|Rally Bike
@P|rallyx|Rally-X
@P|ringking|Ring King
@P|rmpgwt|Rampage World Tour
@P|robocop2|Robocop 2
@P|robotron|Robotron
@P|rohga|Rohga - Armor Force
@P|rp6502|Picocomputer 6502
@P|saturn|Sega Saturn
@P|screamer|Screamer
@P|screamer2|Screamer 2
@P|scummvm|ScummVM
@P|segamodel1|Sega Model 1
@P|segas32|Sega System 32
@P|segasys1|Sega System 1/2
@P|segasys12|Sega System 1 / 2
@P|segasysc|Sega System C/C2
@P|segasystem1|Sega System 1/2
@P|segasysteme|Sega System E
@P|segaxmulti|Sega X Board
@P|segaymulti|Sega Y Board
@P|seicross|Seicross
@P|seta68k|Seta 68K Arcade
@P|sg1000|SG-1000
@P|sgb|Super Gameboy
@P|shollow|Satan's Hollow
@P|simcity|SimCity
@P|skyroads|SkyRoads
@P|slapfight|Slap Fight
@P|smashtv|Smash T.V.
@P|sms|Master System
@P|snes|SNES
@P|snowboar|Snow Board Championship
@P|snowbros|Snow Bros. - Nick & Tom
@P|snowbros2|Snow Bros. 2
@P|solomon|Solomon's Key
@P|spaceinvaders|Space Invaders
@P|spacerace|Space Race
@P|spectrumdeck|SpectrumDeck
@P|spyhunter|Spy Hunter
@P|sstriker|Sorcer Striker
@P|ssv|Sammy Seta Visco (SSV)
@P|starforce|Starforce
@P|stmblade|Storm Blade
@P|streetrod|Street Rod
@P|streetrod2|Street Rod 2
@P|strikeforce|Strike Force
@P|studio2|Studio II
@P|stunrun|S.T.U.N. Runner
@P|stv|Sega ST-V
@P|supbtime|Super Burger Time
@P|superbreakout|Super Breakout
@P|superhiimpact|Super High Impact
@P|supervision|Supervision
@P|sxabcop|A.B. Cop
@P|sxaburner131|After Burner
@P|sxaburner2|After Burner II
@P|sxgpriders|GP Rider
@P|sxlastsurv|Last Survivor
@P|sxloffire|Line of Fire
@P|sxrachero|Racing Hero
@P|sxsmgp|Super Monaco GP
@P|sxthndrbld|Thunder Blade
@P|sygforce2|Galaxy Force II
@P|sygloc|G-LOC Air Battle
@P|sypdrift|Power Drift
@P|syrchase|Rail Chase
@P|system1|System1
@P|system_c|Sega System C/C2
@P|systrkfgtr|Strike Fighter
@P|taitof2|Taito F2
@P|taitof3|Taito F3 System
@P|taitol|Taito L System
@P|taitosj|Taito System SJ
@P|tamagotchi|Tamagotchi (Color)
@P|tamagotchi_p1|Tamagotchi
@P|tapper|Tapper
@P|tau|TAU
@P|tau_gallery|Tau Gallery
@P|tecmo|Tecmo
@P|tekipaki|Teki Paki
@P|tekken3|Tekken 3
@P|tempest|Tempest
@P|term2|Terminator 2
@P|terminator2|Terminator 2
@P|thndzone|Desert Assault / Thunder Zone
@P|timepilot|Time Pilot
@P|timepilot84|Time Pilot '84
@P|tmnt2|TMNT: Turtles In Time
@P|toaplan2|Toaplan V2
@P|toki|Toki
@P|toobin|Toobin'
@P|totalcarnage|Total Carnage
@P|totcarn|Total Carnage
@P|traders|Traders
@P|trog|Trog
@P|truxton2|Truxton 2
@P|tumblep|Tumble Pop
@P|tunit|Midway T-Unit
@P|turtship|Turtle Ship
@P|twincobr|Twin Cobra
@P|twineag2|Twin Eagle II
@P|tyrian|PocketTyrian
@P|ultrax|Ultra X Weapons
@P|uplarcade|UPL Arcade Collection
@P|vaportra|Vapor Trail
@P|varvara|Varvara
@P|vasara|Vasara
@P|vasara2|Vasara 2
@P|vc4000|VC 4000
@P|vector06c|Vector-06C
@P|vectrex|Vectrex
@P|vic20|VIC-20
@P|videobrain|VideoBrain Family Computer
@P|virtualboy|Virtual Boy
@P|vvvvvv|VVVVVV
@P|wardner|Wardner
@P|wizardofwor|Wizard of Wor
@P|wizdfire|Wizard Fire
@P|wolfenstein|Wolfenstein
@P|wolfunit|Mortal Kombat 3
@P|wonderswan|WonderSwan Color
@P|wrally|World Rally
@P|wrally2|World Rally 2
@P|wrestlefest|WWF WrestleFest
@P|wwfmania|WWF WrestleMania
@P|x68000|X68000
@P|xaindsleena|Xain'd Sleena
@P|xenophobe|Xenophobe
@P|xevious|Xevious
@P|yunit|Midway Y-Unit
@P|zaxxon|Zaxxon
@P|zeroteamusa|Zero Team USA
@P|zerowing|Zero Wing
@P|zn1gall|Gallop Racer
@P|zn1sfex|Street Fighter EX
@P|zn1sfexp|Street Fighter EX Plus
@P|zn1star|Star Gladiator
@P|zn1ts2|Battle Arena Toshinden 2
@P|zxspectrum|ZX Spectrum
'@

[void]$form.ShowDialog()

} catch {
    [System.Windows.Forms.MessageBox]::Show(('Error: ' + $_.Exception.Message), 'Error', 'OK', 'Error') | Out-Null
}
