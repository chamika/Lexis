import SwiftUI

enum DiffRenderer {
    static func attributed(_ segments: [DiffSegment]) -> AttributedString {
        var result = AttributedString()
        for seg in segments {
            var part = AttributedString(seg.text)
            switch seg.kind {
            case .equal:
                break
            case .delete:
                part.foregroundColor = Color(nsColor: .systemRed)
                part.backgroundColor = Color(nsColor: .systemRed).opacity(0.15)
                part.strikethroughStyle = .single
            case .insert:
                part.foregroundColor = Color(nsColor: .systemGreen)
                part.backgroundColor = Color(nsColor: .systemGreen).opacity(0.18)
            }
            result += part
        }
        return result
    }
}
