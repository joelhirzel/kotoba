<div align="center">

<img src="Kotoba/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="96" alt="Kotoba app icon">

# Kotoba ことば

**Learn the words of the JLPT N5, and watch them grow into a garden.**

An iPhone app for Japanese beginners, built with SwiftUI.

<img src="docs/today.png" width="200" alt="Today: the garden and the day's words"> <img src="docs/session.png" width="200" alt="A session with the answers covered"> <img src="docs/player.png" width="200" alt="The player, asking a word"> <img src="docs/night.png" width="200" alt="The garden at night, in dark mode">

</div>

Flashcard apps show you a queue that's different every day. Kotoba (*"words"*) uses lists where every word keeps its place, because remembering where a word is helps you remember the word. I built it for my own daily practice.

## Features

- **A small session each day:** 20 words, chosen by what you're about to forget. Keep going whenever you like.
- **Kind to mistakes:** a missed word comes back sooner, but never loses what it has grown.
- **814 N5 words in 28 topics:** the most useful ones come first, and 103 kanji have their own list.
- **Listening:** word drills with quiet music, short conversations and stories, also with the screen locked.
- **A garden:** each word grows from a seed to a flower, on one hillside that greets you every day. In dark mode it's night there.
- **Private:** no account and no server. Your progress stays on your iPhone.

## Run it

You need a Mac with Xcode, Python 3, and an iPhone or simulator with iOS 26.1 or later.

```bash
git clone https://github.com/joelhirzel/kotoba.git
cd kotoba
python3 Tools/build_content.py   # builds the word data
open Kotoba.xcodeproj
```

Then press Run in Xcode. To use your own iPhone, first [set your team](docs/development.md#on-your-own-iphone).

The recorded voices and the music aren't in this repository. Without them, the app uses the iPhone's own voices.

## Under the hood

Kotoba is written in Swift with no third-party packages. The garden, the sky and the onigiri are drawn in code, and the words are plain TSV files that a Python script checks and turns into app data.

- [Guide](docs/guide.md): how learning, reviews and listening work
- [Development](docs/development.md): code structure, word data, voices and tests

## Credits and licence

The code is under the [MIT licence](LICENSE). The N5 vocabulary is based on [Jonathan Waller's lists](https://web.archive.org/web/20200728231522/http://www.tanos.co.uk/jlpt/jlpt5/vocab/) ([CC BY](https://web.archive.org/web/20251114165345/https://www.tanos.co.uk/jlpt/sharing/)), sorted into topics and added to for this app. The example sentences and stories were written for Kotoba.

More about the sources is in [Development](docs/development.md#sources).
