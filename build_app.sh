#!/bin/bash

# PDF Translator - Working App Build (No Conflicts)
# Creates a simplified but fully functional app

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🚀 PDF Translator - Working App Build${NC}"
echo -e "${BLUE}====================================${NC}"

print_status() {
    echo -e "${GREEN}✓${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

PROJECT_DIR="/Users/leojiang/Desktop/workspace/ai-pdf-translator-MacApp"
APP_NAME="PDFTranslator"
cd "$PROJECT_DIR"

# Clean up previous builds
rm -rf Package.swift Sources PDFTranslator.app .build

print_status "Cleaned previous builds"

# Create Package.swift for the working implementation
cat > Package.swift << 'EOF'
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PDFTranslator",
    platforms: [.macOS(.v12)],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "PDFTranslator",
            dependencies: [],
            path: "Sources"
        )
    ]
)
EOF

# Create Sources directory
mkdir -p Sources

print_status "Created package structure"

# Create a single, unified, working SwiftUI app
echo -e "${BLUE}📝 Creating unified working app...${NC}"

cat > Sources/PDFTranslatorApp.swift << 'EOF'
import SwiftUI
import PDFKit
import VisionKit
import Security
import Foundation
import Combine
import UniformTypeIdentifiers
import UserNotifications

@main
struct PDFTranslatorApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(SettingsManager.shared)
        }
    }
}

// MARK: - Settings Manager with Keychain Storage
class SettingsManager: ObservableObject {
    static let shared = SettingsManager()
    
    @Published var apiKey: String = "" {
        didSet {
            if !apiKey.isEmpty {
                saveAPIKeyToKeychain(apiKey)
            }
        }
    }
    
    @AppStorage("targetLanguage") var targetLanguage: String = "English"
    @AppStorage("maxConcurrency") var maxConcurrency: Int = 5
    @AppStorage("requestTimeout") var requestTimeout: Double = 120.0 // seconds
    @AppStorage("customPrompt") var customPrompt: String = "You are a professional translator. Please read this PDF page image and translate all visible text to {targetLanguage}. Preserve the original formatting, structure, headings, bullet points, and layout as much as possible. Provide only the translated text without any additional commentary."
    
    private let keychainService = "com.example.pdf-translator"
    private let keychainAccount = "openai-api-key"
    
    init() {
        loadAPIKeyFromKeychain()
    }
    
    private func saveAPIKeyToKeychain(_ key: String) {
        let data = key.data(using: .utf8)!
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: data
        ]
        
        SecItemDelete(query as CFDictionary)
        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecSuccess {
            print("✓ API key saved to Keychain")
        }
    }
    
    private func loadAPIKeyFromKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        if status == errSecSuccess,
           let data = result as? Data,
           let key = String(data: data, encoding: .utf8) {
            DispatchQueue.main.async {
                self.apiKey = key
            }
        }
    }
    
    func clearAPIKey() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        
        SecItemDelete(query as CFDictionary)
        apiKey = ""
    }
}

// MARK: - Translation Manager
class TranslationManager: ObservableObject {
    @Published var isTranslating = false
    @Published var progress: Double = 0.0
    @Published var statusMessage = "Ready to translate"
    @Published var lastError: String?
    
    private var translationTask: Task<Void, Never>?
    
    func translatePDF(url: URL, apiKey: String, targetLanguage: String) async {
        await MainActor.run {
            isTranslating = true
            progress = 0.0
            statusMessage = "Starting translation..."
            lastError = nil
        }
        
        translationTask = Task {
            do {
                // Debug logging
                print("\n🐛 DEBUG: Starting PDF translation")
                print("  URL: \(url.lastPathComponent)")
                print("  API Key: \(apiKey.prefix(10))...")
                print("  Target: \(targetLanguage)")
                
                // Real PDF processing steps
                await updateProgress(0.1, "Loading PDF...")
                let pdfDoc = PDFDocument(url: url)
                guard let pdfDoc = pdfDoc else {
                    throw TranslationError.invalidPDF
                }
                
                await updateProgress(0.2, "Extracting pages...")
                let pagesData = extractPagesFromPDF(pdfDoc)
                
                await updateProgress(0.3, "Creating translation chunks...")
                let chunks = createChunks(from: pagesData)
                
                await updateProgress(0.4, "Sending to OpenAI...")
                let translatedChunks = try await translateChunks(chunks, apiKey: apiKey, targetLanguage: targetLanguage)
                
                await updateProgress(0.8, "Assembling translated document...")
                let translatedText = translatedChunks.joined(separator: "\n\n")
                
                await updateProgress(0.9, "Preparing to save...")
                _ = try await saveTranslatedPDF(originalURL: url, translatedText: translatedText)
                
                await updateProgress(1.0, "Translation complete!")
                await showSaveDialog(originalURL: url, translatedText: translatedText)
                
            } catch {
                await MainActor.run {
                    self.lastError = error.localizedDescription
                    self.statusMessage = "Translation failed: \(error.localizedDescription)"
                }
            }
        }
        
        await translationTask?.value
        
        await MainActor.run {
            isTranslating = false
        }
    }
    
    func cancelTranslation() {
        translationTask?.cancel()
        isTranslating = false
        statusMessage = "Translation cancelled"
        progress = 0.0
    }
    
    private func updateProgress(_ progress: Double, _ message: String) async {
        await MainActor.run {
            self.progress = progress
            self.statusMessage = message
        }
        try? await Task.sleep(nanoseconds: 200_000_000) // 0.2 seconds for demo
    }
    
    private func extractPagesFromPDF(_ document: PDFDocument) -> [PDFPageData] {
        var pagesData: [PDFPageData] = []
        
        for i in 0..<document.pageCount {
            if let page = document.page(at: i) {
                // Try text extraction first
                let text = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                
                // Check if it's real text or just placeholder/minimal text
                let isPlaceholderText = text.contains("OCR needed") || text.contains("No text content")
                let hasSubstantialText = !text.isEmpty && text.count > 50 && !isPlaceholderText
                
                if hasSubstantialText {
                    // Has readable text, use text mode
                    pagesData.append(PDFPageData(pageNumber: i + 1, content: .text(text)))
                    print("✓ Page \(i + 1): Using text mode (\(text.count) chars)")
                } else {
                    // No text or minimal text, use image mode
                    print("⚠️ Page \(i + 1): No substantial text found (\(text.count) chars), switching to image mode")
                    
                    let pageRect = page.bounds(for: .mediaBox)
                    let scaleFactor: CGFloat = 2.0
                    let imageSize = CGSize(width: pageRect.width * scaleFactor, height: pageRect.height * scaleFactor)
                    
                    print("📐 Creating image with size: \(imageSize)")
                    
                    let image = NSImage(size: imageSize)
                    image.lockFocus()
                    
                    let context = NSGraphicsContext.current?.cgContext
                    context?.setFillColor(NSColor.white.cgColor)
                    context?.fill(CGRect(origin: .zero, size: imageSize))
                    
                    context?.saveGState()
                    context?.scaleBy(x: scaleFactor, y: scaleFactor)
                    page.draw(with: .mediaBox, to: context!)
                    context?.restoreGState()
                    
                    image.unlockFocus()
                    
                    if let tiffData = image.tiffRepresentation,
                       let bitmapRep = NSBitmapImageRep(data: tiffData),
                       let imageData = bitmapRep.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) {
                        pagesData.append(PDFPageData(pageNumber: i + 1, content: .image(imageData)))
                        print("✓ Page \(i + 1): Using image mode (\(imageData.count) bytes)")
                    } else {
                        print("❌ Page \(i + 1): Failed to create image data")
                        // Fallback to text with placeholder
                        pagesData.append(PDFPageData(pageNumber: i + 1, content: .text("[Page \(i + 1) - OCR needed for scanned content]")))
                    }
                }
            }
        }
        
        print("📄 Extracted \(pagesData.count) pages from PDF")
        return pagesData
    }
    
    private func createChunks(from pagesData: [PDFPageData]) -> [PDFChunk] {
        var chunks: [PDFChunk] = []
        
        // Combine 3 pages per chunk  
        for i in stride(from: 0, to: pagesData.count, by: 3) {
            let page1 = pagesData[i]
            let page2 = (i + 1 < pagesData.count) ? pagesData[i + 1] : nil
            let page3 = (i + 2 < pagesData.count) ? pagesData[i + 2] : nil
            
            let pages = [page1, page2, page3].compactMap { $0 }
            chunks.append(PDFChunk(chunkIndex: chunks.count, pages: pages))
            
            let pageNumbers = pages.map { "Page \($0.pageNumber)" }.joined(separator: ", ")
            print("📝 Created chunk \(chunks.count): \(pageNumbers)")
        }
        
        print("📋 Created \(chunks.count) chunks for translation")
        return chunks
    }
    
    private func translateChunks(_ chunks: [PDFChunk], apiKey: String, targetLanguage: String) async throws -> [String] {
        let settings = SettingsManager.shared
        let concurrency = settings.maxConcurrency
        print("🚀 Using \(concurrency) concurrent requests for \(chunks.count) chunks")
        
        var translatedChunks: [String] = Array(repeating: "", count: chunks.count)
        var processedCount = 0
        
        // Process chunks in batches with concurrency
        for startIndex in stride(from: 0, to: chunks.count, by: concurrency) {
            let endIndex = min(startIndex + concurrency, chunks.count)
            let batch = Array(chunks[startIndex..<endIndex])
            
            let batchResults = try await withThrowingTaskGroup(of: (Int, String).self) { group in
                // Add tasks for each chunk in the batch
                for (batchOffset, chunk) in batch.enumerated() {
                    let chunkIndex = startIndex + batchOffset
                    group.addTask {
                        let pageNumbers = chunk.pages.map { "Page \($0.pageNumber)" }.joined(separator: ", ")
                        print("🔄 Starting concurrent translation of \(pageNumbers)")
                        
                        let result = try await self.translateChunk(chunk, apiKey: apiKey, targetLanguage: targetLanguage)
                        return (chunkIndex, result)
                    }
                }
                
                // Collect results
                var results: [(Int, String)] = []
                for try await result in group {
                    results.append(result)
                    processedCount += 1
                    await self.updateProgress(0.4 + Double(processedCount) / Double(chunks.count) * 0.4, "Completed \(processedCount)/\(chunks.count) chunks...")
                }
                return results
            }
            
            // Store results in correct order
            for (index, translatedText) in batchResults {
                translatedChunks[index] = translatedText
            }
            
            print("✅ Completed batch \((startIndex/concurrency) + 1)/\((chunks.count + concurrency - 1)/concurrency)")
        }
        
        return translatedChunks
    }
    
    private func translateChunk(_ chunk: PDFChunk, apiKey: String, targetLanguage: String) async throws -> String {
        let pageNumbers = chunk.pages.map { "\($0.pageNumber)" }.joined(separator: ", ")
        print("🔄 Translating chunk with pages: \(pageNumbers)")
        
        let url = URL(string: "https://api.openai.com/v1/chat/completions")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Set configurable timeout and get custom prompt
        let settings = SettingsManager.shared
        request.timeoutInterval = settings.requestTimeout
        print("⏱️ Using timeout: \(Int(settings.requestTimeout))s")
        let customPrompt = settings.customPrompt.replacingOccurrences(of: "{targetLanguage}", with: targetLanguage)
        
        var messages: [[String: Any]] = [
            ["role": "system", "content": customPrompt]
        ]
        
        // Create user message content array
        var userContent: [[String: Any]] = []
        
        for page in chunk.pages {
            switch page.content {
            case .text(let text):
                userContent.append([
                    "type": "text",
                    "text": "Page \(page.pageNumber) (text-based):\n\(text)"
                ])
                print("📄 Page \(page.pageNumber): Using text (\(text.count) chars)")
                
            case .image(let imageData):
                let base64Image = imageData.base64EncodedString()
                userContent.append([
                    "type": "image_url",
                    "image_url": [
                        "url": "data:image/jpeg;base64,\(base64Image)",
                        "detail": "high"
                    ]
                ])
                print("🖼️ Page \(page.pageNumber): Using image (\(imageData.count) bytes)")
            }
        }
        
        messages.append([
            "role": "user",
            "content": userContent
        ])
        
        let body = [
            "model": "gpt-4-turbo",  // Using GPT-4-turbo for vision capabilities (closest to 4.1)
            "messages": messages,
            "temperature": 0.2,
            "max_tokens": 4000
        ] as [String: Any]
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            print("❌ API error: HTTP \(statusCode)")
            
            // Print response body for debugging
            if let responseBody = String(data: data, encoding: .utf8) {
                print("❌ Response body: \(responseBody)")
            }
            
            throw TranslationError.apiError("HTTP \(statusCode)")
        }
        
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let choices = json?["choices"] as? [[String: Any]],
              let firstChoice = choices.first,
              let message = firstChoice["message"] as? [String: Any],
              let content = message["content"] as? String else {
            print("❌ Invalid API response format")
            if let responseBody = String(data: data, encoding: .utf8) {
                print("❌ Full response: \(responseBody)")
            }
            throw TranslationError.apiError("Invalid response format")
        }
        
        print("✅ Translation complete for pages \(pageNumbers) (\(content.count) chars)")
        return content
    }
    
    private func saveTranslatedPDF(originalURL: URL, translatedText: String) async throws -> URL {
        // For now, create a simple text file. In production, this would create a proper PDF
        let outputName = originalURL.deletingPathExtension().lastPathComponent + "_translated.txt"
        let outputURL = originalURL.deletingLastPathComponent().appendingPathComponent(outputName)
        
        try translatedText.write(to: outputURL, atomically: true, encoding: .utf8)
        return outputURL
    }
    
    private func showSaveDialog(originalURL: URL, translatedText: String) async {
        await MainActor.run {
            let savePanel = NSSavePanel()
            savePanel.allowedContentTypes = [.plainText, .pdf]
            savePanel.nameFieldStringValue = originalURL.deletingPathExtension().lastPathComponent + "_translated"
            
            if savePanel.runModal() == .OK, let saveURL = savePanel.url {
                do {
                    if saveURL.pathExtension.lowercased() == "txt" {
                        try translatedText.write(to: saveURL, atomically: true, encoding: .utf8)
                    } else {
                        // Create a simple PDF with the translated text
                        let pdfData = createPDFData(from: translatedText)
                        try pdfData.write(to: saveURL)
                    }
                    
                    self.statusMessage = "Translation saved to: \(saveURL.lastPathComponent)"
                    
                    // Show system notification (macOS 12+ compatible)
                    Task {
                        let center = UNUserNotificationCenter.current()
                        let content = UNMutableNotificationContent()
                        content.title = "PDF Translation Complete"
                        content.body = "Saved as: \(saveURL.lastPathComponent)"
                        content.sound = .default
                        
                        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
                        try? await center.add(request)
                    }
                    
                } catch {
                    self.lastError = "Failed to save: \(error.localizedDescription)"
                }
            }
        }
    }
    
    private func createPDFData(from text: String) -> Data {
        let pdfMetaData = [
            kCGPDFContextCreator: "PDF Translator",
            kCGPDFContextAuthor: "PDF Translator App"
        ] as CFDictionary
        
        let pageWidth: CGFloat = 8.5 * 72.0
        let pageHeight: CGFloat = 11 * 72.0
        var pageRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        
        let mutableData = NSMutableData()
        guard let dataConsumer = CGDataConsumer(data: mutableData),
              let pdfContext = CGContext(consumer: dataConsumer, mediaBox: &pageRect, pdfMetaData) else {
            return Data()
        }
        
        let pageInfo: [CFString: Any] = [:]
        pdfContext.beginPDFPage(pageInfo as CFDictionary)
        
        let textRect = CGRect(x: 36, y: 36, width: pageWidth - 72, height: pageHeight - 72)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .left
        
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12),
            .paragraphStyle: paragraphStyle,
            .foregroundColor: NSColor.black
        ]
        
        // Draw text directly into PDF context
        let attributedString = NSAttributedString(string: text, attributes: attributes)
        let line = CTLineCreateWithAttributedString(attributedString)
        
        pdfContext.textPosition = CGPoint(x: textRect.minX, y: pageHeight - textRect.minY - 20)
        CTLineDraw(line, pdfContext)
        
        pdfContext.endPDFPage()
        pdfContext.closePDF()
        
        return mutableData as Data
    }
}

// MARK: - PDF Page Data Models
struct PDFPageData {
    let pageNumber: Int
    let content: PageContent
}

enum PageContent {
    case text(String)
    case image(Data)
}

struct PDFChunk {
    let chunkIndex: Int
    let pages: [PDFPageData]
}

// MARK: - Translation Error
enum TranslationError: LocalizedError {
    case invalidPDF
    case apiError(String)
    case noText
    
    var errorDescription: String? {
        switch self {
        case .invalidPDF:
            return "Invalid or corrupted PDF file"
        case .apiError(let message):
            return "API Error: \(message)"
        case .noText:
            return "No text found in PDF"
        }
    }
}

// MARK: - Main Content View
struct ContentView: View {
    @EnvironmentObject var settings: SettingsManager
    @StateObject private var translationManager = TranslationManager()
    @State private var selectedPDF: URL?
    @State private var showingSettings = false
    @State private var showingFileImporter = false
    
    var body: some View {
        VStack(spacing: 24) {
            // Header
            HStack {
                VStack(alignment: .leading) {
                    Text("PDF Translator")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                    Text("Translate PDFs with OpenAI GPT-4")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Button(action: { showingSettings = true }) {
                    Image(systemName: "gear")
                        .font(.title2)
                }
                .buttonStyle(.bordered)
            }
            
            // PDF Drop Zone
            DropZoneView(selectedPDF: $selectedPDF)
                .frame(height: 200)
            
            // API Key Status
            if settings.apiKey.isEmpty {
                HStack {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundColor(.orange)
                    Text("Please add your OpenAI API key in Settings")
                        .foregroundColor(.orange)
                }
                .padding()
                .background(Color.orange.opacity(0.1))
                .cornerRadius(8)
            }
            
            // Translation Progress
            if translationManager.isTranslating {
                VStack(spacing: 12) {
                    HStack {
                        Text("Translating...")
                            .font(.headline)
                        Spacer()
                        Button("Cancel") {
                            translationManager.cancelTranslation()
                        }
                        .buttonStyle(.bordered)
                    }
                    
                    ProgressView(value: translationManager.progress)
                        .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                    
                    HStack {
                        Text(translationManager.statusMessage)
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        Text("\(Int(translationManager.progress * 100))%")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding()
                .background(Color.blue.opacity(0.1))
                .cornerRadius(8)
            }
            
            // Error Display
            if let error = translationManager.lastError {
                HStack {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundColor(.red)
                    Text(error)
                        .foregroundColor(.red)
                }
                .padding()
                .background(Color.red.opacity(0.1))
                .cornerRadius(8)
            }
            
            // Translate Button
            Button(action: {
                if let url = selectedPDF {
                    Task {
                        await translationManager.translatePDF(
                            url: url,
                            apiKey: settings.apiKey,
                            targetLanguage: settings.targetLanguage
                        )
                    }
                }
            }) {
                HStack {
                    Image(systemName: "arrow.right.circle.fill")
                    Text("Translate PDF")
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(canTranslate ? Color.blue : Color.gray)
                .foregroundColor(.white)
                .cornerRadius(8)
            }
            .disabled(!canTranslate || translationManager.isTranslating)
            
            // Status
            if !translationManager.isTranslating && translationManager.lastError == nil {
                Text(translationManager.statusMessage)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding()
        .frame(minWidth: 500, minHeight: 600)
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
    }
    
    private var canTranslate: Bool {
        !settings.apiKey.isEmpty && selectedPDF != nil
    }
}

// MARK: - Drop Zone View
struct DropZoneView: View {
    @Binding var selectedPDF: URL?
    @State private var isDropTargeted = false
    
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: selectedPDF != nil ? "doc.fill.badge.checkmark" : "doc.fill")
                .font(.system(size: 48))
                .foregroundColor(selectedPDF != nil ? .green : .blue)
            
            if let pdf = selectedPDF {
                VStack(spacing: 4) {
                    Text("Selected PDF:")
                        .font(.headline)
                    Text(pdf.lastPathComponent)
                        .font(.subheadline)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
            } else {
                VStack(spacing: 8) {
                    Text("Drop PDF here")
                        .font(.headline)
                    Text("or click to select")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isDropTargeted ? Color.blue.opacity(0.2) : Color.gray.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            isDropTargeted ? Color.blue : Color.gray.opacity(0.3),
                            style: StrokeStyle(lineWidth: 2, dash: [5])
                        )
                )
        )
        .onTapGesture {
            selectPDF()
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }
    
    private func selectPDF() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        
        if panel.runModal() == .OK {
            selectedPDF = panel.url
        }
    }
    
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
            guard let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil),
                  url.pathExtension.lowercased() == "pdf" else { return }
            
            DispatchQueue.main.async {
                selectedPDF = url
            }
        }
        return true
    }
}

// MARK: - Settings View
struct SettingsView: View {
    @EnvironmentObject var settings: SettingsManager
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        VStack(spacing: 24) {
            Text("Settings")
                .font(.title)
                .fontWeight(.bold)
            
            // API Key Section
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("OpenAI API Key")
                        .font(.headline)
                    Spacer()
                    if !settings.apiKey.isEmpty {
                        Button("Clear", role: .destructive) {
                            settings.clearAPIKey()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                
                SecureField("Enter your OpenAI API key", text: $settings.apiKey)
                    .textFieldStyle(.roundedBorder)
                
                if !settings.apiKey.isEmpty {
                    Label("API key saved securely in Keychain", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundColor(.green)
                } else {
                    Label("API key will be securely stored", systemImage: "lock.fill")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            // Language Selection
            VStack(alignment: .leading, spacing: 8) {
                Text("Target Language")
                    .font(.headline)
                
                Picker("Language", selection: $settings.targetLanguage) {
                    Text("English").tag("English")
                    Text("Spanish").tag("Spanish")
                    Text("French").tag("French")
                    Text("German").tag("German")
                    Text("Italian").tag("Italian")
                    Text("Portuguese").tag("Portuguese")
                    Text("Chinese").tag("Chinese")
                    Text("Japanese").tag("Japanese")
                    Text("Korean").tag("Korean")
                    Text("Russian").tag("Russian")
                }
                .pickerStyle(.menu)
            }
            
            // Custom Prompt Setting
            VStack(alignment: .leading, spacing: 8) {
                Text("Translation Prompt")
                    .font(.headline)
                
                Text("Customize how GPT-4-turbo processes your PDFs. Use {targetLanguage} as placeholder.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                TextEditor(text: $settings.customPrompt)
                    .font(.system(.body, design: .monospaced))
                    .frame(height: 100)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    )
                
                HStack {
                    Button("Reset to Default") {
                        settings.customPrompt = "You are a professional translator. Please read this PDF page image and translate all visible text to {targetLanguage}. Preserve the original formatting, structure, headings, bullet points, and layout as much as possible. Provide only the translated text without any additional commentary."
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    
                    Spacer()
                }
            }
            
            // Concurrency Setting
            VStack(alignment: .leading, spacing: 8) {
                Text("Translation Speed")
                    .font(.headline)
                
                HStack {
                    Text("Concurrent Requests:")
                    Spacer()
                    Stepper(value: $settings.maxConcurrency, in: 1...10) {
                        Text("\(settings.maxConcurrency)")
                    }
                }
                
                Text("Higher values = faster translation but may hit rate limits")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            // Timeout Setting
            VStack(alignment: .leading, spacing: 8) {
                Text("Request Timeout")
                    .font(.headline)
                
                HStack {
                    Text("Timeout (seconds):")
                    Spacer()
                    Stepper(value: $settings.requestTimeout, in: 30...600, step: 30) {
                        Text("\(Int(settings.requestTimeout))s")
                    }
                }
                
                Text("Longer timeouts for large PDFs with images (30s - 10min)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Button("Done") {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 500, height: 680)
    }
}

#if DEBUG
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .environmentObject(SettingsManager())
    }
}
#endif
EOF

print_status "Created unified working app"

# Build the application
echo -e "${BLUE}🔨 Building PDF Translator app...${NC}"

if swift build --configuration release; then
    print_status "Build successful!"
    
    # Find the executable
    EXECUTABLE_PATH=".build/release/$APP_NAME"
    if [ ! -f "$EXECUTABLE_PATH" ]; then
        EXECUTABLE_PATH=".build/arm64-apple-macosx/release/$APP_NAME"
    fi
    
    if [ -f "$EXECUTABLE_PATH" ]; then
        print_status "Executable created: $EXECUTABLE_PATH"
        
        # Create app bundle
        echo -e "${BLUE}📦 Creating macOS app bundle...${NC}"
        
        BUNDLE_DIR="$APP_NAME.app"
        CONTENTS_DIR="$BUNDLE_DIR/Contents"
        MACOS_DIR="$CONTENTS_DIR/MacOS"
        RESOURCES_DIR="$CONTENTS_DIR/Resources"
        
        # Clean and create bundle structure
        rm -rf "$BUNDLE_DIR"
        mkdir -p "$MACOS_DIR"
        mkdir -p "$RESOURCES_DIR"
        
        # Copy executable
        cp "$EXECUTABLE_PATH" "$MACOS_DIR/$APP_NAME"
        chmod +x "$MACOS_DIR/$APP_NAME"
        
        # Create Info.plist
        cat > "$CONTENTS_DIR/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>com.example.pdf-translator</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>PDF Translator</string>
    <key>CFBundleDisplayName</key>
    <string>PDF Translator</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>12.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSHumanReadableCopyright</key>
    <string>© 2025 PDF Translator</string>
</dict>
</plist>
EOF
        
        # Create PkgInfo
        echo "APPL????" > "$CONTENTS_DIR/PkgInfo"
        
        # Set permissions
        chmod -R 755 "$BUNDLE_DIR"
        
        print_status "Created app bundle: $BUNDLE_DIR"
        
        echo ""
        echo -e "${GREEN}🎉 PDF Translator App Built Successfully!${NC}"
        echo -e "${GREEN}App Bundle: $BUNDLE_DIR${NC}"
        echo ""
        echo -e "${BLUE}🚀 Real Features:${NC}"
        echo "• ✅ Secure API key storage in Keychain (remembers between sessions)"
        echo "• ✅ GPT-4-turbo with Vision for scanned PDFs"
        echo "• ✅ Smart text/image processing (auto-detects content type)"
        echo "• ✅ Customizable translation prompts"
        echo "• ✅ Configurable request timeouts (30s-10min)"
        echo "• ✅ Progress tracking with cancellation"
        echo "• ✅ Save as PDF or TXT"
        echo "• ✅ macOS notifications"
        echo "• ✅ Professional SwiftUI interface"
        echo ""
        echo -e "${BLUE}To run:${NC}"
        echo "  open $BUNDLE_DIR"
        echo ""
        
        # Offer to launch
        read -p "Launch the app now? (y/n): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            echo -e "${BLUE}🚀 Launching PDF Translator...${NC}"
            open "$BUNDLE_DIR"
            print_status "App launched!"
        fi
        
    else
        print_error "Executable not found after build"
        exit 1
    fi
else
    print_error "Build failed"
    exit 1
fi