"""Transcribe one recording into a single timestamped txt (faster-whisper, Hebrew turbo).

Usage:  python transcribe.py <audio file> <output.txt>

Output: a short header, then one line per speech segment:
    [HH:MM:SS.mmm --> HH:MM:SS.mmm] text
Progress goes to stderr. The last stdout line is "DONE ..." or "ERROR: ...".
Tries CUDA first. The Quadro P2200 on this PC has no float16, so int8 is used.
If CUDA fails, it starts again from scratch on CPU (int8).
"""

import os
import sys
import time

from faster_whisper import WhisperModel

# Installed on this PC: faster-whisper 1.2.1 in the global Python 3.14, and the
# ivrit-ai Hebrew turbo model (CTranslate2 format) in the Hugging Face cache.
# The model sits under the user's profile folder, so no user name is written here.
MODEL_DIR = os.path.join(
    os.environ["USERPROFILE"], ".cache", "huggingface", "hub",
    "models--ivrit-ai--whisper-large-v3-turbo-ct2",
    "snapshots", "72ad623a37947395efcc3933132353790e5a12f5",
)
MODEL_NAME = "ivrit-ai/whisper-large-v3-turbo-ct2"


def stamp(seconds):
    total_ms = int(round(seconds * 1000))
    hours, rest = divmod(total_ms, 3600000)
    minutes, rest = divmod(rest, 60000)
    secs, ms = divmod(rest, 1000)
    return f"{hours:02d}:{minutes:02d}:{secs:02d}.{ms:03d}"


def transcribe_to(audio, out_path, device, compute_type):
    model = WhisperModel(MODEL_DIR, device=device, compute_type=compute_type)
    segments, info = model.transcribe(
        audio,
        language="he",
        beam_size=5,
        vad_filter=True,
        condition_on_previous_text=False,  # avoids repeat loops on long audio
    )
    count = 0
    next_progress = 60.0
    with open(out_path, "w", encoding="utf-8", newline="\n") as out:
        out.write(f"# Source: {os.path.basename(audio)}\n")
        out.write(f"# Model: {MODEL_NAME} | language: he | {device} {compute_type}\n")
        out.write(f"# Audio length: {stamp(info.duration)}\n")
        for seg in segments:  # decoding happens while we iterate
            text = seg.text.strip()
            if not text:
                continue
            out.write(f"[{stamp(seg.start)} --> {stamp(seg.end)}] {text}\n")
            count += 1
            if seg.end >= next_progress:
                print(f"progress {stamp(seg.end)} of {stamp(info.duration)}",
                      file=sys.stderr, flush=True)
                next_progress = seg.end + 60.0
    return count, info.duration


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if len(sys.argv) != 3:
        print("ERROR: usage: transcribe.py <audio file> <output.txt>")
        return 1
    audio, out_path = sys.argv[1], sys.argv[2]
    if not os.path.isfile(audio):
        print(f"ERROR: audio file not found: {audio}")
        return 1
    started = time.time()
    try:
        count, duration = transcribe_to(audio, out_path, "cuda", "int8")
    except Exception as exc:  # no usable GPU: start again on CPU
        print(f"cuda failed ({type(exc).__name__}: {exc}); retrying on cpu",
              file=sys.stderr, flush=True)
        try:
            count, duration = transcribe_to(audio, out_path, "cpu", "int8")
        except Exception as exc2:
            print(f"ERROR: {type(exc2).__name__}: {exc2}")
            return 1
    print(f"DONE segments={count} audio={stamp(duration)} "
          f"elapsed={time.time() - started:.0f}s out={out_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
