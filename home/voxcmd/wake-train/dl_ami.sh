#!/usr/bin/env bash
# The 20 AMI far-field meeting recordings (Array1-01) into $WORK_DIR/dl/ami. Resumable.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/env.sh"
d=$WORK_DIR/dl
a=https://groups.inf.ed.ac.uk/ami/AMICorpusMirror/amicorpus
mkdir -p "$d/ami"
for m in ES2002a ES2005b ES2009c IS1001b IS1004c TS3003b TS3006c EN2001a ES2003a ES2008b ES2013c IS1002b IS1006c IS1008b TS3004b TS3007c EN2002b EN2004a EN2005a ES2014b; do
  [ -f "$d/ami/$m.wav" ] || { wget -c -q -O "$d/ami/$m.part" "$a/$m/audio/$m.Array1-01.wav" && mv "$d/ami/$m.part" "$d/ami/$m.wav"; }
done
n=$(find "$d/ami" -name '*.wav' | wc -l)
[ "$n" -eq 20 ] || {
  echo "dl_ami.sh: expected 20 meetings, found $n" >&2
  exit 1
}
echo ok >"$d/ami.done"
