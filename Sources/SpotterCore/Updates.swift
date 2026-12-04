import Foundation

/// Once a day Spotter asks GitHub's public API for the latest release, so you hear about a new version without an App
/// Store. Nothing about you or your spotters is sent: it's a plain GET with no cookies. Off in Settings.
public enum Updates {
    /// This version. tools/build-app.sh reads it from here for the app's Info.plist.
    public static let current = "0.1.0"
    public struct Release: Equatable, Sendable { public let version: String, page: URL }
    static let latestURL = URL(string: "https://api.github.com/repos/samarthpatel24/Spotter/releases/latest")!

    /// Is `tag` ("v0.2.0") a newer version than `current` ("0.1.0")? Compared part by part as numbers.
    public static func isNewer(_ tag: String, than current: String) -> Bool {
        let parts = { (s: String) in s.drop { !$0.isNumber }.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 } }
        let a = parts(tag), b = parts(current)
        for i in 0..<max(a.count, b.count) where (i < a.count ? a[i] : 0) != (i < b.count ? b[i] : 0) {
            return (i < a.count ? a[i] : 0) > (i < b.count ? b[i] : 0)
        }
        return false
    }

    /// The latest release when it's newer than `current`, else nil (also on any failure: a missed check waits a day).
    public static func check(current: String) async -> Release? {
        var req = URLRequest(url: latestURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        req.httpShouldHandleCookies = false
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let j = try? JSON.parse(data), let tag = j["tag_name"]?.string, j["draft"]?.bool != true, j["prerelease"]?.bool != true,
              let page = j["html_url"]?.string.flatMap(URL.init(string:)), page.host() == "github.com",
              isNewer(tag, than: current) else { return nil }
        return Release(version: String(tag.drop { !$0.isNumber }), page: page)
    }
}
