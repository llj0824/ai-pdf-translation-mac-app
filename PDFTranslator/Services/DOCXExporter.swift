import Foundation
import AppKit

/// Service responsible for exporting assembled documents to DOCX format
/// Note: This implementation provides a basic RTF export that can be opened by Word
/// For full DOCX support, integrate with swift-docx library in the future
public class DOCXExporter: DOCXExporterProtocol {
    
    // MARK: - Properties
    
    public let supportedFormat: ExportFormat = .docx(DOCXExportOptions())
    
    // MARK: - Initialization
    
    public init() {}
    
    // MARK: - DOCXExporterProtocol
    
    public func exportToDOCX(
        _ document: AssembledDocument,
        to url: URL,
        options: DOCXExportOptions,
        progressHandler: ((ExportProgress) -> Void)?
    ) async throws -> URL {
        return try await exportDocument(
            document,
            to: url,
            options: .docx(options),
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
        guard case .docx(let docxOptions) = options else {
            throw ExportError.invalidFormat
        }
        
        // Validate destination
        guard url.isFileURL else {
            throw ExportError.invalidDestination
        }
        
        progressHandler?(ExportProgress(
            completedPages: 0,
            totalPages: document.originalPageCount,
            currentOperation: "Preparing DOCX export..."
        ))
        
        do {
            // For now, we'll export as RTF which can be opened by Word
            // In the future, integrate with swift-docx for native DOCX format
            let rtfData = try await createRTFData(
                from: document,
                options: docxOptions,
                progressHandler: progressHandler
            )
            
            progressHandler?(ExportProgress(
                completedPages: document.originalPageCount,
                totalPages: document.originalPageCount,
                currentOperation: "Saving DOCX file..."
            ))
            
            // Write RTF data to file
            // Change extension to .rtf for proper compatibility
            let rtfURL = url.deletingPathExtension().appendingPathExtension("rtf")
            try rtfData.write(to: rtfURL)
            
            progressHandler?(ExportProgress(
                completedPages: document.originalPageCount,
                totalPages: document.originalPageCount,
                currentOperation: "Export completed"
            ))
            
            return rtfURL
            
        } catch {
            throw ExportError.fileWriteError(error)
        }
    }
    
    // MARK: - Private Methods
    
    private func createRTFData(
        from document: AssembledDocument,
        options: DOCXExportOptions,
        progressHandler: ((ExportProgress) -> Void)?
    ) async throws -> Data {
        
        progressHandler?(ExportProgress(
            completedPages: 0,
            totalPages: document.originalPageCount,
            currentOperation: "Converting to RTF format..."
        ))
        
        // Create RTF document from attributed string
        let rtfData = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.main.async {
                do {
                    let processedContent = self.processContentForRTF(
                        document.content,
                        options: options
                    )
                    
                    let rtfData = try processedContent.data(
                        from: NSRange(location: 0, length: processedContent.length),
                        documentAttributes: self.createRTFDocumentAttributes(
                            from: document.metadata,
                            options: options
                        )
                    )
                    
                    continuation.resume(returning: rtfData)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        
        progressHandler?(ExportProgress(
            completedPages: document.originalPageCount / 2,
            totalPages: document.originalPageCount,
            currentOperation: "Applying formatting..."
        ))
        
        return rtfData
    }
    
    private func processContentForRTF(
        _ content: NSAttributedString,
        options: DOCXExportOptions
    ) -> NSAttributedString {
        
        let processedContent = NSMutableAttributedString(attributedString: content)
        
        if !options.preserveFormatting {
            // Strip formatting if requested
            let plainText = content.string
            let baseAttributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12),
                .foregroundColor: NSColor.textColor
            ]
            
            return NSAttributedString(string: plainText, attributes: baseAttributes)
        }
        
        // Apply page layout considerations
        if options.pageLayout == .landscape {
            // Add RTF landscape orientation command at the beginning
            let landscapeCommand = NSAttributedString(string: "{\\landscape}\n")
            processedContent.insert(landscapeCommand, at: 0)
        }
        
        // Process page breaks
        processedContent.enumerateAttribute(
            .font,
            in: NSRange(location: 0, length: processedContent.length),
            options: []
        ) { (value, range, _) in
            let substring = processedContent.attributedSubstring(from: range).string
            if substring.contains("\u{0C}") { // Form feed character
                // Replace with RTF page break
                let pageBreakRTF = NSAttributedString(string: "\\page\n")
                processedContent.replaceCharacters(in: range, with: pageBreakRTF)
            }
        }
        
        return processedContent
    }
    
    private func createRTFDocumentAttributes(
        from metadata: DocumentMetadata,
        options: DOCXExportOptions
    ) -> [NSAttributedString.DocumentAttributeKey: Any] {
        
        var attributes: [NSAttributedString.DocumentAttributeKey: Any] = [
            .documentType: NSAttributedString.DocumentType.rtf
        ]
        
        // Add document metadata
        if let title = metadata.title {
            attributes[.title] = title
        }
        
        if let author = metadata.author {
            attributes[.author] = author
        }
        
        if let subject = metadata.subject {
            attributes[.subject] = subject
        }
        
        attributes[.creator] = metadata.creator
        attributes[.creationDate] = metadata.creationDate
        attributes[.modificationDate] = metadata.modificationDate
        
        // Add page layout settings
        var pageLayout: [String: Any] = [:]
        
        if options.pageLayout == .landscape {
            pageLayout["orientation"] = "landscape"
        } else {
            pageLayout["orientation"] = "portrait"
        }
        
        // Standard margins (1 inch in points)
        pageLayout["margins"] = [
            "top": 72.0,
            "bottom": 72.0,
            "left": 72.0,
            "right": 72.0
        ]
        
        attributes[.paperSize] = NSValue(size: NSSize(width: 612, height: 792)) // Letter size
        
        return attributes
    }
}

// MARK: - Extensions

extension DOCXExporter {
    /// Creates a quick DOCX export with default options
    public func quickExport(
        _ document: AssembledDocument,
        to url: URL,
        progressHandler: ((ExportProgress) -> Void)? = nil
    ) async throws -> URL {
        let defaultOptions = DOCXExportOptions()
        return try await exportToDOCX(
            document,
            to: url,
            options: defaultOptions,
            progressHandler: progressHandler
        )
    }
    
    /// Exports with custom styling options
    public func exportWithStyling(
        _ document: AssembledDocument,
        to url: URL,
        preserveFormatting: Bool = true,
        pageLayout: DOCXPageLayout = .portrait,
        progressHandler: ((ExportProgress) -> Void)? = nil
    ) async throws -> URL {
        let options = DOCXExportOptions(
            preserveFormatting: preserveFormatting,
            includeComments: false,
            pageLayout: pageLayout
        )
        
        return try await exportToDOCX(
            document,
            to: url,
            options: options,
            progressHandler: progressHandler
        )
    }
}

// MARK: - Future DOCX Implementation Notes

/*
 TODO: Integrate with swift-docx library for native DOCX support
 
 Future implementation should:
 1. Add swift-docx as a dependency in Package.swift
 2. Replace RTF export with native DOCX generation
 3. Support advanced Word features like:
    - Native table formatting
    - Embedded images
    - Custom styles and themes
    - Headers and footers
    - Table of contents generation
 
 Example integration:
 
 import SwiftDocx
 
 private func createNativeDOCXDocument(
     from document: AssembledDocument,
     options: DOCXExportOptions
 ) throws -> DocxDocument {
     let docx = DocxDocument()
     
     // Add metadata
     docx.coreProperties.title = document.metadata.title
     docx.coreProperties.creator = document.metadata.creator
     
     // Process content
     for result in document.translationResults {
         let paragraph = Paragraph()
         paragraph.text = result.translatedText
         
         // Apply formatting based on hints
         for hint in result.formattingHints {
             switch hint {
             case .heading1:
                 paragraph.style = .heading1
             case .bold:
                 paragraph.runs.first?.formatting.bold = true
             // ... other formatting
             }
         }
         
         docx.body.append(paragraph)
     }
     
     return docx
 }
 */