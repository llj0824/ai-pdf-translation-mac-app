import Foundation
import PDFKit

/// Represents extracted text from a PDF page with formatting information
struct ExtractedText {
    let pageIndex: Int
    let text: String
    let attributedText: NSAttributedString?
    let bounds: CGRect
    let confidence: Float // OCR confidence score (1.0 for text-based extraction)
    let formattingHints: [FormattingHint]
    
    init(pageIndex: Int, 
         text: String, 
         attributedText: NSAttributedString? = nil,
         bounds: CGRect = .zero,
         confidence: Float = 1.0,
         formattingHints: [FormattingHint] = []) {
        self.pageIndex = pageIndex
        self.text = text
        self.attributedText = attributedText
        self.bounds = bounds
        self.confidence = confidence
        self.formattingHints = formattingHints
    }
}

/// Represents the result of text extraction from a PDF document
struct PDFExtractionResult {
    let extractedPages: [ExtractedText]
    let totalPages: Int
    let extractionMethod: ExtractionMethod
    let hasImages: Bool
    let processingTime: TimeInterval
    let errors: [ExtractionError]
    
    init(extractedPages: [ExtractedText], 
         totalPages: Int, 
         extractionMethod: ExtractionMethod,
         hasImages: Bool = false,
         processingTime: TimeInterval = 0,
         errors: [ExtractionError] = []) {
        self.extractedPages = extractedPages
        self.totalPages = totalPages
        self.extractionMethod = extractionMethod
        self.hasImages = hasImages
        self.processingTime = processingTime
        self.errors = errors
    }
}

/// Errors that can occur during text extraction
enum ExtractionError: LocalizedError, Equatable {
    case pageNotFound(Int)
    case ocrFailed(Int, String)
    case textExtractionFailed(Int, String)
    case unsupportedFormat
    case memoryError
    case timeout
    
    var errorDescription: String? {
        switch self {
        case .pageNotFound(let page):
            return "Page \(page + 1) not found in PDF"
        case .ocrFailed(let page, let reason):
            return "OCR failed for page \(page + 1): \(reason)"
        case .textExtractionFailed(let page, let reason):
            return "Text extraction failed for page \(page + 1): \(reason)"
        case .unsupportedFormat:
            return "Unsupported PDF format"
        case .memoryError:
            return "Insufficient memory for PDF processing"
        case .timeout:
            return "PDF processing timed out"
        }
    }
}

// MARK: - Extensions

extension ExtractedText {
    /// Check if the extracted text appears to be meaningful (not just whitespace/symbols)
    var isValid: Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed.count > 3
    }
    
    /// Get word count for the extracted text
    var wordCount: Int {
        return text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .count
    }
    
    /// Check if text likely contains structured content (headings, lists, etc.)
    var hasStructuredContent: Bool {
        return !formattingHints.isEmpty || 
               text.contains("•") || 
               text.contains("\n1.") ||
               text.contains("\n-")
    }
}

extension PDFExtractionResult {
    /// Get all text combined from all pages
    var combinedText: String {
        return extractedPages
            .sorted { $0.pageIndex < $1.pageIndex }
            .map { $0.text }
            .joined(separator: "\n\n")
    }
    
    /// Get pages that failed to extract text
    var failedPages: [Int] {
        return errors.compactMap { error in
            switch error {
            case .pageNotFound(let page), .ocrFailed(let page, _), .textExtractionFailed(let page, _):
                return page
            default:
                return nil
            }
        }
    }
    
    /// Get overall confidence score (average of all pages)
    var averageConfidence: Float {
        guard !extractedPages.isEmpty else { return 0.0 }
        let total = extractedPages.reduce(0.0) { $0 + $1.confidence }
        return total / Float(extractedPages.count)
    }
    
    /// Check if extraction was successful overall
    var isSuccessful: Bool {
        return !extractedPages.isEmpty && 
               failedPages.count < totalPages / 2 && // Allow up to 50% failures
               averageConfidence > 0.5
    }
}