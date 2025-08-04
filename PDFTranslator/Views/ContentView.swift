import SwiftUI

/// Main content view of the PDF Translator app
struct ContentView: View {
    @StateObject private var translationViewModel = TranslationViewModel()
    @StateObject private var settingsViewModel = SettingsViewModel()
    @State private var showingFilePicker = false
    @State private var showingSavePanel = false
    @State private var notification: NotificationModel?
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // Header
                headerView
                
                // Main content area
                mainContentView
                
                // Footer with action buttons
                footerView
            }
            .padding(24)
            .frame(minWidth: 600, minHeight: 500)
            .background(Color(.windowBackgroundColor))
        }
        .navigationTitle("PDF Translator")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Settings") {
                    settingsViewModel.showSettings()
                }
            }
        }
        .sheet(isPresented: $settingsViewModel.isShowingSettings) {
            SettingsView(viewModel: settingsViewModel)
        }
        .fileImporter(
            isPresented: $showingFilePicker,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            handleFileSelection(result)
        }
        .overlay(
            NotificationView(notification: $notification)
                .animation(.spring(), value: notification)
        )
        .onAppear {
            settingsViewModel.validateAPIKey()
            showWelcomeIfNeeded()
        }
    }
    
    // MARK: - Header View
    private var headerView: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.text.below.ecg")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)
            
            Text("PDF Translator")
                .font(.largeTitle)
                .fontWeight(.bold)
            
            Text("Translate PDF documents using AI")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
    }
    
    // MARK: - Main Content View
    private var mainContentView: some View {
        VStack(spacing: 16) {
            if translationViewModel.isTranslating {
                TranslationProgressView(viewModel: translationViewModel)
            } else {
                DropZoneView(
                    onFileDropped: { url in
                        handlePDFSelection(url)
                    },
                    isEnabled: settingsViewModel.isConfigurationValid
                )
            }
            
            // Configuration status
            configurationStatusView
        }
    }
    
    // MARK: - Configuration Status View
    private var configurationStatusView: some View {
        VStack(spacing: 8) {
            if !settingsViewModel.isConfigurationValid {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                    Text("Configuration required")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    Button("Open Settings") {
                        settingsViewModel.showSettings()
                    }
                    .buttonStyle(.bordered)
                }
                .padding()
                .background(Color.orange.opacity(0.1))
                .cornerRadius(8)
            }
            
            // Current settings summary
            if settingsViewModel.isConfigurationValid {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text("Ready to translate to \(settingsViewModel.targetLanguage)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
    
    // MARK: - Footer View
    private var footerView: some View {
        HStack {
            Button("Select PDF File") {
                showingFilePicker = true
            }
            .buttonStyle(.bordered)
            .disabled(!settingsViewModel.isConfigurationValid)
            
            Spacer()
            
            if translationViewModel.outputURL != nil {
                Button("Save Translation") {
                    showingSavePanel = true
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
    
    // MARK: - Helper Methods
    private func handleFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let url = urls.first {
                handlePDFSelection(url)
            }
        case .failure(let error):
            showNotification(
                NotificationModel(
                    type: .error,
                    title: "File Selection Error",
                    message: error.localizedDescription
                )
            )
        }
    }
    
    private func handlePDFSelection(_ url: URL) {
        guard settingsViewModel.isConfigurationValid else {
            showNotification(
                NotificationModel(
                    type: .warning,
                    title: "Configuration Required",
                    message: "Please configure your API key and settings before starting translation."
                )
            )
            return
        }
        
        Task {
            await translationViewModel.startTranslation(pdfURL: url)
        }
    }
    
    private func showNotification(_ notificationModel: NotificationModel) {
        notification = notificationModel
        
        // Auto-dismiss after 4 seconds
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            if notification?.id == notificationModel.id {
                notification = nil
            }
        }
    }
    
    private func showWelcomeIfNeeded() {
        if !settingsViewModel.hasShownWelcome {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                settingsViewModel.showSettings()
                settingsViewModel.markWelcomeAsShown()
            }
        }
    }
}

// MARK: - Preview
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .preferredColorScheme(.light)
        
        ContentView()
            .preferredColorScheme(.dark)
    }
}