import Foundation

/// Application settings that persist across sessions
struct AppSettings: Codable, Equatable {
    var apiKey: String
    var targetLanguage: String
    var maxConcurrency: Int
    
    init(
        apiKey: String = "",
        targetLanguage: String = "English",
        maxConcurrency: Int = 5
    ) {
        self.apiKey = apiKey
        self.targetLanguage = targetLanguage
        self.maxConcurrency = max(1, min(maxConcurrency, 10)) // Enforce 1-10 range
    }
    
    /// Available target languages for translation
    static let availableLanguages = [
        "English",
        "Spanish",
        "French",
        "German",
        "Italian",
        "Portuguese",
        "Russian",
        "Japanese",
        "Korean",
        "Chinese (Simplified)",
        "Chinese (Traditional)",
        "Arabic",
        "Hindi",
        "Dutch",
        "Swedish",
        "Norwegian",
        "Danish",
        "Finnish",
        "Turkish",
        "Polish"
    ]
    
    /// Validate settings
    var isValid: Bool {
        return !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
               Self.availableLanguages.contains(targetLanguage) &&
               maxConcurrency >= 1 && maxConcurrency <= 10
    }
}