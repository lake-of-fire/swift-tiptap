//
//  String+HTML.swift
//  TipTapSwift
//
//  Utilities for detecting and stripping HTML tags from strings.
//

import Foundation

// MARK: - Link Auto-Detection

extension String {
    /// Auto-detects the link type and returns a properly prefixed URL string.
    ///
    /// - Email: `hello@example.com` → `mailto:hello@example.com`
    /// - Phone: `+1234567890` or `(123) 456-7890` → `tel:+1234567890`
    /// - URL: `example.com` → `https://example.com`
    /// - Already prefixed values are returned as-is.
    public var autoDetectedLink: String {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }

        // Already has a scheme
        let lowercase = trimmed.lowercased()
        let hasScheme = trimmed.range(of: "^[A-Za-z][A-Za-z0-9+.-]*://", options: .regularExpression) != nil
        if hasScheme || lowercase.hasPrefix("mailto:") || lowercase.hasPrefix("tel:") {
            return trimmed
        }

        // Email: non-empty local part, single @, no URL delimiters or whitespace, dot inside domain
        if let atIndex = trimmed.firstIndex(of: "@") {
            let localPart = trimmed[..<atIndex]
            let domainPart = trimmed[trimmed.index(after: atIndex)...]
            let hasURLDelimitersOrWhitespace = trimmed.contains { $0.isWhitespace || $0 == "/" || $0 == "?" || $0 == "#" }
            if !hasURLDelimitersOrWhitespace,
               !localPart.isEmpty,
               !domainPart.isEmpty,
               !domainPart.contains("@"),
               domainPart.contains("."),
               !domainPart.hasPrefix("."),
               !domainPart.hasSuffix(".") {
                return "mailto:\(trimmed)"
            }
        }

        // Phone: starts with + or digit, contains mostly digits/phone chars
        let digitsOnly = trimmed.filter(\.isWholeNumber)
        let phoneChars = CharacterSet(charactersIn: "0123456789+()-. /")
        let isAllPhoneChars = trimmed.unicodeScalars.allSatisfy(phoneChars.contains)
        let startsLikePhone = trimmed.first?.isWholeNumber == true || trimmed.hasPrefix("+") || trimmed.hasPrefix("(")
        if isAllPhoneChars && startsLikePhone && digitsOnly.count >= 6 && !trimmed.looksLikeIPv4HostOrPath {
            return "tel:\(trimmed)"
        }

        // URL: add https:// if missing
        if !trimmed.hasPrefix("http://") && !trimmed.hasPrefix("https://") {
            return "https://\(trimmed)"
        }

        return trimmed
    }
}

// MARK: - HTML Utilities

extension String {
    /// Returns `true` if the string contains HTML tags (e.g. `<p>`, `<strong>`).
    public var containsHTML: Bool {
        let pattern = "<[a-zA-Z][^>]*>"
        return range(of: pattern, options: .regularExpression) != nil
    }

    /// Returns the string with all HTML tags removed, suitable for plain-text previews.
    ///
    /// Multiple whitespace characters are collapsed into single spaces and
    /// leading/trailing whitespace is trimmed.
    public func strippingHTMLTags() -> String {
        guard containsHTML || contains("<!--") else { return self }
        let stripped = replacingOccurrences(
            of: #"(?s)<!--.*?-->|</?[a-zA-Z](?:"[^"]*"|'[^']*'|[^'">])*>"#,
            with: "",
            options: .regularExpression
        )
        let decoded = stripped.decodingCommonHTMLEntities()
        let collapsed = decoded.replacingOccurrences(
            of: "\\s+",
            with: " ",
            options: .regularExpression
        )
        return collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var looksLikeIPv4HostOrPath: Bool {
        let hostPart = split(whereSeparator: { $0 == "/" || $0 == "?" || $0 == "#" }).first.map(String.init) ?? self
        let octets = hostPart.split(separator: ".", omittingEmptySubsequences: false)
        guard octets.count == 4 else { return false }
        for octet in octets {
            guard !octet.isEmpty,
                  octet.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
                  let value = Int(octet),
                  (0...255).contains(value) else {
                return false
            }
        }
        return true
    }

    private static let htmlEntityRegex = try! NSRegularExpression(
        pattern: #"&(?:#[xX]([0-9A-Fa-f]+)|#([0-9]+)|(nbsp|quot|apos|lt|gt|amp));"#,
        options: []
    )

    private func decodingCommonHTMLEntities() -> String {
        guard contains("&") else { return self }
        let ns = self as NSString
        let matches = Self.htmlEntityRegex.matches(
            in: self,
            options: [],
            range: NSRange(location: 0, length: ns.length)
        )
        guard !matches.isEmpty else { return self }
        var result = ""
        result.reserveCapacity(self.utf8.count)
        var cursor = 0
        for match in matches {
            if match.range.location > cursor {
                result += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            }
            if match.range(at: 1).location != NSNotFound,
               let codePoint = UInt32(ns.substring(with: match.range(at: 1)), radix: 16),
               let scalar = UnicodeScalar(codePoint) {
                result.append(Character(scalar))
            } else if match.range(at: 2).location != NSNotFound,
                      let codePoint = UInt32(ns.substring(with: match.range(at: 2)), radix: 10),
                      let scalar = UnicodeScalar(codePoint) {
                result.append(Character(scalar))
            } else if match.range(at: 3).location != NSNotFound {
                switch ns.substring(with: match.range(at: 3)) {
                case "nbsp": result.append(" ")
                case "quot": result.append("\"")
                case "apos": result.append("'")
                case "lt": result.append("<")
                case "gt": result.append(">")
                case "amp": result.append("&")
                default: result += ns.substring(with: match.range)
                }
            } else {
                result += ns.substring(with: match.range)
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length {
            result += ns.substring(from: cursor)
        }
        return result
    }
}
