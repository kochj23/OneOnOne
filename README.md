# OneOnOne

![Build](https://github.com/kochj23/OneOnOne/actions/workflows/build.yml/badge.svg)
![Version](https://img.shields.io/badge/version-2.9.0-blue)
![Tests](https://img.shields.io/badge/tests-224%20passing-brightgreen)
![Platform](https://img.shields.io/badge/platform-macOS%2014%2B%20%7C%20iOS%2017%2B-blue)
![Swift](https://img.shields.io/badge/swift-5.9-orange)
![AI](https://img.shields.io/badge/AI-NovaAIKit%201.0-purple)
![License](https://img.shields.io/badge/license-MIT-green)

A native macOS and iOS app for engineering managers who run 1:1s, team meetings and performance reviews.
OneOnOne keeps meetings, people, action items, goals, OKRs, career development and feedback in one
privacy-first place, and adds optional AI help: meeting summaries, action-item extraction, conversation
starters, weekly recaps, follow-ups and goal analysis.

AI is optional and pluggable. It runs on [NovaAIKit](https://github.com/kochj23/NovaAIKit) 1.0, so you can
point it at a local model (Ollama, MLX, TinyLLM, TinyChat, OpenWebUI), at Nova Gateway, or at a cloud model
(OpenRouter, OpenAI). When AI is off or nothing answers, every AI feature still works with a built-in,
deterministic result.

> **Note:** Nova now reads meeting data and asks for summaries through [NovaControl](https://github.com/kochj23/NovaControl)
> (port 37400). OneOnOne's own local API (port 37421) is still there for local tools, but Nova no longer needs it.

Written by Jordan Koch.

---

<!-- watch-it-play:start -->
## See it in action

A narrated tour of OneOnOne (Nova's AI voice; all data on screen is synthetic sample data).

**[OneOnOne: a manager's 1:1 notebook with local AI recaps](https://www.youtube.com/watch?v=k9e3QiZzBMQ)**

<a href="https://www.youtube.com/watch?v=k9e3QiZzBMQ"><img src="https://img.youtube.com/vi/k9e3QiZzBMQ/hqdefault.jpg" width="640" alt="OneOnOne: a manager's 1:1 notebook with local AI recaps"></a>

<!-- watch-it-play:end -->

## Contents

- [Screenshots](#screenshots)
- [Features](#features)
- [AI](#ai)
- [Architecture](#architecture)
- [Platform feature matrix](#platform-feature-matrix)
- [Local API](#local-api-macos)
- [Installation](#installation)
- [Building from source](#building-from-source)
- [Tests](#tests)
- [Technical details](#technical-details)
- [Privacy](#privacy)
- [Changelog](#changelog)

---

## Screenshots

![OneOnOne](screenshots/app-screenshot.png)

---

## Features

### Meetings
- 1:1s, team meetings, stand-ups, retrospectives, planning, reviews, brainstorms, interviews and training
- Agendas, free-form notes and structured outcomes per meeting
- Decisions with rationale and participants; tags; mood (Productive, Challenging, Neutral, Positive, Tense)
- Recurring meetings with calendar integration; Outlook import (OLM files and web import)
- **AI Summary** button on every meeting (AI or built-in, labelled with its source)

### People
- Profiles with name, title, department, email and tags
- Meeting-frequency preference (Daily to Quarterly, or As Needed)
- Full meeting history per person, last-met and next-scheduled dates, color-coded initials

### Action items
- One dashboard across all meetings
- Priorities (Low, Medium, High, Urgent), due dates with overdue and due-soon alerts
- Assignees linked to people; filter by priority, assignee or status

### Goals and OKRs
- Goal categories (Development, Performance, Learning, Project, Personal, Team, Career) and statuses
- Milestones with automatic progress; goals linked to the meetings where they came up
- **AI Analysis** button on every goal (AI or built-in)
- OKRs with Increase / Decrease / Maintain / Binary key results, cascading Company → Department → Team → Individual,
  quarterly status (On Track, At Risk, Behind, Achieved, Cancelled) and update history

### Career development and feedback
- Skills (Technical, Leadership, Communication, Problem Solving, Collaboration, Domain Knowledge, Project
  Management) with proficiency, targets, gap analysis and assessment history
- Feedback (Praise, Recognition, Constructive, Achievement, Thanks, Milestone), given/received, linked to
  meetings, with monthly trends

### Team insights and search
- Relationship health with trends (Improving, Stable, Declining), 1-5 sentiment, risk factors
- **AI Insights** view (macOS): weekly recap and conversation starters for your people
- Full-text search across meetings, people, goals and action items, with history

### Sync, data and widgets
- iCloud sync (CloudKit private database, incremental change tokens) in builds signed with the iCloud entitlement
- JSON export/import with merge; automatic local backups
- WidgetKit widgets (small, medium, large) on macOS and iOS: upcoming meetings, overdue items, people due a meeting

### Calendar, recording and integrations
- Calendar.app sync and event creation (macOS and iOS)
- Voice recording with consent tracking and Whisper transcription via the bundled `whisper_transcribe.py` (macOS)
- Slack and Microsoft Teams webhooks for sharing summaries (macOS); webhook URLs live in the Keychain

### Markdown and code snippets

OneOnOne supports Slack-style markdown formatting across all text areas. Notes are stored as plain strings (no migration required) and rendered with rich formatting in view mode.

**Code blocks** with optional language labels:

````
```sql
SELECT name, last_meeting
FROM people
WHERE meeting_overdue = true;
```
````

**Formatting toolbar** provides one-tap insertion of all syntax elements:

```
+------+--------+-------+---+----------+--------+
|  B   |   I    |  </>  | | |   { }    |   *    |
| Bold | Italic | Code  |   | Block    | Bullet |
+------+--------+-------+---+----------+--------+
```

**Supported syntax:**

| Syntax | Renders As |
|---|---|
| `**text**` | **Bold** |
| `*text*` | *Italic* |
| `` `code` `` | Inline code (cyan monospace with background) |
| ```` ``` ```` | Fenced code block with copy button |
| ```` ```swift ```` | Code block with language label |
| `- item` or `* item` | Bullet list with accent-colored bullets |

**Code block features:**
- Language label badge (top-left corner)
- Copy-to-clipboard button with animated checkmark feedback
- Horizontal scroll for long lines
- Monospace font on dark glass background
- Text selection enabled

**Applied across all text areas:**

| View | Edit Mode | View Mode |
|---|:---:|:---:|
| Meeting Notes | Toolbar + Editor | Markdown Renderer |
| Person Notes | Toolbar + Editor | Markdown Renderer |
| Feedback | Toolbar + Editor | Markdown Renderer |
| Meeting Agenda | Toolbar + Editor | -- |
| Goal Description | Toolbar + Editor | -- |
| Career Goals | Toolbar + Editor | -- |

**Rendering pipeline:**

```
                     Plain String (stored in JSON)
                              |
                              v
                   +--------------------+
                   |  MarkdownParser    |
                   |  (block-level)     |
                   +----+-------+-------+
                        |       |       |
                   text |  code |  list |
                        v       v       v
             +----------+ +----------+ +-----------+
             | Inline   | | CodeBlock| | Bullet    |
             | Markdown | | View     | | List      |
             | Text     | |          | | View      |
             +----------+ +----------+ +-----------+
                  |            |             |
                  |   +--------+--------+    |
                  |   | Language label  |    |
                  |   | Copy button    |    |
                  |   | Monospace text  |    |
                  |   +----------------+    |
                  v                         v
        AttributedString          Accent-colored
        (markdown: ...)           bullet points
           |
           +-- **bold** --> .bold weight
           +-- *italic* --> .italic trait
           +-- `code` --> cyan monospace + background
```

### Design
- Glass-style dark UI with navy gradients, floating blobs and frosted panels
- Cyan, purple, pink, orange and green accents, shared with the MLX Code design system

---

## AI

OneOnOne uses [NovaAIKit](https://github.com/kochj23/NovaAIKit) 1.0 for everything AI: backends, Auto
failover, timeouts and retries, API keys, the status indicator, output checks and the settings screen.
OneOnOne itself only keeps its prompts, its built-in fallbacks and its output checks.

### Settings (Settings → AI)

- **Use AI** on/off. Off means no request is sent anywhere and every feature uses its built-in result.
- **Backend:** Auto, Ollama, MLX, TinyLLM, TinyChat, OpenWebUI, Nova Gateway, OpenRouter or OpenAI.
  Auto tries the reachable backends in order and fails over on timeouts and errors.
- **Model picker** per backend (lists the server's models where it can) and an **editable URL** per backend.
- **API keys** for OpenRouter, OpenAI and (optionally) OpenWebUI are stored only in the Keychain, under
  `com.jkoch.oneonone.<backend>`, account `apiKey`. A key is shown as "stored", never as text, and is only ever
  sent over https.
- **Status indicator:** a dot (green online, orange offline, grey off) next to the AI Summary and AI Analysis
  buttons and in the AI Insights header. Click it to re-check.

### What each feature does without AI

| Feature | Where | AI output check | Built-in result |
|---|---|---|---|
| Meeting summary | Meetings, local API | non-empty, ≤ 6,000 chars | attendees, first three sentences of the notes, detected action items |
| Action items | AI service | a marked list, ≤ 20 items, each ≤ 300 chars | lines that look like tasks (TODO, checkboxes, "will", "need to", …) |
| Conversation starters | AI Insights | a marked list, ≤ 8 items | follow-ups on the latest meetings plus career, blockers and wins |
| Weekly recap | AI Insights | non-empty, ≤ 6,000 chars | meeting count and list, open items sorted by priority |
| Follow-ups | AI service | a marked list, ≤ 15 items | questions and "follow up / next time / revisit" lines |
| Goal analysis | Goals | non-empty, ≤ 6,000 chars | progress, milestones done, overdue risk, next milestone |
| Email summary for Nova | local API | non-empty, ≤ 2,000 chars | first three sentences of the email |

A reply that fails its check is asked for once more with the reason; if it fails again, the built-in result is
used. Every result says where it came from ("AI · Ollama (qwen3:8b)" or "Built-in"), in the UI and in the
local API's `source` field.

### Upgrading from 2.8 or earlier

At first launch OneOnOne 2.9 moves the old AI settings into NovaAIKit once:

- Endpoints and models (`ollamaEndpoint`, `ollamaModel`, `openWebUIEndpoint`, `openWebUIModel`, `mlxEndpoint`,
  `mlxModel`, `tinyChatEndpoint`, `novaGatewayURL`, `selectedOpenRouterModel`) become NovaAIKit settings, and the
  old keys are removed.
- The old provider pick and load-balancer toggles are replaced by Auto failover.
- The OpenRouter key in `com.jordankoch.oneonone.openrouter` is copied to `com.jkoch.oneonone.openrouter`,
  verified, and the old item deleted.
- Any plaintext OpenAI key left in UserDefaults moves to the Keychain, and leftover Google / Azure / AWS / IBM
  secrets are deleted. Those backends are not supported.

```mermaid
flowchart LR
    F["Feature<br/>(summary, recap, goal…)"] --> P["AIService<br/>prompt + check + built-in"]
    P --> K{"NovaAIKit<br/>AI on?"}
    K -- off --> B["Built-in result"]
    K -- on --> A["Auto failover<br/>timeouts + retries"]
    A --> L["Local: Ollama · MLX · TinyLLM<br/>TinyChat · OpenWebUI"]
    A --> N["Nova Gateway"]
    A --> C["Cloud (https + Keychain key):<br/>OpenRouter · OpenAI"]
    L & N & C --> V{"Check passes?"}
    V -- yes --> R["AI result + source label"]
    V -- "no (after one re-ask)" --> B
    A -- "nothing answers" --> B
```

---

## Architecture

```mermaid
graph TB
    subgraph App["OneOnOne.app (macOS / iOS)"]
        subgraph Views["SwiftUI views"]
            Dashboard & Meetings & People & Goals & OKR & ActionItems & Career & Feedback & TeamInsights & Search
            AIInsights["AIInsightsView (macOS)"]
            Settings["SettingsView<br/>+ NovaAISettingsView"]
            Indicator["NovaAIStatusIndicator"]
        end
        subgraph Services
            DataStore
            AIService["AIService<br/>prompts · checks · built-ins"]
            CloudKit["CloudKitService"]
            Calendar["CalendarService"]
            Recording["RecordingService"]
            Integrations["IntegrationService"]
            WidgetSync["WidgetSyncService"]
            API["NovaAPIServer<br/>127.0.0.1:37421 (macOS)"]
        end
        AppAI["AppAI.shared<br/>(NovaAIKit)"]
    end

    Views --> Services
    Meetings & Goals & AIInsights --> AIService
    API --> AIService
    AIService --> AppAI
    Settings & Indicator --> AppAI
    AppAI --> Keychain["Keychain<br/>com.jkoch.oneonone.*"]
    AppAI --> Backends["Ollama · MLX · TinyLLM · TinyChat · OpenWebUI<br/>Nova Gateway · OpenRouter · OpenAI"]
    DataStore --> Files["JSON in Application Support"]
    CloudKit --> iCloud["iCloud private DB"]
    WidgetSync --> Widget["WidgetKit extension"]
    Calendar --> EventKit["Calendar.app"]
    Integrations --> Hooks["Slack / Teams webhooks"]
```

---

## Platform feature matrix

| Feature | macOS | iOS |
|---|:---:|:---:|
| Meetings, people, action items | Yes | Yes |
| Goals, OKRs, career, feedback | Yes | Yes |
| Markdown and code snippets | Yes | Yes |
| Team insights | Yes | Yes |
| AI meeting summary and goal analysis (with built-in fallback) | Yes | Yes |
| AI settings and status indicator | Yes | Yes |
| AI Insights view (weekly recap, conversation starters) | Yes | -- |
| iCloud sync | Yes | Yes |
| Calendar integration | Yes | Yes |
| Widgets | Yes | Yes |
| Voice recording and transcription | Yes | -- |
| Slack / Teams webhooks | Yes | -- |
| Local API server | Yes | -- |

---

## Local API (macOS)

OneOnOne serves a small HTTP API on `127.0.0.1:37421` (loopback only) while the macOS app runs.
`POST` requests and the `GET` endpoints that return people or meetings need `Authorization: Bearer <token>`,
where the token is the `NovaAPIToken` value in OneOnOne's preferences.

| Method and path | Returns |
|---|---|
| `GET /api/status` | `status`, `app`, `version`, `port` (no token needed) |
| `GET /api/people` | all people |
| `GET /api/meetings?limit=N` | the N most recent meetings (default 20) |
| `GET /api/meetings/{uuid}` | one meeting; 400 bad UUID, 404 not found |
| `POST /api/summarize` | body `{"content": "...", "context": "..."}` → `{"summary", "source"}`; 400 without content |
| `POST /api/meetings/{uuid}/summary` | summarizes and saves the meeting's notes → `{"summary", "meetingId", "source"}`; 404, 422 without notes |

The summary endpoints always answer: with AI when it is on and reachable, otherwise with the built-in summary
(`"source": "Built-in"`). Errors are JSON: `{"error": "..."}`.

```bash
TOKEN=$(defaults read com.jordankoch.OneOnOne NovaAPIToken)
curl -s -X POST http://127.0.0.1:37421/api/summarize \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"content": "Hi team. The release moved to Friday. Please review the checklist."}'
```

---

## Installation

### macOS

Open `OneOnOne-v2.9.0-build12.dmg` and drag OneOnOne onto Applications. OneOnOne is distributed as a DMG,
not through the Mac App Store, and runs without the App Sandbox so it can reach local AI servers, the
microphone and the file system.

Local DMG builds are ad hoc signed. They carry every entitlement except iCloud (which needs a provisioning
profile), so iCloud sync is switched off in those builds instead of crashing; data stays in local JSON.

### iOS

Build from source (see below) or install through TestFlight.

### Setting up AI (optional)

1. Run a backend. Ollama is the simplest:

   ```bash
   brew install ollama
   ollama pull qwen3:8b
   ollama serve
   ```

2. Open **Settings → AI**. Leave the backend on **Auto**, or choose one and pick a model.
3. For OpenRouter or OpenAI, paste the key in the key field. It goes straight to the Keychain.

### iCloud sync

Sign in to iCloud on every device and enable iCloud for OneOnOne. Sync runs in the background through
CloudKit in builds signed with the iCloud entitlement. Synced: people, meetings, action items, goals, OKRs,
feedback, career profiles, sentiment history and recording metadata.

### Demo mode

Launch with `ONEONONE_DEMO=1` (for example `open -n --env ONEONONE_DEMO=1 -a OneOnOne`) to try the app, or record it,
without touching your data. Demo mode turns iCloud sync off, leaves the widget alone, keeps its data in
`~/Library/Application Support/OneOnOne-Demo`, and seeds it with an invented team, meetings and goals on first launch.

---

## Building from source

### Requirements

- macOS 14+ with Xcode 16 or later (built with Xcode 27)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Swift Package Manager resolves [NovaAIKit](https://github.com/kochj23/NovaAIKit) `from: 1.0.0` automatically

### Build

```bash
xcodegen generate

# macOS
xcodebuild -project OneOnOne.xcodeproj -scheme OneOnOne -configuration Release build

# iOS
xcodebuild -project OneOnOne.xcodeproj -scheme OneOnOne-iOS -configuration Release \
  -destination 'generic/platform=iOS'
```

### Targets

| Target | Platform | Bundle ID | NovaAIKit |
|---|---|---|:---:|
| OneOnOne | macOS 14.0+ | com.jordankoch.OneOnOne | Yes |
| OneOnOne-iOS | iOS 17.0+ | com.jordankoch.OneOnOne | Yes |
| OneOnOneWidget-macOS | macOS 14.0+ | com.jordankoch.OneOnOne.Widget | -- |
| OneOnOneWidget-iOS | iOS 17.0+ | com.jordankoch.OneOnOne.Widget | -- |
| OneOnOneTests | macOS 14.0+ | com.jordankoch.OneOnOne.Tests | Yes |

Version and build number come from `project.yml` (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`).

---

## Tests

```bash
xcodegen generate
xcodebuild test -project OneOnOne.xcodeproj -scheme OneOnOne -destination 'platform=macOS'
```

224 tests, all passing. The AI tests (`OneOnOneTests/AIKitAdoptionTests.swift`) use an in-memory settings
store, an in-memory key store and a stub `URLProtocol`, so they never touch the real Keychain or the
network. All test data is synthetic.

| Category | Tests | Covers |
|---|---:|---|
| Security | 16 | Keychain service names, OpenRouter key migration and old-item removal, plaintext keys leaving UserDefaults, no key over http, no old AI client in the sources; credential scan, input fuzzing, sensitive files, entitlements |
| Performance | 2 | built-in results on large notes; offline fallback returns quickly |
| Retry | 3 | a 503 is retried; a rejected reply is asked once more; rejected twice falls back |
| Unit | 176 | AI output checks, built-in summaries and lists, backend catalog; all models (meetings, people, action items, goals, OKRs, feedback, sentiment, templates, career, recordings, CloudKit service) |
| Integration | 13 | legacy settings migrate once; features use the chosen backend; shared AI identity; local API checks (skipped when the app isn't running) |
| Functional | 11 | every AI feature with AI off and with every backend down; built-in summary content; export/import round trips |
| Frame / UI state | 3 | status off/offline/source, settings view and indicator render |

---

## Technical details

### Data storage

JSON files in `~/Library/Application Support/OneOnOne/`: `people.json`, `meetings.json`, `goals.json`,
`objectives.json`, `feedback.json`, `career_profiles.json`, `sentiment.json`, `templates.json`,
`recordings.json`, `integrations.json`. Recordings live in `Recordings/` next to them. AI settings are in
UserDefaults (`NovaAIKit.settings`, no secrets); AI keys and webhook URLs are in the Keychain.

### Sync

- **iCloud:** CloudKit private database, custom zone, server change tokens, debounced pushes, and a
  subscription that triggers pulls on other devices. Skipped under XCTest and in builds without the iCloud
  entitlement.
- **Widget:** the App Group container (`group.com.jkoch.oneonone`), written by `WidgetSyncService`.

### Frameworks

SwiftUI, NovaAIKit, CloudKit, Network (`NWListener` for the local API), AVFoundation, EventKit, WidgetKit,
and Foundation's `AttributedString(markdown:)`.

### Keyboard shortcuts (macOS)

| Shortcut | Action |
|---|---|
| Cmd+N | New meeting |
| Cmd+Shift+N | New person |
| Cmd+Shift+G | New goal |
| Cmd+Shift+E | Export data |
| Cmd+Shift+I | Import data |
| Cmd+Option+S | Sync with iCloud |

---

## Privacy

- Meeting data is stored on your device, and in your iCloud private database when sync is on.
- With AI off, nothing leaves the device for AI. With a local backend, prompts stay on your machine or LAN.
  Prompts go to a cloud provider only if you choose OpenRouter or OpenAI and store a key.
- API keys are kept only in the Keychain and are only sent over https.
- The local API listens on 127.0.0.1 only and needs a bearer token for anything that returns personal data.
- Calendar access is only used to create and sync meeting events. Recordings stay local.

---

## Changelog

See [CHANGELOG.md](CHANGELOG.md). Latest: **2.9.0** — AI moved to NovaAIKit 1.0.0 (all nine backends, Auto
failover, Keychain-only keys, status indicator, built-in fallbacks, output checks; AI features on iOS too).

| Version | Highlights |
|---|---|
| 2.9.0 | NovaAIKit 1.0.0; built-in fallbacks for every AI feature; iOS builds again; ad hoc builds skip iCloud instead of crashing |
| 2.8.0 | Slack-style markdown everywhere, code blocks with copy, formatting toolbar |
| 2.7.0 | Local API on port 37421 with summary endpoints |
| 2.2.0 | Multi-backend local AI, Outlook calendar import |
| 2.1.0 | WidgetKit extension |
| 2.0.0 | iOS app, iCloud sync |
| 1.1.0 | AI insights, calendar, voice recording |
| 1.0.0 | First macOS release |

---

## License

MIT License. Copyright (c) 2026 Jordan Koch. See [LICENSE](LICENSE).

---

## More apps by Jordan Koch

| App | Description |
|---|---|
| [MLXCode](https://github.com/kochj23/MLXCode) | Local AI coding assistant for Apple Silicon |
| [NMAPScanner](https://github.com/kochj23/NMAPScanner) | Network scanning and host discovery |
| [RsyncGUI](https://github.com/kochj23/RsyncGUI) | macOS GUI for rsync backup and sync |
| [JiraSummary](https://github.com/kochj23/JiraSummary) | Jira dashboard with sprint analytics |
| [MailSummary](https://github.com/kochj23/MailSummary) | Email categorization and summaries |
| [NovaAIKit](https://github.com/kochj23/NovaAIKit) | The shared AI layer used by these apps |

[All projects](https://github.com/kochj23?tab=repositories)

---

> Disclaimer: This is a personal project created on my own time. It is not affiliated with, endorsed by, or
> representative of my employer.
