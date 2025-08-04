import Foundation
import PDFKit
import OSLog

/// Protocol for PDF processing operations
protocol PDFProcessorProtocol {
    func loadPDF(from url: URL) async throws -> PDFDocument
    func extractChunks(from document: PDFDocument) async throws -> [PDFChunk]
    func validatePDF(at url: URL) throws -> PDFValidationResult
}

/// Result of PDF validation
struct PDFValidationResult {
    let isValid: Bool
    let pageCount: Int
    let fileSize: Int64
    let isEncrypted: Bool
    let hasText: Bool
    let issues: [String]
}

/// Main PDF processing service
@MainActor
class PDFProcessor: PDFProcessorProtocol {
    
    private let logger = Logger(subsystem: "com.pdftranslator.app", category: "PDFProcessor")
    private let textExtractor: TextExtractorProtocol
    private let chunkManager: ChunkManagerProtocol
    private let ocrService: OCRServiceProtocol
    
    // Configuration
    private let maxFileSize: Int64 = 100 * 1024 * 1024 // 100MB limit
    private let maxPages: Int = 1000 // Maximum pages to process
    
    init(textExtractor: TextExtractorProtocol = TextExtractor(),
         chunkManager: ChunkManagerProtocol = ChunkManager(),
         ocrService: OCRServiceProtocol = OCRService()) {
        self.textExtractor = textExtractor
        self.chunkManager = chunkManager
        self.ocrService = ocrService
    }
    
    // MARK: - Public Methods
    
    func loadPDF(from url: URL) async throws -> PDFDocument {
        logger.info("Loading PDF from: \(url.lastPathComponent)")
        
        // Validate file exists and is accessible
        guard url.startAccessingSecurityScopedResource() else {
            throw PDFProcessingError.fileAccessDenied(url.lastPathComponent)
        }
        defer { url.stopAccessingSecurityScopedResource() }
        
        // Validate PDF before loading
        let validation = try validatePDF(at: url)
        guard validation.isValid else {
            throw PDFProcessingError.invalidPDF(validation.issues.joined(separator: ", "))
        }
        
        // Load PDF document
        guard let document = PDFDocument(url: url) else {
            throw PDFProcessingError.loadingFailed(url.lastPathComponent)
        }
        
        // Additional validation on loaded document
        guard document.pageCount > 0 else {
            throw PDFProcessingError.emptyDocument
        }
        
        if document.isEncrypted {
            throw PDFProcessingError.encryptedDocument
        }
        
        logger.info("Successfully loaded PDF with \(document.pageCount) pages")
        return document
    }
    
    func extractChunks(from document: PDFDocument) async throws -> [PDFChunk] {
        logger.info("Starting chunk extraction for document with \(document.pageCount) pages")
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // Extract text from all pages
        let extractionResult = await textExtractor.extractText(from: document)
        
        // Determine if OCR is needed for low-confidence pages
        let ocrCandidates = extractionResult.extractedPages.filter { $0.confidence < 0.8 }
        var enhancedPages = extractionResult.extractedPages
        
        if !ocrCandidates.isEmpty {
            logger.info("Running OCR on \(ocrCandidates.count) low-confidence pages")
            let ocrResults = await ocrService.performOCR(on: ocrCandidates, from: document)
            
            // Replace low-confidence pages with OCR results where better
            for ocrResult in ocrResults {
                if let index = enhancedPages.firstIndex(where: { $0.pageIndex == ocrResult.pageIndex }),
                   ocrResult.confidence > enhancedPages[index].confidence {
                    enhancedPages[index] = ocrResult
                }
            }
        }
        
        // Create enhanced extraction result
        let enhancedResult = PDFExtractionResult(
            extractedPages: enhancedPages,
            totalPages: extractionResult.totalPages,
            extractionMethod: ocrCandidates.isEmpty ? .text : .hybrid,
            hasImages: extractionResult.hasImages,
            processingTime: CFAbsoluteTimeGetCurrent() - startTime,
            errors: extractionResult.errors
        )
        
        // Generate chunks using chunk manager
        let chunks = try await chunkManager.createChunks(from: enhancedResult)
        
        logger.info("Created \(chunks.count) chunks in \(String(format: "%.2f", enhancedResult.processingTime))s")
        return chunks
    }
    
    func validatePDF(at url: URL) throws -> PDFValidationResult {
        var issues: [String] = []
        
        // Check file existence
        guard FileManager.default.fileExists(atPath: url.path) else {
            return PDFValidationResult(isValid: false, pageCount: 0, fileSize: 0, 
                                     isEncrypted: false, hasText: false, issues: ["File not found"])
        }
        
        // Check file size
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let fileSize = attributes[.size] as? Int64 ?? 0
        
        if fileSize == 0 {
            issues.append("File is empty")
        } else if fileSize > maxFileSize {
            issues.append("File too large (\(ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)))")
        }
        
        // Try to load PDF for validation
        guard let document = PDFDocument(url: url) else {
            issues.append("Cannot open as PDF document")
            return PDFValidationResult(isValid: false, pageCount: 0, fileSize: fileSize,
                                     isEncrypted: false, hasText: false, issues: issues)
        }
        
        let pageCount = document.pageCount
        let isEncrypted = document.isEncrypted
        
        if pageCount == 0 {
            issues.append("PDF has no pages")
        } else if pageCount > maxPages {
            issues.append("PDF has too many pages (\(pageCount) > \(maxPages))")
        }
        
        if isEncrypted {
            issues.append("PDF is password protected")
        }
        
        // Quick check for text content
        var hasText = false
        if pageCount > 0, let firstPage = document.page(at: 0) {
            let pageText = firstPage.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            hasText = !pageText.isEmpty
        }
        
        let isValid = issues.isEmpty
        
        return PDFValidationResult(
            isValid: isValid,
            pageCount: pageCount,
            fileSize: fileSize,
            isEncrypted: isEncrypted,
            hasText: hasText,
            issues: issues
        )
    }
}

// MARK: - Error Types

enum PDFProcessingError: LocalizedError {
    case fileAccessDenied(String)
    case invalidPDF(String)
    case loadingFailed(String)
    case emptyDocument
    case encryptedDocument
    case processingStopped
    case memoryLimitExceeded
    case timeoutExceeded
    
    var errorDescription: String? {
        switch self {
        case .fileAccessDenied(let filename):
            return "Cannot access file: \(filename)"
        case .invalidPDF(let reason):
            return "Invalid PDF: \(reason)"
        case .loadingFailed(let filename):
            return "Failed to load PDF: \(filename)"
        case .emptyDocument:
            return "PDF document is empty"
        case .encryptedDocument:
            return "PDF is password protected"
        case .processingStopped:
            return "PDF processing was cancelled"
        case .memoryLimitExceeded:
            return "PDF is too large to process"
        case .timeoutExceeded:
            return "PDF processing timed out"
        }
    }
}

// MARK: - Extensions

extension PDFDocument {
    /// Quick check if document contains primarily scanned images
    var appearsScanned: Bool {
        guard pageCount > 0 else { return false }
        
        // Check first few pages for text content
        let samplesToCheck = min(3, pageCount)
        var textualPages = 0
        
        for i in 0..<samplesToCheck {
            if let page = page(at: i),
               let text = page.string,
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                textualPages += 1
            }
        }
        
        // If less than half the sampled pages have text, likely scanned
        return textualPages < (samplesToCheck / 2)
    }
    
    /// Estimate memory usage for processing
    var estimatedMemoryUsage: Int64 {
        // Rough estimate: 1MB per page for processing
        return Int64(pageCount) * 1024 * 1024
    }
}