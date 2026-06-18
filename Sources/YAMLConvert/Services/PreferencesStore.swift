import Foundation

/// Persists user preferences to ~/Library/Application Support/YAMLConvert/
enum PreferencesStore {
    private static var appSupportURL: URL {
        let paths = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
        let dir = paths[0].appendingPathComponent("YAMLConvert")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static var prefsURL: URL {
        appSupportURL.appendingPathComponent("preferences.json")
    }

    static var hidePasteboardNotice: Bool {
        get { load()["hidePasteboardNotice"] as? Bool ?? false }
        set {
            var prefs = load()
            prefs["hidePasteboardNotice"] = newValue
            save(prefs)
        }
    }

    // MARK: - Private

    private static func load() -> [String: Any] {
        guard let data = try? Data(contentsOf: prefsURL),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return dict
    }

    private static func save(_ dict: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: dict, options: .prettyPrinted)
        else { return }
        try? data.write(to: prefsURL, options: .atomic)
    }
}
