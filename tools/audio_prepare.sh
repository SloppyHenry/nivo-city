#!/usr/bin/env bash
# Prepares a downloaded audio file for the game: loudness normalization,
# silence trimming, conversion to 16-bit 44.1 kHz WAV (what LoopPlayer expects).
#
# Usage: tools/audio_prepare.sh <music|sfx|ui> <input> <output.wav>
# Example:
#   tools/audio_prepare.sh music assets/audio/_source/music/x.mp3 assets/audio/music/main_theme.wav
#
# Targets (integrated loudness): music -18 LUFS, sfx -20 LUFS, ui -22 LUFS.
# Afterwards add an entry to assets/audio/CREDITS.toml.
set -euo pipefail

if [[ $# -ne 3 ]]; then
	sed -n '2,10p' "$0"
	exit 1
fi

kind="$1"; input="$2"; output="$3"
case "$kind" in
	music) lufs=-18; trim="" ;;
	sfx)   lufs=-20; trim="silenceremove=start_periods=1:start_threshold=-50dB," ;;
	ui)    lufs=-22; trim="silenceremove=start_periods=1:start_threshold=-50dB," ;;
	*) echo "Unknown kind: $kind (music|sfx|ui)" >&2; exit 1 ;;
esac

# Loudness measurement needs a few seconds of audio. Short one-shots are
# peak-normalized instead (ui -9 dBFS, sfx -3 dBFS).
duration=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$input")
if awk "BEGIN{exit !($duration < 3)}"; then
	[[ "$kind" == ui ]] && peak=-9 || peak=-3
	max=$(ffmpeg -hide_banner -nostats -i "$input" -af "${trim}volumedetect" -f null - 2>&1 \
		| sed -nE 's/.*max_volume: (-?[0-9.]+) dB.*/\1/p')
	gain=$(awk "BEGIN{print $peak - ($max)}")
	ffmpeg -hide_banner -loglevel error -y -i "$input" -af "${trim}volume=${gain}dB" \
		-ar 44100 -c:a pcm_s16le "$output"
	echo "Written: $output (short file, peak ${peak} dBFS)"
	exit 0
fi

# Pass 1: measure loudness.
stats=$(ffmpeg -hide_banner -nostats -i "$input" \
	-af "${trim}loudnorm=I=${lufs}:TP=-1.5:LRA=11:print_format=json" \
	-f null - 2>&1 | sed -n '/^{/,/^}/p')
get() { echo "$stats" | grep "\"$1\"" | sed -E 's/.*: "([^"]+)".*/\1/'; }

# Pass 2: apply measured values (linear normalization, no pumping).
ffmpeg -hide_banner -loglevel error -y -i "$input" \
	-af "${trim}loudnorm=I=${lufs}:TP=-1.5:LRA=11:measured_I=$(get input_i):measured_TP=$(get input_tp):measured_LRA=$(get input_lra):measured_thresh=$(get input_thresh):offset=$(get target_offset):linear=true" \
	-ar 44100 -c:a pcm_s16le "$output"

echo "Written: $output (target ${lufs} LUFS)"
