import Foundation

/// What changed in a version, read from the CHANGELOG.md the app carries.
struct ReleaseNotes: Equatable {
    let title: String
    let lines: [String]

    /// The notes of `version`. A build made between two releases has no
    /// section of its own, so it shows what came since the last one.
    static func of(_ version: String, in changelog: String) -> ReleaseNotes? {
        let sections = sections(changelog)
        if let released = sections.first(where: { $0.name == version }), !released.lines.isEmpty,
           sections.first(where: { $0.name == "Unreleased" })?.lines.isEmpty != false {
            return ReleaseNotes(title: "What changed in \(version)", lines: released.lines)
        }
        if let next = sections.first(where: { $0.name == "Unreleased" }), !next.lines.isEmpty {
            let last = sections.first { $0.name != "Unreleased" }?.name
            return ReleaseNotes(title: last.map { "What changed since \($0)" } ?? "What changed", lines: next.lines)
        }
        return nil
    }

    static func bundled(for version: String, in bundle: Bundle = .main) -> ReleaseNotes? {
        guard let file = bundle.url(forResource: "CHANGELOG", withExtension: "md"),
              let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        return of(version, in: text)
    }

    private static func sections(_ changelog: String) -> [(name: String, lines: [String])] {
        var sections: [(name: String, lines: [String])] = []
        for line in changelog.split(separator: "\n").map(String.init) {
            if let match = line.prefixMatch(of: /## \[([^\]]+)\]/) {
                sections.append((String(match.1), []))
            } else if line.hasPrefix("- "), !sections.isEmpty {
                sections[sections.count - 1].lines.append(plain(String(line.dropFirst(2))))
            }
        }
        return sections
    }

    /// Without the link to the docs that ends a line. Bold and code stay: the
    /// view reads Markdown.
    private static func plain(_ line: String) -> String {
        line.replacing(/\s*→ \[docs\]\([^)]*\)\s*$/, with: "")
    }
}
