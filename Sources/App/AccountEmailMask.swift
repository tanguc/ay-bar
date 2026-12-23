import Foundation

/// An email shown as `s***@g***.com`: enough to know which one it is, not
/// enough to read off a screen share (#375). Anything that isn't an email
/// is left as it is.
enum AccountEmailMask {
    private static let email = try! NSRegularExpression(pattern: #"([A-Za-z0-9._%+-])[A-Za-z0-9._%+-]*@([A-Za-z0-9-])[A-Za-z0-9.-]*\.([A-Za-z]{2,})"#)

    static func masked(_ text: String) -> String {
        email.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "$1***@$2***.$3")
    }

    static func hasEmail(_ text: String) -> Bool {
        email.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}

/// Who may read the accounts' emails on this screen
public enum AccountEmails: Sendable {
    /// The email line is masked until asked; an account without a name is
    /// still called by the first part of its email
    case masked
    /// Emails in full
    case shown
    /// The person hides them everywhere, names made from an email included
    case hidden

    /// `app.hideAccountEmail` as stored; most people never set it
    init(isHidden: Bool?) {
        self = isHidden.map { $0 ? .hidden : .shown } ?? .masked
    }

    var isHidden: Bool? {
        switch self {
        case .masked: nil
        case .shown: false
        case .hidden: true
        }
    }
}

extension AppSettings {
    /// *Hide account emails* everywhere
    var hideAccountEmail: Bool {
        get { accountEmails == .hidden }
        set { accountEmails = newValue ? .hidden : .masked }
    }

    /// The email line of an account
    func shownEmail(_ email: String) -> String {
        accountEmails == .shown ? email : AccountEmailMask.masked(email)
    }

    /// Any other words an email can be part of, such as a gateway's reason
    func shown(_ text: String) -> String {
        accountEmails == .hidden ? AccountEmailMask.masked(text) : text
    }
}
