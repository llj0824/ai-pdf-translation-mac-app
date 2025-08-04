import Foundation
import PDFKit
import OSLog

/// Main service that orchestrates the entire PDF processing pipeline
@MainActor
class PDFProcessingService: PDFProcessingServiceProtocol {
    
    private let logger = Logger(subsystem: "com.pdftranslator.app", category: "PDFProcessingService")
    
    // Component services
    private let pdfProcessor: PDFProcessorProtocol
    private let textExtractor: TextExtractorProtocol
    private let chunkManager: ChunkManagerProtocol
    private let ocrService: OCRServiceProtocol
    
    // Configuration
    private let config: PDFProcessingConfigProtocol
    
    // Progress tracking
    private var progressContinuation: AsyncStream<ProcessingProgress>.Continuation?
    private var currentTask: Task<PDFProcessingResult, Error>?
    
    // MARK: - Initialization
    
    init(config: PDFProcessingConfigProtocol = DefaultPDFProcessingConfig()) {
        self.config = config
        
        // Initialize services with proper dependencies
        self.textExtractor = TextExtractor()
        self.chunkManager = ChunkManager()
        
        // Use appropriate OCR service based on system availability
        if #available(macOS 12.0, *) {
            self.ocrService = OCRService()
        } else {
            self.ocrService = LegacyOCRService()
        }
        
        self.pdfProcessor = PDFProcessor(
            textExtractor: textExtractor,
            chunkManager: chunkManager,
            ocrService: ocrService
        )
    }
    
    // MARK: - Public Interface
    
    var processingProgress: AsyncStream<ProcessingProgress> {
        let (stream, continuation) = AsyncStream<ProcessingProgress>.makeStream()
        self.progressContinuation = continuation
        return stream
    }
    
    func processPDF(from url: URL) async throws -> PDFProcessingResult {
        logger.info("Starting PDF processing for: \(url.lastPathComponent)")
        
        let startTime = CFAbsoluteTimeGetCurrent()
        var warnings: [String] = []
        
        // Cancel any existing processing
        cancelProcessing()
        
        // Create new processing task
        currentTask = Task {
            do {
                // Stage 1: Loading
                updateProgress(.loading, progress: 0.0, message: "Loading PDF...")
                let document = try await pdfProcessor.loadPDF(from: url)
                
                // Extract document metadata
                let metadata = extractDocumentMetadata(from: document, url: url)
                
                // Stage 2: Extract chunks (includes text extraction, OCR, and chunking)
                updateProgress(.extracting, progress: 0.2, message: "Processing pages...")
                let chunks = try await pdfProcessor.extractChunks(from: document)
                
                // Validate chunks
                let validationResult = validateChunks(chunks)
                warnings.append(contentsOf: validationResult.warnings)
                
                updateProgress(.complete, progress: 1.0, message: "Processing complete")
                
                let processingTime = CFAbsoluteTimeGetCurrent() - startTime
                
                let result = PDFProcessingResult(
                    originalURL: url,
                    chunks: validationResult.validChunks,
                    metadata: metadata,
                    processingTime: processingTime,
                    warnings: warnings
                )
                
                logger.info("PDF processing completed in \(String(format: "%.2f", processingTime))s with \(chunks.count) chunks")
                return result
                
            } catch {
                updateProgress(.complete, progress: 0.0, message: "Processing failed")
                logger.error("PDF processing failed: \(error.localizedDescription)")
                throw error
            }
        }
        
        return try await currentTask!.value
    }
    
    func cancelProcessing() {
        currentTask?.cancel()
        currentTask = nil
        updateProgress(.complete, progress: 0.0, message: "Processing cancelled")
    }
    
    // MARK: - Private Methods
    
    private func updateProgress(_ stage: ProcessingStage, progress: Double, message: String? = nil, currentPage: Int? = nil, totalPages: Int? = nil) {
        let progressUpdate = ProcessingProgress(
            stage: stage,
            progress: progress,
            currentPage: currentPage,
            totalPages: totalPages,
            message: message
        )
        
        progressContinuation?.yield(progressUpdate)
    }
    
    private func extractDocumentMetadata(from document: PDFDocument, url: URL) -> PDFDocumentMetadata {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let fileSize = attributes?[.size] as? Int64 ?? 0
        
        // Extract PDF metadata
        let title = document.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String
        let author = document.documentAttributes?[PDFDocumentAttribute.authorAttribute] as? String
        
        // Determine if document appears scanned
        let isScanned = document.appearsScanned
        
        // Try to detect language (simplified)
        let language = detectLanguage(from: document)
        
        // Check for images
        let hasImages = checkForImages(in: document)
        
        return PDFDocumentMetadata(
            title: title,
            author: author,
            pageCount: document.pageCount,
            fileSize: fileSize,
            processingMethod: isScanned ? .ocr : .text,
            hasImages: hasImages,
            isScanned: isScanned,
            language: language
        )
    }
    
    private func detectLanguage(from document: PDFDocument) -> String? {
        // Simple language detection based on first page text
        guard let firstPage = document.page(at: 0),
              let text = firstPage.string,
              !text.isEmpty else {
            return nil
        }
        
        // Use NSLinguisticTagger for language detection
        let tagger = NSLinguisticTagger(tagSchemes: [.language], options: 0)
        tagger.string = text
        let range = NSRange(location: 0, length: min(text.count, 500)) // Sample first 500 chars
        
        if let language = tagger.dominantLanguage {
            return language
        }
        
        return nil
    }
    
    private func checkForImages(in document: PDFDocument) -> Bool {
        // Quick check of first few pages for images
        let pagesToCheck = min(3, document.pageCount)
        
        for i in 0..<pagesToCheck {
            guard let page = document.page(at: i) else { continue }
            
            // Check annotations for images
            for annotation in page.annotations {
                if annotation.type.contains("Image") || annotation.type.contains("Stamp") {
                    return true
                }
            }
        }
        
        return false
    }
    
    private func validateChunks(_ chunks: [PDFChunk]) -> ChunkValidationResult {
        var validChunks: [PDFChunk] = []
        var warnings: [String] = []
        
        for chunk in chunks {
            // Check for empty chunks
            if chunk.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                warnings.append("Skipped empty chunk \(chunk.chunkIndex)")
                continue
            }
            
            // Check for oversized chunks
            if chunk.exceedsTokenLimit {
                warnings.append("Chunk \(chunk.chunkIndex) exceeds token limit (\(chunk.metadata.estimatedTokens) tokens)")
            }
            
            // Check for low-confidence OCR
            if chunk.metadata.extractionMethod == .ocr && chunk.description.contains("low confidence") {
                warnings.append("Chunk \(chunk.chunkIndex) has low OCR confidence")
            }
            
            validChunks.append(chunk)
        }
        
        return ChunkValidationResult(validChunks: validChunks, warnings: warnings)
    }
}

// MARK: - Supporting Types

private struct ChunkValidationResult {
    let validChunks: [PDFChunk]
    let warnings: [String]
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
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               text.count > 50 { // Minimum meaningful text
                textualPages += 1
            }
        }
        
        // If less than half the sampled pages have meaningful text, likely scanned
        return textualPages < (samplesToCheck / 2)
    }
}

// MARK: - Factory Method

extension PDFProcessingService {
    /// Create a configured service for production use
    static func production() -> PDFProcessingService {
        return PDFProcessingService(config: DefaultPDFProcessingConfig())
    }
    
    /// Create a service for testing with custom configuration
    static func testing(config: PDFProcessingConfigProtocol) -> PDFProcessingService {
        return PDFProcessingService(config: config)
    }
}