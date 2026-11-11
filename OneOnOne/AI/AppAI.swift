//
//  AppAI.swift
//  OneOnOne
//
//  The app's one AI object (NovaAIKit). Settings persist in UserDefaults (no secrets); API keys live only in the
//  Keychain under com.jkoch.oneonone.<backend>.
//
//  Created by Jordan Koch on 2026-11-11.
//  Copyright © 2026 Jordan Koch. All rights reserved.
//

import Foundation
import NovaAIKit

@MainActor
enum AppAI {
    nonisolated static let appID = "oneonone"
    nonisolated static let appName = "OneOnOne"

    nonisolated static let configuration = NovaAIConfiguration(appID: appID, appName: appName)

    static let shared: NovaAI = {
        let ai = NovaAI(configuration: configuration)
        AppAI.migrateLegacy(ai)
        return ai
    }()
}

// MARK: - One-time migration from OneOnOne's own AIService (≤ 2.2.0)

extension AppAI {
    /// Old OneOnOne UserDefaults keys → NovaAIKit backend URL / model.
    nonisolated static let legacyURLKeys: [(key: String, backend: NovaAIBackend)] = [
        ("ollamaEndpoint", .ollama), ("openWebUIEndpoint", .openWebUI), ("mlxEndpoint", .mlx),
        ("tinyChatEndpoint", .tinyChat), ("novaGatewayURL", .novaGateway),
    ]
    nonisolated static let legacyModelKeys: [(key: String, backend: NovaAIBackend)] = [
        ("ollamaModel", .ollama), ("openWebUIModel", .openWebUI), ("mlxModel", .mlx),
        ("selectedOpenRouterModel", .openRouter),
    ]
    /// Old keys with no successor (provider pick and the old load-balancer toggles: NovaAIKit's Auto failover
    /// replaces them).
    nonisolated static let legacyObsoleteKeys = ["aiProvider", "useAllLocalModels", "enableAllFrontierModels", "useNovaGateway"]
    /// The OpenRouter key the old AIService kept in its own Keychain service (this app's alone, so it is removed
    /// after a verified copy).
    nonisolated static let legacyOpenRouterService = "com.jordankoch.oneonone.openrouter"
    nonisolated static let legacyMarkerKey = "OneOnOne.legacyAISettingsMigrated"

    static func migrateLegacy(_ ai: NovaAI, defaults: UserDefaults = .standard) {
        // 3a. Generic legacy AI keys (ollamaModel, aiEnabled, plaintext OpenAI keys, obsolete cloud secrets).
        ai.migrateFromLegacyAIBackendManager(defaults: defaults)

        // OneOnOne's own keys, once.
        if !defaults.bool(forKey: legacyMarkerKey) {
            var s = ai.settings
            for (key, backend) in legacyURLKeys {
                if let v = defaults.string(forKey: key), !v.isEmpty { s.setURL(v, for: backend) }
                defaults.removeObject(forKey: key)
            }
            for (key, backend) in legacyModelKeys {
                if let v = defaults.string(forKey: key), !v.isEmpty { s.setModel(v, for: backend) }
                defaults.removeObject(forKey: key)
            }
            legacyObsoleteKeys.forEach { defaults.removeObject(forKey: $0) }
            ai.settings = s
            defaults.set(true, forKey: legacyMarkerKey)
        }

        // 3b. Old Keychain item → com.jkoch.oneonone.openrouter (copy, verify, then delete the old one).
        ai.migrateLegacyKey(service: legacyOpenRouterService, account: "apiKey", to: .openRouter, deleteLegacy: true)

        // 3c. Removed backends' secrets under the old service (delete only, never read).
        ai.keys.deleteObsoleteLegacyItems(service: legacyOpenRouterService)
    }
}
