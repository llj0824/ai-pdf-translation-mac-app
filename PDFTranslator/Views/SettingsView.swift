import SwiftUI

/// Settings view for configuring API key, language selection, and other preferences
struct SettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showingAPIKeyHelp = false
    @State private var isAPIKeyVisible = false
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Header
                    headerView
                    
                    // API Configuration Section
                    apiConfigurationSection
                    
                    // Translation Settings Section
                    translationSettingsSection
                    
                    // Advanced Settings Section
                    advancedSettingsSection
                    
                    // About Section
                    aboutSection
                }
                .padding(24)
            }
            .frame(minWidth: 500, minHeight: 600)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!viewModel.isConfigurationValid)
                }
            }
        }
        .onAppear {
            viewModel.validateAPIKey()
        }
    }
    
    // MARK: - Header View
    private var headerView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PDF Translator Settings")
                .font(.largeTitle)
                .fontWeight(.bold)
            
            Text("Configure your translation preferences and API access")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
    }
    
    // MARK: - API Configuration Section
    private var apiConfigurationSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader("API Configuration")
            
            VStack(alignment: .leading, spacing: 12) {
                // API Key input
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("OpenAI API Key")
                            .font(.headline)
                        
                        Button {
                            showingAPIKeyHelp.toggle()
                        } label: {
                            Image(systemName: "questionmark.circle")
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(.secondary)
                        .popover(isPresented: $showingAPIKeyHelp) {
                            apiKeyHelpView
                        }
                        
                        Spacer()
                        
                        Button {
                            isAPIKeyVisible.toggle()
                        } label: {
                            Image(systemName: isAPIKeyVisible ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(.secondary)
                    }
                    
                    HStack {
                        if isAPIKeyVisible {
                            TextField("sk-...", text: $viewModel.apiKey)
                                .textFieldStyle(.roundedBorder)
                        } else {
                            SecureField("sk-...", text: $viewModel.apiKey)
                                .textFieldStyle(.roundedBorder)
                        }
                        
                        Image(systemName: viewModel.apiKeyValidationState.systemImage)
                            .foregroundColor(viewModel.apiKeyValidationState.color)
                    }
                    
                    if !viewModel.validationMessage.isEmpty {
                        Text(viewModel.validationMessage)
                            .font(.caption)
                            .foregroundColor(viewModel.apiKeyValidationState.color)
                    }
                }
                .onChange(of: viewModel.apiKey) { _ in
                    viewModel.validateAPIKey()
                }
            }
        }
        .padding()
        .background(Color(.controlBackgroundColor))
        .cornerRadius(12)
    }
    
    // MARK: - Translation Settings Section
    private var translationSettingsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader("Translation Settings")
            
            VStack(alignment: .leading, spacing: 16) {
                // Target Language
                VStack(alignment: .leading, spacing: 8) {
                    Text("Target Language")
                        .font(.headline)
                    
                    Picker("Target Language", selection: $viewModel.targetLanguage) {
                        ForEach(viewModel.availableLanguages, id: \.self) { language in
                            Text(language).tag(language)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                
                // Concurrency Control
                VStack(alignment: .leading, spacing: 8) {
                    Text("Max Concurrent Requests")
                        .font(.headline)
                    
                    HStack {
                        Slider(
                            value: Binding(
                                get: { Double(viewModel.maxConcurrency) },
                                set: { viewModel.maxConcurrency = Int($0) }
                            ),
                            in: 1...10,
                            step: 1
                        )
                        .frame(maxWidth: 200)
                        
                        Text("\(viewModel.maxConcurrency)")
                            .font(.headline)
                            .foregroundColor(.accentColor)
                            .frame(width: 30)
                    }
                    
                    Text("Higher values translate faster but may hit rate limits")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding()
        .background(Color(.controlBackgroundColor))
        .cornerRadius(12)
    }
    
    // MARK: - Advanced Settings Section
    private var advancedSettingsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader("Advanced Settings")
            
            VStack(alignment: .leading, spacing: 12) {
                Toggle("Auto-open translated files", isOn: $viewModel.autoOpenTranslatedFile)
                    .toggleStyle(.switch)
                
                Toggle("Retain original formatting", isOn: $viewModel.retainOriginalFormatting)
                    .toggleStyle(.switch)
                
                Divider()
                
                Button("Reset to Defaults") {
                    viewModel.resetToDefaults()
                }
                .buttonStyle(.bordered)
                .foregroundColor(.red)
            }
        }
        .padding()
        .background(Color(.controlBackgroundColor))
        .cornerRadius(12)
    }
    
    // MARK: - About Section
    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader("About")
            
            VStack(alignment: .leading, spacing: 8) {
                Text("PDF Translator")
                    .font(.headline)
                
                Text("Version 1.0.0")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                
                Text("Translate PDF documents using OpenAI's language models")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Link("Visit OpenAI", destination: URL(string: "https://openai.com")!)
                    .font(.caption)
                    .foregroundColor(.accentColor)
            }
        }
        .padding()
        .background(Color(.controlBackgroundColor))
        .cornerRadius(12)
    }
    
    // MARK: - Helper Views
    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.title2)
            .fontWeight(.semibold)
            .foregroundColor(.primary)
    }
    
    private var apiKeyHelpView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Getting Your OpenAI API Key")
                .font(.headline)
            
            VStack(alignment: .leading, spacing: 8) {
                Text("1. Visit platform.openai.com")
                Text("2. Sign in or create an account")
                Text("3. Go to API Keys section")
                Text("4. Create a new secret key")
                Text("5. Copy and paste it here")
            }
            .font(.caption)
            .foregroundColor(.secondary)
            
            Text("Your API key is stored securely and never shared.")
                .font(.caption)
                .foregroundColor(.secondary)
                .italic()
        }
        .padding()
        .frame(width: 300)
    }
}

// MARK: - Preview
struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView(viewModel: SettingsViewModel())
    }
}