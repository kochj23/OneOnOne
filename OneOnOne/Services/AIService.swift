//
//  AIService.swift
//  OneOnOne
//
//  OneOnOne's AI features (meeting summaries, action items, conversation starters, weekly recap, follow-ups,
//  goal analysis, email summaries for Nova). Transport, backends, failover, retries and keys come from NovaAIKit
//  (`AppAI.shared`); this file keeps only the app's prompts, its built-in (non-AI) fallbacks and its validators.
//
//  Every feature returns a value: AI when it is on and answers sensibly, otherwise the deterministic built-in
//  result. `NovaAIResult.source` says which.
//
//  Created by Jordan Koch on 2026-02-02. Migrated to NovaAIKit 1.0.0 on 2026-11-11.
//  Copyright © 2026 Jordan Koch. All rights reserved.
//

import Foundation
import NovaAIKit

@MainActor
enum AIService {
    static let systemPrompt = "You are a helpful assistant for managing 1:1 meetings and team relationships."

    // MARK: - Features

    /// Meeting summary from notes. Built-in: the first sentences of the notes plus detected action items.
    static func generateMeetingSummary(notes: String, attendees: [String], ai: NovaAI? = nil) async -> NovaAIResult<String> {
        let prompt = """
        You are a helpful assistant that summarizes meeting notes concisely.

        Meeting attendees: \(attendees.joined(separator: ", "))

        Meeting notes:
        \(notes)

        Please provide a brief summary (2-3 paragraphs) of the key points discussed, decisions made, and action items identified.

        Summary:
        """
        return await (ai ?? AppAI.shared).text(request(prompt), validate: AIFallbacks.textValidator(max: AIFallbacks.maxSummaryLength)) {
            AIFallbacks.meetingSummary(notes: notes, attendees: attendees)
        }
    }

    /// Action items from notes. Built-in: lines that look like tasks (checkboxes, TODO, "will", "need to", …).
    static func extractActionItems(from notes: String, ai: NovaAI? = nil) async -> NovaAIResult<[String]> {
        let prompt = """
        You are a helpful assistant that identifies action items from meeting notes.

        Meeting notes:
        \(notes)

        Please list all action items mentioned or implied in these notes. Format each action item on its own line starting with "- ".

        Action items:
        """
        return await (ai ?? AppAI.shared).generate(request(prompt), validate: AIFallbacks.listValidator(max: 20)) {
            AIFallbacks.actionItems(from: notes)
        }
    }

    /// Conversation starters for the next 1:1. Built-in: topics derived from the recent meetings and the standard
    /// 1:1 themes (career, challenges, wins).
    static func suggestConversationTopics(for person: Person, recentMeetings: [Meeting], ai: NovaAI? = nil) async -> NovaAIResult<[String]> {
        let meetingContext = recentMeetings.prefix(3).map { meeting in
            "- \(meeting.date.formatted(date: .abbreviated, time: .omitted)): \(meeting.title)"
        }.joined(separator: "\n")

        let prompt = """
        You are a helpful assistant preparing for a 1:1 meeting.

        Person: \(person.name)
        Title: \(person.title ?? "Unknown")

        Recent meetings:
        \(meetingContext)

        Suggest 3-5 conversation topics or questions to ask in the next 1:1. Consider:
        - Following up on previous discussions
        - Career development
        - Current challenges
        - Wins and recognition

        Format each suggestion on its own line starting with "- ".

        Suggestions:
        """
        let titles = recentMeetings.prefix(3).map(\.title)
        return await (ai ?? AppAI.shared).generate(request(prompt), validate: AIFallbacks.listValidator(max: 8)) {
            AIFallbacks.conversationTopics(recentMeetingTitles: titles)
        }
    }

    /// Weekly recap. Built-in: meeting count and list plus the highest-priority open action items.
    static func generateWeeklyRecap(meetings: [Meeting], openActionItems: [ActionItem], ai: NovaAI? = nil) async -> NovaAIResult<String> {
        let meetingList = meetings.map { meeting in
            "- \(meeting.date.formatted(date: .abbreviated, time: .shortened)): \(meeting.title) (\(meeting.meetingType.rawValue))"
        }.joined(separator: "\n")

        let actionList = openActionItems.prefix(10).map { item in
            "- \(item.title) [\(item.priority.rawValue)]"
        }.joined(separator: "\n")

        let prompt = """
        You are a helpful assistant creating a weekly recap.

        Meetings this week:
        \(meetingList)

        Open action items:
        \(actionList)

        Please provide a brief weekly recap including:
        1. Summary of meetings held
        2. Key themes or topics discussed
        3. Priority action items to focus on
        4. Any patterns or insights noticed

        Weekly Recap:
        """
        let meetingTitles = meetings.map(\.title)
        let items = openActionItems.prefix(10).map { ($0.title, $0.priority.rawValue) }
        return await (ai ?? AppAI.shared).text(request(prompt), validate: AIFallbacks.textValidator(max: AIFallbacks.maxSummaryLength)) {
            AIFallbacks.weeklyRecap(meetingTitles: meetingTitles, actionItems: Array(items))
        }
    }

    /// Follow-up topics from notes. Built-in: open questions and "follow up / next time / revisit" lines.
    static func suggestFollowUps(meetingNotes: String, ai: NovaAI? = nil) async -> NovaAIResult<[String]> {
        let prompt = """
        You are a helpful assistant identifying follow-up items from meeting notes.

        Meeting notes:
        \(meetingNotes)

        List topics or questions that should be followed up on in a future meeting. Format each on its own line starting with "- ".

        Follow-ups:
        """
        return await (ai ?? AppAI.shared).generate(request(prompt), validate: AIFallbacks.listValidator(max: 15)) {
            AIFallbacks.followUps(from: meetingNotes)
        }
    }

    /// Email summary for Nova (OneOnOne's local API). Built-in: the first sentences of the email.
    static func summarizeEmailForNova(content: String, context: String = "", ai: NovaAI? = nil) async -> NovaAIResult<String> {
        let contextBlock = context.isEmpty ? "" : "Context: \(context)\n\n"
        let prompt = """
        You are summarizing an email for Jordan Koch's AI assistant Nova.

        \(contextBlock)Email:
        \(content)

        Provide a concise summary (2-3 sentences) covering: who sent it, what they are communicating, and any action required from Jordan.

        Summary:
        """
        return await (ai ?? AppAI.shared).text(request(prompt, maxTokens: 400), validate: AIFallbacks.textValidator(max: 2000)) {
            AIFallbacks.leadingSentences(content, count: 3, max: 600)
        }
    }

    /// Goal progress analysis. Built-in: progress, milestone status, overdue warning and the next milestone.
    static func analyzeGoalProgress(goal: Goal, relatedMeetings: [Meeting], ai: NovaAI? = nil) async -> NovaAIResult<String> {
        let milestoneStatus = goal.milestones.map { milestone in
            "- \(milestone.title): \(milestone.isCompleted ? "Complete" : "Pending")"
        }.joined(separator: "\n")

        let prompt = """
        You are a helpful assistant analyzing goal progress.

        Goal: \(goal.title)
        Description: \(goal.description ?? "No description")
        Category: \(goal.category.rawValue)
        Status: \(goal.status.rawValue)
        Progress: \(Int(goal.progress * 100))%

        Milestones:
        \(milestoneStatus)

        Discussed in \(relatedMeetings.count) meetings.

        Please provide:
        1. Assessment of current progress
        2. Potential blockers or risks
        3. Recommendations for next steps
        4. Suggested timeline adjustments if needed

        Analysis:
        """
        let snapshot = AIFallbacks.GoalSnapshot(goal: goal, meetingCount: relatedMeetings.count)
        return await (ai ?? AppAI.shared).text(request(prompt), validate: AIFallbacks.textValidator(max: AIFallbacks.maxSummaryLength)) {
            AIFallbacks.goalAnalysis(snapshot)
        }
    }

    private static func request(_ prompt: String, maxTokens: Int = 1024) -> NovaAIRequest {
        NovaAIRequest(prompt: prompt, system: systemPrompt, temperature: 0.7, maxTokens: maxTokens)
    }
}

// MARK: - Built-in fallbacks and validators (pure, nonisolated, unit-tested)

enum AIFallbacks {
    static let maxSummaryLength = 6000
    static let maxListItemLength = 300

    // MARK: Validators

    /// Text: non-empty after removing reasoning blocks, capped at `max` characters.
    static func textValidator(max: Int) -> @Sendable (String) throws -> String {
        { raw in
            guard let text = NovaAIText.clean(raw, max: max), text.count >= 2 else {
                throw NovaAIValidationError("empty reply")
            }
            return text
        }
    }

    /// Lists: at least one item, at most `max`, each item trimmed and capped; headings ("Action items:") dropped.
    static func listValidator(max: Int) -> @Sendable (String) throws -> [String] {
        { raw in
            guard let text = NovaAIText.clean(raw) else { throw NovaAIValidationError("empty reply") }
            // Only marked lines count ("- x", "* x", "• x", "1. x"); prose around the list is ignored.
            let marked = text.components(separatedBy: .newlines).filter {
                $0.range(of: #"^\s*(\d+[.)]|[-*•])\s+\S"#, options: .regularExpression) != nil
            }
            let items = parseList(marked.joined(separator: "\n"), max: max)
            if items.isEmpty { throw NovaAIValidationError("no list items; put each item on its own line starting with \"- \"") }
            return items
        }
    }

    static func parseList(_ text: String, max: Int) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for item in NovaAIText.listItems(text) {
            let t = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, !t.hasSuffix(":"), t.count > 2 else { continue }
            let capped = String(t.prefix(maxListItemLength))
            guard seen.insert(capped.lowercased()).inserted else { continue }
            out.append(capped)
            if out.count == max { break }
        }
        return out
    }

    // MARK: Text helpers

    /// The first `count` sentences of `text` (whitespace collapsed), capped at `max` characters.
    static func leadingSentences(_ text: String, count: Int, max: Int) -> String {
        let collapsed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !collapsed.isEmpty else { return "" }
        var sentences: [String] = []
        collapsed.enumerateSubstrings(in: collapsed.startIndex..<collapsed.endIndex, options: .bySentences) { s, _, _, stop in
            if let s = s?.trimmingCharacters(in: .whitespaces), !s.isEmpty { sentences.append(s) }
            if sentences.count == count { stop = true }
        }
        let joined = sentences.isEmpty ? collapsed : sentences.joined(separator: " ")
        return joined.count > max ? String(joined.prefix(max)) + "…" : joined
    }

    private static let actionMarkers = ["todo", "to do", "action:", "action item", "ai:", "[ ]", "will ", "needs to",
                                        "need to", "should ", "must ", "owner:", "by friday", "by monday", "follow up with"]
    private static let followUpMarkers = ["follow up", "follow-up", "followup", "next time", "next 1:1", "revisit",
                                          "circle back", "check in", "check back", "tbd", "open question"]

    private static func noteLines(_ notes: String) -> [String] {
        notes.components(separatedBy: .newlines).compactMap { line in
            let t = line.trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: #"^(\d+[.)]|[-*•])\s*"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? nil : t
        }
    }

    /// Task-like lines in the notes.
    static func actionItems(from notes: String) -> [String] {
        let items = noteLines(notes).filter { line in
            let l = line.lowercased()
            return !line.hasSuffix("?") && actionMarkers.contains { l.contains($0) }
        }.map { $0.replacingOccurrences(of: #"^\[\s?\]\s*"#, with: "", options: .regularExpression) }
        return parseList(items.joined(separator: "\n"), max: 20)
    }

    /// Questions and explicit follow-up lines in the notes.
    static func followUps(from notes: String) -> [String] {
        let items = noteLines(notes).filter { line in
            let l = line.lowercased()
            return line.hasSuffix("?") || followUpMarkers.contains { l.contains($0) }
        }
        return parseList(items.joined(separator: "\n"), max: 15)
    }

    static func meetingSummary(notes: String, attendees: [String]) -> String {
        var parts: [String] = []
        if !attendees.isEmpty { parts.append("Attendees: \(attendees.joined(separator: ", ")).") }
        let lead = leadingSentences(notes, count: 3, max: 800)
        if !lead.isEmpty { parts.append(lead) }
        let actions = actionItems(from: notes)
        if !actions.isEmpty {
            parts.append("Action items:\n" + actions.prefix(10).map { "- \($0)" }.joined(separator: "\n"))
        }
        return parts.isEmpty ? "No notes to summarize." : parts.joined(separator: "\n\n")
    }

    static func conversationTopics(recentMeetingTitles: [String]) -> [String] {
        var topics = recentMeetingTitles.prefix(2).map { "Follow up on \"\($0)\": what has changed since then?" }
        topics += [
            "Career development: what would you like to be doing more of in the next six months?",
            "Current challenges: is anything blocking you that I can help remove?",
            "Wins and recognition: what went well recently that deserves credit?",
        ]
        return topics
    }

    static func weeklyRecap(meetingTitles: [String], actionItems: [(title: String, priority: String)]) -> String {
        var out = "Meetings this week: \(meetingTitles.count)"
        if !meetingTitles.isEmpty {
            out += "\n" + meetingTitles.prefix(15).map { "- \($0)" }.joined(separator: "\n")
        }
        out += "\n\nOpen action items: \(actionItems.count)"
        let rank = ["Critical": 0, "Urgent": 0, "High": 1, "Medium": 2, "Low": 3]
        let sorted = actionItems.enumerated().sorted {
            (rank[$0.element.priority] ?? 2, $0.offset) < (rank[$1.element.priority] ?? 2, $1.offset)
        }.map(\.element)
        if !sorted.isEmpty {
            out += "\n" + sorted.prefix(5).map { "- \($0.title) [\($0.priority)]" }.joined(separator: "\n")
        }
        return out
    }

    /// The goal fields the built-in analysis needs (Sendable copy for the fallback closure).
    struct GoalSnapshot: Sendable {
        var title: String
        var status: String
        var progress: Double
        var completedMilestones: Int
        var totalMilestones: Int
        var nextMilestone: String?
        var isOverdue: Bool
        var meetingCount: Int

        init(title: String, status: String, progress: Double, completedMilestones: Int, totalMilestones: Int,
             nextMilestone: String?, isOverdue: Bool, meetingCount: Int) {
            self.title = title
            self.status = status
            self.progress = progress
            self.completedMilestones = completedMilestones
            self.totalMilestones = totalMilestones
            self.nextMilestone = nextMilestone
            self.isOverdue = isOverdue
            self.meetingCount = meetingCount
        }

        init(goal: Goal, meetingCount: Int) {
            self.init(title: goal.title, status: goal.status.rawValue, progress: goal.progress,
                      completedMilestones: goal.milestones.filter(\.isCompleted).count,
                      totalMilestones: goal.milestones.count,
                      nextMilestone: goal.milestones.first { !$0.isCompleted }?.title,
                      isOverdue: goal.isOverdue, meetingCount: meetingCount)
        }
    }

    static func goalAnalysis(_ g: GoalSnapshot) -> String {
        let pct = Int((min(max(g.progress, 0), 1) * 100).rounded())
        var lines = ["Progress: \(pct)% (\(g.status))."]
        if g.totalMilestones > 0 {
            lines.append("Milestones: \(g.completedMilestones) of \(g.totalMilestones) complete.")
        } else {
            lines.append("No milestones yet: break the goal into milestones to track it.")
        }
        if g.isOverdue { lines.append("Risk: the target date has passed. Agree on a new date or reduce scope.") }
        if let next = g.nextMilestone { lines.append("Next step: \(next).") }
        lines.append(g.meetingCount == 0
                     ? "Not discussed in any meeting yet: put it on the next 1:1 agenda."
                     : "Discussed in \(g.meetingCount) meeting(s).")
        return lines.joined(separator: "\n")
    }
}
