# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [2.9.0] - 2026-11-11

### Changed
- AI: migrated to NovaAIKit 1.0.0 (Auto, Ollama, MLX, TinyLLM, TinyChat, OpenWebUI, Nova Gateway, OpenRouter,
  OpenAI; Auto failover with timeouts and retries; model picker and editable URLs; AI on/off; status
  indicator; Keychain-only keys under `com.jkoch.oneonone.*`, sent only over https). `AIService` keeps only the
  app's prompts, output checks and built-in fallbacks; the settings tab is `NovaAISettingsView`.
- Every AI feature (meeting summary, action items, conversation starters, weekly recap, follow-ups, goal
  analysis, email summary for Nova) now always returns a result: AI, or a deterministic built-in result when AI
  is off, unreachable or its reply fails the check. Results show their source; the local API returns `source`.
- Meeting summary and goal analysis now work on iOS too.
- The multi-model load balancer and its toggles are replaced by NovaAIKit's Auto failover.

### Security
- One-time migration: old AI settings move to NovaAIKit; the OpenRouter key moves from
  `com.jordankoch.oneonone.openrouter` to `com.jkoch.oneonone.openrouter` (old item deleted after a verified
  copy); plaintext OpenAI keys in UserDefaults move to the Keychain; Google/Azure/AWS/IBM secrets are deleted.
  Those backends are not supported.

### Removed
- Old AI client code: `AIService+LoadBalancing`, `ModelRegistry`, `OpenRouterProvider`, `LLMBackendType`,
  `KeychainStore`, `ChatMessage`, the unused widget copies of `AIBackendManager*` / `AIBackendStatusMenu`, and
  the unused `Python/ai_daemon.py`. `LoadBalancerTests` were rewritten as `AIKitAdoptionTests` (7 categories).

### Fixed
- The iOS app builds again (the widget's `AIBackendManager` used `Process`, and the app icon had no iOS entry).
- Ad hoc / locally signed builds skip iCloud setup instead of crashing when the iCloud entitlement is missing.
- `GET /api/status` reports the real app version.
- Zero compiler warnings (unused CloudKit `save` results, test warnings).

## Post-2.8.0 work (not released on its own; superseded by 2.9.0)

### Added
- Multi-model LLM load balancer layered onto the existing AIService providers:
  OpenRouter frontier models (one Keychain-stored key), an optional Nova Gateway
  backend, and balanced dispatch across all discovered local models (Ollama + MLX).
- Three settings toggles (use all local models / enable all frontier models /
  route through Nova Gateway). Meeting-summary generation and other AI features
  route through balanced dispatch when a toggle is on, and fall back to the
  single-provider path otherwise. Ollama and the other providers keep working.
- Network-free `LoadBalancerTests` covering discovery parsing, pool composition,
  and the round-robin / least-busy selection policies.

### Fixed
- Pre-existing launch crash (not introduced by this change): `CloudKitService`
  eagerly called `CKContainer(identifier:)` at startup, which os_crashes an
  unsigned XCTest / CI host app (no iCloud entitlement) before any test runs.
  CloudKit setup is now skipped under XCTest, disabling sync gracefully. This
  lets `xcodebuild test` (and CI) run; production launches are unaffected.

### Changed
- CI (`build.yml`) upgraded from build-only to `xcodebuild test` on macOS with a
  Metal Toolchain step, mirroring the AIStudio workflow.

### Planned
- Performance improvements
- Additional features based on community feedback

## [1.0.0] - 2025-01-01

### Added
- Initial release
- Core functionality
- macOS native interface
- MIT License

---

*For detailed release notes, see [GitHub Releases](https://github.com/kochj23/OneOnOne/releases).*
