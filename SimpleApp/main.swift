import SwiftUI
import PDFKit
import VisionKit

@main
struct PDFTranslatorApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @State private var selectedPDF: URL?
    @State private var apiKey: String = ""
    @State private var targetLanguage: String = "English"
    @State private var isTranslating: Bool = false
    @State private var translationProgress: Double = 0.0
    @State private var statusMessage: String = "Ready to translate PDF"
    
    var body: some View {
        VStack(spacing: 20) {
            Text("PDF Translator")
                .font(.largeTitle)
                .fontWeight(.bold)
            
            // API Key Input
            VStack(alignment: .leading, spacing: 8) {
                Text("OpenAI API Key:")
                    .font(.headline)
                SecureField("Enter your API key", text: $apiKey)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
            }
            
            // Language Selection
            VStack(alignment: .leading, spacing: 8) {
                Text("Target Language:")
                    .font(.headline)
                Picker("Language", selection: $targetLanguage) {
                    Text("English").tag("English")
                    Text("Spanish").tag("Spanish")
                    Text("French").tag("French")
                    Text("German").tag("German")
                    Text("Chinese").tag("Chinese")
                    Text("Japanese").tag("Japanese")
                }
                .pickerStyle(MenuPickerStyle())
            }
            
            // PDF Drop Zone
            VStack {
                if let pdf = selectedPDF {
                    Text("Selected: \(pdf.lastPathComponent)")
                        .foregroundColor(.blue)
                } else {
                    Text("Drop PDF file here or click to select")
                        .foregroundColor(.secondary)
                }
            }
            .frame(height: 100)
            .frame(maxWidth: .infinity)
            .background(Color.gray.opacity(0.1))
            .cornerRadius(8)
            .onTapGesture {
                selectPDF()
            }
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                handleDrop(providers: providers)
            }
            
            // Progress Bar
            if isTranslating {
                VStack {
                    ProgressView(value: translationProgress)
                        .progressViewStyle(LinearProgressViewStyle())
                    Text("\(Int(translationProgress * 100))% - \(statusMessage)")
                        .font(.caption)
                }
            }
            
            // Translate Button
            Button(action: {
                startTranslation()
            }) {
                Text(isTranslating ? "Translating..." : "Translate PDF")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(canTranslate ? Color.blue : Color.gray)
                    .foregroundColor(.white)
                    .cornerRadius(8)
            }
            .disabled(!canTranslate || isTranslating)
            
            // Status
            Text(statusMessage)
                .font(.caption)
                .foregroundColor(.secondary)
            
            Spacer()
        }
        .padding()
        .frame(minWidth: 400, minHeight: 500)
    }
    
    private var canTranslate: Bool {
        !apiKey.isEmpty && selectedPDF != nil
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
        
        provider.loadItem(forTypeIdentifier: "public.file-url", options: nil) { item, error in
            guard let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil),
                  url.pathExtension.lowercased() == "pdf" else { return }
            
            DispatchQueue.main.async {
                selectedPDF = url
            }
        }
        return true
    }
    
    private func startTranslation() {
        guard let pdfURL = selectedPDF else { return }
        
        isTranslating = true
        translationProgress = 0.0
        statusMessage = "Loading PDF..."
        
        Task {
            await simulateTranslation(pdfURL: pdfURL)
        }
    }
    
    private func simulateTranslation(pdfURL: URL) async {
        // This is a simulation - in the real app, this would:
        // 1. Load the PDF
        // 2. Extract text from pages
        // 3. Chunk the text
        // 4. Send to OpenAI API
        // 5. Reassemble and save
        
        for i in 1...10 {
            await MainActor.run {
                translationProgress = Double(i) / 10.0
                statusMessage = "Processing page \(i)..."
            }
            try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
        }
        
        await MainActor.run {
            isTranslating = false
            statusMessage = "Translation completed! (This is a demo - real implementation would save the translated PDF)"
        }
    }
}

#Preview {
    ContentView()
}
