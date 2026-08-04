# ScienceDaily 🔬

A native iOS + Mac app (one SwiftUI codebase) that serves you one cool science paper from arXiv every day — condensed so you can actually read it over coffee.

## What it does

- **Paper of the Day** — every day the app picks one recent paper from the topics you care about. The pick is deterministic per day, so the app and the widget always agree. A 🎲 "surprise me" button re-rolls if today's pick isn't your thing.
- **Two reading modes**, switchable in the reader (and a default you set in Settings):
  - **TL;DR** — a plain-English summary: what they found, why it's cool, and 3–5 key points.
  - **Sections** — the paper's own words: Abstract, Introduction, and Conclusion, pulled straight out of the PDF on-device.
- **Widgets** — small, medium, and large home-screen/desktop widgets plus a lock-screen widget, showing today's paper. Tapping opens the app.
- **AI summaries are optional, and you pick the engine** (Settings → AI Summaries):
  - **Off** — the TL;DR view shows the paper's own abstract. No accounts, no keys.
  - **Claude** — paste an Anthropic API key. Default model `claude-opus-5` (editable).
  - **OpenAI** — paste an OpenAI API key. Default model `gpt-5.1` (editable).
  - **Apple Intelligence** — fully on-device, no key, but needs iOS 26 / macOS 26 on supported hardware.

  Keys live in the Keychain and are only ever sent to the provider's own API. Summaries are cached, so each paper is summarized once.
- **Topics** — pick from 9 fields (astro, quantum, AI/ML, CS, math, biology, materials, complexity, econ/finance); the daily paper is drawn from your selection.
- **History** — every paper you've been shown, tappable to re-read.

## Building it

Requirements: **Xcode 16 or newer** on macOS. The project targets iOS 17+ and macOS 14+ from a single set of targets.

1. Open `ScienceDaily.xcodeproj`.
2. Select the **ScienceDaily** target → *Signing & Capabilities* → choose your **Team** (do the same for the **ScienceDailyWidget** target). A free personal Apple ID works for running on your own devices.
3. If Xcode complains about the App Group `group.com.mikemich.ScienceDaily` (App Groups are tied to your team): either let Xcode register it, or change the bundle IDs *and* the group name to something unique to you. If you rename the group, also update `PaperStore.appGroupID` in `Shared/PaperStore.swift` and both `.entitlements` files. The app still runs without a working App Group — the widget just keeps its own copy of the cache instead of sharing the app's.
4. Pick a run destination — **My Mac**, an iPhone simulator, or your iPhone — and hit **Run**.
5. Add the widget: long-press the home screen (iOS) or open the widget gallery in Notification Center (macOS) and search for "Science Daily".

## Architecture

```
Shared/                  Compiled into BOTH the app and the widget
  Paper.swift            Models + deterministic seeded RNG
  Topics.swift           Topic → arXiv category mapping
  ArxivClient.swift      arXiv Atom API fetch + XML parsing
  PaperStore.swift       App-Group-backed settings, daily pick, history, caches

ScienceDaily/            The app
  ContentView.swift      Today / History / Settings tabs
  ReaderView.swift       TL;DR + Sections reading modes
  SummaryService.swift   Claude / OpenAI / Apple Intelligence providers
  SectionExtractor.swift PDFKit download + Introduction/Conclusion heuristics
  Keychain.swift         API key storage

ScienceDailyWidget/      WidgetKit extension (small/medium/large + lock screen)
```

Notes:

- The daily pick is seeded by the date using a stable FNV-1a hash, so every process picks the same paper for the same day and topic selection. (Swift's built-in `hashValue` is randomly seeded per process and can't be used for this.)
- The widget refreshes just after midnight; if the network was down it retries within about two hours.
- Section extraction is heuristic — most physics and CS papers parse cleanly, but some PDF layouts defeat it, in which case the reader says so and offers the full PDF instead.
- arXiv is queried through its public Atom API at `export.arxiv.org`. Thank you to arXiv for use of its open access interoperability.
