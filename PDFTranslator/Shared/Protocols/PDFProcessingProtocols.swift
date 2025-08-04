import Foundation
import PDFKit

// MARK: - Core PDF Processing Protocols

/// Main protocol for PDF processing operations
protocol PDFProcessorProtocol {
    func loadPDF(from url: URL) async throws -> PDFDocument
    func extractChunks(from document: PDFDocument) async throws -> [PDFChunk]
    func validatePDF(at url: URL) throws -> PDFValidationResult
}

/// Protocol for text extraction operations
protocol TextExtractorProtocol {
    func extractText(from document: PDFDocument) async -> PDFExtractionResult
    func extractText(from page: PDFPage, at index: Int) async -> ExtractedText
}

/// Protocol for chunk management operations
protocol ChunkManagerProtocol {
    func createChunks(from extractionResult: PDFExtractionResult) async throws -> [PDFChunk]
    func optimizeChunks(_ chunks: [PDFChunk]) async throws -> [PDFChunk]
}

/// Protocol for OCR operations
protocol OCRServiceProtocol {
    func performOCR(on pages: [ExtractedText], from document: PDFDocument) async -> [ExtractedText]
    func performOCR(on page: PDFPage, at index: Int) async throws -> ExtractedText
    var isAvailable: Bool { get }
}

// MARK: - Integration Protocols for Other Agents

/// Protocol that other agents can use to interact with PDF processing
protocol PDFProcessingServiceProtocol {
    /// Process a PDF and return chunks ready for translation
    func processPDF(from url: URL) async throws -> PDFProcessingResult
    
    /// Get processing progress updates
    var processingProgress: AsyncStream<ProcessingProgress> { get }
    
    /// Cancel ongoing processing
    func cancelProcessing()
}

/// Result of complete PDF processing
struct PDFProcessingResult {
    let originalURL: URL
    let chunks: [PDFChunk]
    let metadata: PDFDocumentMetadata
    let processingTime: TimeInterval
    let warnings: [String]
}

/// Metadata about the processed PDF document
struct PDFDocumentMetadata {
    let title: String?
    let author: String?
    let pageCount: Int
    let fileSize: Int64
    let processingMethod: ExtractionMethod
    let hasImages: Bool
    let isScanned: Bool
    let language: String?
}

/// Progress information for PDF processing
struct ProcessingProgress {
    let stage: ProcessingStage
    let progress: Double // 0.0 to 1.0
    let currentPage: Int?
    let totalPages: Int?
    let message: String?
}

enum ProcessingStage: String, CaseIterable {
    case loading = "Loading PDF"
    case extracting = "Extracting text"
    case ocr = "Performing OCR"
    case chunking = "Creating chunks"
    case optimizing = "Optimizing chunks"
    case complete = "Complete"
    
    var weight: Double {
        switch self {
        case .loading: return 0.1
        case .extracting: return 0.4
        case .ocr: return 0.3
        case .chunking: return 0.1
        case .optimizing: return 0.1
        case .complete: return 0.0
        }
    }
}

// MARK: - Error Handling Protocols

/// Common error types that can occur during PDF processing
protocol PDFProcessingErrorProtocol: LocalizedError {
    var stage: ProcessingStage { get }
    var isRecoverable: Bool { get }
    var userMessage: String { get }
}

/// Standard PDF processing errors
enum StandardPDFProcessingError: PDFProcessingErrorProtocol {
    case fileNotFound(String)
    case fileAccessDenied(String)
    case invalidPDF(String)
    case corruptedPDF(String)
    case encryptedPDF
    case fileToolarge(Int64)
    case tooManyPages(Int)
    case extractionFailed(String)
    case ocrFailed(String)
    case chunkingFailed(String)
    case cancelled
    case unknown(Error)
    
    var stage: ProcessingStage {
        switch self {
        case .fileNotFound, .fileAccessDenied, .invalidPDF, .corruptedPDF, .encryptedPDF, .fileTooLarge, .tooManyPages:
            return .loading
        case .extractionFailed:
            return .extracting
        case .ocrFailed:
            return .ocr
        case .chunkingFailed:
            return .chunking
        case .cancelled, .unknown:
            return .complete
        }
    }
    
    var isRecoverable: Bool {
        switch self {
        case .fileNotFound, .fileAccessDenied, .invalidPDF, .corruptedPDF, .encryptedPDF, .fileTooLarge, .tooManyPages:
            return false
        case .extractionFailed, .ocrFailed, .chunkingFailed:
            return true
        case .cancelled:
            return false
        case .unknown:
            return false
        }
    }
    
    var userMessage: String {
        switch self {
        case .fileNotFound(let filename):
            return "File '\(filename)' could not be found."
        case .fileAccessDenied(let filename):
            return "Permission denied to access '\(filename)'."
        case .invalidPDF(let reason):
            return "Invalid PDF file: \(reason)"
        case .corruptedPDF(let reason):
            return "PDF file appears to be corrupted: \(reason)"
        case .encryptedPDF:
            return "Password-protected PDFs are not supported."
        case .fileTooLarge(let size):
            return "File is too large (\(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))). Maximum size is 100MB."
        case .tooManyPages(let count):
            return "PDF has too many pages (\(count)). Maximum is 1000 pages."
        case .extractionFailed(let reason):
            return "Failed to extract text: \(reason)"
        case .ocrFailed(let reason):
            return "OCR processing failed: \(reason)"
        case .chunkingFailed(let reason):
            return "Failed to process document chunks: \(reason)"
        case .cancelled:
            return "Processing was cancelled."
        case .unknown(let error):
            return "An unexpected error occurred: \(error.localizedDescription)"
        }
    }
    
    var errorDescription: String? {
        return userMessage
    }
}

// MARK: - Configuration Protocols

/// Configuration for PDF processing
protocol PDFProcessingConfigProtocol {
    var maxFileSize: Int64 { get }
    var maxPages: Int { get }
    var enableOCR: Bool { get }
    var ocrLanguages: [String] { get }
    var chunkingStrategy: ChunkingStrategy { get }
    var tokenModel: GPTModel { get }
}

enum ChunkingStrategy: String, CaseIterable {
    case fixedPageSize = "Fixed page size"
    case tokenOptimized = "Token optimized"
    case contentAware = "Content aware"
}

// Default configuration implementation
struct DefaultPDFProcessingConfig: PDFProcessingConfigProtocol {
    let maxFileSize: Int64 = 100 * 1024 * 1024 // 100MB
    let maxPages: Int = 1000
    let enableOCR: Bool = true
    let ocrLanguages: [String] = ["en-US"]
    let chunkingStrategy: ChunkingStrategy = .contentAware
    let tokenModel: GPTModel = .gpt4
}