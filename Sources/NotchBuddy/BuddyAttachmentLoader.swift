import AppKit
import Foundation
import PDFKit
import UniformTypeIdentifiers
import Vision

/// Ingests ANY dropped item (images, screenshots, PDFs, code/text/CSV/JSON/logs, folders, URLs, or multiple files)
/// into a rich, context-budgeted `ChatAttachment` with Vision PNG + Apple Vision OCR fallback for text-only models.
enum BuddyAttachmentLoader {

    static let acceptedDropTypes: [UTType] = [.fileURL, .image, .url, .plainText, .utf8PlainText]

    /// Handles SwiftUI `.onDrop` providers and returns a ready `ChatAttachment` on MainActor.
    @MainActor
    static func handleDrop(
        providers: [NSItemProvider],
        onLoaded: @escaping @MainActor (ChatAttachment) -> Void
    ) -> Bool {
        let validProviders = providers.filter { provider in
            provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
                || provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
                || provider.hasItemConformingToTypeIdentifier(UTType.url.identifier)
                || provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier)
        }
        guard !validProviders.isEmpty else { return false }

        // Collect all dropped items asynchronously using a thread-safe box
        let collector = DropCollector(total: validProviders.count) { urls, images, texts in
            Task.detached(priority: .userInitiated) {
                let attachment = buildAttachment(urls: urls, rawImages: images, rawTexts: texts)
                if let attachment {
                    await MainActor.run {
                        onLoaded(attachment)
                    }
                }
            }
        }

        for provider in validProviders {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let resolved: URL? = {
                        if let data = item as? Data {
                            return URL(dataRepresentation: data, relativeTo: nil)
                        } else if let url = item as? URL {
                            return url
                        } else if let str = item as? String {
                            return URL(string: str)
                        }
                        return nil
                    }()
                    collector.add(url: resolved)
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    collector.add(imageData: data)
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                    let text: String? = {
                        if let url = item as? URL { return url.absoluteString }
                        if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) { return url.absoluteString }
                        if let str = item as? String { return str }
                        return nil
                    }()
                    collector.add(text: text)
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                    let text: String? = {
                        if let str = item as? String { return str }
                        if let data = item as? Data { return String(data: data, encoding: .utf8) }
                        return nil
                    }()
                    collector.add(text: text)
                }
            } else {
                collector.skip()
            }
        }
        return true
    }

    static func load(urls: [URL]) async -> ChatAttachment? {
        await Task.detached(priority: .userInitiated) {
            buildAttachment(urls: urls, rawImages: [], rawTexts: [])
        }.value
    }

    // MARK: - Synchronous Background Processing

    private static func buildAttachment(urls: [URL], rawImages: [Data], rawTexts: [String]) -> ChatAttachment? {
        var primaryImagePNG: Data?
        var sections: [String] = []
        var names: [String] = []

        for rawURL in urls {
            let url = rawURL.standardizedFileURL
            guard url.isFileURL else {
                names.append(url.host ?? "Link")
                sections.append("Dropped URL: \(url.absoluteString)")
                continue
            }
            names.append(url.lastPathComponent)
            let item = ingestFile(url: url, captureImage: primaryImagePNG == nil)
            if primaryImagePNG == nil, let png = item.imagePNG {
                primaryImagePNG = png
            }
            if let text = item.text, !text.isEmpty {
                sections.append(text)
            }
        }

        for (idx, data) in rawImages.enumerated() {
            let label = rawImages.count == 1 ? "Dropped Image" : "Dropped Image \(idx + 1)"
            names.append(label)
            let processed = processImageData(data, label: label, path: nil)
            if primaryImagePNG == nil, let png = processed.png {
                primaryImagePNG = png
            }
            if let summary = processed.summary {
                sections.append(summary)
            }
        }

        for rawText in rawTexts {
            let clean = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { continue }
            if clean.hasPrefix("http://") || clean.hasPrefix("https://"), let host = URL(string: clean)?.host {
                names.append(host)
                sections.append("Dropped URL: \(clean)")
            } else {
                names.append("Dropped Text")
                sections.append(String(clean.prefix(8000)))
            }
        }

        guard primaryImagePNG != nil || !sections.isEmpty else { return nil }

        let displayName: String = {
            guard let first = names.first else { return "Attachment" }
            if names.count == 1 { return first }
            return "\(first) +\(names.count - 1)"
        }()

        let combinedText: String? = sections.isEmpty
            ? nil
            : String(sections.joined(separator: "\n\n").prefix(16000))

        return ChatAttachment(name: displayName, imagePNG: primaryImagePNG, textContent: combinedText)
    }

    private static func ingestFile(url: URL, captureImage: Bool) -> (imagePNG: Data?, text: String?) {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else {
            return (nil, "[Missing file: \(url.path)]")
        }

        // 1. Directory / Folder
        if isDir.boolValue {
            let listing = listDirectorySummary(url: url, maxDepth: 2, maxEntries: 100)
            return (nil, "[Folder: \(url.lastPathComponent) | path: \(url.path)]\n\(listing)")
        }

        let ext = url.pathExtension.lowercased()
        let utType = UTType(filenameExtension: ext)
        let attrs = try? fm.attributesOfItem(atPath: url.path)
        let fileSize = (attrs?[.size] as? Int64) ?? 0
        let sizeStr = ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)

        // 2. PDF via PDFKit (+ page 1 render & OCR if scanned)
        if ext == "pdf" || utType?.conforms(to: .pdf) == true {
            if let doc = PDFDocument(url: url) {
                var pagesText: [String] = []
                let maxPages = min(doc.pageCount, 30)
                var totalChars = 0
                for idx in 0..<maxPages {
                    guard totalChars < 13_000, let page = doc.page(at: idx) else { break }
                    let raw = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !raw.isEmpty {
                        let snippet = String(raw.prefix(13_000 - totalChars))
                        pagesText.append("--- Page \(idx + 1) ---\n\(snippet)")
                        totalChars += snippet.count
                    }
                }
                var png: Data? = nil
                if pagesText.isEmpty, let firstPage = doc.page(at: 0) {
                    let thumb = firstPage.thumbnail(of: NSSize(width: 1100, height: 1400), for: .mediaBox)
                    if let tiff = thumb.tiffRepresentation {
                        let proc = processImageData(tiff, label: url.lastPathComponent, path: url.path)
                        if captureImage { png = proc.png }
                        if let s = proc.summary { pagesText.append(s) }
                    }
                }
                let header = "[PDF: \(url.lastPathComponent) · \(doc.pageCount) pages · \(sizeStr) | path: \(url.path)]"
                let body = pagesText.isEmpty ? "(No extractable text found in PDF.)" : pagesText.joined(separator: "\n\n")
                return (png, "\(header)\n\(body)")
            }
        }

        // 3. Images (PNG, JPG, HEIC, WebP, GIF, TIFF, BMP, etc.)
        let isImageExt = ["png", "jpg", "jpeg", "heic", "heif", "webp", "gif", "tiff", "tif", "bmp", "icns"].contains(ext)
            || (utType?.conforms(to: .image) == true && ext != "svg")
        if isImageExt, let data = try? Data(contentsOf: url) {
            let proc = processImageData(data, label: url.lastPathComponent, path: url.path)
            return (captureImage ? proc.png : nil, proc.summary)
        }

        // 4. Plain text / code / JSON / CSV / Markdown / logs / SVG / XML
        if fileSize <= 2 * 1024 * 1024, let rawData = try? Data(contentsOf: url), looksLikeText(rawData, ext: ext, utType: utType) {
            if let str = String(data: rawData, encoding: .utf8) ?? String(data: rawData, encoding: .isoLatin1) {
                let lines = str.components(separatedBy: .newlines).count
                let truncated = str.count > 13_500 ? String(str.prefix(13_500)) + "\n…[truncated]" : str
                let header = "[File: \(url.lastPathComponent) · \(lines) lines · \(sizeStr) | path: \(url.path)]"
                return (nil, "\(header)\n\(truncated)")
            }
        }

        // 5. Any other binary / media / archive file — pass full path + metadata so Buddy / Coder can inspect or run tools on it
        let typeLabel = utType?.localizedDescription ?? (ext.isEmpty ? "File" : ".\(ext) file")
        return (nil, "[Attached file: \(url.lastPathComponent) · \(typeLabel) · \(sizeStr) | path: \(url.path)]")
    }

    private static func processImageData(_ data: Data, label: String, path: String?) -> (png: Data?, summary: String?) {
        guard let nsImage = NSImage(data: data) else {
            return (nil, "[Image: \(label)]")
        }
        var proposed = NSRect(origin: .zero, size: nsImage.size)
        guard let cg = nsImage.cgImage(forProposedRect: &proposed, context: nil, hints: nil) else {
            return (nil, "[Image: \(label)]")
        }

        let origW = cg.width
        let origH = cg.height
        let maxDim = 1280
        let scale = min(1.0, Double(maxDim) / Double(max(1, max(origW, origH))))
        let targetW = max(1, Int((Double(origW) * scale).rounded()))
        let targetH = max(1, Int((Double(origH) * scale).rounded()))

        var resizedPNG: Data?
        if let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
           let ctx = CGContext(
               data: nil,
               width: targetW,
               height: targetH,
               bitsPerComponent: 8,
               bytesPerRow: 0,
               space: colorSpace,
               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
           ) {
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
            if let scaled = ctx.makeImage() {
                let rep = NSBitmapImageRep(cgImage: scaled)
                resizedPNG = rep.representation(using: .png, properties: [:])
            }
        }
        if resizedPNG == nil {
            let rep = NSBitmapImageRep(cgImage: cg)
            resizedPNG = rep.representation(using: .png, properties: [:])
        }

        // Run Apple Vision OCR so text-only local models can also understand dropped screenshots & images
        var ocrLines: [String] = []
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        if (try? handler.perform([request])) != nil, let results = request.results {
            for obs in results {
                if let candidate = obs.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines),
                   !candidate.isEmpty {
                    ocrLines.append(candidate)
                }
            }
        }

        let pathPart = path.map { " | path: \($0)" } ?? ""
        var summary = "[Image: \(label) · \(origW)×\(origH)\(pathPart)]"
        if !ocrLines.isEmpty {
            let ocr = String(ocrLines.joined(separator: "\n").prefix(4500))
            summary += "\nExtracted text (Apple Vision OCR):\n\(ocr)"
        }
        return (resizedPNG, summary)
    }

    private static func looksLikeText(_ data: Data, ext: String, utType: UTType?) -> Bool {
        let knownTextExts: Set<String> = [
            "txt", "md", "markdown", "swift", "py", "js", "ts", "tsx", "jsx", "json", "jsonl",
            "csv", "tsv", "yaml", "yml", "toml", "xml", "html", "htm", "css", "scss",
            "sh", "zsh", "bash", "c", "h", "cpp", "hpp", "m", "mm", "rs", "go", "java", "kt",
            "rb", "php", "sql", "graphql", "env", "ini", "conf", "cfg", "log", "diff", "patch",
            "svg", "plist", "dockerfile", "makefile", "gitignore"
        ]
        if knownTextExts.contains(ext) { return true }
        if let utType, utType.conforms(to: .text) || utType.conforms(to: .sourceCode) || utType.conforms(to: .json) || utType.conforms(to: .xml) {
            return true
        }
        // Heuristic: check first 2048 bytes for NUL bytes
        let sample = data.prefix(2048)
        return !sample.contains(0)
    }

    private static func listDirectorySummary(url: URL, maxDepth: Int, maxEntries: Int) -> String {
        let fm = FileManager.default
        let skip: Set<String> = [".git", "node_modules", ".build", "DerivedData", "Pods", ".venv", "venv", ".Trash", "__pycache__", ".DS_Store"]
        var lines: [String] = []

        func walk(_ dir: URL, depth: Int, prefix: String) {
            guard lines.count < maxEntries,
                  let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey], options: []) else { return }
            let sorted = entries.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            for entry in sorted {
                guard lines.count < maxEntries else { return }
                let name = entry.lastPathComponent
                if skip.contains(name) { continue }
                let vals = try? entry.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
                if vals?.isDirectory == true {
                    lines.append("\(prefix)\(name)/")
                    if depth < maxDepth {
                        walk(entry, depth: depth + 1, prefix: prefix + "  ")
                    }
                } else {
                    let sz = vals?.fileSize ?? 0
                    lines.append("\(prefix)\(name) (\(sz)B)")
                }
            }
        }
        walk(url, depth: 1, prefix: "")
        if lines.isEmpty { return "(empty folder)" }
        return lines.joined(separator: "\n")
    }
}

private final class DropCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var remaining: Int
    private var urls: [URL] = []
    private var images: [Data] = []
    private var texts: [String] = []
    private let onComplete: @Sendable ([URL], [Data], [String]) -> Void

    init(total: Int, onComplete: @escaping @Sendable ([URL], [Data], [String]) -> Void) {
        self.remaining = total
        self.onComplete = onComplete
    }

    func add(url: URL?) {
        lock.lock()
        if let url { urls.append(url) }
        finishOneLocked()
    }

    func add(imageData: Data?) {
        lock.lock()
        if let imageData { images.append(imageData) }
        finishOneLocked()
    }

    func add(text: String?) {
        lock.lock()
        if let text { texts.append(text) }
        finishOneLocked()
    }

    func skip() {
        lock.lock()
        finishOneLocked()
    }

    private func finishOneLocked() {
        remaining -= 1
        let done = (remaining <= 0)
        let finalURLs = urls
        let finalImages = images
        let finalTexts = texts
        lock.unlock()
        if done {
            onComplete(finalURLs, finalImages, finalTexts)
        }
    }
}
