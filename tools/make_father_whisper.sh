#!/usr/bin/env bash
# 生成童声"爸爸……"（可复现）：edge-tts 神经语音 + ffmpeg 后期处理。
# 依赖：python + edge-tts（pip install edge-tts）、ffmpeg。
# 输出：assets/sounds/father_whisper.ogg（1.0s、单声道、低通 3200Hz、轻声渐入渐出）

set -e
cd "$(dirname "$0")/.."

RAW=tools/father_whisper_raw.mp3
OUT=assets/sounds/father_whisper.ogg

# 1) 神经语音合成：zh-CN-XiaoyiNeural（儿童音色）+ 升调 25Hz（更年幼）+ 语速 -12%（迟疑）
python -m edge_tts --voice zh-CN-XiaoyiNeural --text "爸爸" --pitch +25Hz --rate -12% --write-media "$RAW"

# 2) 后期：1.5x 加速（1.5s→1.0s）、低通 3200Hz（墙后闷感）、
#    起音 0.12s 渐入（轻声不确定）、尾音 0.3s 渐弱（孤单）、音量 +1.6 倍
ffmpeg -y -i "$RAW" -af "atempo=1.5,lowpass=f=3200,afade=t=in:st=0:d=0.12,afade=t=out:st=0.70:d=0.30,volume=1.6" \
  -ar 44100 -ac 1 -c:a libvorbis -q:a 5 "$OUT"

rm -f "$RAW"
echo "DONE: $OUT"
