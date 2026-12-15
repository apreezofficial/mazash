# Mazash

**Shazam, but for Bible verses** — built natively with **Swift (SwiftUI)** for iOS and **Kotlin (Jetpack Compose)** for Android.

Hear a verse during a sermon, devotional, podcast, or worship session? Tap the Mazash orb and instantly identify the Scripture reference, full verse text, and save it with personal reflections — **100% offline**.

## UI Design Inspiration

Mazash's visual system draws directly from **Accomplivo**:
- **Dark-first canvas** (`#0F0F0F`) with `#242424` rounded surface cards (`16pt`) and bold high-contrast `#EBEBEB` light hero cards (`24pt`).
- **Signature violet accent** (`#7D4AFA`) for the Mazash listening orb, tab bar tint, confidence indicators, and 7-day activity chart.
- **2-column gradient Saved grid** with horizontal category filters (`All`, `Faith`, `Strength`, `Peace`, `Love`, `Wisdom`, `Hope`, `Praise`, `Guidance`) and customizable card themes + reflection notes.

## Features

- **Tap-to-Mazash Live Listening**: Real-time on-device speech recognition (`SFSpeechRecognizer` + `AVAudioEngine` on iOS; `SpeechRecognizer` on Android) with audio-reactive pulsing concentric rings and auto-lock when confidence crosses threshold.
- **Smart Offline Verse Matcher**:
  - Direct Scripture reference parsing (e.g., `John 3:16`, `Phil 4 13`, `Ps 23:1`)
  - Modern-to-KJV normalization (matches spoken modern English like *"I can do all things through Christ who strengthens me"* against KJV text)
  - Phrase alignment, bigram overlap, and single-edit fuzzy tolerance for speech-to-text typos
- **Demo Listen & Type-to-Identify**: Simulate spoken sermon/worship clips (great for testing on simulators) or type any remembered phrase.
- **History & 7-Day Activity**: Tracks identified verses, daily streak, and 7-day discovery chart.
- **Saved Library & Reflections**: Bookmark verses, customize card gradient themes, and attach dated personal notes.
- **Offline Browse**: Search the bundled KJV corpus by reference, keyword, or testament.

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
│   │   │   └── SpeechRecognizer.swift
│   │   ├── Views/
│   │   │   ├── ListenView.swift
│   │   │   ├── VerseMatchSheet.swift
│   │   │   ├── HistoryView.swift
│   │   │   ├── SavedView.swift
│   │   │   ├── VerseDetailView.swift
│   │   │   └── BrowseView.swift
│   │   └── Resources/verses.json
│   └── MazashTests/VerseMatcherTests.swift
├── android/                    # Native Kotlin + Jetpack Compose Android app
│   ├── build.gradle.kts
│   ├── settings.gradle.kts
│   └── app/src/main/
│       ├── assets/verses.json
│       └── java/com/mazash/app/
│           ├── MainActivity.kt
│           ├── data/{BibleVerse.kt,VerseRepository.kt}
│           ├── engine/{VerseMatcher.kt,SpeechListeningManager.kt}
│           └── ui/
│               ├── theme/Theme.kt
│               └── screens/{ListenScreen,HistoryScreen,SavedScreen,BrowseScreen,VerseDetailScreen}.kt
└── shared/verses/verses.json   # Shared offline Bible verse corpus (public-domain KJV)
```

## Running the Apps

### iOS (Swift / SwiftUI)
1. Open `ios/Mazash.xcodeproj` in Xcode (or regenerate with `cd ios && xcodegen generate`).
2. Select an iOS Simulator or physical iPhone and press **Run (`Cmd + R`)**.
3. On Simulator, use **Demo listen** or **Type phrase** to test full verse recognition immediately; on a physical iPhone, tap the **Mazash orb** for live microphone listening.

### Android (Kotlin / Jetpack Compose)
1. Open the `android/` folder in **Android Studio**.
2. Let Gradle sync, then run the `app` configuration on an Android Emulator or device (API 26+).
3. Tap the **Mazash orb** to listen with your microphone, or use **Demo listen** / **Type phrase**.
