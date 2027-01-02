"""Bedient SD FileR im Emulator: Von-bis, Verschieben, ZIP auf exFAT-Karte, Oeffnen, Abziehen."""
import subprocess, time, re, os, sys
os.makedirs('/tmp/emu', exist_ok=True)
PKG = 'de.tobi.sdfiler'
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

# Dem Emulator fehlt nur die Kennzeichnung "kann USB-Host", das Pixel hat sie
adb('root'); time.sleep(4); adb('wait-for-device')
open('/tmp/_f', 'w').write('<permissions><feature name="android.hardware.usb.host" /></permissions>')
sh('rm -rf /data/local/tmp/perm; mkdir /data/local/tmp/perm; cp -a /system/etc/permissions/. /data/local/tmp/perm/'); adb('push', '/tmp/_f', '/data/local/tmp/perm/android.hardware.usb.host.xml')
print(sh('chmod 644 /data/local/tmp/perm/android.hardware.usb.host.xml; chcon -R u:object_r:system_file:s0 /data/local/tmp/perm; mount -o bind /data/local/tmp/perm /system/etc/permissions && echo gebunden; setprop sys.boot_completed 0; stop; sleep 3; start'))
for _ in range(120):
    time.sleep(2)
    if sh('getprop sys.boot_completed').strip() == '1': break
time.sleep(15); adb('unroot'); time.sleep(4); adb('wait-for-device'); print(sh('pm list features | grep usb; ls -lZ /dev/bus/usb/*'))

import hashlib, zipfile
sh('settings put global hide_error_dialogs 1; settings put global window_animation_scale 0; settings put global transition_animation_scale 0; settings put global animator_duration_scale 0')
D = '/sdcard/Download'
def cnt(rx, d=D): return len([x for x in sh(f'ls -a {d}').split('\n') if re.search(rx, x)])
sh(f'mkdir -p {D}/lang; for i in $(seq 1 80); do echo $i > "{D}/lang/Datei $i.txt"; done')
with zipfile.ZipFile('/tmp/t.zip', 'w', zipfile.ZIP_DEFLATED) as z:
    for i in range(30): z.writestr(f'Paket/tief/Inhalt {i}.bin', os.urandom(20000 + i))
    z.writestr('Paket/Lies mich.txt', 'hallo')
adb('push', '/tmp/t.zip', f'{D}/test.zip')
print(adb('install', '-r', '../SD_FileR.apk'))
time.sleep(100)
sh('logcat -c'); sh(f'am start -n {PKG}/.MainActivity'); see('SD FileR'); time.sleep(2); shot('erststart')
tap('^Dateizugriff erlauben$'); tap('(?i)^allow access to manage all files$'); sh('input keyevent BACK'); time.sleep(2)
if not find('^Downloads$'): sh(f'am start -n {PKG}/.MainActivity')
see('Handy-Speicher'); shot('start')
def scroll(rx):
    for _ in range(25):
        f = find(rx)
        if f and f[1] < 1650: time.sleep(1); return
        sh('input swipe 500 1500 500 700 400'); time.sleep(.6)
    die('nicht gescrollt: ' + rx)
def roh(x, y, t, halt):
    """Finger direkt am Touchscreen-Geraet, wie echte Hardware."""
    g = subprocess.run(['adb', 'shell', 'getevent -pl'], capture_output=True, text=True).stdout; dev = None
    for b in g.split('add device')[1:]:
        if re.search(r'multi_touch_1"', b) or (not dev and 'ABS_MT_POSITION_X' in b): dev = re.search(r'(/dev/input/event\d+)', b)[1]; mx = int(re.search(r'ABS_MT_POSITION_X.*max (\d+)', b)[1]); my = int(re.search(r'ABS_MT_POSITION_Y.*max (\d+)', b)[1])
        if re.search(r'multi_touch_1"', b): break
    w, hh = map(int, re.findall(r'(\d+)x(\d+)', sh('wm size'))[-1]); e = f'sendevent {dev}'
    pos = lambda a, c: f'{e} 3 53 {int(a * mx / w)}; {e} 3 54 {int(c * my / hh)}; '
    q = f'{e} 3 47 0; {e} 3 57 7; ' + pos(x, y) + f'{e} 3 58 500; {e} 1 330 1; {e} 0 0 0; sleep {halt}; '
    for i in range(1, 25): q += pos(x + (t[0] - x) * i / 24, y + (t[1] - y) * i / 24) + f'{e} 0 0 0; sleep 0.02; '
    sh(q + 'sleep 0.3'); 
    return lambda: sh(f'{e} 3 57 4294967295; {e} 1 330 0; {e} 0 0 0')
def ziehe(a, b, bild=None):
    f, t = find(a), find(b)
    if not f or not t: die(f'ziehen: {a} {b}')
    up = roh(f[0] - 200, f[1], t, 0.7)
    if bild: shot(bild)
    up(); time.sleep(1)
# Ziehen: ruckartig und wie am echten Touchscreen, danach normales Scrollen
adb('root'); time.sleep(4); adb('wait-for-device'); tap('^Downloads$'); see('^test.zip'); f, t = find('^test.zip'), find('^lang ')
for art in ('ruckartig', 'touchscreen'):
    if art == 'ruckartig': sh(f'input motionevent DOWN {f[0]} {f[1]}; sleep 0.8; input motionevent MOVE {f[0]} {f[1] - 60}; input motionevent MOVE {t[0]} {t[1]}; input motionevent UP {t[0]} {t[1]}')
    else: roh(f[0], f[1], t, 0.7)()
    see('hierher', 15); shot('ziehen_' + art); print('ok  ', art); tap('^Abbrechen$')
sh(f'am force-stop {PKG}'); sh(f'am start -n {PKG}/.MainActivity'); see('Handy-Speicher')
# Von-bis
tap('^Downloads$'); tap('^lang'); tap('^Datei 3.txt auswählen$'); tap('^Von.bis auswählen$'); shot('von'); scroll('^Datei 62.txt auswählen$'); tap('^Datei 62.txt auswählen$'); see('^60 ausgewählt$'); shot('bis')
tap('^Löschen$'); see('Insgesamt 60 Dateien'); shot('loeschen'); tap('^In den Papierkorb$'); time.sleep(3)
is_(cnt(r'^Datei', D + '/lang') == 20 and '2' in sh(f'cat "{D}/lang/Datei 2.txt"') and cnt('^Datei 63.txt', D + '/lang') == 1, 'genau Datei 3 bis 62 im Papierkorb')
tap('^Start$'); sh('input swipe 500 1500 500 500 300'); time.sleep(1)
f = [m for m in re.finditer(r'text="Handy-Speicher"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', dump())][-1]
sh(f'input tap {(int(f[1]) + int(f[3])) // 2} {(int(f[2]) + int(f[4])) // 2}'); tap('60 Einträge'); shot('papierkorb'); tap('^Wiederherstellen$'); time.sleep(3)
is_(cnt(r'^Datei', D + '/lang') == 80, 'alle 80 wieder da')
# exFAT im Leser
tap('^Kartenleser öffnen'); time.sleep(2); tap('(?i)^ok$'); see('^POCKET', 40); shot('karte')
# ZIP aus Downloads direkt auf die Karte
sh('input keyevent BACK'); time.sleep(1); tap('^Downloads$'); tap('^test.zip'); see('31 Dateien'); shot('zip'); tap('^Zielordner wählen'); tap('^POCKET'); tap('^Hier entpacken$'); tap('^Direkt hierher$'); see('^Paket', 60); shot('entpackt')
def md(u): return hashlib.md5(subprocess.run(['adb', 'exec-out', 'content', 'read', '--uri', u], capture_output=True, timeout=120).stdout).hexdigest()
# 60 Dateien vom Handy auf die Karte verschieben
tap('^Start$'); tap('^Downloads$'); tap('^lang'); tap('^Datei 11.txt auswählen$'); tap('^Von.bis auswählen$'); scroll('^Datei 70.txt auswählen$'); tap('^Datei 70.txt auswählen$'); see('^60 ausgewählt$')
tap('^Verschieben$'); tap('^Start$'); tap('^POCKET'); tap('^Paket'); tap('^Hier einfügen$'); see('60 verschoben|^Datei 11', 60); time.sleep(2); shot('verschoben')
is_(cnt(r'^Datei', D + '/lang') == 20, '60 Dateien am Handy weg')
# Lesen durch andere Apps, direkt von der exFAT-Karte
adb('root'); time.sleep(4); adb('wait-for-device')
with zipfile.ZipFile('/tmp/t.zip') as z: want = hashlib.md5(z.read('Paket/tief/Inhalt 7.bin')).hexdigest()
got = md(f'content://{PKG}.dateien/usb/Paket/tief/Inhalt%207.bin'); is_(got == want, 'andere App liest Datei von der exFAT-Karte ' + got)
# Zwei Fenster, Ziehen mit dem Finger, Trennstrich, Bilder gross
from PIL import Image
import pillow_heif, struct
Image.new('RGB', (1600, 1200), (220, 20, 30)).save('/tmp/a_rot.jpg', quality=92); pillow_heif.from_pillow(Image.new('RGB', (1200, 1600), (20, 40, 220))).save('/tmp/b_blau.heic', quality=90)
adb('push', '/tmp/a_rot.jpg', f'{D}/a_rot.jpg'); adb('push', '/tmp/b_blau.heic', f'{D}/b_blau.heic')
def mid():
    b = subprocess.run(['adb', 'exec-out', 'screencap'], capture_output=True).stdout; w, hh = struct.unpack('<II', b[:8]); o = len(b) - w * hh * 4 + (hh // 2 * w + w // 2) * 4; return tuple(b[o:o + 3])
def like(want):
    for _ in range(20):
        g = mid()
        if all(abs(a - b) < 45 for a, b in zip(g, want)): return True
        time.sleep(1)
    print('Farbe', g); return False
tap('^Start$'); tap('^Zwei Fenster'); see('^Saves Ordner'); see('^a_rot.jpg '); shot('zwei_fenster')
ziehe('^a_rot.jpg ', '^Saves Ordner', 'ziehen'); see('hierher'); shot('ablegen'); tap('^Verschieben$'); time.sleep(3)
is_(cnt('^a_rot') == 0, 'Bild mit dem Finger auf die SD-Karte gezogen')
find('^Saves Ordner') and tap('^Saves Ordner'); see('^a_rot.jpg '); y0 = find('^b_blau.heic ')[1]
d = find('Trennstrich'); sh(f'input swipe 540 {d[1]} 540 {d[1] - 450} 600'); time.sleep(1); y1 = find('^b_blau.heic ')[1]; shot('trennstrich'); is_(y0 - y1 > 300, f'Trennstrich verschiebt sich {y0} -> {y1}')
sh(f'input swipe 540 {d[1] - 450} 540 {d[1]} 600'); time.sleep(1)
tap('^a_rot.jpg '); is_(like((220, 20, 30)), 'Bild von der exFAT-Karte gross zu sehen'); shot('bild'); sh('input keyevent BACK'); time.sleep(1)
tap('^b_blau.heic '); is_(like((20, 40, 220)), 'HEIC-Bild gross zu sehen'); sh('input keyevent BACK'); time.sleep(1); shot('nach_bild')
shot('farben'); # Auswahl am Griff ziehen
tap('^test.zip auswählen$'); see('^1 ziehen$'); shot('griff'); g = find('^1 ziehen$'); roh(g[0], g[1], find('^nds Ordner'), 0.1)(); time.sleep(1); see('hierher', 15); tap('^Entpacken$'); tap('^In eigenen Ordner$'); time.sleep(4)
find('^test NEU') or tap('^nds Ordner'); see('^test NEU', 30); shot('neuer_ordner')
# Karte aus dem Leser nehmen, Leser bleibt angeschlossen
import socket, json
q = socket.socket(socket.AF_UNIX); q.connect('/tmp/qmp.sock'); qf = q.makefile('rw')
def qmp(c, **a):
    qf.write(json.dumps({'execute': c, 'arguments': a}) + '\n'); qf.flush()
    while True:
        r = json.loads(qf.readline())
        if 'return' in r or 'error' in r: return r
qf.readline(); qmp('qmp_capabilities'); alle = qmp('query-block')['return']; print('Laufwerke', [(b.get('device'), b.get('qdev'), b.get('removable')) for b in alle])
dev = [b for b in alle if (b.get('inserted') or {}).get('node-name') == 'pk'][0].get('qdev')
def raus(): print('raus', qmp('blockdev-open-tray', id=dev, force=True), qmp('blockdev-remove-medium', id=dev))
def rein(): print('rein', qmp('blockdev-insert-medium', id=dev, **{'node-name': 'pk'}), qmp('blockdev-close-tray', id=dev))
raus(); see('Oberes Fenster', 20); is_(not find('^POCKET'), 'Herausziehen der Karte sofort bemerkt'); shot('karte_raus')
rein(); see('^test NEU', 30); print('ok   Karte wieder erkannt, gleicher Ordner'); shot('karte_rein')
raus(); rein(); tap('^b_blau.heic auswählen$'); tap('^Verschieben ↑$'); time.sleep(6); is_(cnt('^b_blau') == 0, 'direkt nach dem Wiedereinstecken verschoben'); shot('nach_wechsel')
tap('^test NEU'); time.sleep(1); tap('^Zurück$'); see('^test Ordner'); print('ok   Hervorhebung nach Antippen weg')
# Beide Apps gleichzeitig offen
PO = 'de.tobi.pocketorganizer'; print(adb('install', '-r', '/tmp/po.apk')); sh(f'cmd locale set-app-locales {PO} --user 0 --locales de-DE')
sh(f'am start -n {PO}/.MainActivity'); see('Tobis Pocket'); time.sleep(2)
if not find('^Kartenleser öffnen$'): tap('Menü|Menu'); tap('Deutsch')
tap('^Kartenleser öffnen$'); time.sleep(2); tap('(?i)^ok$'); tap('^Karte einlesen$', 40); see('^Pong', 60); shot('organizer')
sh(f'am start -n {PKG}/.MainActivity'); see('^test Ordner', 40); print('ok   SD FileR hat die Karte von allein zurueck'); shot('zurueck_im_filer')
sh(f'am start -n {PO}/.MainActivity'); time.sleep(4); see('Karte wurde geändert', 40); see('^Pong', 30); print('ok   Organizer hat die Karte zurueck und behaelt seine Liste'); shot('organizer2')
sh(f'am start -n {PKG}/.MainActivity'); see('^test Ordner', 40); is_(not crash(), 'kein Absturz mit beiden Apps')
tap('^Nur ein Fenster$')
# ZIP von aussen oeffnen
sh('input keyevent HOME'); sh(f'am start -n {PKG}/.MainActivity -a android.intent.action.VIEW -t application/zip -d content://{PKG}.dateien/int/Download/test.zip'); see('31 Dateien', 40); shot('von_aussen')
is_(cnt(r'^test') == 1, 'ZIP nicht doppelt abgelegt')
tap('^In eigenen Ordner entpacken$'); time.sleep(4); is_(sh(f'cat "{D}/test/Paket/Lies mich.txt"') == 'hallo', 'am Handy entpackt')
tap('^Start$'); tap('POCKET.* auswerfen$'); see('jetzt abziehen'); shot('auswurf'); tap('^Schließen$')
r = subprocess.run("""L=$(sudo losetup -Pf --show /tmp/card.img); sudo fsck.exfat -n ${L}p1; mkdir -p /tmp/k; sudo mount -t exfat -o ro ${L}p1 /tmp/k
ls /tmp/k; find /tmp/k/Saves -name a_rot.jpg -exec cmp /tmp/a_rot.jpg {} \\; -exec echo BILDGLEICH \\; ; ls /tmp/k/Paket | grep -c '^Datei'; cat "/tmp/k/Paket/Datei 70.txt" "/tmp/k/Paket/Datei 11.txt"; ls /tmp/k/Paket/tief | wc -l; find /tmp/k -name '.sdfiler*' | wc -l; ls /tmp/k/Assets/viele/common | wc -l; sudo umount /tmp/k; sudo losetup -d $L""", shell=True, capture_output=True, text=True)
print(r.stdout, r.stderr[:500]); is_('clean' in r.stdout and 'BILDGLEICH' in r.stdout and r.stdout.split()[-6:] == ['60', '70', '11', '30', '0', '300'], 'Linux sieht alles richtig auf der Karte')
# wieder da ohne Frage, dann im Betrieb abziehen
sh(f'am force-stop {PKG}'); sh(f'am start -n {PKG}/.MainActivity'); tap('^POCKET', 40); see('^Paket'); sh('echo 1 > /sys/bus/usb/devices/2-1/remove'); see('Handy-Speicher', 30); time.sleep(1)
is_(not find('^POCKET'), 'Karte nach dem Abziehen verschwunden'); shot('abgezogen')
# normale Karte, die Android selbst einbindet
sh('sm set-virtual-disk true'); time.sleep(4); disk = sh('sm list-disks').split(); sh(f'sm partition {disk[0]} public'); time.sleep(8)
vol = [l for l in sh('sm list-volumes public').splitlines() if 'mounted' in l][0].split(); see('Virtual', 30); shot('fat')
tap('^Downloads$'); tap('^lang auswählen$'); tap('^Kopieren$'); tap('^Start$'); tap('^Virtual'); tap('^Hier einfügen$'); time.sleep(5)
is_(len(sh(f'ls /storage/{vol[-1]}/lang').split('\n')) == 21, 'Ordner auf FAT32-Karte kopiert')
is_(not crash(), 'kein Absturz')
sh('cmd uimode night yes'); time.sleep(3); tap('^Start$'); shot('dunkel')
print('EMULATOR OK')
