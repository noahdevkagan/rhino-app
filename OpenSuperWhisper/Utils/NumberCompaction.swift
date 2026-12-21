import Foundation

/// Output preferences are strings on disk so unknown future values fall back to Smart.
enum NumberFormattingStyle: String, CaseIterable, Identifiable {
    case smart, digits, spoken

    var id: String { rawValue }
    var title: String {
        switch self {
        case .smart: return "Smart"
        case .digits: return "Prefer digits"
        case .spoken: return "Keep as spoken"
        }
    }
    var hint: String {
        switch self {
        case .smart: return "English numbers: point seven → 0.7; seven items → 7 items. Common idioms stay words."
        case .digits: return "English number words use digits, including seven → 7, ten thirty → 10:30, twenty twenty five → 2025 and spoken phone numbers. Common idioms stay words."
        case .spoken: return "Keep numbers as the speech recognizer writes them. It may already use digits."
        }
    }
}

/// Local English number formatting, independent of the optional cleanup model.
/// Ambiguous sequences, idioms and identifiers are left untouched.
enum NumberCompaction {
    private static let units: [String: Int] = [
        "zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
        "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11,
        "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15,
        "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19,
    ]
    private static let tens: [String: Int] = [
        "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50,
        "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90,
    ]
    private static let magnitudes: [String: Int] = [
        "hundred": 100, "thousand": 1_000, "million": 1_000_000, "billion": 1_000_000_000,
    ]

    static let numberWord = "(?:zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million|billion)"
    /// A run of number words separated by spaces or hyphens.
    private static let phraseRegex = try! NSRegularExpression(
        pattern: "(?i)\\b\(numberWord)(?:[ \t-]+(?:and[ \t-]+)?\(numberWord))*\\b")
    /// Digits followed by a spoken/spaced meridiem: "4 p. m.", "10 pm", "7 a.m."
    private static let meridiemRegex = try! NSRegularExpression(
        pattern: "(?i)\\b(\\d{1,2}(?::\\d{2})?)\\s*([ap])\\.?\\s?m\\.?(?=[^\\w]|$)")
    /// "X percent" (digits) → "X%"
    private static let percentRegex = try! NSRegularExpression(
        pattern: "(?i)\\b(\\d+(?:\\.\\d+)?)\\s+percent\\b")

    static func apply(_ text: String, style: NumberFormattingStyle = .smart) -> String {
        guard style != .spoken else { return text }
        var result = compactDecimals(in: text)
        if style == .digits {
            // Ordinals go first so "twenty first" never becomes "20 first".
            result = compactOrdinals(in: result)
            result = compactArticleMagnitudes(in: result)
        }
        result = compactSpelledNumbers(in: result, style: style)
        result = percentRegex.stringByReplacingMatches(
            in: result, range: NSRange(result.startIndex..., in: result), withTemplate: "$1%")
        result = replace(meridiemRegex, in: result, protectPhrases: false) { m, _, after in
            // The last dot doubles as sentence punctuation before the next sentence.
            let next = after.drop(while: \.isWhitespace).first
            let period = m[0].hasSuffix(".") && next?.isUppercase == true ? "." : ""
            return "\(m[1])\(m[2].lowercased())m" + period
        }
        return result
    }

    private static let digitWord = "(?:zero|one|two|three|four|five|six|seven|eight|nine|[0-9]+)"
    private static let decimalRegex = try! NSRegularExpression(pattern:
        "(?i)\\b(?:(minus|negative)[ \\t]+)?"
        + "(?:((?:" + numberWord + "(?:[ \\t-]+(?:and[ \\t-]+)?" + numberWord + ")*)|[0-9]+)[ \\t]+)?"
        + "point[ \\t]+(" + digitWord + "(?:[ \\t-]+" + digitWord + ")*)\\b")

    /// Preserve each fractional digit as text, including zeros and long sequences;
    /// floating-point arithmetic would round exactly the numbers users are dictating.
    private static func compactDecimals(in text: String) -> String {
        replace(decimalRegex, in: text) { groups, before, after in
            // A regex may find a second, overlapping decimal after rejecting the
            // first. Never convert the tail of a dotted/version-like sequence.
            guard before.range(of: "(?:" + numberWord + "|[0-9])[ \\t-]+$",
                               options: [.regularExpression, .caseInsensitive]) == nil else { return groups[0] }
            // An unsupported continuation is not a smaller valid decimal. A lone magnitude is
            // the usual way to say a large figure: "three point five million" → "3.5 million".
            guard matches("^[ \\t-]+(?:" + numberWord + "|point)\\b", after) == false
                    || matches("^[ \\t]+(?:thousand|million|billion)\\b(?![ \\t-]+(?:and[ \\t-]+)?"
                               + numberWord + "\\b)", after) else { return groups[0] }
            if isAtOnePoint(integer: groups[2], fraction: groups[3], before: before, after: after) {
                return groups[0]
            }
            // Without a leading number, "point" is usually the noun: "at that point two
            // people left", "my point two". Only a bare "point" in number position decimalizes.
            if groups[2].isEmpty, groups[1].isEmpty, isNounPoint(before: before, fraction: groups[3], after: after) {
                return groups[0]
            }
            let integer: String
            if groups[2].isEmpty {
                integer = "0"
            } else if groups[2].allSatisfy({ $0.isASCII && $0.isNumber }) {
                integer = groups[2]
            } else if let value = parsePhrase(groups[2]) {
                integer = String(value)
            } else {
                return groups[0]
            }
            let fractional = groups[3].lowercased()
                .split(whereSeparator: { $0.isWhitespace || $0 == "-" })
                .map { units[String($0)].map(String.init) ?? String($0) }.joined()
            return (groups[1].isEmpty ? "" : "-") + integer + "." + fractional
        }
    }

    private static let nounPointModifiers = "the|that|this|which|what|whose|a|an|some|any|every|each|no|my|your|his|her|its|our|their|good|great|fair|valid|main|key|turning|breaking|boiling|starting|sore|high|low|end|same|different|other|another|whole|focal|vantage|entry|exit|data|talking|selling|pressure|pain|price|bullet|match|set|game|power|one"
    private static let countNounsAfterPoint = "people|persons|things|items|ways|reasons|options|questions|ideas|guys|kids|men|women|teams|customers|users"

    private static func matches(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Words that can follow "at one point two" when it is a value: a unit, or the next part
    /// of the sentence ("trading at one point two today", "at one point five and rising").
    private static let afterValueWords = "percent|percentage|basis|x|times|thousand|million|billion|trillion|dollars?|bucks|cents|euros?|pounds?|degrees|seconds|minutes|hours|miles|meters|metres|kilometers|kilometres|kilos|kilograms|grams|inches|feet|volts|amps|watts|gigahertz|megahertz|per|and|or|but|to|in|on|for|with|from|versus|right|now|today|yesterday|currently|instead"

    /// "At one point two people left" is a moment and a count, not 1.2 people.
    private static func isAtOnePoint(integer: String, fraction: String,
                                     before: String, after: String) -> Bool {
        guard ["one", "1"].contains(integer.lowercased()),
              !fraction.contains(where: { $0.isWhitespace || $0 == "-" }),
              matches("\\bat[ \\t]+$", before), matches("^[ \\t]+[a-z]", after) else { return false }
        // Opening a sentence, "at one point two million people joined" is the moment too.
        if matches("(?:^|[.!?\\n])[ \\t]*at[ \\t]+$", before),
           matches("^[ \\t]+(?:thousand|million|billion)\\b", after) { return true }
        return !matches("^[ \\t]+(?:" + afterValueWords + ")\\b", after)
    }

    private static func isNounPoint(before: String, fraction: String, after: String) -> Bool {
        // A label opening a clause: "Point one is price, and point two is quality."
        if matches("(?:^|[.!?,;:\\n]|\\band)[ \\t]*$", before),
           matches("^(?::|[ \\t]+(?:is|was)\\b)", after) { return true }
        if before.range(of: "\\b(?:" + nounPointModifiers + ")[ \\t]+$",
                        options: [.regularExpression, .caseInsensitive]) != nil { return true }
        // "point two people": a single digit followed by a count noun is a count, not 0.2.
        let digits = fraction.split(whereSeparator: { $0.isWhitespace || $0 == "-" })
        return digits.count == 1
            && after.range(of: "^[ \\t]+(?:" + countNounsAfterPoint + ")\\b",
                           options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func parsePhrase(_ phrase: String, style: NumberFormattingStyle = .smart) -> Int? {
        let tokens = phrase.lowercased().split(whereSeparator: { $0.isWhitespace || $0 == "-" }).map(String.init)
        for (index, token) in tokens.enumerated() where token == "and" {
            guard index > 0, magnitudes[tokens[index - 1]] != nil else { return nil }
        }
        return parse(tokens.filter { $0 != "and" }, style: style)
    }

    /// Comparison only. Normalize ordinary quantities even when Smart would
    /// keep the words ("send five"), without guessing years or phone numbers.
    static func comparisonText(_ text: String) -> String {
        let numbers = replace(phraseRegex, in: compactDecimals(in: text), protectPhrases: false) { m, _, _ in
            guard let value = parsePhrase(m[0]), magnitudes[m[0].lowercased()] == nil else { return m[0] }
            return String(value)
        }
        return replace(ordinalRegex, in: numbers, protectPhrases: false) { m, _, _ in
            guard let unit = ordinalUnits[m[2].lowercased()] else { return m[0] }
            let n = (tens[m[1].lowercased()] ?? 0) + unit
            return String(n) + ordinalSuffix(n)
        }
    }

    /// A small cleanup model can ignore the preservation instruction. In Keep as
    /// spoken mode, reject that cleanup rather than silently changing number words
    /// to digits (or changing numeric values). Casing and ordinary punctuation may vary.
    static func preservesNumberRepresentation(input: String, output: String) -> Bool {
        func tokens(_ text: String) -> [String] {
            let regex = numberTokenRegex
            return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
                .map { (text as NSString).substring(with: $0.range).lowercased() }
        }
        return tokens(input) == tokens(output)
    }

    private static let numberTokenRegex = try! NSRegularExpression(
        pattern: "(?i)(?<!\\w)(?:-?[0-9]+(?:[.,:/][0-9]+)*%?|" + numberWord + "|minus|negative|point)(?!\\w)")

    /// Replace spelled-number phrases with digits, when they qualify (see rules
    /// in the type comment). Grouped with thousands separators from 10,000 up —
    /// "42,000" reads like a person typed it; "1200" stays compact.
    private static func compactSpelledNumbers(in text: String, style: NumberFormattingStyle) -> String {
        replace(phraseRegex, in: text) { m, before, after in
            let phrase = m[0]
            let tokens = phrase.lowercased()
                .replacingOccurrences(of: "-", with: " ")
                .split(whereSeparator: { $0.isWhitespace }).map(String.init)
            let words = tokens.filter { $0 != "and" }
            // A magnitude with no count is prose or a title, not a figure: "thanks a
            // million", "Million Dollar Weekend", "a hundred times better".
            if words.count == 1, magnitudes[words[0]] != nil { return phrase }
            guard qualifies(words, before: before, after: after, style: style) else { return phrase }
            guard let value = parsePhrase(phrase, style: style) else {
                if style == .digits,
                   let literal = digitsFallback(words: words, tokens: tokens, phrase: phrase, after: after) {
                    return literal
                }
                return phrase
            }
            return format(value)
        }
    }

    /// Prefer digits is an explicit opt-in, so phrases Smart leaves alone because they
    /// are not one well-formed number still get digits: clock times ("ten thirty" →
    /// 10:30), spoken years ("twenty twenty five" → 2025, "nineteen ninety nine" →
    /// 1999) and digit runs such as phone numbers ("five five five one two one two"
    /// → 5551212). Anything with "and" or a hyphen is prose and stays.
    private static func digitsFallback(words: [String], tokens: [String],
                                       phrase: String, after: String) -> String? {
        guard tokens == words, words.count >= 2 else { return nil }
        // Three or more digits: "four five minutes" is "four, five", not 45.
        if words.count >= 3, !phrase.contains("-"), words.allSatisfy({ (units[$0] ?? 10) < 10 }) {
            return words.map { String(units[$0]!) }.joined()
        }
        guard let first = parse([words[0]], style: .digits),
              let rest = parse(Array(words[1...]), style: .digits) else { return nil }
        if (1...12).contains(first), (10...59).contains(rest) {
            // "ten thirty people" is neither a time nor a year.
            guard after.range(of: "^\\s+(?:" + quantities + ")\\b",
                              options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
            return String(format: "%d:%02d", first, rest)
        }
        if (10...29).contains(first), (10...99).contains(rest) {
            return String(first * 100 + rest)
        }
        return nil
    }

    private static let articleMagnitudeRegex = try! NSRegularExpression(pattern:
        "(?i)\\b(?:a|an)[ \\t]+((?:hundred|thousand|million|billion)(?:[ \\t-]+(?:and[ \\t-]+)?"
        + numberWord + ")*)\\b")

    /// "a hundred people" → "100 people" once the user asked for digits. A bare
    /// magnitude used as a figure of speech or an adjective stays a word: "thanks a
    /// million", "a million dollar idea", "a hundred times better".
    private static func compactArticleMagnitudes(in text: String) -> String {
        replace(articleMagnitudeRegex, in: text) { m, _, after in
            let words = m[1].lowercased().replacingOccurrences(of: "-", with: " ")
                .split(whereSeparator: { $0.isWhitespace }).map(String.init).filter { $0 != "and" }
            if words.count == 1 {
                guard after.range(of: "^[ \\t]+(?:(?!times\\b)[a-z]+s|people|men|women|children|feet|of|percent)\\b",
                                  options: [.regularExpression, .caseInsensitive]) != nil else { return m[0] }
            }
            guard let value = parsePhrase("one " + m[1], style: .digits) else { return m[0] }
            return format(value)
        }
    }

    private static let ordinalUnits: [String: Int] = [
        "first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6,
        "seventh": 7, "eighth": 8, "ninth": 9, "tenth": 10, "eleventh": 11, "twelfth": 12,
        "thirteenth": 13, "fourteenth": 14, "fifteenth": 15, "sixteenth": 16,
        "seventeenth": 17, "eighteenth": 18, "nineteenth": 19, "twentieth": 20,
        "thirtieth": 30, "fortieth": 40, "fiftieth": 50, "sixtieth": 60,
        "seventieth": 70, "eightieth": 80, "ninetieth": 90,
    ]
    private static let ordinalRegex = try! NSRegularExpression(pattern:
        "(?i)\\b(?:(twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)[ \\t-]+)?("
        + "first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|eleventh|twelfth|"
        + "thirteenth|fourteenth|fifteenth|sixteenth|seventeenth|eighteenth|nineteenth|"
        + "twentieth|thirtieth|fortieth|fiftieth|sixtieth|seventieth|eightieth|ninetieth)\\b")
    // "may" is left out before the ordinal ("you may first want to"); after "of" it is a month.
    private static let monthsBefore = "january|february|march|april|june|july|august|september|october|november|december"
    private static let monthsAfter = monthsBefore + "|may"
    // "a twenty second delay" is a duration, not the 22nd.
    private static let durationNouns = "delay|clip|video|timeout|pause|gap|window|ads?|wait|timer|countdown|interval|break|spot|mark|limit|rule|burst|sprint|rest|hold|cooldown|lag|buffer|lead|head[ \\t]+start"

    /// Compound ordinals always convert ("twenty first" → 21st); a lone ordinal is
    /// usually prose ("first of all", "my second job") and converts only beside a
    /// month ("October third", "the third of October").
    private static func compactOrdinals(in text: String) -> String {
        replace(ordinalRegex, in: text) { m, before, after in
            guard let unit = ordinalUnits[m[2].lowercased()] else { return m[0] }
            let value: Int
            if m[1].isEmpty {
                let afterMonth = before.range(of: "\\b(?:" + monthsBefore + ")[ \\t]+(?:the[ \\t]+)?$",
                                              options: [.regularExpression, .caseInsensitive]) != nil
                let beforeMonth = after.range(of: "^[ \\t]+of[ \\t]+(?:the[ \\t]+)?(?:" + monthsAfter + ")\\b",
                                              options: [.regularExpression, .caseInsensitive]) != nil
                guard afterMonth || beforeMonth else { return m[0] }
                value = unit
            } else {
                guard unit < 10, let t = tens[m[1].lowercased()] else { return m[0] }
                if unit == 2, after.range(of: "^[ \\t]+(?:" + durationNouns + ")\\b",
                                          options: [.regularExpression, .caseInsensitive]) != nil { return m[0] }
                value = t + unit
            }
            return String(value) + ordinalSuffix(value)
        }
    }

    private static func ordinalSuffix(_ value: Int) -> String {
        if (11...13).contains(value % 100) { return "th" }
        switch value % 10 {
        case 1: return "st"
        case 2: return "nd"
        case 3: return "rd"
        default: return "th"
        }
    }

    // Explicit quantity vocabulary keeps Smart predictable: an unfamiliar context
    // stays as recognized. This is deliberately English-only, not a language model.
    private static let quantities = "items?|people|persons?|lemons?|apples?|tickets?|times|days?|weeks?|months?|years?|hours?|minutes?|seconds?|dollars?|cents?|euros?|pounds?|kilograms?|grams?|miles?|kilometers?|metres?|meters?|feet|foot|inches|litres?|liters?|percent|emails?|messages?|calls?|meetings?|files?|pages?|slides?|words?|characters?|customers?|users?|orders?|copies|seats?|bottles?|cups?|tablespoons?|teaspoons?|units?|points?|degrees?"

    private static func qualifies(_ words: [String], before: String, after: String,
                                  style: NumberFormattingStyle) -> Bool {
        guard !words.isEmpty else { return false }
        if words.contains(where: { magnitudes[$0] != nil }) || words.count >= 2 { return true }
        // A number alone is usually a form-field answer: "Seven." → "7."
        let padding = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
        let isLoneAnswer = before.trimmingCharacters(in: padding).isEmpty
            && after.trimmingCharacters(in: padding).isEmpty
        if words == ["one"], !isLoneAnswer, isIndefiniteOne(before: before, after: after) { return false }
        if style == .digits || isLoneAnswer { return true }
        if after.range(of: "^\\s+(?:" + quantities + ")\\b|^\\s*[ap]\\.?\\s?m\\.?(?=[^\\w]|$)",
                       options: [.regularExpression, .caseInsensitive]) != nil { return true }
        return before.range(of: "\\b(?:number|item|step|room|chapter|page|version)\\s+$",
                            options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// "One" opening a sentence ("One thing I learned") or meaning "a/some"
    /// ("one day we'll", "one time I", "give me one second") reads as prose, not a count.
    private static func isIndefiniteOne(before: String, after: String) -> Bool {
        if before.range(of: "(?:^|[.!?…][\"')\\]]*)[ \\t\\n]*$", options: .regularExpression) != nil { return true }
        if before.range(of: "\\b(?:the|that|this|which|any|every|some|no|each|someone's|the only)[ \\t]+$",
                        options: [.regularExpression, .caseInsensitive]) != nil { return true }
        return after.range(of: "^[ \\t]+(?:day|days|time|times|week|month|year|minute|second|sec|hour|point|points|more|last|another)\\b",
                           options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func isProtected(before: String, after: String) -> Bool {
        // Don't rewrite pieces of hyphenated idioms, URLs, addresses or identifiers.
        let attached = CharacterSet(charactersIn: "-/@_.")
        if let last = before.unicodeScalars.last, attached.contains(last) { return true }
        if let first = after.unicodeScalars.first,
           CharacterSet(charactersIn: "-/@_").contains(first) { return true }
        if after.range(of: "^\\.[a-z]", options: .regularExpression) != nil { return true }
        // "the nineteen nineties", "the low hundreds": a decade or plural magnitude follows.
        if after.range(of: "^\\s+(?:tens|twenties|thirties|forties|fifties|sixties|seventies|eighties|nineties|hundreds|thousands|millions|billions)\\b",
                       options: [.regularExpression, .caseInsensitive]) != nil { return true }
        // A decimal needs a decimal parser; never partially turn "point seven" into 7.
        if before.range(of: "\\bpoint\\s+$", options: [.regularExpression, .caseInsensitive]) != nil
            || after.range(of: "^\\s+point\\b", options: [.regularExpression, .caseInsensitive]) != nil { return true }
        return false
    }

    private static let idiomRegex = try! NSRegularExpression(pattern:
        "(?i)\\b(?:one of|one another|one at a time|one by one|two by two|one and (?:all|only)|one or two|two or three|one more thing|the one thing|one way or another|(?:no|some|any|every) one|all in one|at one with|my two cents|in two minds|on the one hand|(?:one|two|three|four|five|six|seven|eight|nine|ten) times (?:as|the))\\b")

    /// Standard spelled-number parser: units accumulate, "hundred" scales the
    /// current group, thousand/million/billion close a group. Returns nil for
    /// sequences that aren't a single well-formed number ("one two",
    /// "ten thirty") so prose lists — and spoken clock times — are left alone.
    private static func parse(_ words: [String], style: NumberFormattingStyle = .smart) -> Int? {
        enum Slot { case open, afterTens, closed }
        var total = 0, group = 0
        var lastMagnitude = Int.max
        var hadHundred = false
        var slot = Slot.open
        for word in words {
            if let u = units[word] {
                guard u != 0 || words.count == 1 else { return nil }
                switch slot {
                case .open: group += u; slot = u < 10 ? .afterTens : .closed
                case .afterTens where u < 10 && group % 10 == 0 && group % 100 >= 20:
                    group += u; slot = .closed
                default: return nil
                }
            } else if let t = tens[word] {
                guard slot == .open else { return nil }
                group += t
                slot = .afterTens
            } else if word == "hundred" {
                // "fifteen hundred" is a figure once the user asked for digits.
                guard (1...(style == .digits ? 99 : 9)).contains(group), !hadHundred else { return nil }
                hadHundred = true
                group *= 100
                slot = .open
            } else if let mag = magnitudes[word], mag >= 1000 {
                guard mag < lastMagnitude, group > 0 || words.count == 1 else { return nil }
                total += (group == 0 ? 1 : group) * mag
                lastMagnitude = mag
                group = 0
                hadHundred = false
                slot = .open
            } else {
                return nil
            }
        }
        let value = total + group
        return value > 0 || words == ["zero"] ? value : nil
    }

    private static func format(_ value: Int) -> String {
        if value >= 10_000 {
            let formatter = NumberFormatter()
            formatter.numberStyle = .decimal
            formatter.groupingSeparator = ","
            return formatter.string(from: NSNumber(value: value)) ?? String(value)
        }
        return String(value)
    }

    /// Context rules inspect only adjacent words. Include three on either side
    /// (the longest lookaround is "of the September") and preserve whitespace.
    /// Walk both sorted range lists once, in the original UTF-16 coordinates.
    private static let tokenRegex = try! NSRegularExpression(pattern: #"\S+"#)

    private static func replace(_ regex: NSRegularExpression, in text: String,
                                protectPhrases: Bool = true,
                                _ transform: ([String], String, String) -> String) -> String {
        let source = text as NSString
        let full = NSRange(location: 0, length: source.length)
        let matches = regex.matches(in: text, range: full)
        guard !matches.isEmpty else { return text }
        let idioms = protectPhrases ? idiomRegex.matches(in: text, range: full) : []
        let tokens = tokenRegex.matches(in: text, range: full)
        var idiom = 0, token = 0, cursor = 0
        var result = ""
        for match in matches {
            let range = match.range
            let end = NSMaxRange(range)
            while idiom < idioms.count, NSMaxRange(idioms[idiom].range) <= range.location { idiom += 1 }
            if idiom < idioms.count, NSIntersectionRange(idioms[idiom].range, range) == range {
                continue
            }
            while token < tokens.count, NSMaxRange(tokens[token].range) <= range.location { token += 1 }
            let start = token > 3 ? tokens[token - 3].range.location : 0
            while token < tokens.count, tokens[token].range.location < end { token += 1 }
            let stop = token + 3 < tokens.count ? tokens[token + 3].range.location : source.length
            let before = source.substring(with: NSRange(location: start, length: range.location - start))
            let after = source.substring(with: NSRange(location: end, length: stop - end))
            if protectPhrases && isProtected(before: before, after: after) { continue }

            let groups = (0..<match.numberOfRanges).map { index -> String in
                let r = match.range(at: index)
                return r.location == NSNotFound ? "" : source.substring(with: r)
            }
            let replacement = transform(groups, before, after)
            guard replacement != groups[0] else { continue }
            result += source.substring(with: NSRange(location: cursor, length: range.location - cursor))
            result += replacement
            cursor = end
        }
        guard cursor > 0 else { return text }
        result += source.substring(from: cursor)
        return result
    }
}
