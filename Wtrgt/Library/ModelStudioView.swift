import FoundationModels
import SwiftUI

struct ModelStudioView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(ModelSettings.cleanup) private var cleanup = true
    @AppStorage(ModelSettings.summary) private var summary = true
    @State private var phase: ModelPhase = .checking
    @State private var localeSupported = false
    @State private var languages: [String] = []
    @State private var contextSize: Int?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Status", value: phase.title)
                    LabeledContent("This language", value: localeSupported ? "Supported" : "Not supported")
                    if let contextSize {
                        LabeledContent("Context", value: "\(contextSize) tokens")
                    }
                } footer: {
                    Text("Cleanup stays on this iPhone. Recognition still works without Apple Intelligence. The system may download the model once. wtrgt does not send pages anywhere.")
                }

                Section("On-device writing") {
                    Toggle("Clean up recognition", isOn: $cleanup)
                    Toggle("Write a short summary", isOn: $summary)
                }
                .disabled(!phase.canPrepare)

                if !languages.isEmpty {
                    Section("Languages on this iPhone") {
                        ForEach(languages, id: \.self) { language in
                            Text(language)
                        }
                    }
                }
            }
            .navigationTitle("On-device model")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Prepare") { prepare() }
                        .disabled(!phase.canPrepare)
                }
            }
            .task { refresh() }
        }
    }

    private func refresh() {
        let model = SystemLanguageModel.default
        phase = ModelPhase(model.availability)
        localeSupported = model.supportsLocale(Locale.current)
        languages = model.supportedLanguages.map(\.minimalIdentifier).sorted()
        contextSize = try? model.contextSize
    }

    private func prepare() {
        let session = LanguageModelSession(instructions: "You repair text read from a document. Do not invent facts.")
        session.prewarm()
        refresh()
    }
}

enum ModelSettings {
    static let cleanup = "wtrgt.cleanupEnabled"
    static let summary = "wtrgt.summaryEnabled"
}

enum ModelPhase: Equatable {
    case checking
    case ready
    case preparing
    case intelligenceOff
    case notEligible
    case unknown

    init(_ availability: SystemLanguageModel.Availability) {
        switch availability {
        case .available:
            self = .ready
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible:
                self = .notEligible
            case .appleIntelligenceNotEnabled:
                self = .intelligenceOff
            case .modelNotReady:
                self = .preparing
            @unknown default:
                self = .unknown
            }
        @unknown default:
            self = .unknown
        }
    }

    var canPrepare: Bool { self == .ready || self == .preparing }

    var title: String {
        switch self {
        case .checking:
            return "Checking"
        case .ready:
            return "Ready"
        case .preparing:
            return "Preparing"
        case .intelligenceOff:
            return "Apple Intelligence is off"
        case .notEligible:
            return "Not available on this iPhone"
        case .unknown:
            return "Unavailable"
        }
    }
}
