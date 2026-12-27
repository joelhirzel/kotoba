# Development

The code, the word data and the recordings. How the app behaves is in the [guide](guide.md).

## Not in this repository

- **Recordings:** the voices I use were made with ElevenLabs. Without them the iPhone's own voice speaks. You can make your own, see [Voices](#voices).
- **Extra words:** I add words of my own, which are for personal use. Without them the app has the N5 words, the kanji and all conversations. The files named `Data/extra…` below belong to this part.

## On your own iPhone

With a free Apple ID the app stops opening after 7 days: plug in and press Run again. Progress stays on the phone, but save a backup first (Settings › Save a backup…) to be safe.

## What's where

| Path | What |
|---|---|
| `Kotoba/App` | App entry, tabs, navigation |
| `Kotoba/Model` | Word lists (`Content`), progress and spaced review (`ProgressStore`), the day's session (`Session`), the goal date (`Goal`), filters and orders of All words (`WordBook`) |
| `Kotoba/Audio` | Voices, tap-to-play (`Speaker`), the podcast loop (`PodcastPlayer`, `AudioEngine`), what can be played (`ListenSources`) |
| `Kotoba/Design` | Colours, fonts, the onigiri, small components, the garden picture (`GardenScene.swift`) |
| `Kotoba/Views` | Today, Today's session, Lists, a list, All words, Review ahead, Garden, Listen, the player, Settings |
| `Kotoba/Resources/content.json` | Generated word data, made by `Tools/build_content.py`. Not in the repository |
| `Data/lists.tsv` | The 28 N5 lists |
| `Data/n5/*.tsv` | N5 words with example sentences |
| `Data/stages.tsv` | The round of each N5 word: 1 essentials, 2 everyday, 3 the rest. Change the number to move a word |
| `Data/kanji_n5.tsv` | The N5 kanji list: kanji, readings, meaning, example words. Its order is the order in the app |
| `Data/extra/` | Extra word lists (not in the repository, like all `extra` files) |
| `Data/extra_readings.tsv` | Readings for extra words exported without one |
| `Data/extra_examples_*.tsv` | Example sentences for extra words that aren't N5 |
| `Data/extra_topics.tsv` | The list each extra word that isn't N5 belongs to. Change the topic to move a word |
| `Data/more_topics.tsv` | The extra topic lists ("More topics") for words that fit no N5 list |
| `Data/extra_meanings.tsv` | Better English meanings where the extra word list is cut off or misleading |
| `Data/renamed.tsv` | Old word id → new id, so corrected words keep their progress |
| `Data/extra_renamed.tsv` | The same for extra words: merges one into the N5 word it repeats in another spelling |
| `Data/sentence_words.json` | Generated: the words each example sentence uses. Don't edit by hand. `extra_sentence_words.json` is the same with the extra words, and is used when it is there |
| `Data/episodes/` | Longer listening conversations and stories, one file each (`01_breakfast.tsv` to `06_study.tsv`). Header lines for title, kana, picture, colour and the speakers with their voice, then a line each: who speaks, the text for the voice, kana, English. `voices.tsv` gives the ElevenLabs voice of each voice name |
| `Data/episode_words.json` | Generated: the words each episode uses. Don't edit by hand |
| `Tools/build_content.py` | Builds `content.json` from `Data/` |
| `Tools/sentence_words.py` | Works out `Data/sentence_words.json` and `Data/episode_words.json`, then runs the build |
| `Tools/checks/` | Checks of Today's session on the app's own rules, and a learner simulated over 100 days. See "Checking the rules" |

## Changing words

Edit the TSV files in `Data/`, then run:

```bash
python3 Tools/build_content.py
```

It prints the word count per list and round, and any problems (duplicates, kanji in kana fields, N5 words without a round, extra words without a reading or without a topic).

After adding or changing a word or an example sentence, also run the sentence tool. It works out which words each sentence uses, for "Japanese only" in Listen, and runs the build itself. It needs a Japanese word splitter that nothing else here needs:

```bash
python3 -m venv .venv && .venv/bin/pip install fugashi unidic-lite
```

```bash
.venv/bin/python Tools/sentence_words.py
```

The build says when a sentence has no word list yet. Until the tool has run, that sentence is left out of Japanese only and everything else works.

The picture and colour of each list are set at the top of `Tools/build_content.py` (`EMOJI`, `N5_ORDER`, `MORE_STYLE`).

The background is plain cream everywhere. The coloured top of Today is drawn in `Kotoba/Design/Sky.swift`: a sky that follows the greeting (morning, day, evening) with the sun or moon behind the mascot, ending in a soft hill of the page's cream. Lists has the quiet version: the same sky and hill, nothing in the sky, a smaller mascot. Colours and shapes are at the top of that file.

Extra words that aren't N5 sit in the N5 list of their topic, after the N5 words and under a "More words · beyond N5" line, or in one of the extra topic lists.

## Keeping progress safe

- Progress lives on the iPhone in `progress.json`. Installing a new build from Xcode keeps it. Deleting the app deletes it.
- Progress is saved per word id (`kana|kanji`). Fixing an English meaning or an example sentence, adding lists or changing the design keeps it.
- When a word's kana or kanji changes, its id changes. The build script then warns that the id disappeared: add `old_id<TAB>new_id` to `Data/renamed.tsv` and the app moves the progress over at launch. Keep those lines for good.
- A kanji of the kanji list has the id `kanji:` plus the character, so its readings, meaning and example words can be changed freely. Removing a kanji from `Data/kanji_n5.tsv` drops its progress.
- `progress.json` holds two maps of word id → level and due date: `words` for あ → A and `say` for A → あ. Files from before the two ways were told apart (version 1) only have `words`. They load as they are, with A → あ not started.
- Every field is optional when the app reads `progress.json`, so new fields can be added without breaking old files. If a file still can't be read, the app says so at launch, copies it to Backups as "unreadable" and moves it out of the way instead of overwriting it.
- Before the first change of each day the app copies `progress.json` to Backups (On My iPhone › Kotoba › Backups in the Files app, last 30 days). Settings › Restore from a backup… reads these files as well as backups saved to iCloud Drive.
- Restore shows how many words the backup holds and asks first. Restore and Reset both save what was there to Backups ("before restore", "before reset"). A file without words is refused.
- Due dates are days, not moments: after a move to another time zone a word is still due on the same calendar day.
- Answers are written to the file off the main thread, the newest state only, and at the latest when the app leaves the screen. A quick run of swipes never waits for the disk.
- `session.json` beside it holds the day's chunks and which rounds are done. It is made new every day and holds no progress: without it only the day's place is lost.

## Voices

Without recorded audio the app uses the best Japanese voice installed on the phone. Download Kyoko or O-ren (Enhanced or Premium) in iOS Settings › Accessibility › Read & Speak › Voices › Japanese.

Recorded audio replaces the on-device voice for Japanese. For each text the app looks for an MP3 named after the text's UTF-8 bytes in hex (see `Voices.audioKey`) and plays it when it is there. English stays on the phone's voice.

- A tap in a list plays the recording at the speaker's own pace.
- Listen plays it at the chosen speed: 1× is the speaker's own pace, 0.9× is 10% slower at the same pitch (`AudioEngine.stretch`). Sleep mode never goes above 0.85×.

`Tools/generate_audio.py` makes those files with ElevenLabs (voice Lily, model `eleven_v4`) into `Kotoba/Resources/Audio/`, one per word and one per example sentence:

```
python3 Tools/generate_audio.py --dry-run     # what is missing and roughly what it costs
python3 Tools/generate_audio.py --limit 5     # a few files first
python3 Tools/generate_audio.py               # everything that is missing
python3 Tools/generate_audio.py --check       # clips with an odd length, to listen to
```

It needs `ELEVENLABS_API_KEY` in the environment, in `.env.local` or in `.env` (both ignored by git, never open or share them). The key in `.env` was made by `npx -y @elevenlabs/cli@latest onboard init`. `Data/audio.json` records which voice and model made each file, so a run can be resumed and a changed voice makes the files again. After changing a word's kanji or example, run it again for the new text.

All 2,715 clips were made on 11 Dec 2026 (75 MB, about 76 minutes of audio).

The readings of the kanji list were added on 12 Dec 2026 and have no clips yet: the on-device voice reads them. The dry run shows what making them would cost (94 files, about 206 credits).

The lines of the conversations and stories are made apart from the words, each with the voice of its speaker (`Data/episodes/voices.tsv`: Lily, and Taku for the second speaker):

```
python3 Tools/generate_audio.py --episodes --dry-run
python3 Tools/generate_audio.py --episodes --speaker B --limit 1   # one line of a new voice first
python3 Tools/generate_audio.py --episodes
```

A line's file is named after a fingerprint of voice and text (`audio` of the line in `content.json`), because both speakers can say the same words. Episode 1 was made on 13 Dec 2026: 24 clips, 415 characters, 165 credits as ElevenLabs reported it, less than the 208 the dry run guessed.

If a line is read wrongly, write the word in kana in the `text` column of that line, run the sentence tool and then `generate_audio.py --episodes`: only the changed line is made.

If a word is read wrongly (the voice picks the reading of a kanji itself):

1. Add its `(kana, kanji)` pair to `SAY_KANA` at the top of `Tools/build_content.py`, so the kana is spoken instead.
2. Run `python3 Tools/build_content.py`, then `python3 Tools/generate_audio.py`. Only the changed text is made.

To make one clip again with the same text, delete its MP3 and run the script. The old clip of a changed text stays in the folder until it is deleted, it is just never played.

## Checking the rules

`Tools/checks/run.sh` compiles the app's model files (`Kotoba/Model`) into small command-line programs and runs them in a temp folder, away from the app's data.

```bash
Tools/checks/run.sh
```

- The rules of Today's session, one case each: what is due, which side an answer moves, the second side being planted, the session file, chunk sizes, polite forms.

```bash
Tools/checks/run.sh learner
```

- Also a learner who does the session every day for 100 days, used four ways (from nothing, after two weeks of lists only, with weekends off, without a goal date), each as a shaky and as a sure learner.
- Every day it checks that the chunks hold exactly the due words and the pace's new words, that only a first answer moves a plant, that both sides of every answered word exist, and that Today's count for tomorrow is right. It prints the swipes a day.
- How well the two learners remember is an assumption, set in `Tools/checks/learner/main.swift`. The swipe counts show how the load grows over the weeks, not what a real day will be.

## Sources

- The N5 lists follow the JLPT N5 vocabulary as collected by Jonathan Waller ([tanos.co.uk](http://www.tanos.co.uk/jlpt/), CC BY), sorted into topics and rounds for this app.
- Example sentences, conversations and stories were written for this app.
- The JLPT has published no kanji list since 2010. The 103 kanji are the set most unofficial N5 lists share (checked against nihongomaster.com, 12 Dec 2026). Readings are limited to the ones N5 words use.
- Extra word data comes from personal exports, is for personal use only and is not in this repository.
