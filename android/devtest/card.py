"""Legt die Testkarte an: gleiche Dateien wie im Emulator-Test."""
import os, sys
R = sys.argv[1]
def w(p, b):
    os.makedirs(os.path.dirname(f'{R}/{p}'), exist_ok=True); open(f'{R}/{p}', 'wb').write(b)
core = lambda p, v: ('{"core":{"metadata":{"platform_ids":["%s"],"author":"x","url":"","version":"%s","date_release":"2020-01-01"}}}' % (p, v)).encode()
w('Cores/GuardianSoul.NintendoDS/core.json', core('nds', '0.0.1')); w('Assets/nds/GuardianSoul.NintendoDS/nds_boot.bin', bytes(12288))
w('Assets/nds/common/Spiel.nds', os.urandom(3_000_000)); w('Platforms/nds.json', b'{}')
w('Cores/leer.Pong/core.json', core('pongtest', '1.0')); w('Assets/pongtest/common/.keep', b''); w('Platforms/pongtest.json', b'{}')
w('Saves/nds/common/Spiel.sav', os.urandom(512))
for i in range(300): w(f'Assets/viele/common/Spiel Nummer {i} mit laengerem Namen.rom', os.urandom(500 + i))
