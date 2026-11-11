//
//  AIKitAdoptionTests.swift
//  OneOnOneTests
//
//  OneOnOne's contract with NovaAIKit, grouped into the 7 test categories (security, performance, retry, unit,
//  integration, functional, frame/UI-state). NovaAIKit's own suite covers backends, transport and the Keychain;
//  these tests cover what OneOnOne adds: prompts → validators → built-in fallbacks, migration, settings, sources.
//
//  Never touches the real Keychain, UserDefaults.standard or the network: in-memory stores and a stub URLProtocol.
//  All fixtures are synthetic.
//
//  Copyright © 2026 Jordan Koch. All rights reserved.
//

import XCTest
import SwiftUI
import NovaAIKit
@testable import OneOnOne

// MARK: - Test support

/// Canned HTTP replies. Every request is recorded; nothing reaches a server.
final class AIStub: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var handler: (@Sendable (URLRequest) -> (Int, String)?)?
    private static var seen: [URL] = []

    static func respond(_ h: (@Sendable (URLRequest) -> (Int, String)?)?) { lock.lock(); handler = h; seen = []; lock.unlock() }
    static var requests: [URL] { lock.lock(); defer { lock.unlock() }; return seen }
    static var chatRequests: [URL] { requests.filter { $0.path.hasSuffix("/api/chat") || $0.path.hasSuffix("/chat/completions") } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock()
        if let url = request.url { Self.seen.append(url) }
        let reply = Self.handler?(request)
        Self.lock.unlock()
        guard let (status, body) = reply, let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "application/json"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}

    /// An Ollama /api/chat reply carrying `text`.
    static func ollama(_ text: String) -> (Int, String) {
        let data = try! JSONSerialization.data(withJSONObject: ["model": "qwen3:8b", "done": true,
                                                                "message": ["role": "assistant", "content": text]])
        return (200, String(decoding: data, as: UTF8.self))
    }
}

enum AITestSupport {
    static let ollamaOnly = NovaAISettings(backend: .ollama)

    @MainActor
    static func makeAI(_ s: NovaAISettings = NovaAISettings(), keys: NovaAIMemoryKeyStore = NovaAIMemoryKeyStore()) -> NovaAI {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [AIStub.self]
        return NovaAI(configuration: AppAI.configuration, storage: NovaAIMemoryStorage(s), keyStore: keys,
                      session: URLSession(configuration: cfg), sleep: { _ in })
    }

    static let notes = """
    Discussed the Q3 roadmap and the on-call rotation.
    The team agreed to move the release to next sprint. Morale is good.
    - TODO: Alex will draft the rotation doc by Friday
    - [ ] Sam needs to review the dashboard alerts
    Should we revisit the hiring plan next time?
    """

    static func person() -> Person { Person(name: "Test Person", title: "Engineer") }

    static func meeting(_ title: String) -> Meeting { Meeting(title: title, date: Date()) }

    static func goal() -> Goal {
        var g = Goal(title: "Ship the widget", category: .project)
        g.milestones = [Milestone(title: "Design"), Milestone(title: "Build")]
        g.milestones[0].isCompleted = true
        g.progress = 0.5
        return g
    }

    /// Repo root (…/OneOnOne), from this file's path.
    static var repoRoot: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
}

// MARK: - 1. Security

final class AIKitSecurityTests: XCTestCase {
    override func tearDown() { AIStub.respond(nil); super.tearDown() }

    func testKeychainServiceNames() {
        let c = AppAI.configuration
        XCTAssertEqual(c.appID, "oneonone")
        XCTAssertEqual(c.keychainService(for: .openRouter), "com.jkoch.oneonone.openrouter")
        XCTAssertEqual(c.keychainService(for: .openAI), "com.jkoch.oneonone.openai")
        XCTAssertEqual(NovaAIConfiguration.keychainAccount, "apiKey")
    }

    @MainActor
    func testLegacyOpenRouterKeyMovesToNewServiceAndOldItemIsDeleted() {
        let store = NovaAIMemoryKeyStore()
        store.write("sk-or-synthetic", service: AppAI.legacyOpenRouterService, account: "apiKey")
        let ai = AITestSupport.makeAI(keys: store)
        let defaults = UserDefaults(suiteName: "oneonone.tests.\(UUID().uuidString)")!
        AppAI.migrateLegacy(ai, defaults: defaults)
        XCTAssertTrue(ai.hasAPIKey(for: .openRouter))
        XCTAssertEqual(store.read(service: "com.jkoch.oneonone.openrouter", account: "apiKey"), "sk-or-synthetic")
        XCTAssertNil(store.read(service: AppAI.legacyOpenRouterService, account: "apiKey"))
    }

    @MainActor
    func testPlaintextKeysLeaveUserDefaults() {
        let defaults = UserDefaults(suiteName: "oneonone.tests.\(UUID().uuidString)")!
        defaults.set("sk-synthetic-openai", forKey: "AIBackend_OpenAI_Key")
        defaults.set("synthetic-google", forKey: "AIBackend_GoogleCloud_Key")
        let store = NovaAIMemoryKeyStore()
        let ai = AITestSupport.makeAI(keys: store)
        AppAI.migrateLegacy(ai, defaults: defaults)
        XCTAssertNil(defaults.object(forKey: "AIBackend_OpenAI_Key"))
        XCTAssertNil(defaults.object(forKey: "AIBackend_GoogleCloud_Key"))
        XCTAssertTrue(ai.hasAPIKey(for: .openAI))
        // Settings never hold a key.
        let encoded = String(decoding: try! JSONEncoder().encode(ai.settings), as: UTF8.self)
        XCTAssertFalse(encoded.contains("sk-synthetic"))
    }

    @MainActor
    func testKeyIsNeverSentOverPlainHTTP() async {
        AIStub.respond { _ in AIStub.ollama("should never be called") }
        var s = NovaAISettings(backend: .openRouter)
        s.setURL("http://openrouter.example.invalid/api/v1", for: .openRouter)
        let ai = AITestSupport.makeAI(s)
        ai.setAPIKey("sk-or-synthetic", for: .openRouter)
        let r = await AIService.summarizeEmailForNova(content: "Hello there. Please reply.", ai: ai)
        XCTAssertFalse(r.isAI)
        XCTAssertTrue(AIStub.chatRequests.isEmpty, "a key must not travel over http")
    }

    func testNoLegacyAIClientInSources() throws {
        let root = AITestSupport.repoRoot
        let banned = ["AIBackendManager.shared", "EthicalAIGuardian", "AIBackendStatusMenu", "OPENAI_API_KEY",
                      "OpenRouterProvider", "KeychainStore(", "/api/generate"]
        var hits: [String] = []
        for dir in ["OneOnOne", "OneOnOne Widget"] {
            let e = FileManager.default.enumerator(at: root.appendingPathComponent(dir), includingPropertiesForKeys: nil)
            while let url = e?.nextObject() as? URL {
                guard url.pathExtension == "swift", let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
                for b in banned where text.contains(b) { hits.append("\(url.lastPathComponent): \(b)") }
            }
        }
        XCTAssertEqual(hits, [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Python/ai_daemon.py").path))
    }
}

// MARK: - 2. Performance

final class AIKitPerformanceTests: XCTestCase {
    func testFallbacksAreFastOnLargeNotes() {
        let big = String(repeating: AITestSupport.notes + "\n", count: 2_000)
        measure {
            _ = AIFallbacks.meetingSummary(notes: big, attendees: ["A", "B"])
            _ = AIFallbacks.actionItems(from: big)
            _ = AIFallbacks.followUps(from: big)
        }
    }

    @MainActor
    func testOfflineFallbackDoesNotHang() async {
        AIStub.respond(nil) // every request refused
        let ai = AITestSupport.makeAI()
        let start = Date()
        let r = await AIService.generateMeetingSummary(notes: AITestSupport.notes, attendees: ["A"], ai: ai)
        XCTAssertFalse(r.isAI)
        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
    }
}

// MARK: - 3. Retry

final class AIKitRetryTests: XCTestCase {
    override func tearDown() { AIStub.respond(nil); super.tearDown() }

    @MainActor
    func testTransientServerErrorIsRetried() async {
        let calls = Counter()
        AIStub.respond { req in
            guard req.url?.path == "/api/chat" else { return nil }
            return calls.next() == 1 ? (503, "{}") : AIStub.ollama("Summary after retry.")
        }
        let ai = AITestSupport.makeAI(AITestSupport.ollamaOnly)
        let r = await AIService.generateMeetingSummary(notes: AITestSupport.notes, attendees: [], ai: ai)
        XCTAssertTrue(r.isAI)
        XCTAssertEqual(r.value, "Summary after retry.")
        XCTAssertGreaterThanOrEqual(calls.value, 2)
    }

    @MainActor
    func testRejectedReplyIsAskedAgainOnce() async {
        let calls = Counter()
        AIStub.respond { req in
            guard req.url?.path == "/api/chat" else { return nil }
            return calls.next() == 1 ? AIStub.ollama("No list here at all") : AIStub.ollama("- Check in on the rotation doc\n- Ask about hiring")
        }
        let ai = AITestSupport.makeAI(AITestSupport.ollamaOnly)
        let r = await AIService.suggestFollowUps(meetingNotes: AITestSupport.notes, ai: ai)
        XCTAssertTrue(r.isAI)
        XCTAssertEqual(r.value, ["Check in on the rotation doc", "Ask about hiring"])
        XCTAssertEqual(calls.value, 2)
    }

    @MainActor
    func testRejectedTwiceFallsBack() async {
        AIStub.respond { req in req.url?.path == "/api/chat" ? AIStub.ollama("Action items:") : nil }
        let ai = AITestSupport.makeAI(AITestSupport.ollamaOnly)
        let r = await AIService.extractActionItems(from: AITestSupport.notes, ai: ai)
        XCTAssertFalse(r.isAI)
        guard case .fallback(.validationFailed) = r.source else { return XCTFail("expected validation fallback") }
        XCTAssertEqual(r.value, AIFallbacks.actionItems(from: AITestSupport.notes))
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func next() -> Int { lock.lock(); defer { lock.unlock() }; n += 1; return n }
    var value: Int { lock.lock(); defer { lock.unlock() }; return n }
}

// MARK: - 4. Unit (validators and fallbacks)

final class AIKitUnitTests: XCTestCase {
    func testTextValidatorRejectsEmptyAndThinkOnly() {
        let v = AIFallbacks.textValidator(max: 50)
        XCTAssertThrowsError(try v("   \n "))
        XCTAssertThrowsError(try v("<think>pondering</think>"))
        XCTAssertEqual(try v("<think>x</think> Fine."), "Fine.")
        XCTAssertEqual(try v(String(repeating: "a", count: 80)).count, 50)
    }

    func testListValidatorClampsAndDropsHeadings() throws {
        let v = AIFallbacks.listValidator(max: 3)
        XCTAssertThrowsError(try v("Action items:"))
        XCTAssertThrowsError(try v(""))
        let items = try v("Action items:\n- One thing\n* Two thing\n1. Three thing\n- Four thing\n- One thing")
        XCTAssertEqual(items, ["One thing", "Two thing", "Three thing"])
        let long = try v("- " + String(repeating: "x", count: 1_000))
        XCTAssertEqual(long.first?.count, AIFallbacks.maxListItemLength)
    }

    func testActionItemHeuristic() {
        let items = AIFallbacks.actionItems(from: AITestSupport.notes)
        XCTAssertEqual(items, ["TODO: Alex will draft the rotation doc by Friday", "Sam needs to review the dashboard alerts"])
        XCTAssertEqual(AIFallbacks.actionItems(from: ""), [])
    }

    func testFollowUpHeuristic() {
        XCTAssertEqual(AIFallbacks.followUps(from: AITestSupport.notes), ["Should we revisit the hiring plan next time?"])
    }

    func testLeadingSentences() {
        XCTAssertEqual(AIFallbacks.leadingSentences("One. Two!  Three? Four.", count: 2, max: 100), "One. Two!")
        XCTAssertEqual(AIFallbacks.leadingSentences("", count: 2, max: 100), "")
        XCTAssertTrue(AIFallbacks.leadingSentences(String(repeating: "word ", count: 100), count: 1, max: 20).hasSuffix("…"))
    }

    func testGoalAnalysisClampsProgress() {
        let s = AIFallbacks.GoalSnapshot(title: "G", status: "Active", progress: 7, completedMilestones: 0,
                                         totalMilestones: 0, nextMilestone: nil, isOverdue: true, meetingCount: 0)
        let text = AIFallbacks.goalAnalysis(s)
        XCTAssertTrue(text.contains("Progress: 100%"))
        XCTAssertTrue(text.contains("target date has passed"))
        XCTAssertTrue(text.contains("No milestones yet"))
    }

    func testWeeklyRecapOrdersByPriority() {
        let recap = AIFallbacks.weeklyRecap(meetingTitles: ["Sync"], actionItems: [("low one", "Low"), ("hot one", "Urgent")])
        XCTAssertTrue(recap.contains("Meetings this week: 1"))
        let hot = recap.range(of: "hot one")!.lowerBound
        let low = recap.range(of: "low one")!.lowerBound
        XCTAssertLessThan(hot, low)
    }

    /// Replaces the old LoadBalancerTests' backend-enum checks: NovaAIKit's backend list.
    func testBackendCatalog() {
        XCTAssertEqual(NovaAIBackend.allCases.count, 9)
        XCTAssertEqual(NovaAIBackend.novaGateway.rawValue, "novagateway")
        XCTAssertTrue(NovaAIBackend.novaGateway.displayName.hasPrefix("Nova Gateway"))
        XCTAssertEqual(NovaAIBackend.novaGateway.defaultURL, "http://127.0.0.1:18792")
        XCTAssertEqual(Set(NovaAIBackend.allCases.map(\.rawValue)),
                       ["auto", "ollama", "mlx", "tinyllm", "tinychat", "openwebui", "novagateway", "openrouter", "openai"])
    }
}

// MARK: - 5. Integration (migration + kit wiring)

final class AIKitIntegrationTests: XCTestCase {
    @MainActor
    func testLegacySettingsMigrateOnce() {
        let defaults = UserDefaults(suiteName: "oneonone.tests.\(UUID().uuidString)")!
        defaults.set("http://studio.example.lan:11434", forKey: "ollamaEndpoint")
        defaults.set("llama3.2", forKey: "ollamaModel")
        defaults.set("http://localhost:3000", forKey: "openWebUIEndpoint")
        defaults.set("http://localhost:8800", forKey: "mlxEndpoint")
        defaults.set("mlx-community/Synthetic-4bit", forKey: "mlxModel")
        defaults.set("http://localhost:8001", forKey: "tinyChatEndpoint")
        defaults.set("OpenWebUI", forKey: "aiProvider")
        defaults.set(true, forKey: "useAllLocalModels")

        let ai = AITestSupport.makeAI()
        AppAI.migrateLegacy(ai, defaults: defaults)
        XCTAssertEqual(ai.settings.url(for: .ollama), "http://studio.example.lan:11434")
        XCTAssertEqual(ai.settings.model(for: .ollama), "llama3.2")
        XCTAssertEqual(ai.settings.url(for: .openWebUI), "http://localhost:3000")
        XCTAssertEqual(ai.settings.url(for: .mlx), "http://localhost:8800")
        XCTAssertEqual(ai.settings.model(for: .mlx), "mlx-community/Synthetic-4bit")
        XCTAssertEqual(ai.settings.url(for: .tinyChat), "http://localhost:8001")
        XCTAssertEqual(ai.settings.backend, .auto, "old provider pick auto-switched; Auto failover replaces it")
        for key in ["ollamaEndpoint", "openWebUIEndpoint", "mlxEndpoint", "mlxModel", "tinyChatEndpoint", "aiProvider", "useAllLocalModels"] {
            XCTAssertNil(defaults.object(forKey: key), key)
        }
        XCTAssertTrue(defaults.bool(forKey: AppAI.legacyMarkerKey))

        // Second run: user changes are not overwritten.
        ai.settings.setURL("http://other.example.lan:11434", for: .ollama)
        defaults.set("http://studio.example.lan:11434", forKey: "ollamaEndpoint")
        AppAI.migrateLegacy(ai, defaults: defaults)
        XCTAssertEqual(ai.settings.url(for: .ollama), "http://other.example.lan:11434")
    }

    @MainActor
    func testFeaturesUseTheConfiguredBackend() async {
        AIStub.respond { req in req.url?.path == "/api/chat" ? AIStub.ollama("A concise synthetic summary.") : nil }
        defer { AIStub.respond(nil) }
        let ai = AITestSupport.makeAI(AITestSupport.ollamaOnly)
        let r = await AIService.generateMeetingSummary(notes: AITestSupport.notes, attendees: ["A"], ai: ai)
        XCTAssertTrue(r.isAI)
        XCTAssertEqual(r.value, "A concise synthetic summary.")
        XCTAssertEqual(r.source, .ai(backend: .ollama, model: NovaAIBackend.ollama.defaultModel))
        XCTAssertEqual(AIStub.chatRequests.first?.absoluteString, "http://localhost:11434/api/chat")
        XCTAssertEqual(ai.status.lastSource, r.source)
    }

    @MainActor
    func testSharedInstanceUsesOneOnOneIdentity() {
        XCTAssertEqual(AppAI.shared.configuration.appID, "oneonone")
        XCTAssertEqual(AppAI.shared.configuration.appName, "OneOnOne")
    }
}

// MARK: - 6. Functional (every feature works with AI off and offline)

final class AIKitFunctionalTests: XCTestCase {
    override func tearDown() { AIStub.respond(nil); super.tearDown() }

    @MainActor
    private func runAllFeatures(_ ai: NovaAI) async -> [(String, Bool, Bool)] {
        let p = AITestSupport.person()
        let meetings = [AITestSupport.meeting("Weekly sync"), AITestSupport.meeting("Planning")]
        let item = ActionItem(title: "Synthetic task", priority: .high, meetingId: UUID())
        var out: [(String, Bool, Bool)] = []
        let s = await AIService.generateMeetingSummary(notes: AITestSupport.notes, attendees: ["A"], ai: ai)
        out.append(("summary", !s.value.isEmpty, s.isAI))
        let a = await AIService.extractActionItems(from: AITestSupport.notes, ai: ai)
        out.append(("actions", !a.value.isEmpty, a.isAI))
        let t = await AIService.suggestConversationTopics(for: p, recentMeetings: meetings, ai: ai)
        out.append(("topics", t.value.count >= 3, t.isAI))
        let w = await AIService.generateWeeklyRecap(meetings: meetings, openActionItems: [item], ai: ai)
        out.append(("recap", w.value.contains("Meetings this week: 2"), w.isAI))
        let f = await AIService.suggestFollowUps(meetingNotes: AITestSupport.notes, ai: ai)
        out.append(("followups", !f.value.isEmpty, f.isAI))
        let e = await AIService.summarizeEmailForNova(content: "Hi team. The build is green. Please review.", ai: ai)
        out.append(("email", e.value == "Hi team. The build is green. Please review.", e.isAI))
        let g = await AIService.analyzeGoalProgress(goal: AITestSupport.goal(), relatedMeetings: meetings, ai: ai)
        out.append(("goal", g.value.contains("Milestones: 1 of 2 complete.") && g.value.contains("Next step: Build."), g.isAI))
        return out
    }

    @MainActor
    func testEveryFeatureWorksWithAIOff() async {
        AIStub.respond { _ in AIStub.ollama("must not be called") }
        let ai = AITestSupport.makeAI(NovaAISettings(enabled: false))
        for (name, ok, isAI) in await runAllFeatures(ai) {
            XCTAssertTrue(ok, name)
            XCTAssertFalse(isAI, name)
        }
        XCTAssertTrue(AIStub.requests.isEmpty, "AI off sends nothing")
    }

    @MainActor
    func testEveryFeatureFallsBackWhenOffline() async {
        AIStub.respond(nil)
        let ai = AITestSupport.makeAI()
        for (name, ok, isAI) in await runAllFeatures(ai) {
            XCTAssertTrue(ok, name)
            XCTAssertFalse(isAI, name)
        }
    }

    func testBuiltInSummaryContent() {
        let s = AIFallbacks.meetingSummary(notes: AITestSupport.notes, attendees: ["A", "B"])
        XCTAssertTrue(s.hasPrefix("Attendees: A, B."))
        XCTAssertTrue(s.contains("Action items:\n- TODO: Alex will draft"))
        XCTAssertEqual(AIFallbacks.meetingSummary(notes: "", attendees: []), "No notes to summarize.")
    }
}

// MARK: - 7. Frame / UI state

final class AIKitFrameTests: XCTestCase {
    override func tearDown() { AIStub.respond(nil); super.tearDown() }

    @MainActor
    func testStatusReflectsOnOffAndSource() async {
        let ai = AITestSupport.makeAI(NovaAISettings(enabled: false))
        XCTAssertEqual(ai.status.state, .off)
        _ = await AIService.generateMeetingSummary(notes: "Note.", attendees: [], ai: ai)
        XCTAssertEqual(ai.status.lastSource, .fallback(.disabled))
        XCTAssertEqual(ai.status.lastSource?.label, "Built-in")
        ai.isEnabled = true
        XCTAssertNotEqual(ai.status.state, .off)
    }

    @MainActor
    func testStatusGoesOfflineWhenNothingAnswers() async {
        AIStub.respond(nil)
        let ai = AITestSupport.makeAI(AITestSupport.ollamaOnly)
        await ai.refreshStatus()
        XCTAssertEqual(ai.status.state, .offline)
        XCTAssertFalse(ai.status.isReachable)
    }

    @MainActor
    func testSettingsAndIndicatorRender() {
        let ai = AITestSupport.makeAI()
        #if os(macOS)
        let settings = NSHostingView(rootView: NovaAISettingsView(ai: ai, footer: "footer").frame(width: 560, height: 560))
        settings.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(settings.fittingSize.height, 0)
        let indicator = NSHostingView(rootView: NovaAIStatusIndicator(ai: ai, checksOnAppear: false))
        indicator.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(indicator.fittingSize.width, 0)
        #endif
        XCTAssertNotEqual(NovaAIStatusIndicator.color(.online), NovaAIStatusIndicator.color(.offline))
    }
}
