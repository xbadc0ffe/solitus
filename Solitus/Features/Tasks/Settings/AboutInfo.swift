import Foundation

/// Who makes Solitus and where to find them, as Settings › About shows it
/// (DESIGN.md 7.8). Each address is written once here; the links are built
/// from it. Opening one hands it to Safari or Mail; the app itself makes no
/// request.
nonisolated enum AboutInfo {
    static let maker = "badc0ffe"
    /// The maker's logo in the asset catalog. (Its generated symbol,
    /// `.badc0FfeLogo`, reads like a typo; a unit test checks the name.)
    static let logoAsset = "badc0ffe-logo"

    static let websiteText = "badc0ffe.net"
    static let website = URL(string: "https://" + websiteText)

    static let email = "info@badc0ffe.net"
    /// Opens a new message to `email` in Mail.
    static let mail = URL(string: "mailto:" + email)

    static let repositoryText = "github.com/xbadc0ffe/solitus"
    static let repository = URL(string: "https://" + repositoryText)
}
