# How Kotoba works

Every screen and rule in detail. For a short introduction see the [README](../README.md), for the code and the word data see [development](development.md).

## How learning works

- A list is just there: nothing has to be added first. Japanese is on the left, English on the right, and every row keeps its height and place.
- Lists are learned side by side, in three rounds. Each N5 list starts with its essentials (round 1), then its everyday words (round 2), then the rest of N5 (round 3), then the words beyond N5. Today's "Next" card and the Lists tab follow round 1 through every list before round 2 starts.
- Practice and review are two things:
  - A list is practice. Swipe as often as you like: it plants new words and never grows or shrinks a plant.
  - Today's session is the review. Only there does a plant grow (knew it) or fall back to seed (missed it).
  - Session first, then practise: a word practised in a list a few minutes before its review is easy to know.
- A list is cut into groups of about ten. Under each group the dots show how this go went, and two buttons hide words for another go:
  - "Missed" hides only the words just missed. Repeat until every dot is green.
  - "All" hides the whole group and brings it back to the top of the screen.
- The top bar stays in place while scrolling:
  - Direction: hide the English (あ → A), hide the Japanese (A → あ) or Mix (each word the way that needs it: the side that is due, otherwise the side that has grown less).
  - Shuffle: mixes the words inside each group. Words never leave their group.
  - Eye: hide everything again, or show everything when all is hidden.
  - More (…): say words aloud, listen to the list, mark the rest as already known.
- Tap a hidden word to peek. Swipe the row right if you knew it, left if you missed it, also without peeking. A swipe the other way changes the answer, the same way again takes it back.
- On an open word, tap the Japanese side to hear it. The word takes the list's colour while it is said.
- Tap the English side for its card: example sentence, kanji, for a verb its casual and polite form (たべる and たべます, a tap says it), and for each direction the level, the next review, how often it was reviewed and missed, and when it was last seen.
- Each word is learned in two ways, and each way has its own level and due date:
  - あ → A (see the Japanese, guess the English) is the left side of the word's plant.
  - A → あ (see the English, guess the Japanese) is the right side.
  - An answer only counts for the side that was asked. The flower is whole once both sides have one.
- Levels per side: seed, sprout, young plant, bud, flower, full bloom.
- Practice (a swipe in a list):
  - First swipe in a direction: that side is planted as a seed and has its first review tomorrow, known or missed.
  - Knew it: nothing changes.
  - Missed it: the plant keeps its level. A side that would only come back later is in tomorrow's session instead.
  - A word that is due stays due until it is answered in Today's session.
- Today's session is the one place to go each day. Today says how many words it holds ("24 to review · 10 new") and has one button. Leaving it with every round done means the day's words are learned:
  - It holds every word that is due, in list order, and as many new words as the pace asks for (ten a day without a goal date): the next ones on the way through the lists. A word first met in a list that day joins it.
  - The words are cut into chunks of at most ten, in equal parts (twelve are six and six), so a round fits on one screen. Words and kanji have chunks of their own. A chunk never changes during the day.
  - Each chunk is two rounds, one あ → A and one A → あ. New words are shown open first, then covered. Due words start with the way more of them are due, and with A → あ when it is even: that is the way asked cold.
  - A round is passes through its chunk. The first pass is in list order, every later one in a new order. A miss means another pass through the whole chunk ("Again"), so the missed word comes back with other words in between. A pass without a miss ends the round. "Move on" leaves a round with its misses, and the chunk shows that.
  - Only the first answer of the day to a side that is due is its review. Knew it: one level up, then a wait of 1, 3, 7, 14, then 30 days. Missed it: back to seed, due tomorrow. Every later answer is practice and moves nothing, so drilling a chunk five times costs nothing.
  - Each side answers for itself. A word with only one side gets the other one in the session, as a seed that is due tomorrow. So both directions of a word come up on the same days.
  - The session can be left and continued. When it is done it offers ten more new words and Review ahead.
  - The plan is `Session` (`Kotoba/Model/Session.swift`), the page is `SessionView`.
- Review ahead, for days with time left. Once the session is done, Today and the end of the session offer it:
  - It brings up ten words at a time, the ones that would come up soonest, list by list. "Ten more" adds the next ten below.
  - An answer counts like a review: one level up or back to seed, and the next wait starts today.
  - Here a word is asked once. When both of its sides have opened up it is asked A → あ, and that answer counts for both.
  - A word opens up once at least half of its wait is over (a 3-day wait a day early, a week after 4 days, a month after 15), and never on a day it was already answered or practised. So an early answer still says something about memory.
  - The rule is `earlySides` in `ProgressStore`. The page is `ReviewAheadView`.
- Under the "Next" card, Today says how many words are in tomorrow's session so far: new words and misses of today, waits that end tomorrow, and seeds due today. That is what more new words cost.
- After the last N5 word the "Next" card goes on with the words beyond N5.
- The day's practice answers are saved (`practice` and `sayPractice` in the day's log), so a list shows where you stopped. They are dropped when the next day starts, after that day's backup: only today's are ever read, and the file stays small. Reviews are in `results` and `sayResults` and stay. Files from before this split open as they are and keep every level.
- "I already know these" starts both sides as buds.
- Kanji appear next to the kana once either side is a flower.
- The plant is drawn in `WordPlant` (`Kotoba/Design/Components.swift`). The rules are in `ProgressStore.mark`.

## All words

- Lists › All words is one page with every word of every list, to find what doesn't stick and practise only that.
- Filters, each with its count: All, Hard, Seeds & sprouts, Buds & flowers, Not started. A second menu narrows the page to one list.
- Hard: missed twice or more in review in one direction, and that direction is not a bud again yet. A word leaves Hard by growing back to a bud.
- Orders: List order, Most missed, Longest not seen, Due soonest. Words that aren't started always come last, in list order.
- A small note under the plant says why a word is where it is: 3× (missed three times), 12d (not seen for 12 days), due or 3d (days until the next review).
- Rows work as in a list: tap to peek, swipe right or left, groups of ten with "Missed" and "All". It is practice, so it plants seeds and never grows or shrinks a plant.
- The words on the page are picked when it opens and when a filter, list or order changes. During practice no row moves or disappears.
- "Listen to these" plays the words on the page in Listen.
- Nothing new is saved for this: the counts are the `reviews`, `lapses` and `last` that `progress.json` already holds for each word and direction. Only reviews count, so numbers start from the reviews already done.
- The rules are in `WordBook` and `ProgressStore.records`, the page is `AllWordsView`.

## Listen

- The Listen tab is a library that stays the same while something plays. A tap on a row plays it in the bar above the tabs, which is there on every tab. A tap on the bar, or on the row that is playing, opens the player. Pulling the player down leaves it playing.
- The player shows what is being said, with the buttons at the bottom: previous, play and next, and the options of what is playing. The sleep timer is there for everything. "Stop and close" is under More (…).
- In Chores the answer is covered until it is spoken, also in the bar and on the lock screen. Pausing uncovers it.
- The drill: English first, a moment to answer, then the Japanese twice, with the example sentence if "Examples" is on. Two modes, Chores and Sleep. Sources: today's words, everything started, one list, or the words of the All words page.
- Japanese only: the recorded example sentences at the speaker's own speed, no English, shuffled, and shuffled again each time round. The player shows the sentence in kana, and "Meaning" uncovers the English.
- A sentence plays only when every word in it has been met, in either direction. A word counts as met once it has a plant. Particles and endings (です, ます, て, の, the いる of 住んでいる, the ください of 見てください) are taken as known. A counter after a number (the 時 of 六時) is only a word when the app has it with that reading (円, 歳).
- "One new word" also lets in sentences with one word that hasn't been met.
- A word that is in no list keeps its sentence out for good (147 of the 1,369 sentences), unless "One new word" is on and it is the only one. A word written with a single kanji that is in no word list, such as 日 for day, counts as met once that kanji is started in the kanji list.
- How many sentences play grows with the lists. Going through the N5 words in learning order: 141 sentences after 300 words, 314 after 500, 734 after all 814. About 3.4 seconds a sentence, so 141 sentences are about 8 minutes.
- The words of each sentence come from `Tools/sentence_words.py` (`needs` and `outside` of an example in `content.json`). The choice is `Content.followable`, the playing is `PodcastPlayer` (`Style.sentences`).

### Conversations and stories

Something longer in Japanese only: two people talking, each line in its speaker's own voice, or one person telling a story. They are on the Listen page under "Japanese only". An episode with one speaker is a story: the app then says "story" and leaves the names out of the text.

- Each one says whether you are ready for it: "Ready" once every word in it has a plant, else "12 words to go". It is never locked.
- Each one has a level, 1 to 3, as rising bars in its row: a rough idea of how hard it is by ear before you play it.
  - It is counted, not judged: how many different words of the app the episode uses (up to 50: no point, up to 70: one, more: two) and how many kana a line has on average (up to 16: no point, up to 20: one, more: two). 0 to 1 points is level 1, 2 to 3 is level 2, 4 is level 3.
  - It doesn't know grammar or numbers: a story in the past tense or a shop full of prices gets no extra point. The voices speak at the same pace in all episodes, so pace isn't counted.
  - "Words to go" is your side of it (how many of its words you haven't met), the level is the episode's side (the same for everyone).
  - The cuts are set by the six episodes that exist. They are `LEVEL_WORDS` and `LEVEL_LINE` in `Tools/build_content.py` (`episode_level`): move them, or add a fourth step (`Episode.levels` in `Content.swift`), when harder episodes come. The bars are `LevelBars` in `ListenView.swift`.
- The player shows the whole text and follows along. "Meaning" uncovers the English of the line that is being said, and a tap on a line says it again and carries on from there.
- "Words in this conversation", under More (…) or by holding its row, opens the All words page with only the words of the conversation, on the ones not started. A swipe plants a word, and with the last one the conversation is ready.
- Speed: as spoken, 0.85× or 0.75×, at the same pitch. "Repeat" starts it again at the end instead of stopping. "Text" off hides the lines, to listen by ear: "Show this line" uncovers one line.
- Which words count is worked out as for a sentence. Of words that sound the same (私 as わたし or わたくし) one met is enough.
- Copying, to paste a line into a translator or give it to an AI: hold a line in the player, or use More (…) for the line, the sentence or the whole text. Each time there are three forms: "Japanese, as written" (with kanji, what a translator reads best), "Kana only", and "With English" (written, kana and English under each other, with the speakers' names in a conversation). "Share…" hands the same text to another app. The text is made by `Episode.copyText` and `Example.copyText` in `Content.swift`.
- The episodes use round 1 words only, and each one is ready a bit later on the way through the lists:

| Episode | Kind | Lines | Length | Words | Kana a line | Level | Ready after the first |
|---|---|---|---|---|---|---|---|
| 1 Breakfast (あさごはん) | conversation | 24 | 1½ min | 45 | 17 | 1 | 85 words (7 lists) |
| 2 Luca's day (ルカの あさと よる) | story, Taku | 17 | 1 min | 53 | 22 | 2 | 109 words (10 lists) |
| 3 Luca's room (ルカの へや) | conversation | 30 | 1½ min | 54 | 15 | 1 | 137 words (12 lists) |
| 4 At the shop (みせで) | conversation | 33 | 2 min | 55 | 16 | 1 | 194 words (17 lists) |
| 5 Sunday in town (にちようび) | story, Lily, past tense | 22 | 1½ min | 77 | 22 | 3 | 230 words (22 lists) |
| 6 Japanese class (べんきょう) | conversation | 30 | 2 min | 77 | 21 | 3 | 285 words (all 28 lists) |

- The rules are `Content.words(of:met:)` and `wordsToGo`, the playing is `PodcastPlayer` (`Style.episode`), the library is `ListenView`, the player `PlayerView`.

Adding one:

1. Write `Data/episodes/07_name.tsv` like the others. Kana only in the `kana` column. One `# speaker` line makes it a story. Keep the title and its kana short: they share one line on the Listen page. Write a word in kana in the `text` column when the voice could read its kanji another way (うち, あした).
2. Run `.venv/bin/python Tools/sentence_words.py`. It prints how many words of the app the episode uses and any word that is in no list. A word that is in a list but not in round 1 makes the episode ready much later: check `needs` in `Data/episode_words.json` against the round of each word.
3. Run `python3 Tools/generate_audio.py --episodes --dry-run` for the price, then without `--dry-run`.
4. Run `python3 Tools/build_content.py` once more: it reads the length of the episode from the new files, and prints its words, kana a line and level.

## Finishing by a date

- Settings › Goal: a date, and which words count (the 814 N5 words, or all 1,369 words of the word lists; kanji aren't counted).
- New words end three weeks before the date (`Goal.reviewDays`). A word needs reviews 1, 2, 5 and 12 days after its first meeting before it flowers, and a missed one starts again, so the last weeks are for review only.
- Today shows the pace under the "Next" card: new words a day until that last day, and how many of them are done today. It is worked out again every morning from the words that are left, so a slow week raises it and a fast one lowers it.
- It is only a pace. Nothing limits how many new words or reviews fit in a day.
- The date is a setting on the phone (`goal.on`, `goal.day`, `goal.scope`), not part of `progress.json`, so a backup doesn't carry it.
- Not every word flowers on the same day: a miss sends a word back to seed. With about 85% right, roughly 95% of the words are a bud or better three weeks after the last new word (a calculation with the app's waits, not a measurement).

## Garden

- The Garden tab is one picture of everything learned: a hillside with a bed for each list and a cherry tree for the kanji list. The 28 N5 lists have the large beds, first lists at the front. The 14 extra topic lists ("More topics") have two rows of small beds behind them, at the top of the hill. It only shows progress. Nothing is marked there.
- Every started word is one plant in its list's bed, drawn at the level of its further side: seed, sprout, young plant, bud, flower, full bloom. Flowers have the list's colour (white for the green lists). A bed fills from its front row in list order.
- A plot nobody has touched is meadow. Soil shows only for the rows that have been started, and the ground turns green under each plant as it grows, so the garden gets greener, not browner.
- Each kanji that has been started is one blossom on the tree. Butterflies come once more than 60 words flower.
- Tap a bed or the tree for the list's name and its numbers, then tap that card to open the list. Tap anywhere else to put it away.
- Plants sway and clouds drift. Nothing moves while another tab is open or when the phone is set to Reduce Motion.
- `Hillside` (in `Kotoba/Design/GardenScene.swift`) places the beds: `bedCounts` per band of hill, back to front, with the first `extraBands` bands (14 beds) for the extra lists and the rest (28 beds) for the N5 lists. A 29th N5 list or a 15th extra list would get no bed until that changes. `Garden` turns lists and progress into plants, and the picture is drawn in layers so that only plants and clouds are redrawn for each frame. The screen is `Kotoba/Views/GardenView.swift`.

## Kanji

- Lists › Kanji › N5 kanji holds the 103 kanji usually given for N5, in fixed groups of ten: numbers, money and weekdays, time, position, directions and people, body and nature, describing words, study, verbs, town.
- A row shows the character on the left, its readings and meaning on the right. Readings are in hiragana, with the ending that follows the kanji in brackets: た(べる).
- Directions: 字 → A (see the kanji, guess reading and meaning) is the left side of the plant, A → 字 (see reading and meaning, recall the kanji) the right side. Practice, levels, due dates and Today work as for words.
- On an open row, tap the kanji to hear it, and the reading side for up to three words that use it. They are words from the word lists, so a tap plays their recording.
- Kanji are not part of the three rounds, are not on the All words page and never play in Listen.
- To change one: edit `Data/kanji_n5.tsv` and run `python3 Tools/build_content.py`. Example words are named by their written form and must be words of the app. The script says so when one isn't.
- The rows are drawn in `WordRow` and `WordDetail` (`word.isKanji`).
