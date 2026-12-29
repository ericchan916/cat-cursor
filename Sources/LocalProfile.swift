import Foundation

enum LocalProfile {
    static let sandbox = ProcessInfo.processInfo.environment["CATCURSOR_DIR"]
    static let settings: UserDefaults = {
        if sandbox != nil {
            return UserDefaults(suiteName: "local.catcursor.affinity.test.\(ProcessInfo.processInfo.processIdentifier)")!
        }
        let prefs = UserDefaults.standard
        if !prefs.bool(forKey: "importedOriginalProfile") {
            let old = prefs.persistentDomain(forName: "local.catcursor") ?? [:]
            for key in ["selected","enabled","size","opacity","hidePointer","showDot","hideTyping","naps","sounds","soundVolume","language","look","toy"] {
                if let value = old[key], prefs.object(forKey: key) == nil { prefs.set(value, forKey: key) }
            }
            prefs.set(true, forKey: "importedOriginalProfile")
        }
        return prefs
    }()

    static func folder() -> URL {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dest = sandbox.map { URL(fileURLWithPath: $0) } ?? support.appendingPathComponent("Cat Cursor Affinity")
        try? fm.createDirectory(at: dest, withIntermediateDirectories: true)
        guard sandbox == nil else { return dest }
        let old = support.appendingPathComponent("Cat Cursor")
        let styles = dest.appendingPathComponent("styles.json")
        let langs = dest.appendingPathComponent("Languages")
        if !fm.fileExists(atPath: styles.path), !fm.fileExists(atPath: langs.path),
           let files = try? fm.contentsOfDirectory(at: old.appendingPathComponent("Languages"), includingPropertiesForKeys: [.isRegularFileKey]) {
            try? fm.createDirectory(at: langs, withIntermediateDirectories: true)
            for file in files where file.pathExtension == "json" && (try? file.resourceValues(forKeys:[.isRegularFileKey]))?.isRegularFile == true {
                try? fm.copyItem(at: file, to: langs.appendingPathComponent(file.lastPathComponent))
            }
        }
        if !fm.fileExists(atPath: styles.path), let data = try? Data(contentsOf: old.appendingPathComponent("styles.json")),
           let entries = try? JSONDecoder().decode([Style].self, from: data) {
            // Import only local files referenced by a style, never write back into the original profile.
            for name in Set(entries.compactMap({ $0.imageFile })) where !name.isEmpty && name == (name as NSString).lastPathComponent && ![".",".."].contains(name) {
                let url = old.appendingPathComponent(name)
                if (try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]))?.isRegularFile == true {
                    try? fm.copyItem(at: url, to: dest.appendingPathComponent(name))
                }
            }
            try? data.write(to: styles, options: .atomic)
        }
        return dest
    }
}
