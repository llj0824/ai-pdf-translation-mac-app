import Foundation
import SwiftUI

/// View model managing app settings with persistence
@MainActor
final class SettingsViewModel: ObservableObject {
    // MARK: - Published Properties with AppStorage
    @AppStorage("apiKey") var apiKey: String = ""
    @AppStorage("targetLanguage") var targetLanguage: String = "English"
    @AppStorage("maxConcurrency") var maxConcurrency: Int = 5
    @AppStorage("hasShownWelcome") var hasShownWelcome: Bool = false
    @AppStorage("autoOpenTranslatedFile") var autoOpenTranslatedFile: Bool = true
    @AppStorage("retainOriginalFormatting") var retainOriginalFormatting: Bool = true
    
    // MARK: - Published Properties
    @Published var isShowingSettings: Bool = false
    @Published var apiKeyValidationState: ValidationState = .unknown
    @Published var validationMessage: String = ""
    
    // MARK: - Computed Properties
    var settings: AppSettings {
        AppSettings(
            apiKey: apiKey,
            targetLanguage: targetLanguage,
            maxConcurrency: maxConcurrency
        )
    }
    
    var isConfigurationValid: Bool {
        return settings.isValid && apiKeyValidationState == .valid
    }
    
    var availableLanguages: [String] {
        return AppSettings.availableLanguages
    }
    
    var concurrencyOptions: [Int] {
        return Array(1...10)
    }
    
    // MARK: - Methods
    func updateSettings(_ newSettings: AppSettings) {
        apiKey = newSettings.apiKey
        targetLanguage = newSettings.targetLanguage
        maxConcurrency = newSettings.maxConcurrency
        
        validateAPIKey()
    }
    
    func validateAPIKey() {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        
        if trimmedKey.isEmpty {
            apiKeyValidationState = .invalid
            validationMessage = "API key is required"
            return
        }
        
        if !trimmedKey.hasPrefix("sk-") {
            apiKeyValidationState = .invalid
            validationMessage = "API key should start with 'sk-'"
            return
        }
        
        if trimmedKey.count < 20 {
            apiKeyValidationState = .invalid
            validationMessage = "API key appears to be too short"
            return
        }
        
        // For now, we'll consider it valid if it passes basic format checks
        // In a real implementation, you might want to test the key with a simple API call
        apiKeyValidationState = .valid
        validationMessage = "API key format is valid"
    }
    
    func resetToDefaults() {
        apiKey = ""
        targetLanguage = "English"
        maxConcurrency = 5
        autoOpenTranslatedFile = true
        retainOriginalFormatting = true
        apiKeyValidationState = .unknown
        validationMessage = ""
    }
    
    func showSettings() {
        isShowingSettings = true
    }
    
    func hideSettings() {
        isShowingSettings = false
    }
    
    func markWelcomeAsShown() {
        hasShownWelcome = true
    }
    
    // MARK: - Validation
    func validateConcurrency(_ value: Int) -> Bool {
        return value >= 1 && value <= 10
    }
    
    func validateLanguage(_ language: String) -> Bool {
        return AppSettings.availableLanguages.contains(language)
    }
}

// MARK: - Validation State
enum ValidationState {
    case unknown
    case valid
    case invalid
    case validating
    
    var color: Color {
        switch self {
        case .unknown:
            return .secondary
        case .valid:
            return .green
        case .invalid:
            return .red
        case .validating:
            return .orange
        }
    }
    
    var systemImage: String {
        switch self {
        case .unknown:
            return "questionmark.circle"
        case .valid:
            return "checkmark.circle.fill"
        case .invalid:
            return "xmark.circle.fill"
        case .validating:
            return "clock.circle"
        }
    }
}