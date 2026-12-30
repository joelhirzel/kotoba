# Development

The code, the word data and the recordings. How the app behaves is in the [guide](guide.md).

## Not in this repository

- **Recordings:** the voices I use were made with ElevenLabs. Without them the iPhone's own voice speaks. You can make your own, see [Voices](#voices).
- **Extra words:** you can add words of your own in `Data/extra/`, which git ignores, see [Your own words](#your-own-words). Without them the app has the N5 words, the kanji and all conversations.
- **Signing:** your Apple team goes in a file that git ignores, see below.

## On your own iPhone

Make a file `Config/Local.xcconfig` with your team ID (at developer.apple.com under Membership, or in Keychain Access as the Organisational Unit of your Apple Development certificate) and an app ID of your own:

```
DEVELOPMENT_TEAM = ABCDE12345
PRODUCT_BUNDLE_IDENTIFIER = com.example.kotoba
```

`Config/Kotoba.xcconfig` reads it. The simulator needs neither. Choosing a team in Xcode instead works too, but writes it into the project file: don't commit that.

With a free Apple ID the app stops opening after 7 days: plug in and press Run again. Progress stays on the phone, but save a backup first (Settings › Save a backup…) to be safe.

## What's where

| Path | What |
|---|---|
| `Kotoba/App` | App entry, tabs, navigation |
| `Kotoba/Model` | Word lists (`Content`), progress and spaced review (`ProgressStore`), the day's session (`Session`), the goal date (`Goal`), filters and orders of All words (`WordBook`) |
| `Kotoba/Audio` | Voices, tap-to-play (`Speaker`), the podcast loop (`PodcastPlayer`, `AudioEngine`), the music under it (`Music`), what can be played (`ListenSources`) |
| `Kotoba/Design` | Colours, fonts, the onigiri, small components, the garden picture (`GardenScene.swift`) |
| `Kotoba/Views` | Today with the garden, Today's session, Lists, a list, search, All words, Listen, the player, Settings |
| `Kotoba/Resources/content.json` | Generated word data, made by `Tools/build_content.py`. Not in the repository |
| `Data/lists.tsv` | The 28 N5 lists |
| `Data/n5/*.tsv` | N5 words with example sentences |
| `Data/stages.tsv` | The round of each N5 word: 1 essentials, 2 everyday, 3 the rest. Change the number to move a word |
| `Data/kanji_n5.tsv` | The N5 kanji list: kanji, readings, meaning, example words. Its order is the order in the app |
| `Data/extra/` | Your own words (not in the repository), see [Your own words](#your-own-words) |
| `Data/more_topics.tsv` | The extra topic lists ("More topics") for words that fit no N5 list |
| `Data/spoken_english.tsv` | English meanings that are said differently from how they are written |
| `Data/renamed.tsv` | Old word id → new id, so corrected words keep their progress |
| `Data/word_ids.txt` | Generated: every word id the app has had. The build stops when one is gone |
| `Data/sentence_words.json` | Generated: the words each example sentence uses. Don't edit by hand |
| `Data/episodes/` | Longer listening conversations and stories, one file each (`01_breakfast.tsv` to `06_study.tsv`). Header lines for title, kana, symbol, colour and the speakers with their voice, then a line each: who speaks, the text for the voice, kana, English. `voices.tsv` gives the ElevenLabs voice of each voice name |
| `Data/episode_words.json` | Generated: the words each episode uses. Don't edit by hand |
| `Tools/build_content.py` | Builds `content.json` from `Data/` |
| `Tools/sentence_words.py` | Works out `Data/sentence_words.json` and `Data/episode_words.json`, then runs the build |
| `Tools/check.sh` | Runs every check: word data, house rules, rules, learner, app build |
| `Tools/ui.sh`, `KotobaUITests/` | Uses the app in a simulator: a whole session, lists, search, Listen, reset, and a picture of every page |
| `Tools/ui/` | What `Tools/ui.sh` needs, and `state.py`, which puts the app into a known state to look at it |
| `Tools/review.py`, `Tools/review/` | Has another model review a pull request. What it goes by is in `Tools/review/instructions.md` |
| `Tools/factory/kotoba.ts` | Brings tickets from Linear to `main`, see [The factory](#the-factory) |
| `Tools/checks/` | Checks of Today's session on the app's own rules, and a learner simulated over 120 days. See "The rules and the learner" |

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

The picture of a list is an SF Symbol. Symbol and colour are set at the top of `Tools/build_content.py` (`N5_ORDER`, `MORE_STYLE`), those of an episode in its file.

A → あ shows only the English, so two words must not share it: write what tells them apart ("good morning (polite)", "red (adjective)"). The build names the words when they do.

Every colour has a light and a dark side (`Color(_:dark:)` in `Kotoba/Design/Theme.swift`). The app follows the iPhone, or the choice in Settings › Appearance. Pages stand on `PageBackground`, cards are `Theme.card`, and text on a filled button is `Theme.onFill`: no plain white in the views, or it glares at night.

Only Today is a picture: the garden, with a sky that follows the greeting (`GardenSky`, `Daypart`). At night the hill is the same drawing in moonlight (`colorMultiply`), with `GardenGlow`, `Fireflies` and the lantern (`Walker`) on top.

## Your own words

Put them in `Data/extra/words/` as `1.tsv`, `2.tsv` and so on, one word a line: the Japanese, a tab, the English with the reading in brackets. The build adds them after the N5 words. A word that is already an N5 word counts as that one.

```
眼鏡屋	optician (めがねや)
```

Each file becomes a list of its own. To sort the words into topics instead, add these files to `Data/extra/`, each with a header line. The id of an extra word is `mm:kana|kanji`.

| File | What |
|---|---|
| `topics.tsv` | Word id → the list it belongs to. It then sits in the N5 list of that topic, under a "More words · beyond N5" line, or in one of the extra topic lists |
| `readings.tsv` | Word → reading, for kanji words listed without one |
| `meanings.tsv` | Word id → a better English meaning |
| `examples_1.tsv` and so on | Example sentences: word id, kana, kanji, English |
| `renamed.tsv` | Old word id → new id. Also merges a word into the N5 word it repeats in another spelling |
| `spoken_english.tsv` | Like `Data/spoken_english.tsv`, for these words |
| `sentence_words.json` | Generated, like `Data/sentence_words.json` but with these words. Used when it is there |

## Keeping progress safe

- Progress lives on the iPhone in `progress.json`. Installing a new build from Xcode keeps it. Deleting the app deletes it.
- Progress is saved per word id (`kana|kanji`). Fixing an English meaning or an example sentence, adding lists or changing the design keeps it.
- When a word's kana or kanji changes, its id changes. The build script then stops and names the id: add `old_id<TAB>new_id` to `Data/renamed.tsv` and the app moves the progress over at launch. Keep those lines for good. To take a word out on purpose, with the progress on it, run the script with `--allow-removed`.
- A kanji of the kanji list has the id `kanji:` plus the character, so its readings, meaning and example words can be changed freely. Removing a kanji from `Data/kanji_n5.tsv` drops its progress.
- `progress.json` holds two maps of word id → level and due date: `words` for あ → A and `say` for A → あ. Files from before the two ways were told apart (version 1) only have `words`. They load as they are, with A → あ not started.
- Version 3 keeps the plant and changes the wait: each side also has `wait` (days between two reviews), `recovering` (missed at its last review), `reviewed` and `recent` (its last three answers). In older files a miss took a plant back to seed. When one is read, the answers in `days` give each side back the furthest it had grown, with half of the wait that belongs to it. Dates stay. The old file is kept in Backups as "before the new learning rules", and an old backup is brought up to date the same way.
- Every field is optional when the app reads `progress.json`, so new fields can be added without breaking old files. If a file still can't be read, the app says so at launch, copies it to Backups as "unreadable" and moves it out of the way instead of overwriting it.
- Before the first change of each day the app copies `progress.json` to Backups (On My iPhone › Kotoba › Backups in the Files app, last 30 days). Settings › Restore from a backup… reads these files as well as backups saved to iCloud Drive.
- Restore shows how many words the backup holds and asks first. Restore and Reset both save what was there to Backups ("before restore", "before reset"). A file without words is refused.
- Due dates are days, not moments: after a move to another time zone a word is still due on the same calendar day.
- Answers are written to the file off the main thread, the newest state only, and at the latest when the app leaves the screen. A quick run of swipes never waits for the disk.
- `session.json` beside it holds the day's chunks and which rounds are done. It is made new every day and holds no progress: without it only the day's place is lost.

## Voices

Without recorded audio the app uses the best Japanese and English voices installed on the phone. Download Kyoko or O-ren (Enhanced or Premium) in iOS Settings › Accessibility › Read & Speak › Voices › Japanese.

Recorded audio replaces the on-device voices. For each text the app looks for an MP3 named after the text's UTF-8 bytes in hex (see `Voices.audioKey`) and plays it when it is there. The file of an English meaning has "en-" in front.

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

The English meanings that Listen says are made apart too, with the same voice, so one person speaks both languages:

```
python3 Tools/generate_audio.py --english --dry-run
python3 Tools/generate_audio.py --english --only "to take (a photo)"   # one meaning, to listen to
python3 Tools/generate_audio.py --english
```

The file is named after the meaning as the app shows it, but what is said can differ. The voice leaves out "(polite)", so brackets are turned into plain speech: "good morning, polite" (`spoken_english`). `Data/spoken_english.tsv` holds the meanings that need wording of their own, or a pronunciation between slashes, such as `/wɪnd/`. After changing a line there, run it again: only that meaning is made.

All 1,369 meanings were made on 28 Dec 2026 for about 7,900 credits. A short borrowed word (pizza, notebook) can come out with a Japanese accent: spelling out its pronunciation in that file fixes it.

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

## Music

The music under the word drill is one file per style, `music-guitar.m4a` and so on, in `Kotoba/Resources/Audio/` and so not in the repository. A style without a file isn't offered, and without any file the player has no Music button. The four tracks were made with ElevenLabs Music (`eleven_music_v2_5`, 3 minutes, instrumental) on 28 Dec 2026.

`Tools/prepare_music.py` makes a track fit: one level from start to end, the same loudness as the others, and the end blended into the beginning so it repeats without a seam.

```
.venv/bin/python Tools/prepare_music.py guitar guitar.mp3
```

A new style is a case in `Music` (`Kotoba/Audio/Music.swift`) and its file. `Music.volume` sets how far the music stays below the voice, `MusicBed` plays it.

## Checks

```bash
Tools/check.sh
```

runs all of them and takes about two minutes:

- The word data builds, and no word id is gone.
- `Tools/checks/house.py`: there is no emoji in the app and its word data, every colour comes from the theme, and the text colours of the theme can be read on what they stand on, in light and dark (4.5 to 1, as WCAG asks for small text). The script has the list of these pairs. It doesn't see which pair a view picks, nor a colour that a view makes paler with `opacity`, so a new pair has to be added to the list. Some are too pale today, such as white on the chip that is picked in All words. They are listed as `KNOWN`, and can only get better (KOT-17).
- `Tools/checks/review_rules.py`: how `Tools/review.py` rates the risk of a change, and what it makes of the rounds. What is green merges without the maintainer, so a new rule there needs a case here.
- The rules and the simulated learner below.
- The app and its UI tests build without a warning, with that word data in the app.

GitHub does this for every pull request and every push to `main` (`.github/workflows/checks.yml`), in two halves:

- **checks**, required for a merge: `Tools/check.sh rules` on Linux. The word data, the house rules, the review's rules, the rules and the learner need no Mac.
- **app**, not required: `Tools/check.sh app` on one of GitHub's Macs. Often none is free, and then it is cancelled after a while. That is why the whole of `Tools/check.sh`, and `Tools/ui.sh` for what can be seen, run on the maintainer's Mac before a merge.

### Using the app

```bash
Tools/ui.sh
```

taps and swipes through the app in a simulator of its own, "Kotoba checks", and checks both the screen and what was saved. It takes about five minutes. The pictures of every page, in light and dark, are in `build/check/screens`.

- Each test starts the app in a throwaway folder with progress made for it (`KOTOBA_HOME`, debug builds only), so it never touches saved progress.
- Settings are given at the start, such as ten words a day, and nothing is remembered between tests.
- On the nine main pages, which `ScreenTests` goes through in light and dark, Xcode looks for buttons without a name for VoiceOver and for buttons too small for a finger. What it says about contrast and cut-off text isn't asked for: tried on 30 Dec 2026, it reported text that is fine, and called text that is too pale nearly good enough.
- `Tools/ui.sh compare` then takes the same pictures of `main` and names those of these pages that look different, with both side by side in `build/check/changed.png`. One pixel is enough, unless it is only the least bit lighter or darker. For that the app stands still while the pictures are taken (`-debug.still`, debug builds only): no wind in the garden, no blinking. The pictures of `main` are kept for a day. It needs a checkout without recordings and words of its own, such as a worktree.
- `python3 Tools/ui/state.py prepare weeks` puts the same simulator into a known state to look around by hand, and `state.py saved` shows what changed. How an agent does that is in `.claude/skills/verify/`.

### The rules and the learner

`Tools/checks/run.sh` compiles the app's model files (`Kotoba/Model`) into small command-line programs and runs them in a temp folder, away from the app's data, on a Mac or on Linux.

```bash
Tools/checks/run.sh
```

- The rules, one case each: how plants and waits move, which side an answer counts for, what a day holds, keeping going, a new day, a file from before version 3, polite forms.

```bash
Tools/checks/run.sh learner
```

- Also a learner who does the session for 120 days, used four ways (every day, with "Keep going" once a day, with weekends off, with a week's break), each with two kinds of memory. `Tools/checks/run.sh learner 365` does the same for a year.
- Every day it checks that no day has more than 20 words, that due words come before new ones, that no plant shrinks and that a miss leaves the other side alone. It prints the swipes a day, and fails when it finds a problem.
- How the learner remembers and forgets is an assumption, set in `Tools/checks/learner/main.swift`. The numbers show how the load develops, not what a real day will be.

### The review

```bash
Tools/review.py 12
```

has Codex review pull request 12 and writes the result under it. The changes are written with Claude, so the reviewer is a model of another maker: it doesn't share the author's reasons or blind spots.

- GPT-6.2 Sol reviews a change, unless it touches one of the files in `CAREFUL_FILES` (`Tools/review.py`): those that save, grade and plan progress, the views that tell them to, and the words. These go to GPT-6.3 Astra, which is stronger and dearer. A new view that calls something in `ProgressStore` that changes progress belongs on that list. On 30 Dec 2026 Sol reviewed a change of the factory again in which Astra had found 12 things to fix. It found ten of them, and two more. It missed two rare ones.
- It gets the app as it is on `main`, the app with the change, and what the author says. The rules it goes by come from `main`, and so does the script itself, so a change can't bring its own.
- It works on copies in a temp folder, without network and without a view of the home folder. It can run the rules and add cases of its own there, but not build the app.
- What it finds is one of three things. **Stop:** it must not be merged like this, because progress is lost, something wrong is learned, something private gets out, the app or a tool is broken in normal use, or a check gets weaker. **Fix:** true, but nobody is harmed. The author mends it, without another review when that is a green change of at most 20 lines itself (tests that are added not counted) and touches every file that something was found in. Otherwise, and when the author answers instead, the reviewer looks once more, and small things it finds then stay, or there would always be one more. **Note:** good to know.
- The status "review" on the commit is green when there is nothing to fix, and waits when only small things are left. A commit is reviewed once: a second run on it needs an answer under the review first, or the maintainer's word after three failed rounds. Otherwise it only repeats the result.
- Each round starts fresh and gets the earlier reviews and answers to read. A round fails only when something stops the change. After three of these since the last time there was nothing to fix, the maintainer decides.
- The review names the risk of the change. `risk` in `Tools/review.py` goes by the files and the lines it touches, and the highest counts. The reviewer can raise it, never lower it, and what was raised once stays so.

  | | What | A look at the app | Merge |
  |---|---|---|---|
  | **green** | at most 80 lines in pages that are there, documents, new lines in the guide, and tests and cases that are added | the ticket, and pages that look different | by itself |
  | **yellow** | more than that, a new page, where words are answered, what all pages share, sound, what is played or spoken, Japanese text, a question that asks first, what a page keeps with `@AppStorage`, a line of the guide or of this page, a test that changes | also what shares a part with it | the maintainer |
  | **red** | progress, the session, the model, word data, tools, checks, house rules, and everything that isn't listed | also a round through the app | the maintainer |

  In a page, every line about progress counts as red but for names that are known only to show something (`SHOWN`) or to look up a word (`ASKED`). So a new name in `ProgressStore` makes a change red until it is on one of these lists. It is a rule about lines, and no proof: a page can also do harm in a line that doesn't mention progress. That is what the reviewer and the agent that uses the app are for.
- Only pull requests from this repository by the maintainer's account are reviewed, because the reviewer runs what is in them.
- `Tools/review.py --local` reviews the commits of a checkout before there is a pull request, and only prints the result. It goes by the rules in that checkout, so a change to the review can be tried before it counts.

It needs `gh`, signed in as the maintainer, and `codex`. One review runs at a time.

## The factory

`Tools/factory/kotoba.ts` is a [T3 Code workflow](https://github.com/pingdotgg/t3code/blob/main/docs/user/workflows.md) that takes a ticket from Linear to `main`. It runs on the maintainer's Mac while T3 Code is open.

A ticket in "Todo" that the maintainer wrote is one that may be started. Each minute the workflow looks whether there is one, takes the oldest (of the newest 200 open tickets, more it doesn't see), and works on one at a time:

1. An agent does the ticket in its own copy of the code and opens a pull request. When the ticket can be read in two ways, or touches what the maintainer wants to be asked about, it asks first.
2. `Tools/check.sh` runs on what is on GitHub, and `Tools/ui.sh` too when the app has changed. Which of the main pages look different from `main` is passed on to 4 and shown in its report.
3. `Tools/review.py` has the other model review it.
4. When the app has changed, another agent uses it, the longer the higher the risk. Its report goes under the pull request. It begins with what the maintainer decides by: pictures of the page before and now, with a short video when something moves, or an example when there is nothing to see. A bug that is on `main` in the same way, and that the ticket isn't about, doesn't count against the change. Unless it has a ticket it gets one in "Backlog", where it waits until the maintainer moves it to "Todo". No ticket is written when the open ones can't all be read, because there are 200 or more or Linear doesn't answer, or when Linear doesn't take the new one. The comment under the first ticket then names the bug, and it takes someone to write the ticket.
5. A green change merges by itself. With yellow and red the maintainer is asked before the merge, and can also have something changed. So they are with a green one when they have answered or decided something since it was handed in, or when the app has changed and a picture of before or of now is missing.
6. What has merged by itself is shown to the maintainer afterwards, under "Needs you" with its pictures, for a week. No other ticket waits for that. "Take it back" makes a pull request that undoes it, runs the checks, merges it, and puts the ticket back to "Backlog". When something newer builds on it, the checks fail without it, or that pull request does anything else, the ticket says so, and someone has to do it by hand.

Everything else that is found goes back to the agent that wrote the change, and it starts again at 2. After three failed rounds the maintainer decides. Small things from the review go back, too, but aren't a failed round. When `main` has moved, it is merged into the branch and the checks run again, but the rest isn't repeated. A ticket that is stopped goes back to "Backlog".

The ticket tells the story: a short comment when a pull request is there, when something goes back to the agent and why, when a question or the merge waits for the maintainer, and at the end. The pull request has the evidence: the review and the report with the pictures. The comments come from the maintainer's own account, so they begin with "Factory:", which a comment by hand shouldn't. By that an agent that starts the ticket over knows them as notes and not as the maintainer's words, and the one that uses the app doesn't get them at all. What the maintainer writes in an answer in T3 Code goes under the ticket, too. When Linear can't be reached, a comment is left out and the work goes on. A pause isn't told there.

**At night** an agent goes through the whole app as it is on `main` (`kotoba-tour`), because by day each change is only looked at for itself. It begins with what was merged since the last time. What is broken gets a ticket in "Backlog", five at most. When there is more, a ticket couldn't be written, or it didn't get through the whole app, it goes again the next night. It starts in the first hour between 23:00 and 7:00 in which the Mac is awake with T3 Code open, once a night, and only when something was merged. There is one simulator for all, so a ticket that needs it waits for the tour, and the tour for a ticket.

Questions are in T3 Code under Workflows, "Needs you", and only there they can be answered: what is written under a ticket is read when the work on it starts, not later. Each agent's chat can be opened from its run there, too.

- **Setting it up:** `gh` 2.99 or newer (it uploads the pictures), Settings › Labs › Workflows, Linear under Settings › Source control & issues with its team bound to this project (new tickets have to land in "Backlog" there, as is usual, and not in "Todo"), then, in the folder of this repository, `sed "s|REPOSITORY|$PWD|" Tools/factory/kotoba.ts > ~/.t3/workflows/kotoba.ts`. T3 Code runs that copy, so a change counts only once that has run again. Run it when no ticket is on its way (`t3 workflow list` shows no `kotoba-ticket` that is running, waiting or paused): a ticket that is on its way can't go on with other steps than it began with. The workflow takes `Tools/review.py` from `main`, so when both change, merge and install at the same time.
- **Switching it off:** move `kotoba.ts` out of that folder once no ticket is on its way. In a hurry, turn Workflows off in Labs, which pauses every run.
- **A run that is paused** couldn't go on: no network, or an allowance is used up. `t3 workflow show <run>` says why. When it was an agent, open its chat first: it may have gone on by itself, and "Resume" would start a second one.
- **What was decided** about each ticket, and at which risk: `t3 workflow store list kotoba/`.
- **Being asked about everything again:** in `kotoba.ts`, take out the block that begins with "Green merges by itself", and install it.

## Sources

- The N5 lists follow the JLPT N5 vocabulary as collected by [Jonathan Waller](https://web.archive.org/web/20200728231522/http://www.tanos.co.uk/jlpt/jlpt5/vocab/), sorted into topics and rounds and added to for this app. He shares it under [Creative Commons BY](https://web.archive.org/web/20251114165345/https://www.tanos.co.uk/jlpt/sharing/). His site, tanos.co.uk, was offline on 29 Dec 2026, so the links go to archived copies.
- Example sentences, conversations and stories were written for this app.
- The JLPT has published no kanji list since 2010. The 103 kanji are the set most unofficial N5 lists share (checked against nihongomaster.com, 12 Dec 2026). Readings are limited to the ones N5 words use.
