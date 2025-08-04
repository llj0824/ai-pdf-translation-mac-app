import Foundation
import PDFKit
import AppKit

/// Service responsible for exporting assembled documents to PDF format
public class PDFExporter: PDFExporterProtocol {
    
    // MARK: - Properties
    
    public let supportedFormat: ExportFormat = .pdf(PDFExportOptions())
    
    private let printInfoManager: NSPrintInfo
    
    // MARK: - Initialization
    
    public init() {
        self.printInfoManager = NSPrintInfo.shared
    }
    
    // MARK: - PDFExporterProtocol
    
    public func exportToPDF(
        _ document: AssembledDocument,
        to url: URL,
        options: PDFExportOptions,
        progressHandler: ((ExportProgress) -> Void)?
    ) async throws -> URL {
        return try await exportDocument(
            document,
            to: url,
            options: .pdf(options),
            progressHandler: progressHandler
        )
    }
    
    // MARK: - DocumentExporterProtocol
    
    public func exportDocument(
        _ document: AssembledDocument,
        to url: URL,
        options: ExportFormat,
        progressHandler: ((ExportProgress) -> Void)?
    ) async throws -> URL {
        guard case .pdf(let pdfOptions) = options else {
            throw ExportError.invalidFormat
        }
        
        // Validate destination
        guard url.isFileURL else {
            throw ExportError.invalidDestination
        }
        
        progressHandler?(ExportProgress(
            completedPages: 0,
            totalPages: document.originalPageCount,
            currentOperation: "Preparing PDF export..."
        ))
        
        do {
            // Create PDF document
            let pdfDocument = try await createPDFDocument(
                from: document,
                options: pdfOptions,
                progressHandler: progressHandler
            )
            
            progressHandler?(ExportProgress(
                completedPages: document.originalPageCount,
                totalPages: document.originalPageCount,
                currentOperation: "Saving PDF file..."
            ))
            
            // Write to file
            try await savePDFDocument(pdfDocument, to: url)
            
            progressHandler?(ExportProgress(
                completedPages: document.originalPageCount,
                totalPages: document.originalPageCount,
                currentOperation: "Export completed"
            ))
            
            return url
            
        } catch {
            throw ExportError.fileWriteError(error)
        }
    }
    
    // MARK: - Private Methods
    
    private func createPDFDocument(
        from document: AssembledDocument,
        options: PDFExportOptions,
        progressHandler: ((ExportProgress) -> Void)?
    ) async throws -> PDFDocument {
        
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.main.async {
                do {
                    let pdfDocument = try self.generatePDFDocument(
                        from: document,
                        options: options,
                        progressHandler: progressHandler
                    )
                    continuation.resume(returning: pdfDocument)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
    
    private func generatePDFDocument(
        from document: AssembledDocument,
        options: PDFExportOptions,
        progressHandler: ((ExportProgress) -> Void)?
    ) throws -> PDFDocument {
        
        // Configure print info for PDF generation
        let printInfo = configurePrintInfo(for: options)
        
        // Create a text view for rendering
        let textView = createTextView(with: document.content, printInfo: printInfo)
        
        // Generate PDF data
        let pdfData = try generatePDFData(
            from: textView,
            printInfo: printInfo,
            progressHandler: progressHandler,
            totalPages: document.originalPageCount
        )
        
        // Create PDF document from data
        guard let pdfDocument = PDFDocument(data: pdfData) else {
            throw ExportError.corruptedDocument
        }
        
        // Add metadata if requested
        if options.includeMetadata {
            addMetadata(to: pdfDocument, from: document.metadata)
        }
        
        return pdfDocument
    }
    
    private func configurePrintInfo(for options: PDFExportOptions) -> NSPrintInfo {
        let printInfo = NSPrintInfo()
        
        // Set paper size
        printInfo.paperSize = options.paperSize.size
        
        // Set margins
        printInfo.topMargin = options.margins.top
        printInfo.bottomMargin = options.margins.bottom
        printInfo.leftMargin = options.margins.left
        printInfo.rightMargin = options.margins.right
        
        // Configure for PDF output
        printInfo.jobDisposition = .save
        printInfo.isHorizontallyCentered = false
        printInfo.isVerticallyCentered = false
        
        return printInfo
    }
    
    private func createTextView(with content: NSAttributedString, printInfo: NSPrintInfo) -> NSTextView {
        let textContainer = NSTextContainer()
        let layoutManager = NSLayoutManager()
        let textStorage = NSTextStorage(attributedString: content)
        
        // Configure text container
        let contentWidth = printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin
        textContainer.containerSize = NSSize(width: contentWidth, height: CGFloat.greatestFiniteMagnitude)
        textContainer.widthTracksTextView = true
        
        // Setup text system
        layoutManager.addTextContainer(textContainer)
        textStorage.addLayoutManager(layoutManager)
        
        // Create text view
        let textView = NSTextView(frame: .zero, textContainer: textContainer)
        textView.isEditable = false
        textView.isSelectable = false
        
        return textView
    }
    
    private func generatePDFData(
        from textView: NSTextView,
        printInfo: NSPrintInfo,
        progressHandler: ((ExportProgress) -> Void)?,
        totalPages: Int
    ) throws -> Data {
        
        // Create print operation
        let printOperation = NSPrintOperation(view: textView, printInfo: printInfo)
        printOperation.printInfo.jobDisposition = .save
        printOperation.showsPrintPanel = false
        printOperation.showsProgressPanel = false
        
        // Generate PDF data
        let pdfData = NSMutableData()
        let consumer = CGDataConsumer(data: pdfData)!
        
        var mediaBox = CGRect(origin: .zero, size: printInfo.paperSize)
        let pdfContext = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)!
        
        // Begin PDF document
        pdfContext.beginPDFDocument(nil)
        
        let printableRect = CGRect(
            x: printInfo.leftMargin,
            y: printInfo.bottomMargin,
            width: printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin,
            height: printInfo.paperSize.height - printInfo.topMargin - printInfo.bottomMargin
        )
        
        // Render content to PDF
        var currentPage = 0
        var remainingRange = NSRange(location: 0, length: textView.textStorage?.length ?? 0)
        
        while remainingRange.length > 0 {
            currentPage += 1
            
            // Update progress
            progressHandler?(ExportProgress(
                completedPages: currentPage,
                totalPages: max(totalPages, currentPage),
                currentOperation: "Rendering page \(currentPage)..."
            ))
            
            // Begin new page
            pdfContext.beginPDFPage(nil)
            
            // Set up graphics context
            let nsContext = NSGraphicsContext(cgContext: pdfContext, flipped: false)
            NSGraphicsContext.current = nsContext
            
            // Draw content for this page
            let layoutManager = textView.layoutManager!
            let textContainer = textView.textContainer!
            
            let glyphRange = layoutManager.glyphRange(
                forBoundingRect: printableRect,
                in: textContainer
            )
            
            let characterRange = layoutManager.characterRange(
                forGlyphRange: glyphRange,
                actualGlyphRange: nil
            )
            
            if characterRange.length > 0 {
                layoutManager.drawGlyphs(
                    forGlyphRange: glyphRange,
                    at: CGPoint(x: printableRect.minX, y: printableRect.minY)
                )
                
                remainingRange.location += characterRange.length
                remainingRange.length -= characterRange.length
            } else {
                break
            }
            
            // End page
            pdfContext.endPDFPage()
        }
        
        // End PDF document
        pdfContext.endPDFDocument()
        
        return pdfData as Data
    }
    
    private func addMetadata(to pdfDocument: PDFDocument, from metadata: DocumentMetadata) {
        var attributes: [String: Any] = [:]
        
        if let title = metadata.title {
            attributes[PDFDocumentAttribute.titleAttribute] = title
        }
        
        if let author = metadata.author {
            attributes[PDFDocumentAttribute.authorAttribute] = author
        }
        
        if let subject = metadata.subject {
            attributes[PDFDocumentAttribute.subjectAttribute] = subject
        }
        
        attributes[PDFDocumentAttribute.creatorAttribute] = metadata.creator
        attributes[PDFDocumentAttribute.producerAttribute] = metadata.producer
        attributes[PDFDocumentAttribute.creationDateAttribute] = metadata.creationDate
        attributes[PDFDocumentAttribute.modificationDateAttribute] = metadata.modificationDate
        
        // Add custom metadata for translation info
        var keywords: [String] = []
        if let sourceLanguage = metadata.sourceLanguage {
            keywords.append("Source: \(sourceLanguage)")
        }
        if let targetLanguage = metadata.targetLanguage {
            keywords.append("Target: \(targetLanguage)")
        }
        
        if !keywords.isEmpty {
            attributes[PDFDocumentAttribute.keywordsAttribute] = keywords
        }
        
        pdfDocument.documentAttributes = attributes
    }
    
    private func savePDFDocument(_ pdfDocument: PDFDocument, to url: URL) async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let success = pdfDocument.write(to: url)
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: ExportError.fileWriteError(
                        NSError(domain: "PDFExporter", code: -1, userInfo: [
                            NSLocalizedDescriptionKey: "Failed to write PDF document"
                        ])
                    ))
                }
            }
        }
    }
}

// MARK: - Extensions

extension PDFExporter {
    /// Creates a quick PDF export with default options
    public func quickExport(
        _ document: AssembledDocument,
        to url: URL,
        progressHandler: ((ExportProgress) -> Void)? = nil
    ) async throws -> URL {
        let defaultOptions = PDFExportOptions()
        return try await exportToPDF(
            document,
            to: url,
            options: defaultOptions,
            progressHandler: progressHandler
        )
    }
    
    /// Estimates the number of pages that will be generated
    public func estimatePageCount(
        for document: AssembledDocument,
        options: PDFExportOptions
    ) -> Int {
        // Simple estimation based on character count and page size
        let characterCount = document.content.length
        let avgCharactersPerPage = Int(options.paperSize.size.height * options.paperSize.size.width / 10000)
        
        return max(1, (characterCount / avgCharactersPerPage) + 1)
    }
}