# Kotoba

A personal iPhone app for learning the JLPT N5 vocabulary from fixed, top-to-bottom lists, with spaced review inside the lists, example sentences on demand and a podcast mode for chores and falling asleep.

## Install on the iPhone

1. Plug the iPhone in and open `Kotoba.xcodeproj` in Xcode.
2. Pick the iPhone as the run destination and press Run (⌘R). Signing uses your personal team.
3. With a free Apple ID the app stops opening after 7 days: plug in and press Run again. Progress stays on the phone, but save a backup first (Settings › Save a backup…) to be safe.

## What's where

| Path | What |
|---|---|
| `Kotoba/App` | App entry, tabs, navigation |
| `Kotoba/Model` | Word lists (`Content`), progress and spaced review (`ProgressStore`) |
| `Kotoba/Audio` | Voices, tap-to-play (`Speaker`), the podcast loop (`PodcastPlayer`, `AudioEngine`) |
| `Kotoba/Design` | Colours, fonts, the onigiri, small components |
| `Kotoba/Views` | Today, Lists, a list, today's review, Listen, Settings |
| `Kotoba/Resources/content.json` | Generated word data. Don't edit by hand |
| `Data/lists.tsv` | The 28 N5 lists |
| `Data/n5/*.tsv` | N5 words with example sentences |
| `Data/extra/` | Extra word lists, one list each |
| `Data/extra_readings.tsv` | Readings for extra words exported without one |
| `Data/extra_examples_*.tsv` | Example sentences for extra words that aren't N5 |
| `Data/renamed.tsv` | Old word id → new id, so corrected words keep their progress |
| `Tools/build_content.py` | Builds `content.json` from `Data/` |

## Changing words

Edit the TSV files in `Data/`, then run:

```bash
python3 Tools/build_content.py
```

It prints the word count per list and any problems (duplicates, kanji in kana fields, extra words without a reading).

## Keeping progress safe

- Progress lives on the iPhone in `progress.json`. Installing a new build from Xcode keeps it. Deleting the app deletes it.
- Progress is saved per word id (`kana|kanji`). Fixing an English meaning or an example sentence, adding lists or changing the design keeps it.
- When a word's kana or kanji changes, its id changes. The build script then warns that the id disappeared: add `old_id<TAB>new_id` to `Data/renamed.tsv` and the app moves the progress over at launch. Keep those lines for good.
- Every field is optional when the app reads `progress.json`, so new fields can be added without breaking old files. If a file still can't be read, the app copies it to Backups instead of overwriting it.
- Before the first change of each day the app copies `progress.json` to Backups (On My iPhone › Kotoba › Backups in the Files app, last 30 days). Settings › Restore from a backup… reads these files as well as backups saved to iCloud Drive.

## How review works

- Levels: seed (just started), sprout, young plant, bud, flower, full bloom.
- Knew it: one level up. Next review after 1, 3, 7, 14, then 30 days.
- Missed it: back to seed, due tomorrow. "Go over the missed again" repeats them in the same sitting without moving them in the schedule.
- From sprout on, reviews ask English → Japanese. From flower on, kanji appear next to the kana.
- Lists never reorder: due words are covered in place.

## Voices

The app uses the best Japanese voice installed on the phone. Download Kyoko or O-ren (Enhanced or Premium) in iOS Settings › Accessibility › Read & Speak › Voices › Japanese.

Recorded audio (for example from ElevenLabs) can replace the on-device voice: put an MP3 named after the text's UTF-8 bytes in hex (see `Voices.audioKey`) into `Kotoba/Resources/`. The app plays it instead of the synthetic voice.

## Sources

N5 lists follow the JLPT N5 vocabulary as collected by Jonathan Waller (tanos.co.uk, CC BY). Example sentences were written for this app. Extra word data is from personal exports and for personal use only.
