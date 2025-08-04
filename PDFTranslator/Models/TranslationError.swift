import Foundation

/// Comprehensive error handling for translation operations
enum TranslationError: Error, LocalizedError, Sendable {
    // API-related errors
    case invalidAPIKey
    case rateLimited(retryAfter: TimeInterval?)
    case quotaExceeded
    case modelUnavailable(model: String)
    case invalidRequest(message: String)
    case tokenLimitExceeded(tokens: Int, limit: Int)
    
    // Network errors
    case networkError(underlying: Error)
    case requestTimeout
    case noInternetConnection
    case serverError(statusCode: Int, message: String?)
    
    // Processing errors
    case chunkTooLarge(tokens: Int, limit: Int)
    case invalidChunkData
    case translationCancelled
    case concurrencyLimitExceeded
    
    // System errors
    case memoryPressure
    case unknownError(underlying: Error)
    
    var errorDescription: String? {
        switch self {
        case .invalidAPIKey:
            return "Invalid or missing OpenAI API key. Please check your settings."
        case .rateLimited(let retryAfter):
            if let retryAfter = retryAfter {
                return "Rate limit exceeded. Please wait \(Int(retryAfter)) seconds before retrying."
            } else {
                return "Rate limit exceeded. Please wait before retrying."
            }
        case .quotaExceeded:
            return "OpenAI quota exceeded. Please check your billing and usage limits."
        case .modelUnavailable(let model):
            return "The requested model '\(model)' is not available. Please try a different model."
        case .invalidRequest(let message):
            return "Invalid request: \(message)"
        case .tokenLimitExceeded(let tokens, let limit):
            return "Text chunk too large: \(tokens) tokens exceeds limit of \(limit) tokens."
        case .networkError(let underlying):
            return "Network error: \(underlying.localizedDescription)"
        case .requestTimeout:
            return "Request timed out. Please check your connection and try again."
        case .noInternetConnection:
            return "No internet connection available."
        case .serverError(let statusCode, let message):
            return "Server error (\(statusCode)): \(message ?? "Unknown error")"
        case .chunkTooLarge(let tokens, let limit):
            return "Text chunk too large: \(tokens) tokens exceeds limit of \(limit) tokens."
        case .invalidChunkData:
            return "Invalid chunk data provided for translation."
        case .translationCancelled:
            return "Translation was cancelled by user."
        case .concurrencyLimitExceeded:
            return "Too many concurrent requests. Please reduce concurrency limit."
        case .memoryPressure:
            return "System is under memory pressure. Please try with fewer concurrent translations."
        case .unknownError(let underlying):
            return "Unknown error: \(underlying.localizedDescription)"
        }
    }
    
    var recoverySuggestion: String? {
        switch self {
        case .invalidAPIKey:
            return "Please enter a valid OpenAI API key in the settings."
        case .rateLimited:
            return "Consider reducing the concurrency limit or waiting before retrying."
        case .quotaExceeded:
            return "Check your OpenAI billing dashboard and upgrade your plan if needed."
        case .modelUnavailable:
            return "Try using a different model like gpt-3.5-turbo or gpt-4."
        case .tokenLimitExceeded, .chunkTooLarge:
            return "Try breaking the document into smaller sections."
        case .networkError, .requestTimeout, .noInternetConnection:
            return "Check your internet connection and try again."
        case .serverError:
            return "This appears to be a temporary server issue. Please try again later."
        case .concurrencyLimitExceeded:
            return "Reduce the maximum concurrent requests in settings."
        case .memoryPressure:
            return "Close other applications to free up memory."
        default:
            return "Please try again or contact support if the problem persists."
        }
    }
    
    /// Whether this error should trigger a retry
    var isRetryable: Bool {
        switch self {
        case .rateLimited, .networkError, .requestTimeout, .serverError:
            return true
        case .invalidAPIKey, .quotaExceeded, .modelUnavailable, .invalidRequest, 
             .tokenLimitExceeded, .chunkTooLarge, .invalidChunkData, 
             .translationCancelled, .concurrencyLimitExceeded:
            return false
        case .noInternetConnection, .memoryPressure, .unknownError:
            return true
        }
    }
    
    /// Suggested delay before retry (in seconds)
    var retryDelay: TimeInterval? {
        switch self {
        case .rateLimited(let retryAfter):
            return retryAfter ?? 60.0
        case .networkError:
            return 2.0
        case .requestTimeout:
            return 5.0
        case .serverError(let statusCode, _):
            return statusCode >= 500 ? 10.0 : nil
        case .noInternetConnection:
            return 5.0
        case .memoryPressure:
            return 3.0
        case .unknownError:
            return 1.0
        default:
            return nil
        }
    }
}