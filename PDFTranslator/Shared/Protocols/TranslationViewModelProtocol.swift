import Foundation
import Combine

/// Protocol defining the interface for translation view model
/// This will be implemented by the TranslationViewModel and used by UI components
@MainActor
protocol TranslationViewModelProtocol: ObservableObject {
    /// Current translation progress (0.0 to 1.0)
    var progress: Double { get }
    
    /// Current status of the translation process
    var status: TranslationStatus { get }
    
    /// Error message if translation failed
    var errorMessage: String? { get }
    
    /// Whether a translation is currently in progress
    var isTranslating: Bool { get }
    
    /// Start translation for the given PDF file
    /// - Parameter pdfURL: URL of the PDF file to translate
    func startTranslation(pdfURL: URL) async
    
    /// Cancel the current translation process
    func cancelTranslation()
    
    /// Reset the view model to initial state
    func reset()
}

/// Additional protocol for translation progress updates
/// This allows other components to observe detailed progress information
protocol TranslationProgressDelegate: AnyObject {
    func translationDidUpdateProgress(_ progress: Double, status: TranslationStatus)
    func translationDidComplete(outputURL: URL?)
    func translationDidFail(error: Error)
}