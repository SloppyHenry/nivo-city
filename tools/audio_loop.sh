#!/usr/bin/env bash
# Cuts a seamless loop of <length> seconds from a longer recording: the first
# <fade> seconds are crossfaded with the audio that follows the loop end, so
# jumping from the end back to the start is inaudible.
#
# Usage: tools/audio_loop.sh <input> <output> <length> [fade=2] [offset=0]
# Run tools/audio_prepare.sh on the result afterwards.
set -euo pipefail

if [[ $# -lt 3 ]]; then
	sed -n '2,7p' "$0"
	exit 1
fi

input="$1"; output="$2"; len="$3"; fade="${4:-2}"; off="${5:-0}"
end=$(awk "BEGIN{print $off + $len}")
ffmpeg -hide_banner -loglevel error -y -i "$input" -filter_complex "
	[0:a]asplit=3[a][b][c];
	[a]atrim=${off}:$(awk "BEGIN{print $off + $fade}"),asetpts=N/SR/TB,afade=t=in:d=${fade}[head];
	[b]atrim=${end}:$(awk "BEGIN{print $end + $fade}"),asetpts=N/SR/TB,afade=t=out:d=${fade}[tail];
	[head][tail]amix=inputs=2:normalize=0[joint];
	[c]atrim=$(awk "BEGIN{print $off + $fade}"):${end},asetpts=N/SR/TB[body];
	[joint][body]concat=n=2:v=0:a=1[out]" -map "[out]" "$output"
echo "Loop written: $output (${len}s)"
