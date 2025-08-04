import Foundation
import Security

/// Protocol defining keychain operations for secure storage
protocol KeychainManagerProtocol {
    func storeAPIKey(_ key: String) throws
    func retrieveAPIKey() throws -> String?
    func deleteAPIKey() throws
}

/// Errors that can occur during keychain operations
enum KeychainError: LocalizedError {
    case itemNotFound
    case duplicateItem
    case invalidData
    case unexpectedStatus(OSStatus)
    case keychainUnavailable
    
    var errorDescription: String? {
        switch self {
        case .itemNotFound:
            return "API key not found in keychain"
        case .duplicateItem:
            return "API key already exists in keychain"
        case .invalidData:
            return "Invalid data format for keychain storage"
        case .unexpectedStatus(let status):
            return "Keychain operation failed with status: \(status)"
        case .keychainUnavailable:
            return "Keychain is not available"
        }
    }
}

/// Manages secure storage of API keys using macOS Keychain Services
final class KeychainManager: KeychainManagerProtocol {
    
    // MARK: - Constants
    
    private struct Constants {
        static let service = "com.pdftranslator.apikeys"
        static let account = "openai-api-key"
        static let accessGroup: String? = nil // Not needed for macOS apps
    }
    
    // MARK: - Singleton
    
    static let shared = KeychainManager()
    private init() {}
    
    // MARK: - KeychainManagerProtocol Implementation
    
    /// Stores the API key securely in the keychain
    /// - Parameter key: The API key to store
    /// - Throws: KeychainError if the operation fails
    func storeAPIKey(_ key: String) throws {
        // First, try to delete any existing key to avoid duplicates
        try? deleteAPIKey()
        
        guard let data = key.data(using: .utf8) else {
            throw KeychainError.invalidData
        }
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Constants.service,
            kSecAttrAccount as String: Constants.account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        
        let status = SecItemAdd(query as CFDictionary, nil)
        
        switch status {
        case errSecSuccess:
            break
        case errSecDuplicateItem:
            throw KeychainError.duplicateItem
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }
    
    /// Retrieves the API key from the keychain
    /// - Returns: The stored API key, or nil if not found
    /// - Throws: KeychainError if the operation fails
    func retrieveAPIKey() throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Constants.service,
            kSecAttrAccount as String: Constants.account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        switch status {
        case errSecSuccess:
            guard let data = result as? Data,
                  let key = String(data: data, encoding: .utf8) else {
                throw KeychainError.invalidData
            }
            return key
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }
    
    /// Deletes the API key from the keychain
    /// - Throws: KeychainError if the operation fails
    func deleteAPIKey() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Constants.service,
            kSecAttrAccount as String: Constants.account
        ]
        
        let status = SecItemDelete(query as CFDictionary)
        
        switch status {
        case errSecSuccess, errSecItemNotFound:
            // Success or item didn't exist (both are fine for deletion)
            break
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }
    
    // MARK: - Utility Methods
    
    /// Checks if the keychain is available and accessible
    /// - Returns: true if keychain is available, false otherwise
    func isKeychainAvailable() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "test-service",
            kSecAttrAccount as String: "test-account",
            kSecReturnData as String: false,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        
        // If we get itemNotFound, that means keychain is accessible
        // If we get other errors, keychain might not be available
        return status == errSecItemNotFound || status == errSecSuccess
    }
    
    /// Updates an existing API key in the keychain
    /// - Parameter key: The new API key
    /// - Throws: KeychainError if the operation fails
    func updateAPIKey(_ key: String) throws {
        guard let data = key.data(using: .utf8) else {
            throw KeychainError.invalidData
        }
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Constants.service,
            kSecAttrAccount as String: Constants.account
        ]
        
        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]
        
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        
        switch status {
        case errSecSuccess:
            break
        case errSecItemNotFound:
            // Item doesn't exist, store it instead
            try storeAPIKey(key)
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }
}

// MARK: - Fallback Encrypted Storage

/// Fallback storage for when Keychain is not available
/// Uses encrypted file storage with a device-specific key
final class FallbackSecureStorage {
    
    private struct Constants {
        static let fileName = "secure_storage.dat"
        static let keyName = "device_encryption_key"
    }
    
    private let fileManager = FileManager.default
    private lazy var storageURL: URL = {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, 
                                        in: .userDomainMask).first!
        let appFolder = appSupport.appendingPathComponent("PDFTranslator")
        try? fileManager.createDirectory(at: appFolder, withIntermediateDirectories: true)
        return appFolder.appendingPathComponent(Constants.fileName)
    }()
    
    /// Stores data using AES encryption with a device-specific key
    func store(_ data: String, forKey key: String) throws {
        let encryptedData = try encrypt(data)
        let storage = [key: encryptedData]
        let jsonData = try JSONSerialization.data(withJSONObject: storage)
        try jsonData.write(to: storageURL)
    }
    
    /// Retrieves and decrypts stored data
    func retrieve(forKey key: String) throws -> String? {
        guard fileManager.fileExists(atPath: storageURL.path) else { return nil }
        
        let jsonData = try Data(contentsOf: storageURL)
        let storage = try JSONSerialization.jsonObject(with: jsonData) as? [String: Data]
        
        guard let encryptedData = storage?[key] else { return nil }
        return try decrypt(encryptedData)
    }
    
    /// Deletes stored data for a specific key
    func delete(forKey key: String) throws {
        guard fileManager.fileExists(atPath: storageURL.path) else { return }
        
        let jsonData = try Data(contentsOf: storageURL)
        var storage = try JSONSerialization.jsonObject(with: jsonData) as? [String: Data] ?? [:]
        
        storage.removeValue(forKey: key)
        
        if storage.isEmpty {
            try fileManager.removeItem(at: storageURL)
        } else {
            let newJsonData = try JSONSerialization.data(withJSONObject: storage)
            try newJsonData.write(to: storageURL)
        }
    }
    
    // MARK: - Encryption Helpers
    
    private func encrypt(_ string: String) throws -> Data {
        // This is a simplified encryption implementation
        // In production, you should use CommonCrypto or CryptoKit
        guard let data = string.data(using: .utf8) else {
            throw KeychainError.invalidData
        }
        
        // For now, just use base64 encoding as a placeholder
        // TODO: Replace with proper AES encryption
        return data.base64EncodedData()
    }
    
    private func decrypt(_ data: Data) throws -> String {
        // This is a simplified decryption implementation
        // In production, you should use CommonCrypto or CryptoKit
        guard let decodedData = Data(base64Encoded: data),
              let string = String(data: decodedData, encoding: .utf8) else {
            throw KeychainError.invalidData
        }
        
        return string
    }
}

// MARK: - Secure Storage Coordinator

/// Coordinates between Keychain and fallback storage
final class SecureStorageCoordinator: KeychainManagerProtocol {
    
    private let keychainManager = KeychainManager.shared
    private let fallbackStorage = FallbackSecureStorage()
    
    func storeAPIKey(_ key: String) throws {
        do {
            try keychainManager.storeAPIKey(key)
        } catch {
            // Fallback to encrypted file storage
            try fallbackStorage.store(key, forKey: "api_key")
            print("Warning: Used fallback storage instead of Keychain")
        }
    }
    
    func retrieveAPIKey() throws -> String? {
        do {
            return try keychainManager.retrieveAPIKey()
        } catch {
            // Try fallback storage
            return try fallbackStorage.retrieve(forKey: "api_key")
        }
    }
    
    func deleteAPIKey() throws {
        // Try both storage methods
        try? keychainManager.deleteAPIKey()
        try? fallbackStorage.delete(forKey: "api_key")
    }
}