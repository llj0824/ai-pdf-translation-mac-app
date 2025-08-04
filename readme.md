# PDF Translator - macOS App

## 🚀 Quick Start

**Want to build and run the app right now?**

### Option 1: Quick Working App (Recommended)
```bash
cd /Users/leojiang/Desktop/workspace/ai-pdf-translator-MacApp
./build_final.sh
```
**Creates a working macOS app you can double-click to run!**

### Option 2: Full Xcode Build (Advanced - needs debugging)
```bash
./build_dmg.sh
```
*Note: Currently has Xcode project issues that need fixing*

### Option 3: Need Xcode? Get help installing:
```bash
./install_xcode.sh
```

The quick build creates a `PDFTranslator.app` that you can run immediately. See [setup.md](setup.md) for detailed setup instructions.

**Check your setup first:** Run `./validate_project.sh` to verify everything is ready.

---

## 📖 Project Overview
Below is an end‑to‑end blueprint for a **self‑contained macOS desktop application** that translates an entire PDF “two pages at a time,” with **five concurrent GPT‑4.1 calls**, then reassembles the translated text into a single document you can save as either PDF, Word, or plain‑text.

---

## 1. Core Requirements

| Requirement                                      | Notes                                                                                                        |
| ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------ |
| **Run locally on macOS (Apple Silicon & Intel)** | Uses Swift/SwiftUI so the binary feels “native,” signs/notarises easily, and can be distributed as a `.dmg`. |
| **Translate via GPT‑4.1**                        | OpenAI Chat Completions API, model name configurable.                                                        |
| **Chunk size ≈ 2 PDF pages**                     | Keep below 8 k tokens total (input + output) for GPT‑4‑class context limits.                                 |
| **Five parallel requests**                       | Adjustable concurrency; respect OpenAI rate limits and exponential‑back‑off on 429/500 errors.               |
| **Preserve page order & formatting cues**        | Basic headings, bullet points, italics, etc.                                                                 |
| **Export options**                               | `Save…` → PDF, DOCX (via `docx4j` or `swift‑docx`), or TXT.                                                  |
| **Offline‑first UX**                             | All parsing / recomposition happens locally; only the text sent to/received from OpenAI leaves the machine.  |
| **Simple UI**                                    | Drop‑zone for PDF, progress bar, cancel button, settings pane (API key, target language, max concurrency).   |

---

## 2. High‑Level Architecture

```text
┌───────── UI Layer (SwiftUI) ──────────┐
│  • DocumentPicker / DropZone         │
│  • Progress & Logs                   │
│  • SettingsView (API key, language)  │
└───────────────────────────────────────┘
                │
                ▼
┌────── PDF Parser (PDFKit) ──────┐
│  • load(pdfURL)                 │
│  • extractPlainText(pageIndex)  │
│  • return [String] per page     │
└─────────────────────────────────┘
                │
                ▼
┌──── Chunker / TaskQueue ──────────────┐
│  • combine pages→chunks (size=2)      │
│  • produce TranslationTask objects    │
│  • feed to ConcurrencyManager         │
└───────────────────────────────────────┘
                │
                ▼
┌──── ConcurrencyManager (Actor) ───────┐
│  • Semaphore(maxParallel = 5)         │
│  • asyncForEach(TaskGroup)            │
│  • retry/back‑off logic               │
└───────────────────────────────────────┘
                │
                ▼
┌──── TranslatorService (OpenAI) ───────┐
│  • buildPrompt(srcText, lang)         │
│  • POST → /v1/chat/completions        │
│  • parse JSON → translated text       │
└───────────────────────────────────────┘
                │
                ▼
┌──── Reassembler ──────────────────────┐
│  • order by originalChunkIndex        │
│  • merge into NSAttributedString      │
└───────────────────────────────────────┘
                │
                ▼
┌──── Exporter ─────────────────────────┐
│  • PDF (PDFKit)                       │
│  • DOCX (swift‑docx)                  │
│  • TXT                                │
└───────────────────────────────────────┘
```

---

## 3. Tech Stack Choices

| Layer                  | Recommended Lib / Framework                           | Why                                                             |
| ---------------------- | ----------------------------------------------------- | --------------------------------------------------------------- |
| GUI                    | **SwiftUI + AppKit bridge**                           | Modern macOS look, minimal code.                                |
| PDF I/O                | **PDFKit** (native)                                   | Zero external deps; handles page extraction & new PDF creation. |
| GPT‑4.1 API            | `URLSession` + `Codable` models                       | Native async/await networking.                                  |
| Concurrency            | **Swift Concurrency** (`TaskGroup`, `AsyncSemaphore`) | Simpler than GCD; limits parallelism cleanly.                   |
| DOCX export (optional) | `SwiftDocx` open‑source lib                           | Lightweight, pure Swift.                                        |
| Settings persistence   | `AppStorage` (UserDefaults)                           | One‑liner binding in SwiftUI.                                   |
| Packaging              | Xcode “App” template ➜ sign & notarize                | Single‑click .dmg creation.                                     |

*If you’d rather script it, a Python CLI/GTK app is \~200 loc using `pypdf`, `asyncio`, and `PyInstaller`. Architecture stays identical.*

---

## 4. Detailed Workflow

1. **User drops a PDF** onto the window.

2. `PDFKit` loads the file, counts pages.

3. `Chunker` groups pages `0–1`, `2–3`, … Each chunk is tagged with starting page index so we can restore order.

4. For each chunk, create a `TranslationTask`:

   ```swift
   struct TranslationTask: Identifiable {
       let id: UUID
       let chunkIndex: Int
       let sourceText: String  // pages 2*idx and 2*idx+1
   }
   ```

5. `ConcurrencyManager` holds an `AsyncSemaphore(value: 5)`.

   ```swift
   for task in tasks {
       await semaphore.wait()
       Task.detached {
           defer { semaphore.signal() }
           let result = try await translator.translate(task)
           publisher.send(result) // Combine or async stream
       }
   }
   ```

6. **TranslatorService** builds a system & user message:

   ```json
   [
     {"role":"system","content":"You are a professional translator..."},
     {"role":"user","content":"Translate the following two PDF pages from Spanish to English. ..."}
   ]
   ```

   and calls

   ```http
   POST https://api.openai.com/v1/chat/completions
   {
     "model": "gpt-4.1",
     "temperature": 0.2,
     "messages": [...]
   }
   ```

7. On success, the chunk’s translation arrives as `String`; on failure, automatic retry with jittered back‑off (e.g., 1 s, 2 s, 4 s, max 5 tries).

8. **Reassembler** listens to results, stores them in an array sized `chunkCount`, inserts at `chunkIndex`. When `completed == total`, it concatenates:

   ```swift
   let fullDoc = results.joined(separator: "\n\n")
   ```

   For PDF export, wrap each original page’s bounding box in a new `PDFPage` with translated text overlay.

9. **Exporter** presents a save dialog: choose `.pdf`, `.docx`, or `.txt`.

---

## 5. Key Code Snippets (Swift 5.9+)

### Concurrency manager

```swift
actor ConcurrencyManager {
    private let semaphore = AsyncSemaphore(value: 5)

    func perform<T>(_ tasks: [() async throws -> T]) async throws -> [T] {
        try await withThrowingTaskGroup(of: (Int, T).self) { group in
            for (i, work) in tasks.enumerated() {
                await semaphore.wait()
                group.addTask {
                    defer { await semaphore.signal() }
                    return (i, try await work())
                }
            }
            var results = Array<T?>(repeating: nil, count: tasks.count)
            for try await (i, value) in group {
                results[i] = value
            }
            return results.compactMap { $0 }
        }
    }
}
```

### Translation call

```swift
struct ChatRequest: Codable {
    let model: String
    let messages: [Message]
    let temperature: Double
}

func translate(_ text: String) async throws -> String {
    let req = ChatRequest(model: "gpt-4.1",
                          messages: systemAndUserMessages(for: text),
                          temperature: 0.2)
    var urlReq = URLRequest(url: URL(string: "https://api.openai.com/v1/chat/completions")!)
    urlReq.httpMethod = "POST"
    urlReq.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    urlReq.httpBody = try JSONEncoder().encode(req)

    let (data, response) = try await URLSession.shared.data(for: urlReq)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw MyError.badStatus }
    let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
    return decoded.choices.first?.message.content ?? ""
}
```

---

## 6. Handling Tricky Cases

| Issue                           | Mitigation                                                                                                                   |
| ------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| **OCR needed for scanned PDFs** | Run `VisionKit` (`VNRecognizeTextRequest`) first, then feed text to translator.                                              |
| **Tables & formulas**           | Add custom pre‑/post‑processors: for LaTeX segments wrap them in back‑ticks and instruct GPT “do not translate code blocks.” |
| **Rate limits**                 | Read `x-ratelimit-remaining` headers; throttle; exponential back‑off.                                                        |
| **Token overflow**              | If 2 pages > context, fallback to 1 page. Provide warning in UI.                                                             |
| **API key security**            | Store in macOS Keychain via `KeychainAccess` Swift package.                                                                  |

---

## 7. Build & Distribution Steps

1. **Create Xcode project** → “App” ➜ select *SwiftUI*, *SwiftData* off.
2. Add `OpenAIKit` (or your own thin wrapper) via Swift Package Manager.
3. Enable Hardened Runtime, App Sandbox (`com.apple.security.network.client`).
4. Sign with Developer ID, archive, “Distribute as notarized dmg”.
5. Ship a notarized `.dmg` or, if internal use only, just a zipped `.app`.

---

## 8. Alternative: 180‑line Python CLI

```bash
pip install pypdf aiohttp tenacity python-docx rich
```

```python
# translate_pdf.py  (abridged)
import asyncio, aiohttp, pypdf, os, tenacity, docx
...
```

* Use `asyncio.Semaphore(5)`; chunk two pages; write translated docx.
* Bundle into a Mac “app” via `py2app` or `briefcase create macOS`.
* Much faster to prototype but non‑native feel.

---

## 9. Time & Effort Estimates

| Task                          | Hours                |
| ----------------------------- | -------------------- |
| SwiftUI UI + settings         | 4                    |
| PDF parsing & chunker         | 2                    |
| OpenAI networking layer       | 2                    |
| Concurrency manager & retry   | 2                    |
| Reassembler & export          | 3                    |
| OCR (optional)                | 3                    |
| Polishing, notarization, docs | 4                    |
| **Total**                     | **\~20 h** (one dev) |

---

## 10. Next‑Level Enhancements (road‑map)

1. **Glossary / term‑memory** per project: store previous translations in SQLite, do look‑ups to keep wording consistent.
2. **Inline preview**: show side‑by‑side original vs translated pages with diff highlights.
3. **Batch mode**: drag multiple PDFs into a queue; reuse the same 5‑thread pool.
4. **Offline translation**: swap GPT‑4.1 for a local model (Mistral 8x22B) via Ollama; enable fully‑offline workflow.
5. **CLI automation**: expose a `translate` shell command installed via `brew tap your‑repo`.

---

### Bottom line

You can reach a shippable MVP in **one weekend** with Swift/SwiftUI. The concurrency model is trivial with `TaskGroup + AsyncSemaphore`, and PDFKit spares you all the low‑level parsing. Once solid, polish the UX (progress, error toast, drag‑and‑drop) and notarize the bundle—then drop the app in your `~/Applications` folder and translate books at will.

