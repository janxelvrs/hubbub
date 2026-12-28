import Foundation

struct Correction: Hashable, Codable {
    let heard: String
    let corrected: String
}

/// Compares the pasted text with its edited version. Pure logic without system access.
enum CorrectionFinder {
    private static let maxWords = 3
    private static let minimumSimilarity = 0.4
    private static let maxLetters = 60
    /// Keeps the comparison instant. Texts this different are rewritten, not corrected.
    private static let maxComparisons = 1_000_000

    /// Returns only places where a word was replaced by a similar sounding one.
    /// Additions, deletions, rephrased sentences and changes in case do not count.
    static func corrections(from original: String, to edited: String) -> [Correction] {
        var old = words(original), new = words(edited)
        // Equal beginnings and ends are the normal case and need no comparison.
        let prefix = zip(old, new).prefix { $0.lowercased() == $1.lowercased() }.count
        old.removeFirst(prefix)
        new.removeFirst(prefix)
        let suffix = zip(old.reversed(), new.reversed()).prefix { $0.lowercased() == $1.lowercased() }.count
        old.removeLast(suffix)
        new.removeLast(suffix)
        guard old.count * new.count <= maxComparisons else { return [] }

        var result: [Correction] = []
        for (oldRange, newRange) in changedBlocks(old.map { $0.lowercased() }, new.map { $0.lowercased() }) {
            let heard = Array(old[oldRange]), corrected = Array(new[newRange])
            guard (1...maxWords).contains(heard.count), (1...maxWords).contains(corrected.count) else { continue }
            let pairs = zip(heard, corrected).map { Correction(heard: $0, corrected: $1) }
            if heard.count == corrected.count, pairs.allSatisfy(isSimilar) {
                result += pairs
            } else {
                let whole = Correction(heard: heard.joined(separator: " "), corrected: corrected.joined(separator: " "))
                if isSimilar(whole) { result.append(whole) }
            }
        }
        return result
    }

    /// Finds the edited text between the unchanged parts before and after it.
    static func editedRegion(in value: String, before: String, after: String) -> String? {
        guard value.count >= before.count + after.count, value.hasPrefix(before), value.hasSuffix(after) else { return nil }
        return String(value.dropFirst(before.count).dropLast(after.count))
    }

    /// Text fields return line breaks and spaces in different ways.
    static func normalized(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func words(_ text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: .punctuationCharacters.union(.symbols)) }
            .filter { !$0.isEmpty }
    }

    /// Ranges between the words both texts share (longest common subsequence).
    private static func changedBlocks(_ old: [String], _ new: [String]) -> [(Range<Int>, Range<Int>)] {
        var length = [[Int]](repeating: [Int](repeating: 0, count: new.count + 1), count: old.count + 1)
        for i in old.indices.reversed() {
            for j in new.indices.reversed() {
                length[i][j] = old[i] == new[j] ? length[i + 1][j + 1] + 1 : max(length[i + 1][j], length[i][j + 1])
            }
        }
        var blocks: [(Range<Int>, Range<Int>)] = []
        var i = 0, j = 0, startOld = 0, startNew = 0
        func close() { if startOld < i, startNew < j { blocks.append((startOld..<i, startNew..<j)) } }
        while i < old.count, j < new.count {
            if old[i] == new[j] {
                close()
                i += 1
                j += 1
                (startOld, startNew) = (i, j)
            } else if length[i + 1][j] >= length[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        (i, j) = (old.count, new.count)
        close()
        return blocks
    }

    private static func isSimilar(_ correction: Correction) -> Bool {
        let a = letters(correction.heard), b = letters(correction.corrected)
        guard (3...maxLetters).contains(a.count), (3...maxLetters).contains(b.count), a != b || correction.heard.contains(where: { " -".contains($0) }) else { return false }
        // "Forbest" sounds like "4Based", so digits are also compared the way they are spoken.
        return similarity(a, b) >= minimumSimilarity
            || spokenDigits.contains { similarity(spoken(a, $0), spoken(b, $0)) >= minimumSimilarity }
    }

    private static func similarity(_ a: [Character], _ b: [Character]) -> Double {
        1 - Double(distance(a, b)) / Double(max(a.count, b.count))
    }

    private static let spokenDigits = [
        ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"],
        ["null", "eins", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun"],
    ]

    private static func spoken(_ letters: [Character], _ digits: [String]) -> [Character] {
        letters.flatMap { letter -> [Character] in
            guard let digit = letter.wholeNumberValue, digits.indices.contains(digit) else { return [letter] }
            return Array(digits[digit])
        }
    }

    private static func letters(_ text: String) -> [Character] {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// Levenshtein distance.
    private static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for i in 1...a.count {
            var diagonal = row[0]
            row[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? diagonal : diagonal + 1
                diagonal = row[j]
                row[j] = min(cost, row[j] + 1, row[j - 1] + 1)
            }
        }
        return row[b.count]
    }
}
