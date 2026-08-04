import Foundation

/// A single arXiv paper.
struct Paper: Codable, Identifiable, Hashable {
    var id: String            // arXiv identifier, e.g. "2408.01234v1"
    var title: String
    var authors: [String]
    var abstract: String
    var categories: [String]  // arXiv category codes, e.g. ["astro-ph.CO"]
    var published: Date
    var pdfURL: URL?
    var absURL: URL?

    var primaryCategory: String { categories.first ?? "arXiv" }

    var authorLine: String {
        if authors.count > 3 {
            return authors.prefix(3).joined(separator: ", ") + " et al."
        }
        return authors.joined(separator: ", ")
    }

    /// First sentence or so of the abstract, for compact widget display.
    var teaser: String {
        let text = abstract.trimmingCharacters(in: .whitespacesAndNewlines)
        if let end = text.firstIndex(of: "."), text.distance(from: text.startIndex, to: end) > 40 {
            return String(text[...end])
        }
        return String(text.prefix(180))
    }
}

/// The paper chosen for a given calendar day.
struct DailyPick: Codable {
    var dayKey: String        // "2026-08-04"
    var topicsFingerprint: String
    var paper: Paper
}

/// A history entry for previously featured papers.
struct HistoryEntry: Codable, Identifiable, Hashable {
    var dayKey: String
    var paper: Paper
    var id: String { dayKey + "|" + paper.id }
}
