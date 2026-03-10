import SwiftUI

struct AISettingsView: View {
    @ObservedObject private var providerManager = AIProviderManager.shared

    @State private var anthropicKey = ""
    @State private var openAIKey    = ""
    @State private var geminiKey    = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {

                // MARK: Provider picker
                GroupBox {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Image(systemName: "brain.head.profile")
                                .font(.title2)
                                .foregroundColor(.accentColor)

                            VStack(alignment: .leading, spacing: 4) {
                                Text("AI Provider")
                                    .font(.headline)
                                Text("Select the AI service to power your sessions")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            Spacer()
                        }

                        Picker("", selection: $providerManager.selectedProviderType) {
                            ForEach(AIProviderType.allCases, id: \.self) { provider in
                                Text(provider.rawValue).tag(provider)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    .padding()
                }

                // MARK: Configuration — contextual to selected provider
                GroupBox {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Image(systemName: providerManager.selectedProviderType == .ollama
                                  ? "desktopcomputer" : "key.fill")
                                .font(.title2)
                                .foregroundColor(.accentColor)

                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(providerManager.selectedProviderType.rawValue) Configuration")
                                    .font(.headline)
                                Text(providerManager.selectedProviderType == .ollama
                                     ? "Local Ollama daemon URL and model"
                                     : "API key and model for the selected provider")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            Spacer()
                        }

                        Divider()

                        if providerManager.selectedProviderType == .ollama {
                            ollamaSection
                        } else {
                            apiKeySection
                        }
                    }
                    .padding()
                }

                Spacer()
            }
            .padding()
        }
        .onAppear {
            loadKeys()
            if providerManager.selectedProviderType == .ollama {
                Task { await providerManager.fetchOllamaModels() }
            }
        }
        .onChange(of: providerManager.selectedProviderType) { _, newProvider in
            if newProvider == .ollama && providerManager.ollamaModels.isEmpty {
                Task { await providerManager.fetchOllamaModels() }
            }
        }
        // Save each cloud key independently whenever it changes
        .onChange(of: anthropicKey) { _, val in AIKeyManager.shared.setAPIKey(val, for: .anthropic) }
        .onChange(of: openAIKey)    { _, val in AIKeyManager.shared.setAPIKey(val, for: .openai)    }
        .onChange(of: geminiKey)    { _, val in AIKeyManager.shared.setAPIKey(val, for: .gemini)    }
    }

    // MARK: - Ollama section

    @ViewBuilder
    private var ollamaSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Base URL")
                    .font(.subheadline)
                    .fontWeight(.medium)
                Spacer()
                Link("Get Ollama →", destination: URL(string: "https://ollama.ai")!)
                    .font(.caption)
            }

            TextField("http://localhost:11434", text: $providerManager.ollamaBaseURL)
                .textFieldStyle(.roundedBorder)
        }

        Divider()

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Model")
                    .font(.subheadline)
                    .fontWeight(.medium)
                Spacer()
                Button {
                    Task { await providerManager.fetchOllamaModels() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundColor(.accentColor)
            }

            if providerManager.ollamaModels.isEmpty {
                Text("Click Refresh to load models installed on your machine")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                Picker("", selection: $providerManager.selectedModelID) {
                    ForEach(providerManager.ollamaModels, id: \.id) { model in
                        Text(model.name).tag(model.id)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - Cloud API key section

    @ViewBuilder
    private var apiKeySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("API Key")
                    .font(.subheadline)
                    .fontWeight(.medium)
                Spacer()
                Link("Get API key →", destination: URL(string: activeProviderKeyLink)!)
                    .font(.caption)
            }

            SecureField(activeProviderPlaceholder, text: activeKeyBinding)
                .textFieldStyle(.roundedBorder)
        }

        Divider()

        VStack(alignment: .leading, spacing: 8) {
            Text("Model")
                .font(.subheadline)
                .fontWeight(.medium)

            Picker("", selection: $providerManager.selectedModelID) {
                ForEach(providerManager.selectedProviderType.availableModels, id: \.id) { model in
                    Text(model.name).tag(model.id)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Computed helpers (switch with provider selection)

    private var activeKeyBinding: Binding<String> {
        switch providerManager.selectedProviderType {
        case .anthropic: return $anthropicKey
        case .openai:    return $openAIKey
        case .gemini:    return $geminiKey
        case .ollama:    return .constant("") // Not used — handled by ollamaSection
        }
    }

    private var activeProviderPlaceholder: String {
        switch providerManager.selectedProviderType {
        case .anthropic: return "sk-ant-…"
        case .openai:    return "sk-…"
        case .gemini:    return "AIza…"
        case .ollama:    return ""
        }
    }

    private var activeProviderKeyLink: String {
        switch providerManager.selectedProviderType {
        case .anthropic: return "https://console.anthropic.com/settings/keys"
        case .openai:    return "https://platform.openai.com/api-keys"
        case .gemini:    return "https://aistudio.google.com/app/apikey"
        case .ollama:    return "https://ollama.ai"
        }
    }

    private func loadKeys() {
        anthropicKey = AIKeyManager.shared.getAPIKey(for: .anthropic) ?? ""
        openAIKey    = AIKeyManager.shared.getAPIKey(for: .openai)    ?? ""
        geminiKey    = AIKeyManager.shared.getAPIKey(for: .gemini)    ?? ""
    }
}

#Preview {
    AISettingsView()
        .frame(width: 500)
}
