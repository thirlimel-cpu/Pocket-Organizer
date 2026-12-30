#!/bin/bash
# exFAT-Treiber der App gegen mkfs/fsck und den Linux-Kernel pruefen
set -e; export LC_ALL=C.UTF-8; unset JAVA_TOOL_OPTIONS _JAVA_OPTIONS
CP=${1:-/tmp/cls2}; W=$(mktemp -d); T="java -Dsun.jnu.encoding=UTF-8 -Dfile.encoding=UTF-8 -cp $CP de.tobi.sdfiler.ExTest"
check() { fsck.exfat -n "$1" > $W/fsck.txt 2>&1 && grep -q clean $W/fsck.txt && echo "ok   fsck sauber" || { cat $W/fsck.txt; exit 1; }; }
for cs in 4K 32K 128K 512; do for seed in 1 2 3; do
  echo "== Cluster $cs, Lauf $seed"
  rm -rf $W/m $W/i; mkdir $W/m; truncate -s 300M $W/i; mkfs.exfat -c $cs -L POCKET $W/i > /dev/null
  $T rand $W/i $W/m $seed 1200; check $W/i
done; done
if sudo -n true 2>/dev/null && { sudo modprobe exfat 2>/dev/null || grep -q exfat /proc/filesystems; }; then
  mkdir -p $W/k; sudo mount -o loop,uid=$(id -u),gid=$(id -g),iocharset=utf8 $W/i $W/k
  diff -r $W/m $W/k && echo "ok   Linux-Kernel liest alles gleich"
  # Kernel loescht, legt an und fragmentiert, danach liest und schreibt die App weiter
  find $W/k -type f | awk 'NR%3==0' | while read -r f; do rm "$f"; done
  mkdir -p "$W/k/vom Kernel/tief"; for i in $(seq 1 400); do head -c $((i*777)) /dev/urandom > "$W/k/vom Kernel/tief/Datei $i.bin"; done
  truncate -s 100000 "$W/k/vom Kernel/leer.bin"
  rm -rf $W/m2; cp -r $W/k $W/m2; sudo umount $W/k
  $T dump $W/i $W/m2; check $W/i
  # Mit MBR-Partition wie auf einer gekauften Karte
  truncate -s 200M $W/p; echo '2048,,7' | sfdisk -q $W/p; L=$(sudo losetup -Pf --show $W/p); sudo mkfs.exfat -c 128K ${L}p1 > /dev/null; sudo losetup -d $L
  rm -rf $W/m; mkdir $W/m; $T rand $W/p $W/m 9 800; L=$(sudo losetup -Pf --show $W/p); sudo fsck.exfat -n ${L}p1 | grep clean; sudo losetup -d $L; echo "ok   mit Partitionstabelle"
else echo "HINWEIS: Kernel-Gegenprobe hier nicht moeglich"; [ -z "$CI" ]; fi
for n in 0 1 2 3 5 8 13 40 77 150 333 1000; do cp $W/i $W/c; $T crash $W/c $n; done
echo "EXFAT OK"
