import SwiftUI
import WidgetKit

struct SettingsView: View {
    @State private var selectedTopics: Set<String> = Set(PaperStore.selectedTopicIDs)
    @State private var provider: AIProvider = AIProvider(rawValue: PaperStore.aiProviderRawValue) ?? .off
    @State private var readingMode: String = PaperStore.preferredReadingMode

    @State private var claudeKey: String = ""
    @State private var openAIKey: String = ""
    @State private var claudeModel: String = PaperStore.claudeModel
    @State private var openAIModel: String = PaperStore.openAIModel
    @State private var savedBanner: String?

    var body: some View {
        NavigationStack {
            Form {
                topicsSection
                readingSection
                aiSection
                aboutSection
            }
            .formStyle(.grouped)
            .navigationTitle("Settings")
            .onAppear {
                claudeKey = Keychain.read(key: .claudeAPIKey) ?? ""
                openAIKey = Keychain.read(key: .openAIAPIKey) ?? ""
            }
        }
    }

    // MARK: - Topics

    private var topicsSection: some View {
        Section {
            ForEach(Topic.all) { topic in
                Toggle(isOn: binding(for: topic)) {
                    Text("\(topic.emoji)  \(topic.name)")
                }
            }
        } header: {
            Text("Topics")
        } footer: {
            Text("The daily paper is drawn from these fields. Pick at least one.")
        }
    }

    private func binding(for topic: Topic) -> Binding<Bool> {
        Binding(
            get: { selectedTopics.contains(topic.id) },
            set: { isOn in
                if isOn {
                    selectedTopics.insert(topic.id)
                } else if selectedTopics.count > 1 {
                    selectedTopics.remove(topic.id)
                }
                PaperStore.selectedTopicIDs = Array(selectedTopics)
                WidgetCenter.shared.reloadAllTimelines()
            }
        )
    }

    // MARK: - Reading

    private var readingSection: some View {
        Section("Reading") {
            Picker("Default mode", selection: $readingMode) {
                Text("TL;DR").tag("tldr")
                Text("Sections").tag("sections")
            }
            .onChange(of: readingMode) { _, newValue in
                PaperStore.preferredReadingMode = newValue
            }
        }
    }

    // MARK: - AI

    private var aiSection: some View {
        Section {
            Picker("Summaries", selection: $provider) {
                ForEach(AIProvider.allCases) { p in
                    Text(p.displayName).tag(p)
                }
            }
            .onChange(of: provider) { _, newValue in
                PaperStore.aiProviderRawValue = newValue.rawValue
            }

            if provider == .claude {
                SecureField("Claude API key (sk-ant-…)", text: $claudeKey)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                TextField("Model", text: $claudeModel)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                Button("Save Claude Settings") {
                    Keychain.save(claudeKey.trimmingCharacters(in: .whitespacesAndNewlines), key: .claudeAPIKey)
                    PaperStore.claudeModel = claudeModel.trimmingCharacters(in: .whitespacesAndNewlines)
                    flashBanner("Claude settings saved")
                }
            }

            if provider == .openAI {
                SecureField("OpenAI API key (sk-…)", text: $openAIKey)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                TextField("Model", text: $openAIModel)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                Button("Save OpenAI Settings") {
                    Keychain.save(openAIKey.trimmingCharacters(in: .whitespacesAndNewlines), key: .openAIAPIKey)
                    PaperStore.openAIModel = openAIModel.trimmingCharacters(in: .whitespacesAndNewlines)
                    flashBanner("OpenAI settings saved")
                }
            }

            if let savedBanner {
                Label(savedBanner, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.callout)
            }
        } header: {
            Text("AI Summaries")
        } footer: {
            switch provider {
            case .off:
                Text("With summaries off, the TL;DR view shows the paper's own abstract.")
            case .claude:
                Text("Your key is stored in the Keychain and only ever sent to api.anthropic.com. Summaries are cached, so each paper is summarized once.")
            case .openAI:
                Text("Your key is stored in the Keychain and only ever sent to api.openai.com. Summaries are cached, so each paper is summarized once.")
            case .apple:
                Text("Runs entirely on-device. Requires Apple Intelligence (iOS 26 / macOS 26 or later on supported hardware).")
            }
        }
    }

    @MainActor
    private func flashBanner(_ text: String) {
        savedBanner = text
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            savedBanner = nil
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Source", value: "arXiv.org")
            LabeledContent("Version", value: "1.0")
            Text("Thank you to arXiv for use of its open access interoperability.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    SettingsView()
}
