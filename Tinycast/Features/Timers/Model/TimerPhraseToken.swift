import Foundation

/// One word, number or clock time of a typed phrase, with where it stood in the text.
struct TimerPhraseToken: Equatable {
    enum Kind: Equatable {
        case word(String)
        /// The digits as typed: `07` and `0730` mean a 24-hour clock where `7` and `730` do not.
        case number(Double, digits: String)
        case clock([Int], digits: String)
    }

    let kind: Kind
    let range: Range<String.Index>
    /// True when nothing separates it from the token before, as in `1h30` or `7pm`.
    let isGlued: Bool

    var word: String? {
        if case .word(let word) = kind { return word }
        return nil
    }

    var isNumeric: Bool { word == nil }

    static func tokens(in text: String) -> [TimerPhraseToken] {
        var tokens: [TimerPhraseToken] = []
        var index = text.startIndex
        while index < text.endIndex {
            let start = index
            let kind: Kind
            if text[index].isASCIIDigit {
                index = numberEnd(in: text, from: index)
                kind = number(String(text[start..<index]))
            } else if text[index] == "½" {
                index = text.index(after: index)
                kind = .number(0.5, digits: "½")
            } else if text[index].isLetter {
                index = wordEnd(in: text, from: index)
                kind = .word(normalized(text[start..<index]))
            } else {
                index = text.index(after: index)
                continue
            }
            // `1½` is one amount.
            if case .number(let half, "½") = kind, let last = tokens.last, last.range.upperBound == start,
                case .number(let whole, let digits) = last.kind
            {
                tokens[tokens.count - 1] = TimerPhraseToken(
                    kind: .number(whole + half, digits: digits + "½"),
                    range: last.range.lowerBound..<index, isGlued: last.isGlued)
                continue
            }
            tokens.append(
                TimerPhraseToken(
                    kind: kind, range: start..<index, isGlued: tokens.last?.range.upperBound == start))
        }
        return tokens
    }

    /// A separator only continues a number when a digit follows it, so a full stop ends one.
    private static func numberEnd(in text: String, from start: String.Index) -> String.Index {
        var index = start
        while index < text.endIndex {
            if text[index].isASCIIDigit {
                index = text.index(after: index)
                continue
            }
            let next = text.index(after: index)
            guard ":.,".contains(text[index]), next < text.endIndex, text[next].isASCIIDigit else { break }
            index = next
        }
        return index
    }

    /// Dots and apostrophes stay inside a word, so `p.m.` and `o'clock` are each one.
    private static func wordEnd(in text: String, from start: String.Index) -> String.Index {
        var index = start
        while index < text.endIndex, text[index].isLetter || ".'’".contains(text[index]) {
            index = text.index(after: index)
        }
        return index
    }

    private static func normalized(_ word: Substring) -> String {
        word.lowercased().filter(\.isLetter)
    }

    private static func number(_ digits: String) -> Kind {
        if digits.contains(":") {
            let parts = digits.split(separator: ":").map { Int($0) ?? -1 }
            return .clock(parts, digits: digits)
        }
        let decimal = digits.replacing(",", with: ".")
        return .number(Double(decimal) ?? -1, digits: digits)
    }
}

extension Character {
    fileprivate var isASCIIDigit: Bool { isASCII && isNumber }
}
