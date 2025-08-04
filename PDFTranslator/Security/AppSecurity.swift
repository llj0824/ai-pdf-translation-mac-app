import Foundation
import Security
import CryptoKit

/// App security manager handling sandboxing, permissions, and security validations
final class AppSecurity {
    
    // MARK: - Singleton
    
    static let shared = AppSecurity()
    private init() {}
    
    // MARK: - Security Validation
    
    /// Validates that the app is running in a secure environment
    /// - Returns: SecurityValidationResult with details about security status
    func validateSecurityEnvironment() -> SecurityValidationResult {
        var issues: [SecurityIssue] = []
        var warnings: [SecurityWarning] = []
        
        // Check if running in sandbox
        if !isRunningInSandbox() {
            warnings.append(.notSandboxed)
        }
        
        // Check keychain availability
        if !KeychainManager.shared.isKeychainAvailable() {
            issues.append(.keychainUnavailable)
        }
        
        // Check code signing
        if !isCodeSigned() {
            warnings.append(.notCodeSigned)
        }
        
        // Check for debugger attachment (security concern in production)
        if isDebuggerAttached() {
            warnings.append(.debuggerAttached)
        }
        
        // Check system integrity
        if !validateSystemIntegrity() {
            issues.append(.systemIntegrityCompromised)
        }
        
        return SecurityValidationResult(
            isSecure: issues.isEmpty,
            issues: issues,
            warnings: warnings
        )
    }
    
    /// Checks if the application is running within macOS App Sandbox
    /// - Returns: true if sandboxed, false otherwise
    func isRunningInSandbox() -> Bool {
        let processInfo = ProcessInfo.processInfo
        let environment = processInfo.environment
        
        // Check for sandbox indicators
        if environment["APP_SANDBOX_CONTAINER_ID"] != nil {
            return true
        }
        
        // Alternative check using entitlements
        let task = Process()
        task.launchPath = "/usr/bin/codesign"
        task.arguments = ["--display", "--entitlements", "-", Bundle.main.bundlePath]
        
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        
        do {
            try task.run()
            task.waitUntilExit()
            
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8) ?? ""
            
            return output.contains("com.apple.security.app-sandbox")
        } catch {
            return false
        }
    }
    
    /// Checks if the application is properly code signed
    /// - Returns: true if code signed, false otherwise
    func isCodeSigned() -> Bool {
        let task = Process()
        task.launchPath = "/usr/bin/codesign"
        task.arguments = ["--verify", "--verbose", Bundle.main.bundlePath]
        
        let pipe = Pipe()
        task.standardError = pipe
        
        do {
            try task.run()
            task.waitUntilExit()
            
            return task.terminationStatus == 0
        } catch {
            return false
        }
    }
    
    /// Checks if a debugger is currently attached to the process
    /// - Returns: true if debugger is attached, false otherwise
    func isDebuggerAttached() -> Bool {
        var info = kinfo_proc()
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        var size = MemoryLayout<kinfo_proc>.stride
        
        let result = sysctl(&mib, u_int(mib.count), &info, &size, nil, 0)
        
        if result != 0 {
            return false
        }
        
        return (info.kp_proc.p_flag & P_TRACED) != 0
    }
    
    /// Validates system integrity (basic checks)
    /// - Returns: true if system appears to be intact, false otherwise
    private func validateSystemIntegrity() -> Bool {
        // Check if critical system directories exist
        let criticalPaths = [
            "/System/Library",
            "/usr/bin",
            "/Applications"
        ]
        
        for path in criticalPaths {
            if !FileManager.default.fileExists(atPath: path) {
                return false
            }
        }
        
        return true
    }
    
    // MARK: - File Security
    
    /// Validates that a file is safe to process
    /// - Parameter url: URL of the file to validate
    /// - Returns: FileValidationResult with validation details
    func validateFile(at url: URL) -> FileValidationResult {
        var issues: [FileSecurityIssue] = []
        var warnings: [FileSecurityWarning] = []
        
        // Check if file exists and is readable
        guard FileManager.default.fileExists(atPath: url.path) else {
            issues.append(.fileNotFound)
            return FileValidationResult(isSafe: false, issues: issues, warnings: warnings)
        }
        
        // Check file size (prevent extremely large files)
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            if let fileSize = attributes[.size] as? Int64 {
                if fileSize > 500 * 1024 * 1024 { // 500MB limit
                    warnings.append(.fileTooLarge)
                }
                if fileSize == 0 {
                    issues.append(.emptyFile)
                }
            }
        } catch {
            issues.append(.cannotReadAttributes)
        }
        
        // Check file extension
        let allowedExtensions = ["pdf"]
        let fileExtension = url.pathExtension.lowercased()
        if !allowedExtensions.contains(fileExtension) {
            issues.append(.unsupportedFileType)
        }
        
        // Check if file is quarantined (downloaded from internet)
        if isFileQuarantined(url) {
            warnings.append(.fileQuarantined)
        }
        
        return FileValidationResult(
            isSafe: issues.isEmpty,
            issues: issues,
            warnings: warnings
        )
    }
    
    /// Checks if a file has the quarantine attribute (com.apple.quarantine)
    /// - Parameter url: URL of the file to check
    /// - Returns: true if file is quarantined, false otherwise
    private func isFileQuarantined(_ url: URL) -> Bool {
        do {
            let resourceValues = try url.resourceValues(forKeys: [.quarantinePropertiesKey])
            return resourceValues.quarantineProperties != nil
        } catch {
            return false
        }
    }
    
    // MARK: - Network Security
    
    /// Validates an API endpoint URL for security
    /// - Parameter url: The URL to validate
    /// - Returns: true if URL is considered safe, false otherwise
    func validateAPIEndpoint(_ url: URL) -> Bool {
        // Ensure HTTPS is used
        guard url.scheme?.lowercased() == "https" else {
            return false
        }
        
        // Check for known safe domains
        let safeDomains = [
            "api.openai.com",
            "platform.openai.com"
        ]
        
        guard let host = url.host?.lowercased() else {
            return false
        }
        
        return safeDomains.contains(host)
    }
    
    // MARK: - Data Sanitization
    
    /// Sanitizes user input to prevent injection attacks
    /// - Parameter input: The input string to sanitize
    /// - Returns: Sanitized string
    func sanitizeUserInput(_ input: String) -> String {
        // Remove potentially dangerous characters
        let dangerousCharacters = CharacterSet(charactersIn: "<>\"'&;")
        let components = input.components(separatedBy: dangerousCharacters)
        let sanitized = components.joined(separator: "")
        
        // Limit length to prevent buffer overflow-like issues
        let maxLength = 10000
        if sanitized.count > maxLength {
            return String(sanitized.prefix(maxLength))
        }
        
        return sanitized.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    /// Validates an API key format
    /// - Parameter apiKey: The API key to validate
    /// - Returns: true if format appears valid, false otherwise
    func validateAPIKeyFormat(_ apiKey: String) -> Bool {
        // OpenAI API keys typically start with "sk-" and have specific length
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Basic format validation
        if !trimmed.hasPrefix("sk-") {
            return false
        }
        
        // Length validation (OpenAI keys are typically around 51 characters)
        if trimmed.count < 20 || trimmed.count > 100 {
            return false
        }
        
        // Character set validation (should be alphanumeric plus some special chars)
        let allowedCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        return trimmed.unicodeScalars.allSatisfy { allowedCharacters.contains($0) }
    }
    
    // MARK: - Logging Security
    
    /// Logs security events while ensuring sensitive data is not logged
    /// - Parameters:
    ///   - event: The security event to log
    ///   - details: Additional details (will be sanitized)
    func logSecurityEvent(_ event: SecurityEvent, details: [String: Any] = [:]) {
        var sanitizedDetails: [String: Any] = [:]
        
        // Sanitize details to remove sensitive information
        for (key, value) in details {
            switch key.lowercased() {
            case "apikey", "password", "token", "secret":
                sanitizedDetails[key] = "[REDACTED]"
            case "email", "username":
                if let stringValue = value as? String {
                    sanitizedDetails[key] = stringValue.replacingOccurrences(
                        of: #"(\w+)@(\w+\.\w+)"#,
                        with: "[EMAIL]",
                        options: .regularExpression
                    )
                }
            default:
                sanitizedDetails[key] = value
            }
        }
        
        let logEntry = SecurityLogEntry(
            timestamp: Date(),
            event: event,
            details: sanitizedDetails
        )
        
        // In a production app, you would send this to your logging system
        print("SECURITY LOG: \(logEntry)")
    }
}

// MARK: - Supporting Types

/// Result of security environment validation
struct SecurityValidationResult {
    let isSecure: Bool
    let issues: [SecurityIssue]
    let warnings: [SecurityWarning]
    
    var overallStatus: String {
        if isSecure && warnings.isEmpty {
            return "Secure"
        } else if isSecure {
            return "Secure with warnings"
        } else {
            return "Security issues detected"
        }
    }
}

/// Security issues that must be addressed
enum SecurityIssue {
    case keychainUnavailable
    case systemIntegrityCompromised
    case criticalPermissionDenied
    
    var description: String {
        switch self {
        case .keychainUnavailable:
            return "Keychain is not available for secure storage"
        case .systemIntegrityCompromised:
            return "System integrity check failed"
        case .criticalPermissionDenied:
            return "Critical security permission was denied"
        }
    }
}

/// Security warnings that should be noted but don't prevent operation
enum SecurityWarning {
    case notSandboxed
    case notCodeSigned
    case debuggerAttached
    
    var description: String {
        switch self {
        case .notSandboxed:
            return "Application is not running in sandbox mode"
        case .notCodeSigned:
            return "Application is not properly code signed"
        case .debuggerAttached:
            return "Debugger is attached to the process"
        }
    }
}

/// Result of file security validation
struct FileValidationResult {
    let isSafe: Bool
    let issues: [FileSecurityIssue]
    let warnings: [FileSecurityWarning]
}

/// File security issues
enum FileSecurityIssue {
    case fileNotFound
    case cannotReadAttributes
    case unsupportedFileType
    case emptyFile
    case corrupted
    
    var description: String {
        switch self {
        case .fileNotFound:
            return "File not found"
        case .cannotReadAttributes:
            return "Cannot read file attributes"
        case .unsupportedFileType:
            return "Unsupported file type"
        case .emptyFile:
            return "File is empty"
        case .corrupted:
            return "File appears to be corrupted"
        }
    }
}

/// File security warnings
enum FileSecurityWarning {
    case fileTooLarge
    case fileQuarantined
    
    var description: String {
        switch self {
        case .fileTooLarge:
            return "File is very large and may impact performance"
        case .fileQuarantined:
            return "File has quarantine attribute (downloaded from internet)"
        }
    }
}

/// Security events for logging
enum SecurityEvent {
    case apiKeyAccessed
    case apiKeyStored
    case apiKeyDeleted
    case fileValidationFailed
    case networkRequestBlocked
    case suspiciousActivity
    
    var description: String {
        switch self {
        case .apiKeyAccessed:
            return "API key accessed from keychain"
        case .apiKeyStored:
            return "API key stored in keychain"
        case .apiKeyDeleted:
            return "API key deleted from keychain"
        case .fileValidationFailed:
            return "File failed security validation"
        case .networkRequestBlocked:
            return "Network request blocked due to security policy"
        case .suspiciousActivity:
            return "Suspicious activity detected"
        }
    }
}

/// Security log entry
struct SecurityLogEntry {
    let timestamp: Date
    let event: SecurityEvent
    let details: [String: Any]
}

// MARK: - Security Extensions

extension URL {
    /// Checks if the URL points to a location within the app's sandbox
    var isWithinSandbox: Bool {
        guard let containerURL = FileManager.default.urls(for: .applicationSupportDirectory, 
                                                         in: .userDomainMask).first else {
            return false
        }
        
        return self.path.hasPrefix(containerURL.path)
    }
}

extension String {
    /// Returns a version of the string with sensitive data redacted
    var redactedForLogging: String {
        // Redact anything that looks like an API key
        let apiKeyPattern = #"sk-[A-Za-z0-9_-]+"#
        let emailPattern = #"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b"#
        
        var result = self
        result = result.replacingOccurrences(of: apiKeyPattern, 
                                           with: "[API_KEY_REDACTED]", 
                                           options: .regularExpression)
        result = result.replacingOccurrences(of: emailPattern, 
                                           with: "[EMAIL_REDACTED]", 
                                           options: .regularExpression)
        
        return result
    }
}