import Foundation

/// Settings shared between the app and the Broadcast Upload Extension
/// through an App Group. Change the group ID in both .entitlements files
/// and here if you change the bundle IDs.
enum SharedConfig {
    /// AltStore/SideStore re-signing rewrites the App Group ID and records
    /// the granted one in Info.plist under ALTAppGroups; prefer that.
    static var appGroupID: String {
        if let groups = Bundle.main.infoDictionary?["ALTAppGroups"] as? [String],
           let first = groups.first {
            return first
        }
        return "group.com.example.ipadmirror"
    }

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    static var host: String {
        get { defaults?.string(forKey: "host") ?? "" }
        set { defaults?.set(newValue, forKey: "host") }
    }

    static var port: Int {
        get {
            let value = defaults?.integer(forKey: "port") ?? 0
            return value == 0 ? 8787 : value
        }
        set { defaults?.set(newValue, forKey: "port") }
    }

    static var key: String {
        get { defaults?.string(forKey: "key") ?? "" }
        set { defaults?.set(newValue, forKey: "key") }
    }

    static var frameURL: URL? {
        guard !host.isEmpty, !key.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "http"
        components.host = host
        components.port = port
        components.path = "/frame"
        components.queryItems = [URLQueryItem(name: "key", value: key)]
        return components.url
    }
}
