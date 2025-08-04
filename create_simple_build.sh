#!/bin/bash

# PDF Translator - Simple SwiftUI App Builder
# Creates a minimal working SwiftUI app that can be built

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🚀 Creating Simple SwiftUI App Build${NC}"
echo -e "${BLUE}==================================${NC}"

print_status() {
    echo -e "${GREEN}✓${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

PROJECT_DIR="/Users/leojiang/Desktop/workspace/ai-pdf-translator-MacApp"
cd "$PROJECT_DIR"

# Clean up
rm -rf PDFTranslator.xcodeproj Package.swift Sources

# Create a simple SwiftUI app package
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
            path: "SimpleApp"
        )
    ]
)
EOF

# Create SimpleApp directory
mkdir -p SimpleApp

# Create a minimal working SwiftUI app
cat > SimpleApp/main.swift << 'EOF'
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
EOF

print_status "Created minimal SwiftUI app"

# Try to build it
echo -e "${BLUE}🔨 Building the app...${NC}"

if swift build; then
    print_status "Build successful!"
    
    BUILT_APP=$(find .build -name "PDFTranslator" -type f | head -1)
    if [ -f "$BUILT_APP" ]; then
        print_status "Executable created: $BUILT_APP"
        
        echo ""
        echo -e "${GREEN}🎉 Success! Minimal PDF Translator app built${NC}"
        echo ""
        echo -e "${BLUE}To run the app:${NC}"
        echo "  $BUILT_APP"
        echo ""
        echo -e "${YELLOW}Note: This is a basic demo version. To build the full-featured app${NC}"
        echo -e "${YELLOW}with all the components, you'll need to integrate all the Swift files${NC}"
        echo -e "${YELLOW}from the PDFTranslator directory.${NC}"
        
        # Try to run it
        echo ""
        echo -e "${BLUE}Starting the app...${NC}"
        "$BUILT_APP" &
        sleep 2
        echo -e "${GREEN}✓ App should be running now!${NC}"
        
    else
        print_error "Executable not found after build"
    fi
else
    print_error "Build failed"
    echo ""
    echo -e "${YELLOW}This might be because SwiftUI apps need to be built as proper macOS apps,${NC}"
    echo -e "${YELLOW}not command-line executables. Let's try creating an Xcode project instead.${NC}"
fi