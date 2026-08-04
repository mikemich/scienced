import Foundation

/// Shared settings + cache, backed by the App Group container so the app and
/// the widget see the same data. Falls back to standard UserDefaults when the
/// App Group isn't configured yet, so the app still runs out of the box.
enum PaperStore {

    static let appGroupID = "group.com.mikemich.ScienceDaily"

    static var defaults: UserDefaults {
        if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) != nil,
           let shared = UserDefaults(suiteName: appGroupID) {
            return shared
        }
        return .standard
    }

    // MARK: - Settings keys

    private enum Key {
        static let topics = "settings.topics"
        static let aiProvider = "settings.aiProvider"
        static let claudeModel = "settings.claudeModel"
        static let openAIModel = "settings.openAIModel"
        static let readingMode = "settings.readingMode"
        static let dailyPick = "cache.dailyPick"
        static let history = "cache.history"
        static let summaries = "cache.summaries"
    }

    // MARK: - Settings

    static var selectedTopicIDs: [String] {
        get { defaults.stringArray(forKey: Key.topics) ?? Topic.defaultSelection }
        set { defaults.set(newValue, forKey: Key.topics) }
    }

    static var selectedCategories: [String] {
        Topic.topics(withIDs: selectedTopicIDs).flatMap(\.categories)
    }

    static var aiProviderRawValue: String {
        get { defaults.string(forKey: Key.aiProvider) ?? "off" }
        set { defaults.set(newValue, forKey: Key.aiProvider) }
    }

    static var claudeModel: String {
        get { defaults.string(forKey: Key.claudeModel) ?? "claude-opus-5" }
        set { defaults.set(newValue, forKey: Key.claudeModel) }
    }

    static var openAIModel: String {
        get { defaults.string(forKey: Key.openAIModel) ?? "gpt-5.1" }
        set { defaults.set(newValue, forKey: Key.openAIModel) }
    }

    /// "tldr" or "sections"
    static var preferredReadingMode: String {
        get { defaults.string(forKey: Key.readingMode) ?? "tldr" }
        set { defaults.set(newValue, forKey: Key.readingMode) }
    }

    // MARK: - Daily pick

    static func dayKey(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = .current
        return formatter.string(from: date)
    }

    private static var topicsFingerprint: String {
        selectedTopicIDs.sorted().joined(separator: ",")
    }

    /// Process-stable FNV-1a hash (String.hashValue is randomly seeded per
    /// process, so it can't be used for cross-process determinism).
    private static func stableHash(_ string: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return hash
    }

    static func cachedDailyPick() -> DailyPick? {
        guard let data = defaults.data(forKey: Key.dailyPick) else { return nil }
        return try? JSONDecoder().decode(DailyPick.self, from: data)
    }

    private static func saveDailyPick(_ pick: DailyPick) {
        if let data = try? JSONEncoder().encode(pick) {
            defaults.set(data, forKey: Key.dailyPick)
        }
        appendHistory(HistoryEntry(dayKey: pick.dayKey, paper: pick.paper))
    }

    /// Returns today's paper, fetching and picking deterministically if needed.
    static func todaysPaper() async throws -> Paper {
        let key = dayKey()
        let fingerprint = topicsFingerprint
        if let cached = cachedDailyPick(), cached.dayKey == key, cached.topicsFingerprint == fingerprint {
            return cached.paper
        }

        let papers = try await ArxivClient.fetchRecent(categories: selectedCategories)
        guard let paper = deterministicPick(from: papers, dayKey: key) else {
            throw ArxivError.emptyFeed
        }
        saveDailyPick(DailyPick(dayKey: key, topicsFingerprint: fingerprint, paper: paper))
        return paper
    }

    /// Picks a *different* random paper for today (the "surprise me" button).
    static func reroll(excluding currentID: String?) async throws -> Paper {
        let papers = try await ArxivClient.fetchRecent(categories: selectedCategories)
        let candidates = papers.filter { $0.id != currentID }
        guard let paper = (candidates.isEmpty ? papers : candidates).randomElement() else {
            throw ArxivError.emptyFeed
        }
        saveDailyPick(DailyPick(dayKey: dayKey(), topicsFingerprint: topicsFingerprint, paper: paper))
        return paper
    }

    /// Scores every candidate by hash(dayKey + paper.id) and takes the lowest.
    /// Deliberately *not* index-based: arXiv keeps publishing during the day, so
    /// an index into the feed would drift as the feed grows, while a per-paper
    /// score keeps the same winner as long as it's still in the feed.
    private static func deterministicPick(from papers: [Paper], dayKey: String) -> Paper? {
        papers.min { a, b in
            stableHash(dayKey + "|" + a.id) < stableHash(dayKey + "|" + b.id)
        }
    }

    // MARK: - History

    static func history() -> [HistoryEntry] {
        guard let data = defaults.data(forKey: Key.history) else { return [] }
        return (try? JSONDecoder().decode([HistoryEntry].self, from: data)) ?? []
    }

    private static func appendHistory(_ entry: HistoryEntry) {
        var entries = history().filter { $0.paper.id != entry.paper.id }
        entries.insert(entry, at: 0)
        if entries.count > 60 { entries = Array(entries.prefix(60)) }
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: Key.history)
        }
    }

    // MARK: - Summary cache

    static func cachedSummaryData(for cacheKey: String) -> Data? {
        let dict = defaults.dictionary(forKey: Key.summaries) as? [String: Data]
        return dict?[cacheKey]
    }

    static func storeSummaryData(_ data: Data, for cacheKey: String) {
        var dict = (defaults.dictionary(forKey: Key.summaries) as? [String: Data]) ?? [:]
        if dict.count > 50 { dict.removeAll() }
        dict[cacheKey] = data
        defaults.set(dict, forKey: Key.summaries)
    }
}
