"""Makes Dr. Sehat's voice clips with Microsoft's neural voices (edge-tts).

Runs on GitHub Actions (.github/workflows/voices.yml), because it needs the internet.
Reads tool/voice_lines.json and writes assets/voice/<en|ur>/<id>.mp3 and assets/voice/manifest.json.
Only lines whose text changed are made again. Hindko plays the Urdu clips.
"""
import asyncio, hashlib, json, os, sys

import edge_tts

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VOICES = {'ur': 'ur-PK-AsadNeural', 'en': 'en-IN-PrabhatNeural'}
RATE = '-5%'


async def make(text, voice, path):
    for attempt in range(4):
        try:
            await edge_tts.Communicate(text, voice, rate=RATE).save(path)
            if os.path.getsize(path) > 1000:
                return True
        except Exception as e:  # network hiccups: wait and retry
            print('  retry', attempt + 1, e, file=sys.stderr)
        await asyncio.sleep(2 + attempt * 3)
    return False


async def main():
    lines = json.load(open(os.path.join(ROOT, 'tool', 'voice_lines.json'), encoding='utf-8'))
    hpath = os.path.join(ROOT, 'assets', 'voice', 'hashes.json')
    hashes = json.load(open(hpath)) if os.path.exists(hpath) else {}
    manifest, failed = {}, []
    for lang, items in lines.items():
        folder = os.path.join(ROOT, 'assets', 'voice', lang)
        os.makedirs(folder, exist_ok=True)
        manifest[lang] = []
        for key, text in items.items():
            path = os.path.join(folder, key + '.mp3')
            h = hashlib.sha1((VOICES[lang] + RATE + text).encode()).hexdigest()
            tag = lang + '/' + key
            if hashes.get(tag) != h or not os.path.exists(path):
                print('making', tag)
                if not await make(text, VOICES[lang], path):
                    failed.append(tag)
                    if os.path.exists(path):
                        os.remove(path)
                    continue
                hashes[tag] = h
            manifest[lang].append(key)
        # clips for lines that were removed
        for f in os.listdir(folder):
            if f.endswith('.mp3') and f[:-4] not in items:
                os.remove(os.path.join(folder, f))
    json.dump(manifest, open(os.path.join(ROOT, 'assets', 'voice', 'manifest.json'), 'w'), indent=1)
    json.dump(hashes, open(hpath, 'w'), indent=1, sort_keys=True)
    print('done:', {k: len(v) for k, v in manifest.items()}, 'failed:', failed)


asyncio.run(main())
