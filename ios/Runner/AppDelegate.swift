import Flutter
import UIKit
import PDFKit
import Vision
import ImageIO

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let worker = DispatchQueue(label: "app.yourpdf.engine", qos: .userInitiated)

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(name: "app.yourpdf/engine", binaryMessenger: controller.binaryMessenger)
      let ocrChannel = FlutterMethodChannel(name: "app.yourpdf/ocr", binaryMessenger: controller.binaryMessenger)
      ocrChannel.setMethodCallHandler { [weak self] call, result in
        guard call.method == "recognizeText",
              let args = call.arguments as? [String: Any],
              let path = args["path"] as? String else {
          return result(FlutterError(code: "OCR_REQUEST", message: "Invalid OCR request.", details: nil))
        }
        self?.worker.async {
          do {
            let url = URL(fileURLWithPath: path)
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
              throw self?.failure("Unable to open the selected image for text recognition.") ?? NSError(domain: "YourPDF", code: 2)
            }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            let supported = (try? request.supportedRecognitionLanguages()) ?? []
            let preferred = supported.filter { $0 == "en-US" || $0 == "hi-IN" }
            if !preferred.isEmpty { request.recognitionLanguages = preferred }
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            let text = (request.results ?? [])
              .compactMap { $0.topCandidates(1).first?.string }
              .joined(separator: "\\n")
            DispatchQueue.main.async { result(text) }
          } catch {
            DispatchQueue.main.async {
              result(FlutterError(code: "OCR_ERROR", message: error.localizedDescription, details: nil))
            }
          }
        }
      }

      channel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else { return result(FlutterError(code: "PDF_ERROR", message: "Engine unavailable", details: nil)) }
        self.worker.async {
          do {
            let value = try autoreleasepool { try self.execute(call) }
            DispatchQueue.main.async { result(value) }
          } catch {
            DispatchQueue.main.async { result(FlutterError(code: "PDF_ERROR", message: error.localizedDescription, details: nil)) }
          }
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func failure(_ message: String) -> NSError {
    NSError(domain: "YourPDF", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
  }
  private func document(_ path: String) throws -> PDFDocument {
    guard let doc = PDFDocument(url: URL(fileURLWithPath: path)), !doc.isLocked, doc.pageCount > 0 else {
      throw failure("Unable to open this PDF. It may be damaged or password-protected.")
    }
    return doc
  }
  private func page(_ doc: PDFDocument, _ index: Int) throws -> PDFPage {
    guard index >= 0, index < doc.pageCount, let page = doc.page(at: index) else { throw failure("Page is out of range.") }
    return page
  }
  private func execute(_ call: FlutterMethodCall) throws -> Any? {
    guard let args = call.arguments as? [String: Any] else { throw failure("Invalid request.") }
    switch call.method {
    case "pageCount":
      return try document(args["path"] as! String).pageCount
    case "render":
      let doc = try document(args["path"] as! String)
      let p = try page(doc, args["index"] as! Int)
      let image = thumbnail(p, maxSize: args["width"] as! Int)
      guard let bytes = image.pngData() else { throw failure("Unable to render page.") }
      return FlutterStandardTypedData(bytes: bytes)
    case "assemble":
      let specs = args["pages"] as! [[String: Any]]
      guard !specs.isEmpty else { throw failure("No pages selected.") }
      let output = PDFDocument()
      var sourceDocs: [PDFDocument] = []
      var exportedMarkCount = 0
      var exportedVectorCount = 0
      for spec in specs {
        // A fresh source permits duplicates without mutating a previously inserted page.
        let source = try document(spec["path"] as! String)
        sourceDocs.append(source)
        let sourcePage = try page(source, spec["index"] as! Int)
        sourcePage.rotation = (sourcePage.rotation + (spec["turns"] as! Int) * 90) % 360
        let exportedMarks = spec["marks"] as? [[String: Any]] ?? []
        print("YourPDF assemble marks count=\(exportedMarks.count)")
        for rawMark in exportedMarks {
          addMark(rawMark, to: sourcePage)
          exportedMarkCount += 1
          if let kind = rawMark["kind"] as? String, kind == "ink" || kind == "signature" {
            exportedVectorCount += 1
          }
        }
        output.insert(sourcePage, at: output.pageCount)
      }
      let saved = withExtendedLifetime(sourceDocs) {
        output.write(to: URL(fileURLWithPath: args["output"] as! String))
      }
      guard saved else { throw failure("Unable to save PDF.") }
      return ["marks": exportedMarkCount, "vectors": exportedVectorCount]
    case "imagesToPdf":
      let paths = args["images"] as! [String]
      guard !paths.isEmpty else { throw failure("No images selected.") }
      let a4 = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
      let renderer = UIGraphicsPDFRenderer(bounds: a4)
      try renderer.writePDF(to: URL(fileURLWithPath: args["output"] as! String)) { context in
        for path in paths {
          autoreleasepool {
            guard let image = UIImage(contentsOfFile: path) else { return }
            context.beginPage()
            draw(image, in: a4.insetBy(dx: 12, dy: 12))
          }
        }
      }
      let generated = try document(args["output"] as! String)
      guard generated.pageCount == paths.count else { throw failure("An image could not be decoded.") }
      return nil
    case "rasterize":
      let input = try document(args["path"] as! String)
      let maxSize = args["width"] as! Int
      let quality = CGFloat(args["quality"] as! Int) / 100
      let a4 = args["a4"] as? Bool ?? false
      let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595.28, height: 841.89))
      try renderer.writePDF(to: URL(fileURLWithPath: args["output"] as! String)) { context in
        for index in 0..<input.pageCount {
          autoreleasepool {
            guard let p = input.page(at: index) else { return }
            let original = p.bounds(for: .mediaBox)
            let bounds = a4 ? CGRect(x: 0, y: 0, width: 595.28, height: 841.89) :
                CGRect(origin: .zero, size: original.size)
            let rendered = thumbnail(p, maxSize: maxSize)
            let image = rendered.jpegData(compressionQuality: quality).flatMap { UIImage(data: $0) } ?? rendered
            context.beginPage(withBounds: bounds, pageInfo: [:])
            draw(image, in: bounds)
          }
        }
      }
      guard try document(args["output"] as! String).pageCount == input.pageCount else { throw failure("Could not process every page.") }
      return nil
    default:
      throw failure("Operation is not supported.")
    }
  }
  private func addMark(_ mark: [String: Any], to page: PDFPage) {
    let media = page.bounds(for: .mediaBox)
    let argb = (mark["color"] as? NSNumber)?.uint32Value ?? 0xff241b4b
    let color = UIColor(
      red: CGFloat((argb >> 16) & 0xff) / 255,
      green: CGFloat((argb >> 8) & 0xff) / 255,
      blue: CGFloat(argb & 0xff) / 255,
      alpha: 1
    )
    let points = (mark["points"] as? [[String: Any]] ?? []).compactMap { point -> CGPoint? in
      guard let x = (point["x"] as? NSNumber)?.doubleValue,
            let y = (point["y"] as? NSNumber)?.doubleValue else { return nil }
      return CGPoint(x: media.minX + CGFloat(x) * media.width,
                     y: media.minY + (1 - CGFloat(y)) * media.height)
    }

    if mark["kind"] as? String == "text" {
      guard let text = mark["text"] as? String, !text.isEmpty, let origin = points.first else { return }
      let bounds = CGRect(x: origin.x, y: origin.y - 20,
                          width: min(media.maxX - origin.x, max(150, CGFloat(text.count) * 9)),
                          height: 26)
      let note = PDFAnnotation(bounds: bounds, forType: .freeText, withProperties: nil)
      note.contents = text
      note.shouldPrint = true
      note.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
      note.fontColor = color
      page.addAnnotation(note)
      return
    }

    guard points.count > 1,
          let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
          let minY = points.map(\.y).min(), let maxY = points.map(\.y).max() else { return }
    let annotationBounds = CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
      .insetBy(dx: -4, dy: -4)
    let path = UIBezierPath()
    for (index, point) in points.enumerated() {
      let local = CGPoint(x: point.x - annotationBounds.minX,
                          y: point.y - annotationBounds.minY)
      if index == 0 { path.move(to: local) } else { path.addLine(to: local) }
    }
    let ink = PDFAnnotation(bounds: annotationBounds, forType: .ink, withProperties: nil)
    ink.color = color
    ink.shouldPrint = true
    let border = PDFBorder()
    border.lineWidth = 3
    ink.border = border
    ink.add(path)
    page.addAnnotation(ink)
    print("YourPDF ink annotation points=\(points.count) print=\(ink.shouldPrint) bounds=\(ink.bounds)")
  }

  private func thumbnail(_ page: PDFPage, maxSize: Int) -> UIImage {
    let bounds = page.bounds(for: .mediaBox)
    let scale = CGFloat(max(64, min(2400, maxSize))) / max(1, max(bounds.width, bounds.height))
    return page.thumbnail(of: CGSize(width: max(1, bounds.width * scale), height: max(1, bounds.height * scale)), for: .mediaBox)
  }
  private func draw(_ image: UIImage, in bounds: CGRect) {
    let ratio = min(bounds.width / max(1, image.size.width), bounds.height / max(1, image.size.height))
    let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
    image.draw(in: CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                          width: size.width, height: size.height))
  }
}
