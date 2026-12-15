# Mazash

**Shazam, but for Bible verses** — built natively with **Swift (SwiftUI)** for iOS and **Kotlin (Jetpack Compose)** for Android.

Hear a verse during a sermon, devotional, podcast, or worship session? Tap the Mazash orb and instantly identify the Scripture reference across **all 66 books & 31,102 verses** of the Bible — **100% offline**.

## UI Design Inspiration

Mazash's visual system is inspired by [**Accomplivo**](https://github.com/apreezofficial/accomplivo):
- **Dark-first canvas** (`#0F0F0F`) with `#242424` rounded surface cards (`16pt`) and bold high-contrast `#EBEBEB` light hero cards (`24pt`).
- **Signature violet accent** (`#7D4AFA`) for the Mazash listening orb, tab bar tint, confidence indicators, and 7-day activity chart.
- **2-column gradient Saved grid** with horizontal category filters (`All`, `Faith`, `Strength`, `Peace`, `Love`, `Wisdom`, `Hope`, `Praise`, `Guidance`) and customizable card themes + personal reflection notes.

## Open-Source Scripture Data & APIs

- **Full Offline KJV Bible (66 books, 1,189 chapters, 31,102 verses)**: Bundled from the open-source public-domain corpus [`thiagobodruk/bible`](https://github.com/thiagobodruk/bible).
- **Multi-Translation Lookup (`WEB`, `BBE`, `ASV`, `KJV`)**: Powered on-demand by the open-source [`bible-api.com`](https://github.com/seven1m/bible_api) project (no API key required).

## Features

- **Tap-to-Mazash Live Listening**: Real-time speech recognition (`SFSpeechRecognizer` + `AVAudioEngine` on iOS; `SpeechRecognizer` on Android) with audio-reactive pulsing concentric rings and auto-lock when confidence crosses threshold.
- **Fast Inverted-Index Verse Matcher (<5ms across 31,102 verses)**:
  - O(1) direct Scripture reference parsing (e.g., `John 3:16`, `Phil 4 13`, `Rom 8:28`, `Ps 23:1`)
  - Modern-to-KJV normalization (matches spoken modern English like *"I can do all things through Christ who strengthens me"* against KJV text)
  - IDF-weighted candidate retrieval, phrase alignment, bigram overlap, and single-edit fuzzy tolerance for speech-to-text typos
- **Full Offline Bible Reader (`Bible` tab)**: Browse all 66 books (Old & New Testament), jump to any chapter, read verse-by-verse, and search all 31,102 verses instantly.
- **Built-in Test Calls & Spoken Audio Test**: Run 10 real-world recognition test calls right inside the app with pass/fail and latency metrics (ms), ping `bible-api.com`, or play spoken TTS audio (`AVSpeechSynthesizer`) to test live microphone capture.
- **History & 7-Day Activity**: Tracks identified verses, daily streak, and 7-day discovery chart.
- **Saved Library & Reflections**: Bookmark verses, customize card gradient themes, and attach dated personal notes.

## Project Structure

```text
mazash/
├── ios/                        # Native SwiftUI iOS app (XcodeGen + SwiftData + Speech)
│   ├── project.yml
│   ├── Mazash.xcodeproj/
│   ├── Mazash/
│   │   ├── MazashApp.swift
│   │   ├── Theme/MazashTheme.swift
│   │   ├── Models/BibleVerse.swift
│   │   ├── Services/
│   │   │   ├── VerseCorpus.swift
│   │   │   ├── VerseMatcher.swift
│   │   │   ├── BibleAPIService.swift
│   │   │   └── SpeechRecognizer.swift
│   │   ├── Views/
│   │   │   ├── ListenView.swift
│   │   │   ├── TestCallsSheet.swift
│   │   │   ├── VerseMatchSheet.swift
│   │   │   ├── BrowseView.swift (BibleView)
│   │   │   ├── HistoryView.swift
│   │   │   ├── SavedView.swift
│   │   │   └── VerseDetailView.swift
│   │   └── Resources/{kjv_bible.json,verses.json}
│   └── MazashTests/VerseMatcherTests.swift
├── android/                    # Native Kotlin + Jetpack Compose Android app
│   ├── build.gradle.kts
│   ├── settings.gradle.kts
│   └── app/src/main/
│       ├── assets/{kjv_bible.json,verses.json}
│       └── java/com/mazash/app/
│           ├── MainActivity.kt
│           ├── data/{BibleVerse.kt,VerseRepository.kt}
│           ├── engine/{VerseMatcher.kt,SpeechListeningManager.kt}
│           └── ui/
│               ├── theme/Theme.kt
│               └── screens/{ListenScreen,BrowseScreen,HistoryScreen,SavedScreen,VerseDetailScreen}.kt
└── shared/verses/              # Shared open-source KJV Bible corpus (31,102 verses)
```

## Running the Apps

### iOS (Swift / SwiftUI)
1. Open `ios/Mazash.xcodeproj` in Xcode (or regenerate with `cd ios && xcodegen generate`).
2. Select an iOS Simulator or physical iPhone and press **Run (`Cmd + R`)**.
3. Tap **Test Calls** on the Listen tab to benchmark all 31,102 verses in milliseconds, or tap the **Mazash orb** for live microphone listening.

### Android (Kotlin / Jetpack Compose)
1. Open the `android/` folder in **Android Studio**.
2. Let Gradle sync, then run the `app` configuration on an Android Emulator or device (API 26+).
3. Tap the **Mazash orb** to listen with your microphone, browse the full 66-book **Bible** tab, or use **Demo listen** / **Type phrase**.
