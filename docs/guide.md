# How Kotoba works

Every screen and rule in detail. For a short introduction see the [README](../README.md), for the code and the word data see [development](development.md).

## How learning works

- A list is just there: nothing has to be added first. Japanese is on the left, English on the right, and every row keeps its height and place.
- Lists are learned side by side, in three rounds. Each N5 list starts with its essentials (round 1), then its everyday words (round 2), then the rest of N5 (round 3), then the words beyond N5. New words follow round 1 through every list before round 2 starts. The bar on the Lists page has a piece for each round.
- Practice and review are two things:
  - A list is practice. Swipe as often as you like: it plants new words and never grows a plant.
  - Today's session is the review. Only there does a plant grow.
- Each word is learned in two ways, and each way has its own level and date:
  - あ → A (see the Japanese, guess the English) is the left side of the word's plant.
  - A → あ (see the English, guess the Japanese) is the right side. The flower is whole once both sides have one.
- Levels per side: seed, sprout, young plant, bud, flower, full bloom. **A plant never shrinks.** What a miss changes is how soon the word comes back.
- The flower next to a word has the colour of its list, the same as in the garden.
- Kanji appear next to the kana once either side is a flower.

### Today

- Today is the garden, with the day's words on one card. The words are chosen when the app is first opened that day, and the number doesn't grow by itself.
- A day has 20 words at most (10, 20, 30 or 40 in Settings). Due words come first, a quarter of the day may be new ones. While more is due than fits, there are no new words.
- What doesn't fit waits. After a week off the day still has 20 words.
- With more due than fits, the words missed at their last review go first, then those that have waited longest for the wait they have. Between equals the day decides, so it isn't always the first list.
- "Keep going" adds about ten more, as often as you like: words still due, then up to five new ones, then words of the coming days that are far enough along.

### The session

- One page of up to ten words after the other, in the order of the lists, and in the end all of them together. Words and kanji have pages of their own. The line at the top has a piece for each page, and a tap on one opens it.
- Swipe right if you knew the word, left if you missed it. Tap a cover to peek first. A swipe the other way changes the answer, the same way again takes it back.
- **Reviews** are asked one way:
  - The side that is due. With both sides due it is A → あ, the harder one, and knowing that settles both.
  - When A → あ was missed the last time, あ → A comes first the next day, and A → あ after it.
  - After a miss, "Again" covers only the missed words, in their places. "Next" moves on at any time.
- **New words** are shown open first. A swipe to the right there says "I know this one": it becomes a bud on both sides, comes back in a week and isn't asked today. The others are asked as a whole group, both ways, in a new order after each miss.
- **All together** is the last page: every word of the day once more, in a new order. Right after its own page a word is still fresh in mind, here it has to be remembered.
  - Each word is asked the way it was asked that day, a new word A → あ. "Again" covers only the missed words.
  - A word missed here comes back tomorrow, also when it was known on its own page. Its plant stays as it is.
  - A day with a single page has none. "Keep going" ends with one for the words it added.
- Only the first answer of the day counts for the plant.
- The session can be left and continued.

### When a word comes back

| Answer | Plant | Next time |
|---|---|---|
| Known | one level up | after about 2.5 times the last wait: 1, 3, 8, 20, 50, 125 days and so on, a year at most |
| Known, though overdue | one level up | a little later than that |
| Missed | stays | tomorrow, and then after half of its last wait, a month at most |
| Missed twice in a row | stays | tomorrow, and then after a week at most |
| Known for the first time after a miss | stays | after the wait that the miss left |

- A word known early earns only its share: half of the wait must be over for the plant to grow.
- A miss in a list, or on the last page of the session, brings the word back tomorrow. Nothing else changes.
- The rules are `WordProgress.grade`, `ProgressStore.mark` and `Session.prepare`.

### In a list

- A list is cut into groups of about ten. Under each group the dots show how this go went. "Missed" hides only the words just missed, "All" hides the whole group for another go.
- The top bar: direction (あ → A, A → あ, or Mix, which asks each word the way that needs it), shuffle inside each group, hide or show everything, and More (…) for the voice, Listen, and marking the rest as already known.
- On an open word, tap the Japanese side to hear it. Tap the English side for its card: example sentence, kanji, for a verb its casual and polite form, and for each direction the level, the next review and what was counted.
- Someone who has never swiped sees the first covered row move once to each side.
- The day's practice answers are saved, so a list shows where you stopped. They are dropped when the next day starts.

### Finding a word

- The magnifier on the Lists page finds words by English, kana, kanji or Latin letters (taberu), and lists by name.
- When neither a word nor a list fits, the page says "Nothing found".

## All words

- Lists › All words is one page with every word of every list, to find what doesn't stick and practise only that.
- Filters, each with its count: All, Hard, Seeds & sprouts, Buds & flowers, Not started. A second menu narrows the page to one list.
- Hard: missed at least twice in the last three reviews of one direction. Known twice in a row, a word isn't hard any more.
- Orders: List order, Most missed, Longest not seen, Due soonest. Words that aren't started always come last, in list order.
- A small note under the plant says why a word is where it is: 3× (missed three times), 12d (not seen for 12 days), due or 3d (days until the next review).
- Rows work as in a list, and it is practice too.
- The words on the page are picked when it opens and when a filter, list or order changes. During practice no row moves or disappears.
- "Listen to these" plays the words on the page in Listen.
- The rules are in `WordBook` and `ProgressStore.records`, the page is `AllWordsView`.

## Listen

- The Listen tab is a library that stays the same while something plays. A tap on a row plays it in the bar above the tabs, which is there on every tab. A tap on the bar, or on the row that is playing, opens the player. Pulling the player down leaves it playing.
- The player shows what is being said, with the buttons at the bottom: previous, play and next, and the options of what is playing. The sleep timer is there for everything, and makes the onigiri on the Listen page sleepy. "Stop and close" is under More (…).
- In Chores the answer is covered until it is spoken, also in the bar and on the lock screen. Pausing uncovers it.
- The drill: English first, a moment to answer, then the Japanese twice, with the example sentence if "Examples" is on. Two modes, Chores and Sleep. Sources: today's words, everything started, one list, or the words of the All words page.
- Quiet music plays under the drill, so the pauses aren't empty: guitar, lo-fi, a cosy game tune or piano, or none, under "Music" in the player. It keeps the same volume all the time, goes on when a word is skipped, and fades out on a pause and with the sleep timer. Sentences, conversations and stories have none: those are for listening closely.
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

- Settings › Pace: the words a day, and if you like a date, for the 814 N5 words or all 1,369 words of the word lists. Kanji aren't counted.
- Settings then says how many new words a day the date needs, and how many a day has room for. New words are counted until three weeks before the date (`Goal.reviewDays`), so the last ones still get a few reviews.
- A date never makes a day longer and never limits one. To go faster, choose more words a day or keep going.
- The date is a setting on the phone, not part of `progress.json`, so a backup doesn't carry it.

## Progress

The chart next to the gear on Today opens it. The page only shows: nothing on it changes a word or a day.

- **N5 words:** how many are started, and the way to all of them. The line goes on, dotted, at the pace of the last four weeks, with three weeks of reviews after the last new word. The date at its end is the day all of them are learned. With a goal for all word lists it is about those.
  - The pace is the new words a day since the first of them, days without any included. Kanji and words marked as already known aren't counted in it.
  - Once every word is started, the three weeks after the last new one still count. When they are over it is "On track", whatever the date was.
  - With a goal date its flag stands under the picture, unless the date was over before the first word. The label says "On track" when the dotted line ends by then, else how many days behind it is. It says only "Behind" when that is a hundred days or more, or when there was no new word for four weeks.
  - A tap on the label opens Settings, where the date is. Without one it says "Set a date".
- **Known and Started:** how many words were started and how many were known on each day since the first. Known is what All words calls "Buds & flowers": every side that was started by that day was a bud or further. The answers of every day are saved, and how many words were learned on it. The days are worked out from that, with the same rules that grew the plants. A second side started later can take a word back out of it. After a move to another time zone a word that was marked as known can stand a day off, and so can the second direction of a word when a list was where it began: nothing saved says on which day that was.
- **Last 4 weeks:** a bar for each day.
  - New words, kanji included.
  - Study time, on pages with words (the session, a list, All words) and listening. Listening in Sleep mode or with the sleep timer isn't counted. Marking a word as known counts as an answer, too. Two minutes without one, and the time stands still until the next one, or goes on as listening when something plays. Each day gets its own part of a night.
  - Reviews: how many words were known and how many missed, and the share that was known. A word missed in one of its two ways counts as missed. Practice isn't counted, nor is the first meeting with a word. Only in the very first versions of the app, which didn't tell the two apart, a miss in a list counted as a review, and it still does. A word missed twice on its first day can't always be told from one missed once there.
- The past is read from what was saved all along, so the page is full from the start. Only study time begins with the version that brought it.
- Study time isn't in a backup, and a reset leaves it as it is.
- The rules are `History`, `Outlook` and `StudyTime`, the page is `ProgressPage`.

## Garden

- Today is one picture of everything learned: a hillside with a bed for each list and a cherry tree for the kanji list. The 28 N5 lists have the large beds, first lists at the front. The 14 extra topic lists have two rows of small beds behind them, at the top of the hill.
- Every started word is one plant in its list's bed, drawn at the level of its further side. Flowers have the list's colour (white for the green lists). A bed fills from its front row in list order.
- A plot nobody has touched is meadow. Soil shows only for the rows that have been started, and the ground turns green under each plant as it grows.
- Each kanji that has been started is one blossom on the tree. Butterflies come once more than 60 words flower, and sleep in the evening.
- The sky follows the greeting: a low sun in the morning, blue by day, the moon and a few stars in the evening.
- Tap a bed or the tree for the list's name, then tap that to open the list. Tap anywhere else to put it away.
- The onigiri walks up the path with the day's words and stands at the top of the hill when they are done. "Keep going" never takes it back down.
- In the dark look it is night, whatever the time: moon and stars, flowers that glow, fireflies instead of butterflies, and the onigiri carries a lantern.
- Plants sway and clouds drift. Nothing moves while another page is open or when the phone is set to Reduce Motion.
- `Hillside` (in `Kotoba/Design/GardenScene.swift`) places the beds: `bedCounts` per band of hill, back to front, with the first `extraBands` bands (14 beds) for the extra lists and the rest (28 beds) for the N5 lists. A 29th N5 list or a 15th extra list would get no bed until that changes. `Garden` turns lists and progress into plants, and the picture is drawn in layers so that only plants and clouds are redrawn for each frame. The screen is `Kotoba/Views/TodayView.swift`.

## Kanji

- Lists › N5 kanji holds the 103 kanji usually given for N5, in fixed groups of ten: numbers, money and weekdays, time, position, directions and people, body and nature, describing words, study, verbs, town.
- A row shows the character on the left, its readings and meaning on the right. Readings are in hiragana, with the ending that follows the kanji in brackets: た(べる).
- Directions: 字 → A (see the kanji, guess reading and meaning) is the left side of the plant, A → 字 (see reading and meaning, recall the kanji) the right side. Practice, levels, due dates and Today work as for words.
- On an open row, tap the kanji to hear it, and the reading side for up to three words that use it. They are words from the word lists, so a tap plays their recording.
- Kanji are not part of the three rounds, are not on the All words page and never play in Listen.
- To change one: edit `Data/kanji_n5.tsv` and run `python3 Tools/build_content.py`. Example words are named by their written form and must be words of the app. The script says so when one isn't.
- The rows are drawn in `WordRow` and `WordDetail` (`word.isKanji`).
