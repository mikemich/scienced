import Foundation

/// A user-facing topic that maps onto a set of concrete arXiv categories.
struct Topic: Identifiable, Hashable {
    let id: String
    let name: String
    let emoji: String
    let categories: [String]

    static let all: [Topic] = [
        Topic(id: "astro", name: "Astronomy & Astrophysics", emoji: "🔭",
              categories: ["astro-ph.CO", "astro-ph.EP", "astro-ph.GA", "astro-ph.HE", "astro-ph.SR"]),
        Topic(id: "quantum", name: "Quantum & Particle Physics", emoji: "⚛️",
              categories: ["quant-ph", "hep-th", "hep-ph", "gr-qc"]),
        Topic(id: "ai", name: "AI & Machine Learning", emoji: "🤖",
              categories: ["cs.AI", "cs.LG", "cs.CL", "cs.CV", "stat.ML"]),
        Topic(id: "cs", name: "Computer Science", emoji: "💻",
              categories: ["cs.DS", "cs.CR", "cs.SE", "cs.DC", "cs.RO"]),
        Topic(id: "math", name: "Mathematics", emoji: "📐",
              categories: ["math.CO", "math.NT", "math.PR", "math.AG", "math.DS"]),
        Topic(id: "bio", name: "Quantitative Biology", emoji: "🧬",
              categories: ["q-bio.NC", "q-bio.PE", "q-bio.GN", "q-bio.BM"]),
        Topic(id: "materials", name: "Materials & Condensed Matter", emoji: "🧪",
              categories: ["cond-mat.mtrl-sci", "cond-mat.supr-con", "cond-mat.soft", "physics.optics"]),
        Topic(id: "complexity", name: "Complexity & Society", emoji: "🌐",
              categories: ["nlin.AO", "nlin.CD", "physics.soc-ph"]),
        Topic(id: "econ", name: "Economics & Finance", emoji: "📈",
              categories: ["econ.GN", "q-fin.ST", "q-fin.PM"]),
    ]

    static let defaultSelection: [String] = ["astro", "quantum", "ai"]

    static func topics(withIDs ids: [String]) -> [Topic] {
        all.filter { ids.contains($0.id) }
    }

    /// Human-readable label for a raw arXiv category code.
    static func label(forCategory code: String) -> String {
        for topic in all where topic.categories.contains(code) {
            return topic.name
        }
        return code
    }

    static func emoji(forCategory code: String) -> String {
        for topic in all where topic.categories.contains(code) {
            return topic.emoji
        }
        return "🔬"
    }
}
