import SwiftUI

/// EDIT THIS FILE to tune the app.
enum AppConfig {
    static let appName = "Cinejoy"
    static let baseURL = URL(string: "https://cinejoy.pk/")!

    /// Domains that stay inside the app (subdomains included).
    /// Tapped links to other domains open in an in-app Safari sheet.
    static let allowedHosts = ["cinejoy.pk"]

    static let forceDarkMode = true
    static let accent = Color.pink

    /// Makes the web view identify like mobile Safari.
    static let userAgentSuffix = "Version/26.0 Mobile/15E148 Safari/604.1"

    /// CSS selectors of website elements to hide so it feels native (banners, footers...).
    static let hideSelectors: [String] = []

    struct TabItem: Identifiable {
        let title: String
        let symbol: String   // SF Symbol
        let path: String     // path on the site
        var id: String { path }
        var url: URL { URL(string: path, relativeTo: AppConfig.baseURL)!.absoluteURL }
    }

    /// One tab = one page of the site. With a single entry the tab bar is hidden.
    static let tabs: [TabItem] = [
        .init(title: "Home", symbol: "house.fill", path: "/")
    ]
}
