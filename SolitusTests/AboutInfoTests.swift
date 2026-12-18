import Foundation
import Testing
import UIKit
@testable import Solitus

/// Settings › About's addresses and logo (DESIGN.md 7.8).
struct AboutInfoTests {
    @Test func theWebsiteOpensOverHTTPS() throws {
        let website = try #require(AboutInfo.website)
        #expect(website.scheme == "https")
        #expect(website.host() == AboutInfo.websiteText)
        #expect(website.absoluteString == "https://badc0ffe.net")
    }

    @Test func contactWritesAnEmailToTheAddressShown() throws {
        let mail = try #require(AboutInfo.mail)
        #expect(mail.scheme == "mailto")
        #expect(mail.absoluteString == "mailto:" + AboutInfo.email)
        #expect(AboutInfo.email == "info@badc0ffe.net")
    }

    @Test func sourceOpensTheRepositoryShown() throws {
        let repository = try #require(AboutInfo.repository)
        #expect(repository.scheme == "https")
        #expect(repository.host() == "github.com")
        #expect(repository.path() == "/xbadc0ffe/solitus")
        #expect(repository.absoluteString == "https://" + AboutInfo.repositoryText)
    }

    /// `Image(_:)` with a name not in the catalogue draws nothing and only
    /// logs, so the name is checked here.
    @MainActor
    @Test func theLogoIsInTheAssetCatalogue() throws {
        let logo = try #require(UIImage(named: AboutInfo.logoAsset))
        #expect(logo.size.width > 0)
        #expect(logo.size.width == logo.size.height)
    }
}
