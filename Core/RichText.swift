import SwiftUI
import UIKit
import QuickLook

struct RichText: View {
    let source: String
    init(_ source: String) { self.source = source }

    var body: some View {
        let parts = source.components(separatedBy: "```")
        VStack(alignment: .leading, spacing: 10) {
            ForEach(parts.indices, id: \.self) { index in
                if index % 2 == 1 {
                    let code = parts[index].hasPrefix("python\n") ? String(parts[index].dropFirst(7)) : parts[index]
                    ScrollView(.horizontal) {
                        Text(code.trimmingCharacters(in: .newlines))
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(10)
                    }
                    .background(ThemeManager.elevated, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                } else {
                    let line = parts[index].trimmingCharacters(in: .newlines)
                    if !line.isEmpty { textBlock(line) }
                }
            }
        }
    }

    @ViewBuilder private func textBlock(_ text: String) -> some View {
        let lines = text.components(separatedBy: .newlines)
        let tableStart = lines.firstIndex { $0.hasPrefix("|") && $0.hasSuffix("|") }
        if let tableStart {
            let leading = lines.prefix(tableStart).joined(separator: "\n")
            let table = lines.dropFirst(tableStart).prefix { $0.hasPrefix("|") && $0.hasSuffix("|") }
            let trailing = lines.dropFirst(tableStart + table.count).joined(separator: "\n")
            if !leading.isEmpty { Text(render(leading)).textSelection(.enabled) }
            ScrollView(.horizontal) {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 0) {
                    let rows = table.filter { $0.contains(where: { $0 != "|" && $0 != "-" && $0 != ":" && !$0.isWhitespace }) }
                    ForEach(Array(rows.enumerated()), id: \.offset) { row in
                        GridRow {
                            let fields = row.element.dropFirst().dropLast().components(separatedBy: "|")
                            ForEach(fields.indices, id: \.self) { index in
                                Text(render(fields[index].trimmingCharacters(in: .whitespaces)))
                                    .font(.subheadline.weight(row.offset == 0 ? .semibold : .regular))
                                    .padding(.vertical, 7)
                            }
                        }
                        Divider()
                    }
                }
                .padding(.horizontal, 10)
            }
            .background(ThemeManager.elevated, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            if !trailing.isEmpty { Text(render(trailing)).textSelection(.enabled) }
        } else {
            Text(render(text)).textSelection(.enabled)
        }
    }

    private func render(_ input: String) -> AttributedString {
        let normalized = input.replacingOccurrences(of: #"\("#, with: "$")
            .replacingOccurrences(of: #"\)"#, with: "$")
            .replacingOccurrences(of: #"\["#, with: "$")
            .replacingOccurrences(of: #"\]"#, with: "$")
            .replacingOccurrences(of: "$$", with: "$")
        let pieces = normalized.components(separatedBy: "$")
        guard pieces.count % 2 == 1 else { return AttributedString(input) }
        return AttributedString(pieces.enumerated().map { $0.offset.isMultiple(of: 2) ? $0.element : InlineMath.format($0.element) }.joined())
    }
}

struct AttachmentList: View {
    var names: [String]
    @State private var preview: URL?

    var body: some View {
        ForEach(Array(Set(names)).sorted(), id: \.self) { name in
            if let url = try? ImportService.attachmentURL(name),
               FileManager.default.fileExists(atPath: url.path) {
                if ["jpg", "jpeg", "png", "heic", "tiff"].contains(url.pathExtension.lowercased()),
                   let photo = UIImage(contentsOfFile: url.path) {
                    Button { preview = url } label: {
                        Image(uiImage: photo).resizable().scaledToFit().frame(maxHeight: 240)
                    }
                    .accessibilityLabel("Открыть изображение")
                } else {
                    Button { preview = url } label: {
                        Label(String(name.dropFirst(37)), systemImage: "paperclip")
                    }
                }
            }
        }
        .quickLookPreview($preview)
    }
}
