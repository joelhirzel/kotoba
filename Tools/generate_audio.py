#!/usr/bin/env python3
"""Makes the app's Japanese audio with ElevenLabs.

One MP3 per text the app speaks: every word (what `Word.speechText` returns in the app) and every
example sentence. A file is named after the text's UTF-8 bytes in hex, the key `Voices.audioKey`
builds in the app, so the app finds it without any list of files.

Files already made with the same voice and model are skipped: a run can be stopped and started again.

    python3 Tools/generate_audio.py --dry-run     # what would be made, and roughly what it costs
    python3 Tools/generate_audio.py --limit 5     # a few files first, to listen to
    python3 Tools/generate_audio.py               # everything that is missing
    python3 Tools/generate_audio.py --check       # list clips with an odd length, to listen to

The API key is read from ELEVENLABS_API_KEY, or from .env.local / .env in the project folder.
It is never printed and never written anywhere.
"""

import argparse
import json
import os
import re
import subprocess
import sys
import time
import ssl
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTENT = ROOT / "Kotoba" / "Resources" / "content.json"
OUT = ROOT / "Kotoba" / "Resources" / "Audio"
MANIFEST = ROOT / "Data" / "audio.json"

# Lily - Warm, Friendly, Clear: the voice Joel picked on 11 Dec 2026.
VOICE = "H7OsgnLXrI3SazKbLfLC"
MODEL = "eleven_v4"
FORMAT = "mp3_44100_128"
# Keeps a lone kanji word Japanese: without it "水" could come out in Chinese.
LANGUAGE = "ja"
API = "https://api.elevenlabs.io/v1/text-to-speech"
# Charged per character on the Starter plan for this model, as seen on the test clips.
CREDITS_PER_CHAR = 0.5



def tls_context():
    """Certificate checks always stay on. The python.org Python for macOS ships without root
    certificates until "Install Certificates.command" is run, so fall back to the system's list."""
    context = ssl.create_default_context()
    if not context.get_ca_certs() and not os.path.exists(ssl.get_default_verify_paths().openssl_cafile or ""):
        for path in ("/etc/ssl/cert.pem",):
            if os.path.exists(path):
                context.load_verify_locations(cafile=path)
                break
    return context


TLS = tls_context()

def clean(text):
    """The app takes the spaces out of Japanese before it speaks or looks up a file."""
    return text.replace(" ", "")


def key(text):
    return text.encode("utf-8").hex()


def items(scope, stage):
    """Every distinct text to speak, the most important words first: round 1, 2, 3, then the extras."""
    words = json.loads(CONTENT.read_text(encoding="utf-8"))["words"]
    if scope == "n5":
        words = [w for w in words if not w["id"].startswith("mm:")]
    if stage:
        words = [w for w in words if w.get("stage") == stage]
    words = sorted(words, key=lambda w: w.get("stage") or 9)
    seen, out = set(), []
    for w in words:
        texts = [w.get("say") or w.get("kanji") or w["kana"]]
        example = (w.get("ex") or {}).get("kanji")
        if example:
            texts.append(example)
        for t in texts:
            t = clean(t)
            if t and t not in seen:
                seen.add(t)
                out.append(t)
    return out


def load_manifest():
    if MANIFEST.exists():
        return json.loads(MANIFEST.read_text(encoding="utf-8"))
    return {}


def save_manifest(manifest):
    tmp = MANIFEST.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(manifest, ensure_ascii=False, indent=0, sort_keys=True) + "\n", encoding="utf-8")
    tmp.replace(MANIFEST)


def settings():
    return {"voice": VOICE, "model": MODEL, "format": FORMAT, "language": LANGUAGE}


def is_done(text, manifest):
    entry = manifest.get(key(text))
    if not entry or (OUT / f"{key(text)}.mp3").exists() is False:
        return False
    return all(entry.get(k) == v for k, v in settings().items())


def api_key():
    value = os.environ.get("ELEVENLABS_API_KEY")
    if value:
        return value.strip()
    for name in (".env.local", ".env"):
        path = ROOT / name
        if not path.exists():
            continue
        for line in path.read_text(encoding="utf-8").splitlines():
            m = re.match(r"\s*(?:export\s+)?ELEVENLABS_API_KEY\s*=\s*(.*)", line)
            if m:
                return m.group(1).strip().strip("'\"")
    return None


class Stop(Exception):
    """Something no retry will fix: a wrong key, no credits left, an unknown voice."""


def speak(text, secret):
    """One request. Returns the MP3 bytes, or raises Stop / RuntimeError."""
    body = json.dumps({"text": text, "model_id": MODEL, "language_code": LANGUAGE}).encode("utf-8")
    request = urllib.request.Request(
        f"{API}/{VOICE}?output_format={FORMAT}",
        data=body,
        headers={"xi-api-key": secret, "Content-Type": "application/json", "Accept": "audio/mpeg"},
        method="POST",
    )
    wait = 2.0
    for attempt in range(6):
        try:
            with urllib.request.urlopen(request, timeout=120, context=TLS) as response:
                data = response.read()
                kind = response.headers.get("Content-Type", "")
            if not kind.startswith("audio/") or len(data) < 500:
                raise RuntimeError(f"no audio came back ({kind}, {len(data)} bytes)")
            return data
        except urllib.error.HTTPError as e:
            detail = e.read().decode("utf-8", "replace")[:300]
            if e.code == 429 or e.code >= 500:
                time.sleep(wait)
                wait = min(wait * 2, 60)
                continue
            if e.code in (401, 402, 403) or "quota" in detail or "voice_not_found" in detail:
                raise Stop(f"HTTP {e.code}: {detail}")
            raise RuntimeError(f"HTTP {e.code}: {detail}")
        except (urllib.error.URLError, TimeoutError) as e:
            if attempt == 5:
                raise RuntimeError(f"network: {e}")
            time.sleep(wait)
            wait = min(wait * 2, 60)
    raise RuntimeError("still busy after six tries")


def duration(path):
    """Seconds of audio, read with macOS's afinfo. None when it can't be read."""
    try:
        out = subprocess.run(["afinfo", str(path)], capture_output=True, text=True, timeout=20).stdout
    except (OSError, subprocess.TimeoutExpired):
        return None
    m = re.search(r"estimated duration:\s*([\d.]+)", out)
    return float(m.group(1)) if m else None


def odd_length(text, seconds):
    """A clip far longer or shorter than its text suggests is worth listening to."""
    if seconds is None:
        return "can't be read"
    if seconds < 0.3:
        return "very short"
    if seconds > 1.5 + 0.6 * len(text):
        return "very long"
    return None


def check(texts):
    found = 0
    for t in texts:
        path = OUT / f"{key(t)}.mp3"
        if not path.exists():
            continue
        seconds = duration(path)
        reason = odd_length(t, seconds)
        if reason:
            found += 1
            print(f"  {reason}: {t}  ({seconds if seconds is None else round(seconds, 2)} s)  {path.name}")
    print(f"{found} clips to listen to." if found else "All clip lengths look normal.")


def main():
    parser = argparse.ArgumentParser(description="Make the app's Japanese audio with ElevenLabs.")
    parser.add_argument("--scope", choices=["all", "n5"], default="all", help="all words, or only the N5 lists")
    parser.add_argument("--stage", type=int, choices=[1, 2, 3], help="only one N5 round")
    parser.add_argument("--limit", type=int, help="make at most this many files")
    parser.add_argument("--workers", type=int, default=2, help="requests at the same time (default 2)")
    parser.add_argument("--dry-run", action="store_true", help="show what would be made, spend nothing")
    parser.add_argument("--check", action="store_true", help="list existing clips with an odd length")
    args = parser.parse_args()

    texts = items(args.scope, args.stage)
    if args.check:
        check(texts)
        return 0

    manifest = load_manifest()
    todo = [t for t in texts if not is_done(t, manifest)]
    if args.limit is not None:
        todo = todo[: args.limit]
    chars = sum(len(t) for t in todo)
    print(f"{len(texts)} texts, {len(texts) - len([t for t in texts if not is_done(t, manifest)])} already made.")
    print(f"To make now: {len(todo)} files, {chars} characters, about {round(chars * CREDITS_PER_CHAR)} credits.")
    if args.dry_run or not todo:
        return 0

    secret = api_key()
    if not secret:
        print("No API key found. Set ELEVENLABS_API_KEY, or put it in .env.local in the project folder.")
        return 1

    OUT.mkdir(parents=True, exist_ok=True)
    made, failed, stopped = [], [], None

    def one(text):
        data = speak(text, secret)
        path = OUT / f"{key(text)}.mp3"
        tmp = path.with_suffix(".part")
        tmp.write_bytes(data)
        tmp.replace(path)
        return text

    try:
        with ThreadPoolExecutor(max_workers=max(1, min(args.workers, 4))) as pool:
            jobs = {pool.submit(one, t): t for t in todo}
            for n, job in enumerate(as_completed(jobs), 1):
                text = jobs[job]
                try:
                    job.result()
                except Stop as e:
                    stopped = str(e)
                    for other in jobs:
                        other.cancel()
                    break
                except Exception as e:  # one text failing must not lose the rest
                    failed.append((text, str(e)))
                    if len(failed) >= 10:
                        stopped = "ten texts failed"
                        for other in jobs:
                            other.cancel()
                        break
                    continue
                manifest[key(text)] = {"text": text, **settings()}
                made.append(text)
                if n % 25 == 0:
                    save_manifest(manifest)
                    print(f"  {n} / {len(todo)}")
    finally:
        save_manifest(manifest)

    print(f"Made {len(made)} files in {OUT.relative_to(ROOT)}.")
    for text, why in failed:
        print(f"  failed: {text}: {why}")
    if stopped:
        print(f"Stopped early: {stopped}")
    if made:
        check(made)
    return 1 if (failed or stopped) else 0


if __name__ == "__main__":
    sys.exit(main())
