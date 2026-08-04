import Foundation
import PDFKit

struct PaperSections {
    var introduction: String?
    var conclusion: String?
}

enum SectionExtractorError: LocalizedError {
    case downloadFailed
    case notAPDF

    var errorDescription: String? {
        switch self {
        case .downloadFailed: return "The PDF couldn't be downloaded."
        case .notAPDF: return "The downloaded file wasn't a readable PDF."
        }
    }
}

/// Downloads a paper's PDF and heuristically extracts the Introduction and
/// Conclusion sections from its text layer.
enum SectionExtractor {

    static func extract(from url: URL) async throws -> PaperSections {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw SectionExtractorError.downloadFailed
        }
        guard let document = PDFDocument(data: data) else {
            throw SectionExtractorError.notAPDF
        }

        var text = ""
        let pageCount = min(document.pageCount, 40)
        for index in 0..<pageCount {
            if let pageText = document.page(at: index)?.string {
                text += pageText + "\n"
            }
        }

        return PaperSections(
            introduction: extractIntroduction(from: text),
            conclusion: extractConclusion(from: text)
        )
    }

    // MARK: - Heuristics

    /// Heading on its own line: "Introduction", "1. Introduction", "I INTRODUCTION".
    private static let introStrict =
        #"(?mi)^[ \t]*(?:(?:1|I)[\.\):]?[ \t]+)?introduction[ \t]*$"#
    /// Heading followed by body text on the same line — common when a
    /// two-column PDF's text layer collapses the line break. The numeric or
    /// roman prefix is required here so the word alone can't match mid-sentence.
    private static let introRelaxed =
        #"(?mi)^[ \t]*(?:1|I)[\.\):][ \t]*introduction\b"#

    private static let conclusionStrict =
        #"(?mi)^[ \t]*(?:[\dIVX]+[\.\):]?[ \t]+)?(?:conclusions?|summary and (?:conclusions?|outlook)|discussion and conclusions?|concluding remarks)[ \t]*$"#
    private static let conclusionRelaxed =
        #"(?mi)^[ \t]*[\dIVX]+[\.\):][ \t]*(?:conclusions?|concluding remarks)\b"#

    /// Text that reliably follows the body of a paper.
    private static let endMatterPattern =
        #"(?mi)^[ \t]*(?:references|bibliography|acknowledg(?:e)?ments?|appendix|supplementary)\b"#

    /// The section heading that follows an introduction, when it's numbered.
    private static let nextNumberedHeading =
        #"(?m)^[ \t]*(?:2|II)[\.\):]?[ \t]+\S+"#

    /// A section heading by name, numbered or not. Papers that don't number
    /// their sections have nothing for `nextNumberedHeading` to catch, so
    /// without this the introduction swallows the whole body.
    private static let namedSectionHeading =
        #"(?mi)^[ \t]*(?:[\dIVX]+[\.\):]?[ \t]+)?(?:background|related work|prior work|preliminaries|methods?|methodology|materials and methods|approach|experimental setup|experiments?|results?|discussion|analysis|conclusions?|concluding remarks)[ \t]*$"#

    private static func extractIntroduction(from text: String) -> String? {
        guard let start = firstMatchEnd(of: introStrict, in: text)
                ?? firstMatchEnd(of: introRelaxed, in: text) else { return nil }

        // Stop at whichever boundary comes first, not whichever pattern is
        // tried first — a named heading can precede a numbered one.
        let tail = String(text[start...])
        let end = [nextNumberedHeading, namedSectionHeading, endMatterPattern]
            .compactMap { firstMatchStart(of: $0, in: tail) }
            .min()
        let chunk = end.map { String(tail[..<$0]) } ?? String(tail.prefix(9000))
        return cleanup(String(chunk.prefix(9000)))
    }

    private static func extractConclusion(from text: String) -> String? {
        guard let start = lastMatchEnd(of: conclusionStrict, in: text)
                ?? lastMatchEnd(of: conclusionRelaxed, in: text) else { return nil }

        let tail = String(text[start...])
        let end = firstMatchStart(of: endMatterPattern, in: tail)
        let chunk = end.map { String(tail[..<$0]) } ?? String(tail.prefix(9000))
        return cleanup(String(chunk.prefix(9000)))
    }

    // MARK: - Regex helpers

    private static func firstMatchStart(of pattern: String, in text: String) -> String.Index? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        return Range(match.range, in: text)?.lowerBound
    }

    private static func firstMatchEnd(of pattern: String, in text: String) -> String.Index? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        return Range(match.range, in: text)?.upperBound
    }

    private static func lastMatchEnd(of pattern: String, in text: String) -> String.Index? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        let matches = regex.matches(in: text, range: range)
        guard let match = matches.last else { return nil }
        return Range(match.range, in: text)?.upperBound
    }

    /// Rejoin hyphenated line breaks and reflow paragraphs so PDF text reads naturally.
    private static func cleanup(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count > 80 else { return nil }
        text = text.replacingOccurrences(of: "-\n", with: "")
        let paragraphMarker = "\u{0001}"
        text = text.replacingOccurrences(of: "\n\n", with: paragraphMarker)
        text = text.replacingOccurrences(of: "\n", with: " ")
        text = text.replacingOccurrences(of: paragraphMarker, with: "\n\n")
        while text.contains("  ") {
            text = text.replacingOccurrences(of: "  ", with: " ")
        }
        return text
    }
}
