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
| `Data/extra/` | Extra word lists |
| `Data/extra_readings.tsv` | Readings for extra words exported without one |
| `Data/extra_examples_*.tsv` | Example sentences for extra words that aren't N5 |
| `Data/extra_topics.tsv` | The list each extra word that isn't N5 belongs to. Change the topic to move a word |
| `Data/more_topics.tsv` | The extra topic lists ("More topics") for words that fit no N5 list |
| `Data/extra_meanings.tsv` | Better English meanings where the extra word list is cut off or misleading |
| `Data/renamed.tsv` | Old word id → new id, so corrected words keep their progress. Also merges an extra word into the N5 word it repeats in another spelling |
| `Tools/build_content.py` | Builds `content.json` from `Data/` |

## Changing words

Edit the TSV files in `Data/`, then run:

```bash
python3 Tools/build_content.py
```

It prints the word count per list and any problems (duplicates, kanji in kana fields, extra words without a reading or without a topic).

Extra words that aren't N5 sit in the N5 list of their topic, after the N5 words and under a "More words · beyond N5" line, or in one of the extra topic lists.

## Keeping progress safe

- Progress lives on the iPhone in `progress.json`. Installing a new build from Xcode keeps it. Deleting the app deletes it.
- Progress is saved per word id (`kana|kanji`). Fixing an English meaning or an example sentence, adding lists or changing the design keeps it.
- When a word's kana or kanji changes, its id changes. The build script then warns that the id disappeared: add `old_id<TAB>new_id` to `Data/renamed.tsv` and the app moves the progress over at launch. Keep those lines for good.
- Every field is optional when the app reads `progress.json`, so new fields can be added without breaking old files. If a file still can't be read, the app copies it to Backups instead of overwriting it.
- Before the first change of each day the app copies `progress.json` to Backups (On My iPhone › Kotoba › Backups in the Files app, last 30 days). Settings › Restore from a backup… reads these files as well as backups saved to iCloud Drive.

## How learning works

- A list is just there: nothing has to be added first. Japanese is on the left, English on the right, and every row keeps its height and place.
- Above the list: hide the English (あ → A), hide the Japanese (A → あ), Mix (each word switches side at every review) or Both (nothing hidden). Shuffle breaks the order once the position has done its job.
- Tap a hidden word to peek. Swipe the row right if you knew it, left if you missed it, also without peeking. A swipe the other way changes the answer, the same way again takes it back.
- Tap an open word for its example sentence, its kanji and its level.
- Levels: seed, sprout, young plant, bud, flower, full bloom.
  - The first swipe on a word starts it: sprout (knew it) or seed (missed it), back tomorrow.
  - Due word: knew it is one level up and waits 1, 3, 7, 14, then 30 days. Missed it is back to seed, due tomorrow.
  - Word that isn't due: knew it is practice and changes nothing. Missed it sends it back to seed.
- A word has one schedule, not one per direction. Mix covers both directions over time.
- Today collects every due word from all lists, grouped by list and in list order.
- From flower on, kanji appear next to the kana.

## Voices

The app uses the best Japanese voice installed on the phone. Download Kyoko or O-ren (Enhanced or Premium) in iOS Settings › Accessibility › Read & Speak › Voices › Japanese.

Recorded audio (for example from ElevenLabs) can replace the on-device voice: put an MP3 named after the text's UTF-8 bytes in hex (see `Voices.audioKey`) into `Kotoba/Resources/`. The app plays it instead of the synthetic voice.

## Sources

N5 lists follow the JLPT N5 vocabulary as collected by Jonathan Waller (tanos.co.uk, CC BY). Example sentences were written for this app. Extra word data is from personal exports and for personal use only.
