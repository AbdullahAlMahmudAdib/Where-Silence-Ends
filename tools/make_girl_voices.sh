#!/usr/bin/env bash
# 女儿童声 v3：年幼女孩、自然、平静、熟悉而亲近、略带见到父亲的高兴。
# - 同一名女孩（XiaoyiNeural 轻快女声 + 升调 + 放慢）生成全部台词；
# - 禁止反向音频/怪物变声：仅标准 TTS 语气参数 + 轻低通柔化 + 淡入淡出；
# - 输出：
#   assets/sounds/daughter_whisper.ogg       —— 左侧一次性"爸爸……"
#   assets/sounds/final_girl_dialogue.ogg    —— 窗前最终三句（句间 1.2s 停顿）
#   assets/sounds/final_girl_line1/2/3.ogg   —— 最终三句分句切片（字幕系统逐句播放用；
#       按实测静音中点从 final_girl_dialogue.ogg 切片，语音内容零改动，
#       各段自带句首静音/句末淡出，接续播放保持原句间停顿时序）
# 响度：峰值 ≤ -6dBFS（防播放器正增益削波）、mean ≈ -22dB（雨中可闻）。
set -e
cd "$(dirname "$0")/.."

V=zh-CN-XiaoyiNeural
P="+25Hz"
R="-10%"

rm -f tools/girl_raw_1.mp3 tools/girl_raw_2.mp3 tools/girl_raw_3.mp3 \
      tools/girl_proc_1.wav tools/girl_proc_2.wav tools/girl_proc_3.wav \
      tools/girl_dialogue_concat.wav

# 1) 三句台词（同一声音、同一参数）
python -m edge_tts --voice "$V" --text "爸爸……" --pitch "$P" --rate "$R" --write-media tools/girl_raw_1.mp3
python -m edge_tts --voice "$V" --text "那些花，开得可红了。" --pitch "$P" --rate "$R" --write-media tools/girl_raw_2.mp3
python -m edge_tts --voice "$V" --text "你不是一直想见我吗？" --pitch "$P" --rate "$R" --write-media tools/girl_raw_3.mp3

# 2) 单句处理：轻低通柔化 + 0.12s 淡入 + 句尾 0.35s 淡出（自然收尾，不剪硬边）
for i in 1 2 3; do
  dur=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "tools/girl_raw_$i.mp3")
  fade_out=$(python -c "print(max(0.0, float('$dur') - 0.35))")
  ffmpeg -y -i "tools/girl_raw_$i.mp3" \
    -af "lowpass=f=4200,afade=t=in:st=0:d=0.12,afade=t=out:st=${fade_out}:d=0.35" \
    -ar 44100 -ac 1 "tools/girl_proc_$i.wav"
done

# 3) 拼接最终对话：句间 1.2s 静音（[0]+1.2s、[1]+1.2s 再 concat）
ffmpeg -y -i tools/girl_proc_1.wav -i tools/girl_proc_2.wav -i tools/girl_proc_3.wav \
  -filter_complex "[0]apad=pad_dur=1.2[a];[1]apad=pad_dur=1.2[b];[a][b][2]concat=n=3:v=0:a=1" \
  -ar 44100 -ac 1 tools/girl_dialogue_concat.wav

# 4) 响度校准（峰值 → -6dBFS；mean 报告）
normalize() {
  local in="$1" out="$2"
  local stats; stats=$(ffmpeg -i "$in" -af volumedetect -f null - 2>&1)
  local max_db; max_db=$(echo "$stats" | grep "max_volume" | sed 's/.*max_volume: //;s/ dB//')
  local mean_db; mean_db=$(echo "$stats" | grep "mean_volume" | sed 's/.*mean_volume: //;s/ dB//')
  local gain; gain=$(python -c "print(-6.0 - float('$max_db'))")
  ffmpeg -y -i "$in" -af "volume=${gain}dB" -c:a libvorbis -q:a 5 "$out"
  local stats2; stats2=$(ffmpeg -i "$out" -af volumedetect -f null - 2>&1)
  echo "$stats2" | grep -E "max_volume|mean_volume" | sed "s|^|  $out |"
}
normalize tools/girl_proc_1.wav assets/sounds/daughter_whisper.ogg
normalize tools/girl_dialogue_concat.wav assets/sounds/final_girl_dialogue.ogg

# 5) 分句切片：按实测静音段中点从拼接音频切出三句（内容零改动；切片点随
#    TTS 实际输出自动检测，不硬编码）。字幕系统逐句播放，各段自带句首静音。
python - <<'PY'
import subprocess, re
def probe(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    return r.stdout + r.stderr
out = probe(['ffmpeg', '-i', 'assets/sounds/final_girl_dialogue.ogg',
             '-af', 'silencedetect=noise=-45dB:d=0.4', '-f', 'null', '-'])
starts = [float(m) for m in re.findall(r'silence_start: ([\d.]+)', out)]
ends = [float(m) for m in re.findall(r'silence_end: ([\d.]+)', out)]
# 静音段 = 句间停顿×2 + 文件末尾收尾；取前两个静音段中点作切片点
cuts = [(s + e) / 2 for s, e in zip(starts, ends)][:2]
if len(cuts) < 2:
    print('SLICE ERROR: 未检测到两句间停顿，无法分句'); raise SystemExit(1)
subprocess.run(['ffmpeg', '-y', '-v', 'error', '-i', 'assets/sounds/final_girl_dialogue.ogg',
                '-c:a', 'copy', '-t', f'{cuts[0]:.3f}', 'assets/sounds/final_girl_line1.ogg'], check=True)
subprocess.run(['ffmpeg', '-y', '-v', 'error', '-i', 'assets/sounds/final_girl_dialogue.ogg',
                '-c:a', 'copy', '-ss', f'{cuts[0]:.3f}', '-t', f'{cuts[1]-cuts[0]:.3f}', 'assets/sounds/final_girl_line2.ogg'], check=True)
subprocess.run(['ffmpeg', '-y', '-v', 'error', '-i', 'assets/sounds/final_girl_dialogue.ogg',
                '-c:a', 'copy', '-ss', f'{cuts[1]:.3f}', 'assets/sounds/final_girl_line3.ogg'], check=True)
print('SLICE: 切片点 %.3f / %.3f' % (cuts[0], cuts[1]))
PY

rm -f tools/girl_raw_1.mp3 tools/girl_raw_2.mp3 tools/girl_raw_3.mp3 \
      tools/girl_proc_1.wav tools/girl_proc_2.wav tools/girl_proc_3.wav \
      tools/girl_dialogue_concat.wav
echo "DONE"
