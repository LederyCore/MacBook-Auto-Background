import Foundation

public enum NtfyHeaderEncoder {
    /// Encodes a header value using RFC 2047 UTF-8 Base64 when non-ASCII characters are present,
    /// ensuring safe transmission across HTTP clients and proxies while ntfy renders Unicode titles properly.
    public static func encodeHeaderValue(_ value: String) -> String {
        let sanitized = value
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")

        let isPurePrintableASCII = sanitized.unicodeScalars.allSatisfy { scalar in
            scalar.value >= 0x20 && scalar.value <= 0x7E
        }

        if isPurePrintableASCII {
            return sanitized
        }

        let base64 = Data(sanitized.utf8).base64EncodedString()
        return "=?UTF-8?B?\(base64)?="
    }
}
