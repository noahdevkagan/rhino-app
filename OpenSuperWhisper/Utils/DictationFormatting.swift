import Foundation

enum CleanupMode {
    case verbatim, formatOnly, ai
}

/// Formatting without a generative model. Keep the speaker's words in order, including
/// list labels. Only explicit punctuation commands can consume words.
enum DictationFormatting {
    static func apply(_ input: String, language: String) -> String {
        guard language == "en" || language == "it" else { return input }
        let italian = language == "it"
        let marked = italian ? italianPunctuation(input) : SpokenPunctuation.apply(input)
        let quotePattern = italian
            ? #"(?i)\bapri (?:le )?virgolette\b[,:.]*\s+(.+?)\s+chiudi (?:le )?virgolette\b"#
            : #"(?i)\bopen quote\b[,:.]*\s+(.+?)\s+close quote\b"#
        let quoted = marked.replacingOccurrences(of: quotePattern, with: "“$1”", options: .regularExpression)
        // A colon after a speech verb and one complete sentence give us both
        // boundaries. Don't guess at indirect speech or where a longer quote ends.
        let directSpeech = italian
            ? #"(?i)(\b(?:ha detto|ha risposto|disse|rispose):\s+)(\p{L}[^\n.!?“”«»"]*[.!?])$"#
            : #"(?i)(\b(?:said|replied):\s+)(\p{L}[^\n.!?“”«»"]*[.!?])$"#
        let prose = quoted.replacingOccurrences(of: directSpeech, with: "$1“$2”", options: .regularExpression)
        let lines = prose.components(separatedBy: "\n").map { line -> String in
            let listed = list(line, italian: italian)
            guard listed == line, line.count >= MessageLayout.minChars,
                  !line.hasPrefix("- "), !line.hasPrefix("• ") else { return listed }
            let layout = MessageLayout.paragraphs(in: line, italian: italian).joined(separator: "\n\n")
            // The sentence tokenizer can skip standalone symbols. Never sacrifice
            // content for a paragraph break, even for pasted code or emoji.
            return layout.filter { !$0.isWhitespace } == line.filter { !$0.isWhitespace } ? layout : line
        }
        return lines.joined(separator: "\n")
    }

    // Require a sequence, not a lone "first" or "second". An ordinal must
    // start a clause and have a pause ("Primo, ... Secondo, ...").
    private static func list(_ line: String, italian: Bool) -> String {
        let labels = italian
            ? ["primo", "secondo", "terzo", "quarto", "quinto", "sesto", "settimo", "ottavo", "nono", "decimo"]
            : ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth"]
        let bullet = italian ? "punto elenco" : "bullet(?: point)?"
        let pattern = #"(?i)(?:(?:^|(?<=[.!?:;,])[ \t]+)("# + labels.joined(separator: "|")
            + #")(?=[,:]\s+)|(?:^|[ \t]+)"# + bullet + #"[,:.]?\s+)(?=\S)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return line }
        let matches = regex.matches(in: line, range: NSRange(line.startIndex..., in: line))
        guard matches.count >= 2 else { return line }
        let explicit = matches[0].range(at: 1).location == NSNotFound
        for (index, match) in matches.enumerated() {
            if let range = Range(match.range(at: 1), in: line) {
                guard !explicit, index < labels.count, line[range].lowercased() == labels[index] else { return line }
            } else if !explicit { return line }
        }
        let result = NSMutableString(string: line)
        for match in matches.reversed() {
            let range = match.range
            let label = explicit ? "" : result.substring(with: match.range(at: 1))
            result.replaceCharacters(in: range, with: (range.location == 0 ? "" : "\n") + "- " + label)
        }
        return result as String
    }

    private static let commands = try! NSRegularExpression(
        pattern: #"(?i)([.,!?;:]*)[ \t]+(punto e virgola|punto interrogativo|punto esclamativo|punto e a capo|punto|virgola|due punti|a capo|nuova riga|nuovo paragrafo)\b([.,!?;:]*)"#)

    static func italianPunctuation(_ text: String) -> String {
        let source = text as NSString
        let matches = commands.matches(in: text, range: NSRange(location: 0, length: source.length))
        guard !matches.isEmpty else { return text }
        let result = NSMutableString(string: text)
        for match in matches.reversed() {
            let word = source.substring(with: match.range(at: 2)).lowercased()
            let start = match.range.location
            let end = NSMaxRange(match.range)
            guard start > 0 else { continue }
            let pre = source.substring(with: match.range(at: 1))
            let post = source.substring(with: match.range(at: 3))
            // "il punto", "a capo del team", "due virgola cinque" and
            // "a questo punto" are prose, even when followed by a pause.
            let prefix = source.substring(with: NSRange(location: max(0, start - 32), length: min(32, start)))
            if prefix.range(of: #"(?i)\b(il|la|un|una|al|sul|del|dal|in|per|ogni|questo|quel|quale|primo|secondo|terzo|parola|numero|segno|di|nessun|altro|ultimo|mio|tuo|suo|tale|a)$"#,
                            options: .regularExpression) != nil { continue }
            let following = source.substring(with: NSRange(location: end, length: min(20, source.length - end)))
            let mark: String
            switch word {
            case "punto":
                if following.range(of: #"(?i)^\s+(elenco|di|che|in|per|sul|della)\b"#, options: .regularExpression) != nil { continue }
                guard end == source.length || post.contains(".") || !pre.isEmpty ||
                        following.range(of: #"(?i)^\s+a capo\b"#, options: .regularExpression) != nil else { continue }
                mark = "."
            case "virgola":
                if prefix.range(of: #"(?i)\b(\d+|zero|uno|due|tre|quattro|cinque|sei|sette|otto|nove|dieci)$"#,
                                options: .regularExpression) != nil { continue }
                mark = ","
            case "due punti":
                guard !pre.isEmpty && !post.isEmpty else { continue }
                mark = ":"
            case "punto e virgola": mark = ";"
            case "punto interrogativo": mark = "?"
            case "punto esclamativo": mark = "!"
            default:
                if word == "a capo", following.range(of: #"(?i)^\s+(di|del|dei|della|delle|dello|degli)\b"#,
                                                     options: .regularExpression) != nil { continue }
                let stop = word == "punto e a capo" ? "." : pre
                let gap = word == "nuovo paragrafo" ? "\n\n" : "\n"
                var next = end
                while next < result.length && result.character(at: next) == 32 { next += 1 }
                capitalizeNextLetter(in: result, at: next)
                result.replaceCharacters(in: NSRange(location: start, length: next - start),
                                         with: stop + (next == result.length ? "" : gap))
                continue
            }
            if [".", "?", "!"].contains(mark) {
                var next = end
                while next < result.length && result.character(at: next) == 32 { next += 1 }
                capitalizeNextLetter(in: result, at: next)
            }
            result.replaceCharacters(in: match.range, with: mark)
        }
        return result as String
    }

    private static func capitalizeNextLetter(in text: NSMutableString, at index: Int) {
        guard index < text.length else { return }
        let range = text.rangeOfComposedCharacterSequence(at: index)
        let letter = text.substring(with: range)
        if letter.first?.isLowercase == true {
            text.replaceCharacters(in: range, with: letter.uppercased())
        }
    }
}
