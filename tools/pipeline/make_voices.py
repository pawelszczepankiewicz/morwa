"""Recording script for voice actors: every spoken dialogue line with the file name the game looks for.
Default: writes only tools/build/voice_script.csv (the synthetic stand-ins were dropped – they sounded wrong).
--tts: the old placeholder voices (local macOS speech + ffmpeg) into assets/voice/.

Placeholder voices for every spoken dialogue line (local macOS speech + ffmpeg, no internet).

There is one Polish system voice (Zosia); male characters get a lower pitch, so every voice profile
sounds a bit different. These are stand-ins: record real actors later with the same file names
(see assets/voice/manifest.csv) and the game picks them up unchanged.

Output: assets/voice/<profile>_<md5(text)[:12]>.mp3   (only missing files are made: safe to re-run)
        assets/voice/manifest.csv                     (file, profile, who, text) – a script for voice actors
Run:    python3 make_voices.py [--jobs 6]
"""
import csv, glob, hashlib, json, os, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

GAME = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(GAME, "assets", "voice")

# profile -> (pitch factor, tempo factor, speech rate in words per minute)
PROFILES = {
    "hero":         (0.80, 1.00, 180),
    "male_deep":    (0.70, 1.00, 170),
    "male":         (0.78, 1.02, 185),
    "male_old":     (0.74, 0.90, 160),
    "female":       (1.00, 1.00, 180),
    "female_young": (1.08, 1.04, 190),
    "female_old":   (0.94, 0.92, 165),
}
# fallback if an NPC has no "voice" in data/npcs.json
DEFAULT = "male"

# said by the dialogue window itself (memory of a beating), see scripts/ui/dialogue_view.gd
BUILTIN_NPC_LINES = [
    "Ty… Najpierw mnie pobiłeś, potem okradłeś. I jeszcze chcesz gadać?",
    "Ty… jeszcze mnie łeb boli od twojej pięści. Czego?",
]
SHARED = {"kradziez"}           # dialogues any person may speak (theft witnesses)


def key(profile, text):
    return "%s_%s" % (profile, hashlib.md5(text.encode("utf-8")).hexdigest()[:12])


def collect():
    npcs = json.load(open(os.path.join(GAME, "data", "npcs.json")))
    speakers = {}                       # dialogue file -> set of npc ids speaking it
    for nid, n in npcs.items():
        speakers.setdefault(n.get("dialogue", nid), set()).add(nid)
    people = [nid for nid, n in npcs.items() if "frames" in n]
    lines = {}                          # key -> (profile, who, text)

    def add(profile, who, text):
        lines.setdefault(key(profile, text), (profile, who, text))

    for path in sorted(glob.glob(os.path.join(GAME, "data", "dialogues", "*.json"))):
        name = os.path.splitext(os.path.basename(path))[0]
        d = json.load(open(path))
        who = people if name in SHARED else sorted(speakers.get(name, []))

        def walk(o):
            if isinstance(o, list) and len(o) >= 2 and o[0] in ("npc", "hero") and isinstance(o[1], str):
                if o[0] == "hero":
                    add("hero", "Wit", o[1])
                else:
                    for nid in who:
                        add(npcs[nid].get("voice", DEFAULT), npcs[nid]["name"], o[1])
            elif isinstance(o, dict):
                for v in o.values():
                    walk(v)
            elif isinstance(o, list):
                for v in o:
                    walk(v)
        walk(d)
    for text in BUILTIN_NPC_LINES:
        for nid in people:
            add(npcs[nid].get("voice", DEFAULT), npcs[nid]["name"], text)
    return lines


def render(item):
    k, (profile, _who, text) = item
    out = os.path.join(OUT, k + ".mp3")
    if os.path.exists(out):
        return False
    pitch, tempo, rate = PROFILES[profile]
    with tempfile.TemporaryDirectory() as tmp:
        aiff = os.path.join(tmp, "l.aiff")
        subprocess.run(["say", "-v", "Zosia", "-r", str(rate), "-o", aiff, text], check=True)
        sr = 22050
        # asetrate shifts pitch (and speed), atempo brings the speed back (times the profile's tempo)
        af = "aresample=%d,asetrate=%d,aresample=%d,atempo=%.4f" % (sr, int(sr * pitch), sr, tempo / pitch)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", aiff, "-af", af, "-ac", "1",
                        "-codec:a", "libmp3lame", "-b:a", "40k", out], check=True)
    return True


def main():
    jobs = int(sys.argv[sys.argv.index("--jobs") + 1]) if "--jobs" in sys.argv else 6
    lines = collect()
    made = 0
    script = os.path.join(GAME, "tools", "build", "voice_script.csv")
    if "--tts" in sys.argv:
        os.makedirs(OUT, exist_ok=True)
        with ThreadPoolExecutor(jobs) as ex:
            made = sum(ex.map(render, sorted(lines.items())))
        script = os.path.join(OUT, "manifest.csv")
    os.makedirs(os.path.dirname(script), exist_ok=True)
    with open(script, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["file", "profile", "who", "text"])
        for k, (profile, who, text) in sorted(lines.items(), key=lambda kv: (kv[1][1], kv[0])):
            w.writerow([k + ".mp3", profile, who, text])
    print("voices: %d lines, %d new" % (len(lines), made))


if __name__ == "__main__":
    main()
