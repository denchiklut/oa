import Foundation

/// Arc's `TidyTitleConfiguration`, in its shape: a site's rules for the title its tabs show.
struct TidyTitleConfiguration: Decodable {
    struct TidyTabTitle: Decodable {
        struct URLMatchType: Decodable {
            var pathEquals: String?
            var pathContainsRegex: String?
            var fragmentEquals: String?
            var fragmentContainsRegex: String?

            func matches(_ url: URL) -> Bool {
                if let pathEquals { return url.path == pathEquals }
                if let pathContainsRegex {
                    return url.path.range(of: pathContainsRegex, options: .regularExpression) != nil
                }
                if let fragmentEquals { return url.fragment == fragmentEquals }
                if let fragmentContainsRegex {
                    return url.fragment?.range(of: fragmentContainsRegex, options: .regularExpression) != nil
                }
                return true
            }
        }

        struct TitleModifier: Decodable {
            var always: String?
            var removingPattern: String?
            var removingPatterns: [String]?
        }

        var match: URLMatchType?
        var title: TitleModifier
    }

    var siteName: String
    var rules: [TidyTabTitle]

    /// What Arc 1.175.0 bundles as `tidyTitles` in its `web_content_behavior.json`, by host.
    static let current: [String: TidyTitleConfiguration] = {
        struct BundledTidyTitles: Decodable { var tidyTitles: [String: TidyTitleConfiguration] }
        guard let url = Bundle.module.url(forResource: "web_content_behavior", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let bundled = try? JSONDecoder().decode(BundledTidyTitles.self, from: data)
        else { return [:] }
        return bundled.tidyTitles
    }()

    /// As Arc's: the host without its `www.` names the site, whose first rule that matches the address makes the
    /// title, and a blank one is none.
    static func tidyTitle(_ title: String?, at url: URL) -> String? {
        guard var host = url.host() else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        guard let modifier = current[host]?.rules.first(where: { $0.match?.matches(url) ?? true })?.title else {
            return nil
        }
        let patterns = modifier.removingPatterns ?? [modifier.removingPattern].compactMap { $0 }
        let tidy =
            modifier.always
            ?? title.map {
                patterns.reduce($0) { $0.replacingOccurrences(of: $1, with: "", options: .regularExpression) }
            }
        guard let tidy, !tidy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return tidy
    }
}
