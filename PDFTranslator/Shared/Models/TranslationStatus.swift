import Foundation

/// Represents the current status of the translation process
enum TranslationStatus: String, CaseIterable {
    case idle = "idle"
    case loading = "loading"
    case extracting = "extracting"
    case translating = "translating"
    case assembling = "assembling"
    case completed = "completed"
    case cancelled = "cancelled"
    case error = "error"
    
    var displayName: String {
        switch self {
        case .idle:
            return "Ready"
        case .loading:
            return "Loading PDF..."
        case .extracting:
            return "Extracting text..."
        case .translating:
            return "Translating..."
        case .assembling:
            return "Assembling document..."
        case .completed:
            return "Translation completed"
        case .cancelled:
            return "Translation cancelled"
        case .error:
            return "Error occurred"
        }
    }
    
    var isActive: Bool {
        switch self {
        case .loading, .extracting, .translating, .assembling:
            return true
        default:
            return false
        }
    }
}