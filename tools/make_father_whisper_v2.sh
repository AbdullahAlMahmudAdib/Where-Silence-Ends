#!/usr/bin/env bash
# 童声 v2：响度链路重构（配合 CLAMPED 衰减模型 unit_size 6 + 播放器 vol +5）。
# 音频 max -6dBFS（防播放器正增益削波）、mean -22dB，轻声感由包络保留。
set -e
cd "$(dirname "$0")/.."

RAW=tools/father_whisper_raw.mp3
OUT=assets/sounds/father_whisper.ogg

python -m edge_tts --voice zh-CN-XiaoyiNeural --text "爸爸" --pitch +25Hz --rate -12% --write-media "$RAW"
ffmpeg -y -i "$RAW" -af "atempo=1.5,lowpass=f=3200,afade=t=in:st=0:d=0.12,afade=t=out:st=0.70:d=0.30,volume=2.0" \
  -ar 44100 -ac 1 -c:a libvorbis -q:a 5 "$OUT"
rm -f "$RAW"
echo "DONE"
