import Foundation

/// Copies the data folder into a folder you chose (for example in iCloud Drive),
/// so your history survives even if the app is deleted.
enum Backup {
    static var folderName: String? {
        guard let url = resolveFolder() else { return nil }
        return url.lastPathComponent
    }

    static func setFolder(_ url: URL) -> Bool {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) else { return false }
        Prefs.backupBookmark = data
        return true
    }

    private static func resolveFolder() -> URL? {
        guard let data = Prefs.backupBookmark else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            Prefs.backupBookmark = fresh
        }
        return url
    }

    /// Runs a backup if the last one is older than 20 hours.
    static func runIfDue(completion: ((Bool) -> Void)? = nil) {
        guard Prefs.backupBookmark != nil,
              Date().timeIntervalSince1970 - Prefs.lastBackup > 20 * 3600 else { return }
        runNow(completion: completion)
    }

    static func runNow(completion: ((Bool) -> Void)? = nil) {
        DataStore.shared.flush()
        DispatchQueue.global(qos: .utility).async {
            let ok = perform()
            DispatchQueue.main.async {
                if ok { Prefs.lastBackup = Date().timeIntervalSince1970 }
                completion?(ok)
            }
        }
    }

    private static func perform() -> Bool {
        guard let folder = resolveFolder() else { return false }
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }

        let fm = FileManager.default
        let source = DataStore.shared.root
        let dest = folder.appendingPathComponent("Recup-Sauvegarde", isDirectory: true)
        do {
            try fm.createDirectory(at: dest, withIntermediateDirectories: true)
            guard let walker = fm.enumerator(at: source, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey]) else { return false }
            for case let file as URL in walker {
                let values = try file.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
                let srcPath = source.resolvingSymlinksInPath().path
                let filePath = file.resolvingSymlinksInPath().path
                guard filePath.hasPrefix(srcPath + "/") else { continue }
                let relative = String(filePath.dropFirst(srcPath.count + 1))
                let target = dest.appendingPathComponent(relative)
                if values.isDirectory == true {
                    try fm.createDirectory(at: target, withIntermediateDirectories: true)
                    continue
                }
                // Copy only new or changed files
                if fm.fileExists(atPath: target.path) {
                    let old = try? target.resourceValues(forKeys: [.fileSizeKey]).fileSize
                    if old == values.fileSize { continue }
                    try fm.removeItem(at: target)
                }
                try fm.copyItem(at: file, to: target)
            }
            return true
        } catch {
            return false
        }
    }
}
