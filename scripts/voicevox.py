#!/usr/bin/env python3
"""やじ1行を VOICEVOX で合成して afplay で再生する。
   usage: voicevox.py "<text>" [speaker_id]
   env:   VOICEVOX_HOST (default http://127.0.0.1:50021)
"""
import os
import sys
import tempfile
import subprocess
import urllib.parse
import urllib.request

def main():
    if len(sys.argv) < 2 or not sys.argv[1].strip():
        return 0
    text = sys.argv[1]
    speaker = sys.argv[2] if len(sys.argv) > 2 else "3"  # 3 = ずんだもん(ノーマル)
    host = os.environ.get("VOICEVOX_HOST", "http://127.0.0.1:50021")

    def post(url, data=None, headers=None):
        req = urllib.request.Request(url, data=data, headers=headers or {}, method="POST")
        return urllib.request.urlopen(req, timeout=10).read()

    try:
        q = post(f"{host}/audio_query?speaker={speaker}&text={urllib.parse.quote(text)}")
        wav = post(f"{host}/synthesis?speaker={speaker}", data=q,
                   headers={"content-type": "application/json"})
    except Exception as e:
        sys.stderr.write(f"voicevox: {e}\n")
        return 1

    path = None
    try:
        with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
            f.write(wav)
            path = f.name
        subprocess.run(["afplay", path], check=False)
    finally:
        if path and os.path.exists(path):
            os.unlink(path)
    return 0

if __name__ == "__main__":
    sys.exit(main())
