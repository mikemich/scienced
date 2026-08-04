import WidgetKit
import SwiftUI

// MARK: - Timeline

struct PaperEntry: TimelineEntry {
    let date: Date
    let paper: Paper?

    static let placeholder = PaperEntry(
        date: Date(),
        paper: Paper(
            id: "0000.00000",
            title: "Observation of Gravitational Waves from a Binary Black Hole Merger",
            authors: ["B. P. Abbott", "LIGO Collaboration"],
            abstract: "On September 14, 2015, the two detectors of the Laser Interferometer Gravitational-Wave Observatory simultaneously observed a transient gravitational-wave signal. This is the first direct detection of gravitational waves and the first observation of a binary black hole merger.",
            categories: ["gr-qc"],
            published: Date(),
            pdfURL: nil,
            absURL: nil
        )
    )
}

struct PaperProvider: TimelineProvider {
    func placeholder(in context: Context) -> PaperEntry {
        .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (PaperEntry) -> Void) {
        if context.isPreview {
            completion(.placeholder)
            return
        }
        if let cached = PaperStore.cachedDailyPick(), cached.dayKey == PaperStore.dayKey() {
            completion(PaperEntry(date: Date(), paper: cached.paper))
        } else {
            completion(.placeholder)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PaperEntry>) -> Void) {
        Task {
            let paper = try? await PaperStore.todaysPaper()
            let entry = PaperEntry(date: Date(), paper: paper)

            let nextMidnight = Calendar.current.startOfDay(for: Date()).addingTimeInterval(24 * 3600 + 5 * 60)
            let retrySoon = Date().addingTimeInterval(2 * 3600)
            let refresh = paper == nil ? retrySoon : nextMidnight

            completion(Timeline(entries: [entry], policy: .after(refresh)))
        }
    }
}

// MARK: - Views

struct PaperWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PaperEntry

    var body: some View {
        Group {
            if let paper = entry.paper {
                content(for: paper)
                    .widgetURL(URL(string: "scienced://paper/\(paper.id)"))
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "wifi.slash")
                        .foregroundStyle(.secondary)
                    Text("Paper unavailable — check back soon")
                        .font(.caption2)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    @ViewBuilder
    private func content(for paper: Paper) -> some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("PAPER OF THE DAY")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(paper.title)
                    .font(.headline)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                categoryChip(paper)
                Spacer(minLength: 0)
                Text(paper.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(5)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        case .systemMedium:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    categoryChip(paper)
                    Spacer()
                    Text(paper.published, style: .date)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(paper.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Text(paper.teaser)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        default: // systemLarge and anything else
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    categoryChip(paper)
                    Spacer()
                    Text(paper.published, style: .date)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(paper.title)
                    .font(.headline)
                    .lineLimit(3)
                Text(paper.authorLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Divider()
                Text(paper.abstract)
                    .font(.caption)
                    .foregroundStyle(.primary.opacity(0.85))
                Spacer(minLength: 0)
                Text("Tap to read the TL;DR →")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.tint)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func categoryChip(_ paper: Paper) -> some View {
        Text("\(Topic.emoji(forCategory: paper.primaryCategory)) \(Topic.label(forCategory: paper.primaryCategory))")
            .font(.system(size: 10, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(.tint.opacity(0.15), in: Capsule())
    }
}

// MARK: - Widget definition

struct ScienceDailyWidget: Widget {
    let kind: String = "ScienceDailyWidget"

    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular]
        #else
        [.systemSmall, .systemMedium, .systemLarge]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PaperProvider()) { entry in
            PaperWidgetView(entry: entry)
        }
        .configurationDisplayName("Paper of the Day")
        .description("A cool science paper from arXiv, fresh every day.")
        .supportedFamilies(families)
    }
}

@main
struct ScienceDailyWidgetBundle: WidgetBundle {
    var body: some Widget {
        ScienceDailyWidget()
    }
}
