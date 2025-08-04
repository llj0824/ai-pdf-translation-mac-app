# PDF Translator - Security & Configuration

This directory contains the security and configuration components for the PDF Translator macOS app.

## 🔐 Security Components

### KeychainManager.swift
Provides secure storage for API keys using macOS Keychain Services.

**Key Features:**
- Protocol-based design for testability
- Automatic fallback to encrypted file storage
- Comprehensive error handling
- Thread-safe operations

**Usage:**
```swift
let keychain = KeychainManager.shared

// Store API key
try keychain.storeAPIKey("sk-your-api-key-here")

// Retrieve API key
let apiKey = try keychain.retrieveAPIKey()

// Delete API key
try keychain.deleteAPIKey()
```

### AppSecurity.swift
Comprehensive security validation and utilities.

**Key Features:**
- Security environment validation
- File security checks
- Network endpoint validation
- Input sanitization
- Secure logging with data redaction

**Usage:**
```swift
let security = AppSecurity.shared

// Validate security environment
let validation = security.validateSecurityEnvironment()
if !validation.isSecure {
    // Handle security issues
}

// Validate files before processing
let fileValidation = security.validateFile(at: pdfURL)
if !fileValidation.isSafe {
    // Handle unsafe file
}

// Sanitize user input
let cleanInput = security.sanitizeUserInput(userInput)
```

## ⚙️ Configuration Components

### AppConfig.swift
Main application configuration with persistent settings.

**Key Features:**
- SwiftUI @AppStorage integration
- Automatic validation and clamping
- Configuration export/import
- Theme management
- Multi-language support

**Usage:**
```swift
@StateObject private var config = AppConfig()

// Access settings
config.targetLanguage = "Spanish"
config.maxConcurrency = 3

// Store API key securely
try config.storeAPIKey("sk-your-key")

// Check API key status
if config.hasAPIKey {
    // Proceed with translation
}
```

### BuildConfig.xcconfig
Xcode build configuration file.

**Configured Settings:**
- Code signing for Developer ID and App Store
- App sandboxing with minimal permissions
- Hardened runtime security
- Universal binary support (Apple Silicon + Intel)
- Notarization settings
- Feature flags

### PDFTranslator.entitlements
App entitlements for sandboxing and security.

**Permissions:**
- User-selected file read/write access
- Network client access (HTTPS only)
- Keychain access
- Hardened runtime protections

## 🚀 Build & Distribution Scripts

### Scripts/notarize.sh
Automated notarization workflow for macOS distribution.

**Features:**
- Automatic zip creation
- Notarization submission and monitoring
- Ticket stapling
- Gatekeeper validation
- Comprehensive error handling

**Usage:**
```bash
# Basic usage
./Scripts/notarize.sh

# With custom paths
./Scripts/notarize.sh --app-path "build/MyApp.app" --apple-id "dev@example.com"

# Using environment variables
export APP_PATH="build/MyApp.app"
export APPLE_ID="dev@example.com"
export APP_PASSWORD="@keychain:AC_PASSWORD"
./Scripts/notarize.sh
```

### Scripts/package_dmg.sh
Professional DMG creation with custom layout and branding.

**Features:**
- Custom background images
- Automatic icon positioning
- Applications folder symlink
- Window size and appearance customization
- DMG compression and validation

**Usage:**
```bash
# Basic usage
./Scripts/package_dmg.sh

# With custom settings
./Scripts/package_dmg.sh --version "1.0.0" --background "custom-bg.png"

# Environment variables
export VERSION="2.0.0"
export DMG_WINDOW_SIZE="800x600"
./Scripts/package_dmg.sh
```

## 🔒 Security Best Practices

### API Key Security
- ✅ Stored in macOS Keychain with restricted access
- ✅ Never logged or stored in plain text
- ✅ Automatic fallback to encrypted storage
- ✅ Secure deletion on app uninstall

### Input Validation
- ✅ All user inputs sanitized
- ✅ File type and size validation
- ✅ Network endpoint validation
- ✅ Path traversal protection

### App Sandboxing
- ✅ Minimal required permissions
- ✅ User-selected file access only
- ✅ No unnecessary network or system access
- ✅ Hardened runtime protections

### Build Security
- ✅ Code signing with Developer ID
- ✅ Notarization for Gatekeeper approval
- ✅ Static analysis enabled
- ✅ Secure compilation flags

## 🧪 Testing Security Components

```swift
// Test Keychain operations
func testKeychainStorage() {
    let keychain = KeychainManager.shared
    
    // Test storage
    XCTAssertNoThrow(try keychain.storeAPIKey("test-key"))
    
    // Test retrieval
    let retrieved = try keychain.retrieveAPIKey()
    XCTAssertEqual(retrieved, "test-key")
    
    // Test deletion
    XCTAssertNoThrow(try keychain.deleteAPIKey())
    XCTAssertNil(try keychain.retrieveAPIKey())
}

// Test security validation
func testSecurityValidation() {
    let security = AppSecurity.shared
    let result = security.validateSecurityEnvironment()
    
    XCTAssertTrue(result.isSecure || !result.warnings.isEmpty)
}
```

## 📋 Configuration Checklist

Before building for distribution:

- [ ] Update `DEVELOPMENT_TEAM` in BuildConfig.xcconfig
- [ ] Set correct `PRODUCT_BUNDLE_IDENTIFIER`
- [ ] Configure notarization credentials
- [ ] Test on clean macOS installation
- [ ] Verify sandboxing permissions
- [ ] Test Keychain access
- [ ] Validate file access permissions
- [ ] Check network connectivity requirements

## 🚨 Security Incident Response

If security issues are detected:

1. **API Key Compromise**: Immediately revoke and regenerate API keys
2. **Sandbox Bypass**: Review file access patterns and permissions
3. **Network Issues**: Validate all network requests and endpoints
4. **Data Leaks**: Check logging output for sensitive information

## 📞 Support

For security-related questions or issues:
- Review security validation logs
- Check system Console for sandbox violations
- Verify entitlements and permissions
- Test on multiple macOS versions

## 🔄 Updates

When updating security components:
1. Run full security validation suite
2. Test on clean system
3. Verify backward compatibility
4. Update documentation
5. Increment build numbers