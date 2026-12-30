---
name: verify
description: Use Kotoba in a simulator like a person and prove that it does what it should. For checking a change, a pull request or a whole build, after Tools/check.sh and before anyone calls it done.
---

# Verify Kotoba by using it

You are not here to confirm that a change works. You are here to find out whether it does. The fixed tests (`Tools/ui.sh`) already walk the main paths. You look where they don't: next to them, in between, and at what the pages look like.

## What is right

1. What the ticket or pull request asks for, in its own words.
2. `docs/guide.md`: how every screen and rule behaves.
3. "Rules of the house" in `AGENTS.md`.

When checking someone's change, don't read their explanation or their code before you have used the app. Their reasons would become yours.

## Start

```bash
python3 Tools/ui/state.py prepare day
```

It builds this checkout, installs it freshly in the simulator "Kotoba checks" and saves progress to begin with. Without a state it lists them: `empty`, `day`, `weeks`, `behind`. Add `--no-build` to start over with the same build. It prints the simulator's id. Don't run `Tools/ui.sh` at the same time, and don't use any other simulator: it may be someone's own.

## Use it

In T3 Code: `device_open` with that id (host `local`) gives you a command, `$A` below. Every launch, tap, swipe and screenshot goes through it.

```bash
$A open com.joelhirzel.kotoba --relaunch
$A snapshot -i                         # everything on the page, with labels
$A press 'label="Start"' --settle
$A swipe 100 180 320 180 --settle      # a row to the right: known
$A swipe 300 180 80 180 --settle       # to the left: missed
$A settings appearance dark
```

- Where a name is there twice, add the role: `$A press 'role=button label="Lists"'`. `$A fill 'editable=true' "taberu"` types into an empty search.
- A covered side reads "Hidden. Tap to peek.". After an answer the row begins with "Knew it" or "Missed it".
- Rows are 58 points high. Take the coordinates from the snapshot, and start a swipe at least 30 points from the left edge: closer in it goes back a page.
- The label of a page isn't its look. Take a picture (`device_screenshot`) of every page you judge, and look at it.
- `python3 Tools/ui/state.py saved` lists every word whose saved progress has changed, before and after. `saved こんにちは` shows one word. Check it after answers, not only the screen.

## Where to go

`features.md`, next to this file, has every feature: how to get there, what proves it, what is easy to get wrong. How far to go depends on the risk that the review gave the change:

- **Green:** what the ticket is about, in light and dark, and the pages that look different. About ten minutes.
- **Yellow:** also everything that shares a part with it.
- **Red, or when nobody told you:** also one round through the app in light and dark. About half an hour.
- **A whole build:** all features, which takes more than an hour.

The less you look at, the more it matters to say what you didn't. What you come across on the way counts, wherever it is.

Go through a feature line by line, and do each thing a line says on each page it is about. A button that is there twice is two buttons: "Again" on a review says nothing about "Again" on the last page.

When you were told which pages look different from `main`, go to each of them and find out what is different and why. Whether that is right is for you to say, by the ticket, the guide and the house rules, as with everything else.

Then leave the path: answer twice, change your mind, go back in the middle, relaunch, turn the look around, use words with long texts, and states with nothing in them.

## Show it

The maintainer decides by what you show, not by the code. So a change one can see comes with pictures: the page before and now, in the same state, and in the dark look too when it differs there. Two to six pictures, only of what has changed. When it is about something that moves (a swipe, an order of pages, a message that comes and goes), add one video of it, under 30 seconds.

For "before", build `main` next to this checkout and start it from the same state. It takes about a minute:

```bash
[[ -d build/check/before ]] || git clone -q . build/check/before    # Tools/ui.sh compare puts it there, too
git -C build/check/before checkout -q --detach "$(git merge-base origin/main HEAD)"
python3 build/check/before/Tools/ui/state.py prepare day
```

Afterwards `python3 Tools/ui/state.py prepare day --no-build` brings the change back. Everything goes into `build/check/look/`:

```bash
mkdir -p build/check/look && cd build/check/look          # a recording is saved in the current folder
$A screenshot nothing-found-now.png --pixel-density 3
$A record start search-now.mp4 --scope device             # shows the taps as well
$A record stop
avconvert -s search-now.mp4 -o search.mp4 -p Preset960x540    # GitHub takes up to 10 MB
```

Look at every picture before you hand it over. They get public, so only the prepared states, never anyone's own progress. And only from a checkout without `Data/extra/`: with it, private words show up in the lists and in Search. A worktree or a clone has none.

When there is nothing to see, such as with a learning rule, show an example instead: what happened before, and what happens now.

## Report

Every line of `features.md` you were to check gets one of three words: works, broken, not checked. "Works" means you did it and saw it. If you only saw the button, or did it somewhere else, it is not checked. A gap you name is fine, a gap you hide lets a bug through.

For what is broken or odd: what you did, what should happen (with the line of the guide or ticket), what happened, and the evidence. Put pictures in `build/check/look/`.

- **Broken:** it contradicts the ticket, the guide or the house rules. Steps from a prepared state, so anyone can repeat it. Do it twice before you report it.
- **Was there before:** broken, but the same steps on `main` end the same way, and the ticket isn't about it. Do them there, in the build from "Show it", and don't guess. It doesn't count against the change. It gets a ticket of its own, unless it has one.
- **Odd:** nothing says it is wrong, but a person would stumble.
- **Not checked:** what you didn't get to, and what a simulator can't show (real sound, the lock screen, a call coming in).

Don't fix anything. Say `VERIFIED` only when nothing is broken but what was there before, and nothing the ticket asks for is unchecked.

## Afterwards

Close the simulator with `device_close`. A new or changed feature changes `features.md` in the same pull request.
