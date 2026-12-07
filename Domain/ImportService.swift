import Foundation
import PDFKit
import Vision
import UIKit

enum ImportService {
    enum Failure: LocalizedError {
        case noContent, tooLarge
        var errorDescription: String? {
            switch self {
            case .noContent: "В выбранных файлах не найдено заданий."
            case .tooLarge: "Размер файла превышает 50 МБ."
            }
        }
    }

    struct Draft: Identifiable {
        var question: Question
        var id: String { question.id }
        var original: URL? = nil
    }

    struct Material {
        var drafts: [Draft]
        var title: String
        var rules: ExamRules?
    }

    static func scan(_ url: URL, subject: Subject, year: Int) throws -> Material {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let title = url.deletingPathExtension().lastPathComponent
        if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
            let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey]
            let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys,
                                                            options: [.skipsHiddenFiles, .skipsPackageDescendants])
            var files: [URL] = []
            while let child = enumerator?.nextObject() as? URL {
                let info = try child.resourceValues(forKeys: Set(keys))
                if info.isSymbolicLink == true { enumerator?.skipDescendants(); continue }
                if info.isRegularFile == true { files.append(child) }
            }
            let documents = files.filter { ["pdf", "txt", "json", "csv"].contains($0.pathExtension.lowercased()) }
            let images = files.filter { ["jpg", "jpeg", "png", "heic", "tiff"].contains($0.pathExtension.lowercased()) }
            let primary = documents.isEmpty ? images : documents
            let materials = try primary.sorted { $0.path < $1.path }.map {
                try scan($0, subject: subject, year: year)
            }
            let extras = documents.isEmpty ? files.filter { !images.contains($0) } : files.filter { !documents.contains($0) }
            let attachments = try extras.map(copy)
            var drafts = materials.flatMap(\.drafts)
            for index in drafts.indices { drafts[index].question.attachments += attachments }
            guard !drafts.isEmpty else { throw Failure.noContent }
            return Material(drafts: drafts, title: title, rules: materials.count == 1 ? materials.first?.rules : nil)
        }

        guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 50 * 1024 * 1024 else {
            throw Failure.tooLarge
        }
        let notes: [Question]
        let rules: ExamRules?
        var original: URL?
        switch url.pathExtension.lowercased() {
        case "json":
            let data = try Data(contentsOf: url)
            if let set = try? JSONDecoder().decode(QuestionSet.self, from: data) {
                notes = set.questions
                rules = set.rules
            } else {
                notes = try ImportParser.decodeQuestions(data, subject: subject, year: year, label: title)
                rules = nil
            }
        case "csv":
            let plain = try String(contentsOf: url, encoding: .utf8)
            notes = try ImportParser.parseCSV(plain, subject: subject, year: year, label: title)
            rules = nil
        case "txt":
            let plain = try String(contentsOf: url, encoding: .utf8)
            notes = ImportParser.parseText(plain, subject: subject, year: year, label: title)
            rules = nil
        case "pdf":
            guard let document = PDFDocument(url: url), document.pageCount > 0 else { throw Failure.noContent }
            let pages = (0..<document.pageCount).compactMap { index -> String? in
                guard let page = document.page(at: index) else { return nil }
                if let value = page.string, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return value }
                let thumbnail = page.thumbnail(of: CGSize(width: 1800, height: 2400), for: .mediaBox)
                guard let image = thumbnail.cgImage else { return nil }
                return try? recognize(VNImageRequestHandler(cgImage: image))
            }
            notes = ImportParser.parseText(pages.joined(separator: "\n"), subject: subject, year: year, label: title)
            original = url
            rules = nil
        case "jpg", "jpeg", "png", "heic", "tiff":
            let plain = (try? recognize(VNImageRequestHandler(url: url))) ?? ""
            notes = ImportParser.parseText(plain, subject: subject, year: year, label: title)
            original = url
            rules = nil
        default:
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let attachment = try original.map(copy)
        let drafts = notes.map { note in
            var question = note
            question.id = UUID().uuidString
            question.verified = false
            question.permission = ""
            question.attachments = attachment.map { [$0] } ?? []
            return Draft(question: question, original: original)
        }
        guard !drafts.isEmpty else { throw Failure.noContent }
        return Material(drafts: drafts, title: title, rules: rules)
    }

    static func recognize(_ handler: VNImageRequestHandler) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["ru-RU", "en-US"]
        try handler.perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    static func attachmentURL(_ name: String) throws -> URL {
        guard name == URL(fileURLWithPath: name).lastPathComponent else { throw CocoaError(.fileReadInvalidFileName) }
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                              appropriateFor: nil, create: true).appendingPathComponent("Attachments", isDirectory: true)
        return root.appendingPathComponent(name)
    }

    static func copy(_ source: URL) throws -> String {
        guard (try source.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 50 * 1024 * 1024 else {
            throw Failure.tooLarge
        }
        let name = UUID().uuidString + "-" + source.lastPathComponent
        let destination = try attachmentURL(name)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: source, to: destination)
        return name
    }
}
