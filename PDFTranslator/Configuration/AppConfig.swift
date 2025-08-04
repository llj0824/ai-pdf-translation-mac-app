import Foundation
import SwiftUI

/// Main application configuration class using @AppStorage for persistence
@MainActor
final class AppConfig: ObservableObject {
    
    // MARK: - Published Properties with AppStorage
    
    /// Target language for translation
    @AppStorage("targetLanguage") 
    var targetLanguage: String = "English" {
        didSet {
            objectWillChange.send()
        }
    }
    
    /// Maximum number of concurrent translation requests
    @AppStorage("maxConcurrency") 
    var maxConcurrency: Int = 5 {
        didSet {
            objectWillChange.send()
        }
    }
    
    /// Preferred chunk size for PDF processing (in pages)
    @AppStorage("chunkSize") 
    var chunkSize: Int = 2 {
        didSet {
            objectWillChange.send()
        }
    }
    
    /// Whether to enable OCR for scanned PDFs
    @AppStorage("enableOCR") 
    var enableOCR: Bool = true {
        didSet {
            objectWillChange.send()
        }
    }
    
    /// Preferred export format
    @AppStorage("defaultExportFormat") 
    var defaultExportFormat: String = "pdf" {
        didSet {
            objectWillChange.send()
        }
    }
    
    /// Whether to preserve original formatting
    @AppStorage("preserveFormatting") 
    var preserveFormatting: Bool = true {
        didSet {
            objectWillChange.send()
        }
    }
    
    /// API request timeout in seconds
    @AppStorage("apiTimeout") 
    var apiTimeout: Double = 30.0 {
        didSet {
            objectWillChange.send()
        }
    }
    
    /// Whether to show detailed progress information
    @AppStorage("showDetailedProgress") 
    var showDetailedProgress: Bool = false {
        didSet {
            objectWillChange.send()
        }
    }
    
    /// Last used directory for file operations
    @AppStorage("lastUsedDirectory") 
    var lastUsedDirectory: String = "" {
        didSet {
            objectWillChange.send()
        }
    }
    
    /// Whether to automatically open translated files after export
    @AppStorage("autoOpenExported") 
    var autoOpenExported: Bool = true {
        didSet {
            objectWillChange.send()
        }
    }
    
    // MARK: - Non-persistent Published Properties
    
    /// Current API key status (not persisted for security)
    @Published var hasAPIKey: Bool = false
    
    /// Current application theme
    @Published var currentTheme: AppTheme = .system
    
    // MARK: - Private Properties
    
    private let secureStorage: KeychainManagerProtocol
    private let userDefaults = UserDefaults.standard
    
    // MARK: - Initialization
    
    init(secureStorage: KeychainManagerProtocol = SecureStorageCoordinator()) {
        self.secureStorage = secureStorage
        
        // Check if API key exists on startup
        Task {
            await checkAPIKeyStatus()
        }
        
        // Validate and clamp configuration values
        validateConfiguration()
    }
    
    // MARK: - API Key Management
    
    /// Stores the API key securely
    /// - Parameter key: The API key to store
    /// - Throws: KeychainError if storage fails
    func storeAPIKey(_ key: String) throws {
        guard !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ConfigurationError.invalidAPIKey
        }
        
        try secureStorage.storeAPIKey(key)
        hasAPIKey = true
    }
    
    /// Retrieves the stored API key
    /// - Returns: The API key if available
    /// - Throws: KeychainError if retrieval fails
    func getAPIKey() throws -> String? {
        return try secureStorage.retrieveAPIKey()
    }
    
    /// Deletes the stored API key
    /// - Throws: KeychainError if deletion fails
    func deleteAPIKey() throws {
        try secureStorage.deleteAPIKey()
        hasAPIKey = false
    }
    
    /// Checks if an API key is stored
    func checkAPIKeyStatus() async {
        do {
            let key = try secureStorage.retrieveAPIKey()
            hasAPIKey = key != nil && !key!.isEmpty
        } catch {
            hasAPIKey = false
        }
    }
    
    // MARK: - Configuration Management
    
    /// Resets all settings to default values
    func resetToDefaults() {
        targetLanguage = "English"
        maxConcurrency = 5
        chunkSize = 2
        enableOCR = true
        defaultExportFormat = "pdf"
        preserveFormatting = true
        apiTimeout = 30.0
        showDetailedProgress = false
        lastUsedDirectory = ""
        autoOpenExported = true
        
        validateConfiguration()
    }
    
    /// Validates and clamps configuration values to acceptable ranges
    private func validateConfiguration() {
        // Clamp concurrency to reasonable limits
        if maxConcurrency < 1 {
            maxConcurrency = 1
        } else if maxConcurrency > 10 {
            maxConcurrency = 10
        }
        
        // Clamp chunk size
        if chunkSize < 1 {
            chunkSize = 1
        } else if chunkSize > 10 {
            chunkSize = 10
        }
        
        // Clamp API timeout
        if apiTimeout < 5.0 {
            apiTimeout = 5.0
        } else if apiTimeout > 300.0 {
            apiTimeout = 300.0
        }
        
        // Validate export format
        let validFormats = ["pdf", "docx", "txt"]
        if !validFormats.contains(defaultExportFormat) {
            defaultExportFormat = "pdf"
        }
    }
    
    /// Exports current configuration to a dictionary
    /// - Returns: Dictionary containing all configuration values (excluding sensitive data)
    func exportConfiguration() -> [String: Any] {
        return [
            "targetLanguage": targetLanguage,
            "maxConcurrency": maxConcurrency,
            "chunkSize": chunkSize,
            "enableOCR": enableOCR,
            "defaultExportFormat": defaultExportFormat,
            "preserveFormatting": preserveFormatting,
            "apiTimeout": apiTimeout,
            "showDetailedProgress": showDetailedProgress,
            "autoOpenExported": autoOpenExported
        ]
    }
    
    /// Imports configuration from a dictionary
    /// - Parameter config: Dictionary containing configuration values
    func importConfiguration(_ config: [String: Any]) {
        if let value = config["targetLanguage"] as? String {
            targetLanguage = value
        }
        if let value = config["maxConcurrency"] as? Int {
            maxConcurrency = value
        }
        if let value = config["chunkSize"] as? Int {
            chunkSize = value
        }
        if let value = config["enableOCR"] as? Bool {
            enableOCR = value
        }
        if let value = config["defaultExportFormat"] as? String {
            defaultExportFormat = value
        }
        if let value = config["preserveFormatting"] as? Bool {
            preserveFormatting = value
        }
        if let value = config["apiTimeout"] as? Double {
            apiTimeout = value
        }
        if let value = config["showDetailedProgress"] as? Bool {
            showDetailedProgress = value
        }
        if let value = config["autoOpenExported"] as? Bool {
            autoOpenExported = value
        }
        
        validateConfiguration()
    }
}

// MARK: - Supporting Types

/// Application theme options
enum AppTheme: String, CaseIterable {
    case light = "light"
    case dark = "dark"
    case system = "system"
    
    var displayName: String {
        switch self {
        case .light: return "Light"
        case .dark: return "Dark"
        case .system: return "System"
        }
    }
}

/// Configuration-related errors
enum ConfigurationError: LocalizedError {
    case invalidAPIKey
    case invalidConfiguration
    case exportFailed
    case importFailed
    
    var errorDescription: String? {
        switch self {
        case .invalidAPIKey:
            return "The provided API key is invalid or empty"
        case .invalidConfiguration:
            return "Invalid configuration values provided"
        case .exportFailed:
            return "Failed to export configuration"
        case .importFailed:
            return "Failed to import configuration"
        }
    }
}

// MARK: - Constants

extension AppConfig {
    
    /// Available target languages for translation
    static let supportedLanguages = [
        "English", "Spanish", "French", "German", "Italian", "Portuguese",
        "Russian", "Chinese", "Japanese", "Korean", "Arabic", "Hindi",
        "Dutch", "Swedish", "Norwegian", "Danish", "Finnish", "Polish",
        "Czech", "Hungarian", "Romanian", "Bulgarian", "Croatian", "Serbian",
        "Slovak", "Slovenian", "Estonian", "Latvian", "Lithuanian", "Ukrainian",
        "Turkish", "Greek", "Hebrew", "Thai", "Vietnamese", "Indonesian",
        "Malay", "Filipino", "Swahili"
    ]
    
    /// Available export formats
    static let supportedExportFormats = [
        ExportFormat(id: "pdf", name: "PDF Document", extension: "pdf"),
        ExportFormat(id: "docx", name: "Word Document", extension: "docx"),
        ExportFormat(id: "txt", name: "Plain Text", extension: "txt")
    ]
    
    /// Concurrency limits
    static let concurrencyRange = 1...10
    
    /// Chunk size limits
    static let chunkSizeRange = 1...10
    
    /// API timeout range (in seconds)
    static let timeoutRange = 5.0...300.0
}

/// Export format definition
struct ExportFormat: Identifiable, Hashable {
    let id: String
    let name: String
    let `extension`: String
}

// MARK: - UserDefaults Extensions

extension UserDefaults {
    
    /// Safely sets a value for a key with validation
    func setSafely<T>(_ value: T, forKey key: String, validator: ((T) -> Bool)? = nil) {
        if let validator = validator, !validator(value) {
            return // Don't set invalid values
        }
        set(value, forKey: key)
    }
    
    /// Gets a value with a fallback default
    func getSafely<T>(_ type: T.Type, forKey key: String, defaultValue: T) -> T {
        if let value = object(forKey: key) as? T {
            return value
        }
        return defaultValue
    }
}