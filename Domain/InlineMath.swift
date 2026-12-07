import Foundation

enum InlineMath {
    static func format(_ source: String) -> String {
        var text = source
        let macros = [#"\cdot"#: "·", #"\times"#: "×", #"\div"#: "÷", #"\leq"#: "≤",
                      #"\geq"#: "≥", #"\ne"#: "≠", #"\pi"#: "π", #"\sin"#: "sin ",
                      #"\cos"#: "cos ", #"\tan"#: "tan ", #"\circ"#: "°", #"\left"#: "",
                      #"\right"#: "", #"\alpha"#: "α", #"\beta"#: "β", #"\infty"#: "∞"]
        for (command, rendered) in macros.sorted(by: { $0.key.count > $1.key.count }) {
            text = text.replacingOccurrences(of: command, with: rendered)
        }
        let replacements: [(String, ([String]) -> String)] = [
            (#"\\frac\{([^{}]+)\}\{([^{}]+)\}"#, { parts in
                let top = parts[0]
                let bottom = parts[1]
                if let raised = digits(top, superscript: true), let lowered = digits(bottom, superscript: false) {
                    return raised + "⁄" + lowered
                }
                return "(\(top))⁄(\(bottom))"
            }),
            (#"\\sqrt(?:\[([0-9]+)\])?\{([^{}]+)\}"#, { parts in
                let prefix = digits(parts[0], superscript: true) ?? parts[0]
                return prefix + "√(" + parts[1] + ")"
            }),
            (#"\^\{([^{}]+)\}|\^([0-9°+-])"#, { parts in
                let value = parts[0].isEmpty ? parts[1] : parts[0]
                return value == "°" ? value : digits(value, superscript: true) ?? "^(\(value))"
            }),
            (#"_\{([^{}]+)\}|_([0-9])"#, { parts in
                let value = parts[0].isEmpty ? parts[1] : parts[0]
                return digits(value, superscript: false) ?? "_(\(value))"
            })
        ]
        for (pattern, replacement) in replacements {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let original = text as NSString
            for match in regex.matches(in: text, range: NSRange(location: 0, length: original.length)).reversed() {
                let groups = (1..<match.numberOfRanges).map {
                    match.range(at: $0).location == NSNotFound ? "" : original.substring(with: match.range(at: $0))
                }
                if let range = Range(match.range, in: text) {
                    text.replaceSubrange(range, with: replacement(groups))
                }
            }
        }
        return text.replacingOccurrences(of: "{,}", with: ",")
    }

    private static func digits(_ source: String, superscript: Bool) -> String? {
        let map = Dictionary(uniqueKeysWithValues: zip("0123456789+-", superscript ? "⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻" : "₀₁₂₃₄₅₆₇₈₉₊₋"))
        let chars = source.compactMap { map[$0] }
        return chars.count == source.count ? String(chars) : nil
    }
}

