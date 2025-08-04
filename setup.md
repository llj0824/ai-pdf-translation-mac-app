# PDF Translator App - Setup Guide

## Overview
This guide will walk you through setting up and running the PDF Translator macOS app on your Mac. The app translates PDFs using OpenAI's GPT-4 with 5 concurrent requests for fast processing.

## Prerequisites

### System Requirements
- **macOS 12.0 (Monterey) or later**
- **Xcode 14.0 or later** (for building from source)
- **Apple Developer Account** (for code signing and notarization)
- **OpenAI API Key** (for translation services)

### Hardware Requirements
- **Apple Silicon (M1/M2/M3)** or **Intel Mac**
- **8GB RAM minimum** (16GB+ recommended for large PDFs)
- **2GB free disk space**

---

## Step 1: Install Development Tools

### Install Xcode
1. Open the **Mac App Store**
2. Search for "Xcode" and install it (this may take 30+ minutes)
3. Launch Xcode and accept the license agreement
4. Install additional components when prompted

### Install Command Line Tools
```bash
xcode-select --install
```

### Verify Installation
```bash
# Check Xcode version (should be 14.0+)
xcodebuild -version

# Check Swift version (should be 5.7+)
swift --version
```

---

## Step 2: Get Your OpenAI API Key

1. Go to [OpenAI API Keys](https://platform.openai.com/api-keys)
2. Sign in or create an account
3. Click **"Create new secret key"**
4. Copy the key (starts with `sk-...`)
5. **Important**: Store this securely - you won't see it again

### API Key Requirements
- Must have access to **GPT-4** or **GPT-4 Turbo**
- Sufficient credits for translation requests
- Rate limits: 5 requests per minute (handled automatically)

---

## Step 3: Download and Setup the Project

### Clone or Download
```bash
# Navigate to your desired directory
cd ~/Desktop/workspace

# The project should already be in ai-pdf-translator-MacApp/
cd ai-pdf-translator-MacApp
```

### Verify Project Structure
```bash
ls -la
```
You should see:
```
PDFTranslator/           # Main app source code
Scripts/                 # Build and packaging scripts
plan.md                  # Development plan
readme.md               # Project overview
setup.md                # This file
```

---

## Step 4: Configure the Xcode Project

### Open the Project
```bash
cd PDFTranslator
open PDFTranslator.xcodeproj
```

### Configure Code Signing
1. In Xcode, select the **PDFTranslator** project in the navigator
2. Select the **PDFTranslator** target
3. Go to **"Signing & Capabilities"** tab
4. Check **"Automatically manage signing"**
5. Select your **Team** (Apple Developer Account)
6. Verify the **Bundle Identifier** is unique (e.g., `com.yourname.pdftranslator`)

### Update Build Settings
1. Select **PDFTranslator** project → **Build Settings**
2. Search for **"Code Signing Identity"**
3. Set to **"Apple Development"** for testing
4. Set to **"Developer ID Application"** for distribution

---

## Step 5: Install Dependencies

### Check Swift Package Dependencies
The project should automatically resolve these dependencies:
- No external dependencies required (uses native frameworks)

### If Build Fails with Missing Frameworks
1. Go to **File → Add Package Dependencies**
2. The project uses only native Apple frameworks:
   - SwiftUI
   - PDFKit
   - VisionKit (for OCR)
   - Security (for Keychain)

---

## Step 6: First Build and Test

### Build the Project
1. In Xcode, press **⌘+B** to build
2. Fix any signing or build errors
3. Ensure build succeeds before proceeding

### Run the App
1. Press **⌘+R** to run
2. The app should launch with the main window
3. You'll see a PDF drop zone and settings button

---

## Step 7: Configure the App

### Add Your API Key
1. Click the **Settings** (gear) button in the app
2. Enter your OpenAI API key in the secure field
3. The key will be stored in your Mac's Keychain (secure)
4. Select your target language (default: English)
5. Set concurrency (default: 5 requests)

### Test with a Sample PDF
1. Download a sample PDF (non-English text)
2. Drag it into the app's drop zone
3. Click **"Start Translation"**
4. Monitor progress in the UI
5. Save the translated document when complete

---

## Step 8: Building for Distribution (Optional)

### Create Release Build
```bash
# Navigate to project directory
cd /Users/leojiang/Desktop/workspace/ai-pdf-translator-MacApp/PDFTranslator

# Make scripts executable
chmod +x Scripts/notarize.sh
chmod +x Scripts/package_dmg.sh

# Build for release
xcodebuild -scheme PDFTranslator -configuration Release -archivePath PDFTranslator.xcarchive archive

# Export app
xcodebuild -exportArchive -archivePath PDFTranslator.xcarchive -exportPath Export -exportOptionsPlist ExportOptions.plist
```

### Notarize (Requires Paid Developer Account)
```bash
# Run notarization script
./Scripts/notarize.sh Export/PDFTranslator.app
```

### Create DMG
```bash
# Create distributable DMG
./Scripts/package_dmg.sh Export/PDFTranslator.app
```

---

## Troubleshooting

### Common Build Issues

**"Failed to register bundle identifier"**
- Solution: Change Bundle Identifier in project settings to something unique

**"Code signing error"**
- Solution: Ensure you're signed into Xcode with Apple ID and have selected correct team

**"VisionKit not available"**
- Solution: Ensure macOS 12.0+ and try building for macOS target

### Runtime Issues

**"API key invalid"**
- Verify your OpenAI API key is correct and has GPT-4 access
- Check API quota and billing status

**"PDF processing failed"**
- Verify PDF is not password-protected or corrupted
- Try with a smaller PDF first
- Check file permissions

**"Translation requests failing"**
- Check internet connection
- Verify API key has sufficient credits
- Rate limits may be hit (app handles this automatically)

### Performance Issues

**"App uses too much memory"**
- Increase chunk size in settings to process fewer pages at once
- Close other memory-intensive applications
- Try with smaller PDFs

**"Translation is slow"**
- Reduce concurrency in settings (try 3 instead of 5)
- Check internet connection speed
- Large PDFs naturally take longer

---

## Security Notes

### API Key Storage
- API keys are stored in macOS Keychain (encrypted)
- Never stored in plain text or logged
- App uses secure fallback if Keychain unavailable

### File Access
- App uses security-scoped bookmarks for file access
- Only accesses files you explicitly select
- Sandboxed for security

### Network Security
- All API calls use HTTPS
- No data stored on external servers
- Translation happens via OpenAI API only

---

## App Usage Guide

### Basic Workflow
1. **Launch** the PDF Translator app
2. **Configure** settings (API key, language, concurrency)
3. **Drag & Drop** or select a PDF file
4. **Start Translation** and monitor progress
5. **Save** translated document in desired format (PDF, DOCX, TXT)

### Advanced Features
- **OCR Support**: Automatically handles scanned PDFs
- **Batch Processing**: Drag multiple PDFs for queue processing
- **Format Preservation**: Maintains headings, bullets, and basic formatting
- **Error Recovery**: Automatic retry with exponential backoff
- **Cancellation**: Stop translation at any time

### Supported Languages
The app supports translation to 38+ languages including:
- English, Spanish, French, German, Italian
- Chinese (Simplified/Traditional), Japanese, Korean
- Arabic, Russian, Portuguese, Dutch
- And many more...

---

## Support and Updates

### Getting Help
- Check the console output in Xcode for detailed error messages
- Review the `plan.md` file for technical architecture details
- Create issues in the project repository

### Performance Tips
- Start with smaller PDFs (< 50 pages) for testing
- Use lower concurrency (2-3) for slower connections
- Close other apps when processing large documents
- Ensure sufficient disk space for temporary files

### Cost Management
- Monitor OpenAI API usage at [platform.openai.com](https://platform.openai.com/usage)
- Typical cost: $0.01-0.03 per page depending on text density
- Set usage limits in your OpenAI account

---

## Ready to Go! 🚀

Once you've completed these setup steps, your PDF Translator app should be ready to use. The app provides a native macOS experience with professional-quality translation results.

**Quick Start Checklist:**
- [ ] Xcode installed and working
- [ ] OpenAI API key obtained and configured
- [ ] Project builds successfully in Xcode
- [ ] App launches and shows main interface
- [ ] Settings configured with API key
- [ ] Test translation completed successfully

**Next Steps:**
- Test with various PDF types (text-based and scanned)
- Experiment with different languages and settings
- Build and distribute to other Macs if needed

---

*Setup Guide - Last Updated: August 4, 2025*