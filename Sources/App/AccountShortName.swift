import Foundation

/// What an account is called in a list. A name the person gave stays; an
/// email is cut to the part before the `@`, and keeps its domain only when
/// two accounts of the list would otherwise read the same. Two that still
/// read the same, as masked emails can, are numbered.
enum AccountShortName {
    static func names(_ names: [String], isMasked: Bool) -> [String] {
        let short = names.map { cut($0, isMasked: isMasked) }
        let told = names.indices.map { index in
            isAlone(short[index], in: short) ? short[index] : masked(names[index], isMasked)
        }
        return told.indices.map { index in
            guard !isAlone(told[index], in: told) else { return told[index] }
            let before = told[..<index].filter { $0 == told[index] }.count
            return "\(before + 1) \(told[index])"
        }
    }

    private static func isAlone(_ name: String, in names: [String]) -> Bool { names.filter { $0 == name }.count < 2 }

    private static func masked(_ name: String, _ isMasked: Bool) -> String { isMasked ? AccountEmailMask.masked(name) : name }

    private static func cut(_ name: String, isMasked: Bool) -> String {
        let name = masked(name, isMasked)
        guard !name.contains(" "), let at = name.firstIndex(of: "@"), at > name.startIndex else { return name }
        return String(name[..<at])
    }
}

extension AppSettings {
    /// Accounts listed together, by their names in the same order
    func shortNames(_ names: [String]) -> [String] { AccountShortName.names(names, isMasked: hideAccountEmail) }

    /// An account named on its own
    func shortName(_ name: String) -> String { shortNames([name])[0] }
}
