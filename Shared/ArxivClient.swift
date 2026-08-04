import Foundation

enum ArxivError: LocalizedError {
    case badResponse
    case emptyFeed

    var errorDescription: String? {
        switch self {
        case .badResponse: return "arXiv returned an unexpected response."
        case .emptyFeed: return "No recent papers found for the selected topics."
        }
    }
}

enum ArxivClient {

    /// Fetches the most recently submitted papers across the given arXiv categories.
    static func fetchRecent(categories: [String], maxResults: Int = 80) async throws -> [Paper] {
        guard !categories.isEmpty else { throw ArxivError.emptyFeed }

        let query = categories.map { "cat:\($0)" }.joined(separator: " OR ")
        var components = URLComponents(string: "https://export.arxiv.org/api/query")!
        components.queryItems = [
            URLQueryItem(name: "search_query", value: query),
            URLQueryItem(name: "sortBy", value: "submittedDate"),
            URLQueryItem(name: "sortOrder", value: "descending"),
            URLQueryItem(name: "start", value: "0"),
            URLQueryItem(name: "max_results", value: String(maxResults)),
        ]

        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 30
        request.setValue("ScienceDaily/1.0 (personal reading app)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw ArxivError.badResponse
        }

        let papers = AtomFeedParser.parse(data: data)
        guard !papers.isEmpty else { throw ArxivError.emptyFeed }
        return papers
    }
}

/// Minimal Atom feed parser for the arXiv API response.
final class AtomFeedParser: NSObject, XMLParserDelegate {

    static func parse(data: Data) -> [Paper] {
        let delegate = AtomFeedParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.papers
    }

    private var papers: [Paper] = []
    private var inEntry = false
    private var inAuthor = false
    private var currentText = ""

    private var entryID = ""
    private var entryTitle = ""
    private var entrySummary = ""
    private var entryPublished = ""
    private var entryAuthors: [String] = []
    private var entryCategories: [String] = []
    private var entryPDF: URL?
    private var entryAbs: URL?

    private static let isoFormatter = ISO8601DateFormatter()

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "entry":
            inEntry = true
            entryID = ""; entryTitle = ""; entrySummary = ""; entryPublished = ""
            entryAuthors = []; entryCategories = []; entryPDF = nil; entryAbs = nil
        case "author":
            inAuthor = true
        case "category" where inEntry:
            if let term = attributeDict["term"] { entryCategories.append(term) }
        case "link" where inEntry:
            if let href = attributeDict["href"], let url = URL(string: forceHTTPS(href)) {
                if attributeDict["title"] == "pdf" {
                    entryPDF = url
                } else if attributeDict["rel"] == "alternate" {
                    entryAbs = url
                }
            }
        default:
            break
        }
        currentText = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        guard inEntry else { return }
        let text = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        switch elementName {
        case "id":
            // Feed-level <id> is filtered out because inEntry guards this path.
            entryID = text.replacingOccurrences(of: "http://arxiv.org/abs/", with: "")
                          .replacingOccurrences(of: "https://arxiv.org/abs/", with: "")
        case "title":
            entryTitle = collapseWhitespace(text)
        case "summary":
            entrySummary = collapseWhitespace(text)
        case "published":
            entryPublished = text
        case "name" where inAuthor:
            entryAuthors.append(text)
        case "author":
            inAuthor = false
        case "entry":
            inEntry = false
            let date = Self.isoFormatter.date(from: entryPublished) ?? Date()
            if !entryTitle.isEmpty && !entrySummary.isEmpty {
                papers.append(Paper(
                    id: entryID.isEmpty ? UUID().uuidString : entryID,
                    title: entryTitle,
                    authors: entryAuthors,
                    abstract: entrySummary,
                    categories: entryCategories,
                    published: date,
                    pdfURL: entryPDF,
                    absURL: entryAbs
                ))
            }
        default:
            break
        }
        currentText = ""
    }

    private func collapseWhitespace(_ s: String) -> String {
        s.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private func forceHTTPS(_ urlString: String) -> String {
        urlString.hasPrefix("http://") ? "https://" + urlString.dropFirst("http://".count) : urlString
    }
}
