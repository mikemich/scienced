import SwiftUI

struct HistoryView: View {
    @State private var entries: [HistoryEntry] = []
    @State private var selected: HistoryEntry?

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView(
                        "No papers yet",
                        systemImage: "books.vertical",
                        description: Text("Papers you've been shown will collect here, one per day.")
                    )
                } else {
                    List(entries) { entry in
                        Button {
                            selected = entry
                        } label: {
                            row(entry)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("History")
            .onAppear { entries = PaperStore.history() }
            .sheet(item: $selected) { entry in
                ReaderView(paper: entry.paper)
                    #if os(macOS)
                    .frame(minWidth: 640, minHeight: 520)
                    #endif
            }
        }
    }

    private func row(_ entry: HistoryEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("\(Topic.emoji(forCategory: entry.paper.primaryCategory)) \(entry.dayKey)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            Text(entry.paper.title)
                .font(.headline)
                .lineLimit(2)
            Text(entry.paper.authorLine)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

#Preview {
    HistoryView()
}
