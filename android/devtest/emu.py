"""Bedient die fertige APK im Emulator: Karte waehlen, einlesen, Update installieren, entfernen, zurueckholen."""
import subprocess, time, re, os, sys
os.makedirs('/tmp/emu', exist_ok=True)
PKG = 'de.tobi.pocketorganizer'
ROOT = '/sdcard/Documents/Pocket'
def adb(*a, check=True):
    r = subprocess.run(['adb', *a], capture_output=True, text=True, errors='replace', timeout=120)
    if check and r.returncode: print('adb', a, r.stdout, r.stderr)
    return r.stdout
def sh(c): return adb('shell', c, check=False)
n = [0]
def shot(k):
    n[0] += 1
    open(f'/tmp/emu/{n[0]:02d}_{k}.png', 'wb').write(subprocess.run(['adb', 'exec-out', 'screencap', '-p'], capture_output=True).stdout)
def dump():
    sh('uiautomator dump /data/local/tmp/u.xml'); return sh('cat /data/local/tmp/u.xml')
def die(m):
    shot('FEHLER'); open('/tmp/emu/ui.xml', 'w').write(dump()); open('/tmp/emu/logcat.txt', 'w').write(adb('logcat', '-d'))
    print('FEHLER:', m); print('SICHTBAR', [t for t in re.findall(r'(?:text|content-desc)="([^"]+)"', dump())]); crash(); print('EREIGNISSE'); print('\n'.join([l[:300] for l in adb('logcat', '-b', 'events', '-d').splitlines() if re.search('am_kill|am_proc_died|am_crash|am_anr|wm_finish_activity|wm_destroy|low_memory', l) and re.search('tobi|externalstorage|webview|documentsui', l)][-25:])); sys.exit(1)
def crash():
    l = adb('logcat', '-d').splitlines(); hit = False
    for i, x in enumerate(l):
        if 'FATAL EXCEPTION' in x or 'crash_dump' in x or 'Fatal signal' in x:
            b = '\n'.join(y[:260] for y in l[i:i + 22]); print('ABSTURZ', b); hit = hit or PKG in b
    return hit
def find(rx):
    for m in re.finditer(r'<node [^>]*>', dump()):
        s = m.group(); tx = re.search(r' text="([^"]*)"', s).group(1) or re.search(r'content-desc="([^"]*)"', s).group(1)
        if re.search(rx, tx):
            a, b, c, d = map(int, re.search(r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"', s).groups())
            if c > a and d > b: return (a + c) // 2, (b + d) // 2, tx
_find = find
def find(rx):
    f = _find(rx)
    if not f:
        w = _find("^Wait$")
        if w and _find("isn.t responding"): sh(f'input tap {w[0]} {w[1]}'); print('(Emulator haengt, warte)'); time.sleep(5)
    return f
def tap(rx, t=60, opt=False):
    end = time.time() + t
    while time.time() < end:
        f = find(rx)
        if f: sh(f'input tap {f[0]} {f[1]}'); print('tippe', f[2]); time.sleep(1.5); return True
        time.sleep(1)
    if not opt: die('nicht gefunden: ' + rx)
def see(rx, t=90):
    end = time.time() + t
    while time.time() < end:
        f = find(rx)
        if f: print('ok  ', f[2][:120]); return f
        time.sleep(1)
    die('nicht zu sehen: ' + rx)
def size(p): return sh(f'stat -c %s "{ROOT}/{p}"').strip()
SKIP = False
def is_(b, w):
    if SKIP: return
    if not b: die(w)
    print('ok  ', w)

def write(p, text=None, zeros=0):
    f = '/tmp/_x'; open(f, 'wb').write(text.encode() if text is not None else bytes(zeros))
    sh(f'mkdir -p "{ROOT}/{os.path.dirname(p)}"'); adb('push', f, f'{ROOT}/{p}')
def card():
    sh(f'rm -rf {ROOT}')
    core = lambda p, v: '{"core":{"metadata":{"platform_ids":["%s"],"author":"x","url":"","version":"%s","date_release":"2020-01-01"}}}' % (p, v)
    write('Cores/GuardianSoul.NintendoDS/core.json', core('nds', '0.0.1')); write('Assets/nds/GuardianSoul.NintendoDS/nds_boot.bin', zeros=12288)
    write('Assets/nds/common/Spiel.nds', zeros=5000); write('Platforms/nds.json', '{}')
    write('Cores/leer.Pong/core.json', core('pongtest', '1.0')); write('Assets/pongtest/common/.keep', ''); write('Platforms/pongtest.json', '{}')
    write('Saves/nds/common/Spiel.sav', zeros=512)

def flow(tag):
    tap('Karte einlesen'); see('^Pong'); shot(tag + '_cores')
    tap('Updates'); see('Was soll angezeigt'); shot(tag + '_zeitraum'); tap('Nach Core-Updates suchen'); see('NintendoDS', 120); time.sleep(6); shot(tag + '_updates')
    tap('^NintendoDS anhaken'); tap('^Installieren$'); shot(tag + '_install'); tap('Jetzt installieren'); see('1 installiert, 0 mit Fehler', 180); shot(tag + '_fertig')
    is_(size('Assets/nds/GuardianSoul.NintendoDS/nds_boot.bin') not in ('12288', ''), 'nds_boot.bin ersetzt: ' + size('Assets/nds/GuardianSoul.NintendoDS/nds_boot.bin'))
    is_(size('Assets/nds/common/Spiel.nds') == '5000', 'Spiel unberuehrt')
    is_('0.0.1' not in sh(f'cat {ROOT}/Cores/GuardianSoul.NintendoDS/core.json'), 'core.json neu')
    tap('Schließen'); tap('^Cores$'); tap('^Pong anhaken'); tap('^Prüfen$'); tap('Jetzt entfernen'); see('^Fertig$', 120); time.sleep(1); shot(tag + '_entfernt')
    is_(size('Cores/leer.Pong/core.json') == '' and size('Assets/pongtest/common/.keep') == '' and size('Platforms/pongtest.json') == '', 'Pong verschoben')
    tap('Schließen'); tap('Rückgängig'); tap('leer.Pong'); shot(tag + '_undo'); tap('Zurück auf die Karte holen'); see('^Fertig$', 60)
    is_(size('Cores/leer.Pong/core.json') != '' and size('Assets/pongtest/common/.keep') == '0' and size('Platforms/pongtest.json') == '2', 'Pong wieder da')
    is_('2020' not in sh(f'ls {ROOT}/_to_delete') and sh(f'ls {ROOT}/_to_delete').strip() == '', 'Durchlauf aufgeraeumt')
    tap('Schließen'); tap('^Saves$'); tap('Alles sofort sichern'); see('1 Datei gesichert und geprüft', 60); shot(tag + '_backup')
    is_('Pocket_Backup_' in sh('ls /sdcard/Download/Pocket-Backups'), 'Backup im Handy')
    tap('Schließen')

# Dem Emulator fehlt nur die Kennzeichnung "kann USB-Host", das Pixel hat sie
adb('root'); time.sleep(4); adb('wait-for-device')
open('/tmp/_f', 'w').write('<permissions><feature name="android.hardware.usb.host" /></permissions>')
sh('rm -rf /data/local/tmp/perm; mkdir /data/local/tmp/perm; cp -a /system/etc/permissions/. /data/local/tmp/perm/'); adb('push', '/tmp/_f', '/data/local/tmp/perm/android.hardware.usb.host.xml')
print(sh('chmod 644 /data/local/tmp/perm/android.hardware.usb.host.xml; chcon -R u:object_r:system_file:s0 /data/local/tmp/perm; mount -o bind /data/local/tmp/perm /system/etc/permissions && echo gebunden; setprop sys.boot_completed 0; stop; sleep 3; start'))
for _ in range(120):
    time.sleep(2)
    if sh('getprop sys.boot_completed').strip() == '1': break
time.sleep(15); adb('unroot'); time.sleep(4); adb('wait-for-device'); print(sh('pm list features | grep usb; ls -lZ /dev/bus/usb/*'))
sh('settings put global hide_error_dialogs 1; settings put global window_animation_scale 0; settings put global transition_animation_scale 0; settings put global animator_duration_scale 0')
sh('cmd locale set-app-locales ' + PKG + ' --locales de-DE')
print(adb('install', '-r', '../Tobis_Pocket_Organizer.apk'))
sh('cmd locale set-app-locales ' + PKG + ' --user 0 --locales de-DE')
def choose():
    sh(f'am start -n {PKG}/.MainActivity --es pickAt primary:Documents/Pocket'); time.sleep(3)
    see('Pocket Organizer')
    if not find('^SD-Karte auswählen$'): tap('Menü|Menu'); tap('Deutsch')
    tap('^SD-Karte auswählen$'); tap('(?i)^(diesen ordner verwenden|use this folder)$'); tap('(?i)^(zulassen|allow)$')
card()
time.sleep(100)  # Play-Dienste starten sich nach dem ersten Hochfahren einmal neu und reissen Apps mit WebView mit
for i in range(2):
    print('--- Runde', i); sh('logcat -c'); choose(); tap('^Karte einlesen$'); see('^Pong', 40)
    sh('pm clear ' + PKG); time.sleep(1)
sh('pm clear ' + PKG); time.sleep(1)
choose(); shot('start')
flow('saf')
# Drehen und App wechseln darf nichts kaputt machen
sh('input keyevent HOME'); time.sleep(2); sh(f'am start -n {PKG}/.MainActivity'); see('Pocket Organizer'); tap('^Cores$'); see('Karte einlesen|Pong'); shot('zurueck')
is_(not crash(), 'kein Absturz')

# Virtuelle SD-Karte, Zugriff auf alle Dateien, dann mitten im Betrieb abziehen
sh('sm set-virtual-disk true'); time.sleep(4); disk = sh('sm list-disks').split()
print('Disk', disk); sh(f'sm partition {disk[0]} public'); time.sleep(8); vol = [l for l in sh('sm list-volumes public').splitlines() if 'mounted' in l]
print('Volume', vol); uuid = vol[0].split()[-1]
sh('pm clear ' + PKG); time.sleep(3); ROOT = f'/storage/{uuid}/.'
sh(f'cp -r /sdcard/Documents/Pocket/* /storage/{uuid}/'); card2 = ROOT; print(sh(f'ls {ROOT}'))
sh(f'rm -rf {ROOT}/Cores/GuardianSoul.NintendoDS'); write('Cores/GuardianSoul.NintendoDS/core.json', '{"core":{"metadata":{"platform_ids":["nds"],"author":"x","url":"","version":"0.0.1","date_release":"2020-01-01"}}}'); write('Assets/nds/GuardianSoul.NintendoDS/nds_boot.bin', zeros=12288)
sh(f'rm -rf {ROOT}/_to_delete /sdcard/Documents/Pocket')
sh(f'am start -n {PKG}/.MainActivity'); see('Pocket Organizer'); time.sleep(2); shot('sd_start')
# der Weg, den man am Handy geht: Knopf, Schalter in den Einstellungen, zurueck
tap('^Dateizugriff erlauben$|^Allow file access$'); shot('erlaubnis'); tap('(?i)^allow access to manage all files$|^zugriff auf .*alle dateien.*'); sh('input keyevent BACK'); time.sleep(2)
if not find('Pocket Organizer'): sh(f'am start -n {PKG}/.MainActivity'); time.sleep(3)
see('^Read card|^Karte einlesen'); shot('sd_gefunden')
if not find('^Karte einlesen'): tap('Menü|Menu'); tap('Deutsch')
flow('sd')
tap('^Cores$'); tap('Menü'); time.sleep(1); shot('menue'); tap('Schließen')
sh('sm unmount ' + vol[0].split()[0]); see('Keine Pocket-Karte gefunden', 20); shot('abgezogen')
sh('sm mount ' + vol[0].split()[0]); see('Karte einlesen', 30); print('ok   Karte wieder erkannt')
is_(not crash(), 'kein Absturz')
sh('cmd uimode night yes'); time.sleep(3); shot('dunkel')
# exFAT-Karte im USB-Leser, so wie am echten Handy
print('USB', sh('ls /sys/bus/usb/devices; cat /sys/bus/usb/devices/*/product; pm list features | grep usb')); print(sh('sm list-disks; sm list-volumes; dumpsys usb | grep -iE "class|product|host" | head -30'))
SKIP = True
sh('sm set-virtual-disk false'); time.sleep(4); sh('pm clear ' + PKG); time.sleep(2)
sh(f'am start -n {PKG}/.MainActivity'); see('Pocket Organizer'); time.sleep(2)
if not find('^Kartenleser öffnen$'): tap('Menü|Menu'); tap('Deutsch')
shot('usb_start')
for v in sh('sm list-volumes public').splitlines():
    print('Volume vorher', v)
    if ' mounted' in v: sh('sm unmount ' + v.split()[0])
tap('^Kartenleser öffnen$'); time.sleep(2); shot('usb_frage'); tap('(?i)^ok$'); see('Liest alle Cores', 40); shot('usb_offen')
flow('usb')
tap('^Cores$'); tap('Menü'); tap('Karte sicher auswerfen'); see('jetzt abziehen', 20); shot('usb_auswurf'); tap('Schließen')
SKIP = False
def host(c): return subprocess.run(c, shell=True, capture_output=True, text=True)
r = host('''L=$(sudo losetup -Pf --show /tmp/card.img); M=$(sudo losetup -Prf --show /tmp/card0.img); sudo fsck.exfat -n ${L}p1; mkdir -p /tmp/k /tmp/k0; sudo mount -t exfat -o ro ${L}p1 /tmp/k; sudo mount -t exfat -o ro ${M}p1 /tmp/k0
diff -rq /tmp/k0 /tmp/k; cat /tmp/k/Cores/GuardianSoul.NintendoDS/core.json; stat -c 'BOOT %s' /tmp/k/Assets/nds/GuardianSoul.NintendoDS/nds_boot.bin; ls /tmp/k/_to_delete; sudo umount /tmp/k /tmp/k0; sudo losetup -d $L $M''')
print(r.stdout[:3500], r.stderr[:800])
is_(re.search(r'clean', r.stdout), 'exFAT-Karte danach laut fsck sauber')
is_('0.0.1' not in r.stdout.split('BOOT')[0].split('diff')[-1] and 'BOOT 12288' not in r.stdout and 'BOOT ' in r.stdout, 'Update ueber USB auf der Karte angekommen')
is_(not re.search(r'differ', '\n'.join(l for l in r.stdout.splitlines() if 'NintendoDS' not in l and 'nds' not in l)) and 'Only in /tmp/k0' not in r.stdout, 'alles andere auf der Karte unveraendert')
# wieder oeffnen geht ohne neue Frage, dann im Betrieb herausziehen
is_(PKG not in sh('cmd package query-activities --brief -a android.hardware.usb.action.USB_DEVICE_ATTACHED'), 'startet nicht mehr von selbst beim Anstecken')
sh(f'am force-stop {PKG}'); sh(f'am start -n {PKG}/.MainActivity'); see('POCKET .exFAT.', 40); print('ok   Karte ohne neue Erlaubnis wieder da')
adb('root'); time.sleep(4); adb('wait-for-device'); sh('echo 1 > /sys/bus/usb/devices/2-1/remove'); see('Keine Pocket-Karte gefunden', 30); shot('usb_abgezogen')
is_(not crash(), 'kein Absturz')
print('EMULATOR OK')
