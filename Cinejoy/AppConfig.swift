import SwiftUI

/// EDIT THIS FILE to tune the app.
enum AppConfig {
    static let appName = "Cinejoy"
    static let baseURL = URL(string: "https://cinejoy.pk/")!

    /// Domains that stay inside the app (subdomains included).
    /// Tapped links to other domains open in an in-app Safari sheet.
    static let allowedHosts = ["cinejoy.pk"]

    /// Overall size of the native UI and of the web content (1.0 = normal, 0.85 = 15% smaller).
    static let uiScale: CGFloat = 0.85

    /// Replaces the website's video player controls with the app's own player UI.
    static let customPlayer = true

    static let forceDarkMode = true
    static let accent = Color.pink

    /// Makes the web view identify like mobile Safari.
    static let userAgentSuffix = "Version/26.0 Mobile/15E148 Safari/604.1"

    /// CSS selectors of website elements to hide so it feels native (banners, footers...).
    static let hideSelectors: [String] = []

    /// Path used by the native Search tab. `%@` is replaced by the URL-encoded query.
    /// "/?s=%@" is the WordPress default - change it to match the site's real search URL.
    static let searchPath = "/?s=%@"

    struct TabItem: Identifiable {
        let title: String
        let symbol: String   // SF Symbol
        let path: String     // path on the site
        var id: String { path }
        var url: URL { URL(string: path, relativeTo: AppConfig.baseURL)!.absoluteURL }
    }

    /// One tab = one page of the site. A Search tab is always added after these,
    /// and Settings opens from the gear button.
    /// The paths below are guesses - change them to the site's real URLs.
    static let tabs: [TabItem] = [
        .init(title: "Home",    symbol: "house.fill",       path: "/"),
        .init(title: "Movies",  symbol: "film.fill",        path: "/movies/"),
        .init(title: "Shows",   symbol: "tv.fill",          path: "/shows/"),
        .init(title: "My List", symbol: "bookmark.fill",    path: "/my-list/")
    ]

    static func searchURL(for query: String) -> URL? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=#"))
        guard !q.isEmpty,
              let encoded = q.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        let path = searchPath.replacingOccurrences(of: "%@", with: encoded)
        return URL(string: path, relativeTo: baseURL)?.absoluteURL
    }
}
