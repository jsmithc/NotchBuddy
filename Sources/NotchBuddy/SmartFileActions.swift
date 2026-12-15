import AppKit
import CoreImage
import Foundation
import UniformTypeIdentifiers
import Vision

enum SmartFileActionKind: String, CaseIterable, Identifiable {
    case ocr = "OCR Text"
    case removeBG = "Remove BG"
    case toPNG = "To PNG"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .ocr: return "text.viewfinder"
        case .removeBG: return "person.crop.rectangle.badge.plus"
        case .toPNG: return "photo.badge.arrow.down"
        }
    }
}

enum SmartFileProcessor {
    private static let ciContext = CIContext()

    static func run(_ action: SmartFileActionKind, on urls: [URL], cache: FileCacheStore, clipboard: ClipboardMonitor, onFeedback: @escaping @MainActor (String) -> Void) {
        guard let first = urls.first else { return }
        let fileURL = first.standardizedFileURL

        Task.detached(priority: .userInitiated) {
            switch action {
            case .ocr:
                do {
                    let text = try performOCR(url: fileURL)
                    await MainActor.run {
                        if text.isEmpty {
                            onFeedback("No text found in \(fileURL.lastPathComponent)")
                        } else {
                            let pb = NSPasteboard.general
                            pb.clearContents()
                            pb.setString(text, forType: .string)
                            clipboard.captureCurrentNow()
                            onFeedback("Copied OCR text (\(text.count)c)")
                        }
                    }
                } catch {
                    await MainActor.run { onFeedback("OCR failed: \(error.localizedDescription)") }
                }

            case .removeBG:
                do {
                    let pngData = try performRemoveBackground(url: fileURL)
                    let baseName = fileURL.deletingPathExtension().lastPathComponent
                    let outName = "\(baseName)-nobg.png"
                    await MainActor.run {
                        cache.ingestData(pngData, filename: outName, utType: .png)
                        onFeedback("Removed BG → \(outName)")
                    }
                } catch {
                    await MainActor.run { onFeedback("Remove BG failed: \(error.localizedDescription)") }
                }

            case .toPNG:
                do {
                    let pngData = try performConvertToPNG(url: fileURL)
                    let baseName = fileURL.deletingPathExtension().lastPathComponent
                    let outName = "\(baseName).png"
                    await MainActor.run {
                        cache.ingestData(pngData, filename: outName, utType: .png)
                        onFeedback("Converted → \(outName)")
                    }
                } catch {
                    await MainActor.run { onFeedback("Convert failed: \(error.localizedDescription)") }
                }
            }
        }
    }

    private static func performOCR(url: URL) throws -> String {
        guard let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw NSError(domain: "NotchBuddyVision", code: 1, userInfo: [NSLocalizedDescriptionKey: "Drop an image file"])
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }

    private static func performRemoveBackground(url: URL) throws -> Data {
        guard let ciInput = CIImage(contentsOf: url) else {
            throw NSError(domain: "NotchBuddyVision", code: 2, userInfo: [NSLocalizedDescriptionKey: "Drop an image file"])
        }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(ciImage: ciInput, options: [:])
        try handler.perform([request])
        guard let observation = request.results?.first else {
            throw NSError(domain: "NotchBuddyVision", code: 3, userInfo: [NSLocalizedDescriptionKey: "No foreground subject detected"])
        }
        let maskedBuffer = try observation.generateMaskedImage(
            ofInstances: observation.allInstances,
            from: handler,
            croppedToInstancesExtent: true
        )
        let ciOut = CIImage(cvPixelBuffer: maskedBuffer)
        guard let cgOut = ciContext.createCGImage(ciOut, from: ciOut.extent) else {
            throw NSError(domain: "NotchBuddyVision", code: 4, userInfo: [NSLocalizedDescriptionKey: "Could not render PNG"])
        }
        let rep = NSBitmapImageRep(cgImage: cgOut)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "NotchBuddyVision", code: 5, userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"])
        }
        return png
    }

    private static func performConvertToPNG(url: URL) throws -> Data {
        guard let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw NSError(domain: "NotchBuddyVision", code: 6, userInfo: [NSLocalizedDescriptionKey: "Drop an image file"])
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "NotchBuddyVision", code: 7, userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"])
        }
        return png
    }
}
