import SwiftUI
import WidgetKit

struct ContentView: View {
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            TodayView()
                .tabItem { Label("Today", systemImage: "sparkles") }
                .tag(0)
            HistoryView()
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
                .tag(1)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(2)
        }
        .onOpenURL { _ in
            // Widget taps deep-link here; land on Today.
            selectedTab = 0
        }
    }
}

// MARK: - Today

struct TodayView: View {
    enum LoadState {
        case loading
        case loaded(Paper)
        case failed(String)
    }

    @State private var state: LoadState = .loading
    @State private var isRerolling = false
    @State private var showReader = false

    var body: some View {
        NavigationStack {
            Group {
                switch state {
                case .loading:
                    ProgressView("Finding today's paper…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .failed(let message):
                    VStack(spacing: 12) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text(message)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                        Button("Try Again") { Task { await load() } }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .loaded(let paper):
                    ScrollView {
                        paperCard(paper)
                            .padding()
                            .frame(maxWidth: 640)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle("Paper of the Day")
            .toolbar {
                ToolbarItem {
                    Button {
                        Task { await reroll() }
                    } label: {
                        if isRerolling {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Surprise me", systemImage: "dice")
                        }
                    }
                    .help("Pick a different recent paper")
                    .disabled(isRerolling)
                }
            }
            .task { await load() }
            .refreshable { await load() }
            .sheet(isPresented: $showReader) {
                if case .loaded(let paper) = state {
                    ReaderView(paper: paper)
                        #if os(macOS)
                        .frame(minWidth: 640, minHeight: 520)
                        #endif
                }
            }
        }
    }

    @ViewBuilder
    private func paperCard(_ paper: Paper) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("\(Topic.emoji(forCategory: paper.primaryCategory))  \(Topic.label(forCategory: paper.primaryCategory))")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.tint.opacity(0.15), in: Capsule())
                Spacer()
                Text(paper.published, style: .date)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(paper.title)
                .font(.title2.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)

            Text(paper.authorLine)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text(paper.abstract)
                .font(.body)
                .lineLimit(6)
                .foregroundStyle(.primary.opacity(0.85))

            HStack(spacing: 12) {
                Button {
                    showReader = true
                } label: {
                    Label("Read It", systemImage: "book")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                if let pdf = paper.pdfURL {
                    Link(destination: pdf) {
                        Label("PDF", systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
        }
        .padding(20)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 20))
    }

    private func load() async {
        do {
            let paper = try await PaperStore.todaysPaper()
            state = .loaded(paper)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func reroll() async {
        isRerolling = true
        defer { isRerolling = false }
        let currentID: String?
        if case .loaded(let paper) = state { currentID = paper.id } else { currentID = nil }
        do {
            let paper = try await PaperStore.reroll(excluding: currentID)
            state = .loaded(paper)
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

#Preview {
    ContentView()
}
