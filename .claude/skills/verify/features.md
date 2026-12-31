# Features

How to get to each feature, what proves it, and what is easy to get wrong. How it should behave is in `docs/guide.md`: this is the way there. "Saved" means `python3 Tools/ui/state.py saved`.

## Today

- **There:** first tab. States `day`, `weeks`, `empty`.
- **Proof:** the number on the card is the day's words. The garden has a plant for every started word (its label says how many). A tap on a bed names the list, a tap on that opens it.
- **Easy to miss:** the button says Start, then Continue once a page is done, then Keep going. The number never changes during the day by itself. The onigiri has walked up the path when you come back from the session.

## Progress

- **There:** Today › the chart next to the gear. States `months`, `empty`, `weeks` (words without a log: flat lines and empty bars).
- **Proof:** "Known" is the number of "Buds & flowers" on All words, without the extra words. After a few answers in the session the page has them: Reviews, Known, Study time.
- **On track:** Settings › Finish by a date. The label turns between "On track" and days behind when the date moves past the end of the dotted line.
- **Easy to miss:** a tap on the label opens Settings and Back returns here. Study time stands still on other pages and two minutes after the last answer, also with Sleep mode playing. The page follows the iPhone's text size.

## The session

- **There:** Today › Start. `day` has four pages: eight reviews (A → あ), two new words both ways, and "All together". In `behind` some words were missed A → あ last time: those are asked あ → A first.
- **Proof:** saved, after each answer. Known: a level up on both sides, wait 8 becomes 20. A side that was missed last time doesn't grow the first time it is known again. Missed: same level, due in 1 day, on the side that was asked.
- **Reviews:** no button until every word has an answer. After a miss "Again" covers only the missed words, in their places, and the known ones fade. "Next" moves on with misses.
- **New words:** open first. A swipe to the right there means "I know this one": a tick, a bud, and it isn't asked. Then the whole group both ways, in a new order after a miss.
- **All together:** every word once, in a new order, asked the way it was asked today, new words A → あ. "Again" covers only the missed words here too. A miss changes when the word comes back, never its plant.
- **Easy to miss:** a swipe the other way changes the answer, the same way again takes it back, on the screen and in the file. A tap on the line at the top opens any page. Leave and relaunch in the middle.

## Lists

- **There:** second tab › any list. States `weeks`, `empty`.
- **Proof:** a known word here doesn't change what is saved for it. A new word is planted as a seed. A miss is due in 1 day at the latest and keeps its plant.
- **Rows:** a tap uncovers, a tap on the Japanese says it, a tap on the English opens its card.
- **Bar at the top:** direction (あ → A, A → あ, Mix), shuffle, hide or show all, More.
- **Below ten words:** dots for this go, "Missed" covers only the missed ones, "All" covers the group.
- **Easy to miss:** words keep their place unless shuffle is on. The answers of today are still there when the list is opened again.

## Word card

- **There:** the English side of an open row.
- **Proof:** example sentence with its English, kanji if the word has one, casual and polite form for a verb, and for both directions the level, the next review and the reviews so far. Compare those with saved.

## N5 kanji

- **There:** Lists › N5 kanji. State `weeks`.
- **Proof:** the character on the left, readings and meaning on the right, directions 字 → A and A → 字. The card shows up to three words that use it.

## All words

- **There:** Lists › All words. States `weeks`, `behind`.
- **Proof:** each filter's number is the number of rows it shows. One list at a time, and four orders. The note under a plant fits the order.
- **Easy to miss:** no row moves or goes away while you answer. "Listen to these" plays these words.

## Search

- **There:** Lists › magnifier.
- **Proof:** the same word by English (eat), kana (たべる), kanji (食べる) and Latin letters (taberu). Lists by name (food). Nonsense says that nothing was found.
- **Easy to miss:** the background fills the page before typing, with results and with none.

## Listen

- **There:** third tab. State `weeks`.
- **Proof:** a tap plays a row in the bar above the tabs, on every tab. A tap on the bar or on the playing row opens the player. More › Stop and close ends it.
- **Word drill:** the answer is covered until it is spoken, pausing uncovers it. Chores and Sleep, speed, pause, examples, music.
- **Conversations and stories:** the text follows, "Meaning" uncovers one line, a tap on a line plays from there. Speed, text, repeat.
- **Sleep timer:** the label shows the minutes that were picked, and the onigiri on the Listen page gets sleepy.
- **Easy to miss:** "Ready" and "words to go" depend on the started words. In the session nothing plays.

## Settings

- **There:** Today › gear.
- **Words a day:** counts from the next day on.
- **Finish by a date:** says how many new words a day it needs. Never locks anything.
- **Appearance:** Light, Dark, Automatic, at once and after a relaunch.
- **Backup and reset:** both ask first. Reset saves a copy "before reset" in Documents/Backups. Afterwards every word is not started and a new day can begin. "Save a backup…" holds the progress of that moment, also right after a restore or a reset without leaving the page.

## Every page

- Light and dark: nothing white glares at night, nothing disappears, text can be read on its card.
- Nothing cut off, nothing under the tab bar that can't be scrolled free, long words and long meanings included.
- No emoji, and no text that explains the app.
