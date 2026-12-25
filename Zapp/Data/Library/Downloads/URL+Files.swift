import Foundation

nonisolated extension URL {
    /// For files that can be loaded again, and for what somebody has watched.
    func excludeFromBackup() throws {
        var file = self
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try file.setResourceValues(values)
    }

    /// Size of a file, or of everything in a folder.
    var bytesOnDisk: Int64 {
        let files = FileManager.default.enumerator(at: self, includingPropertiesForKeys: [.fileSizeKey])?.allObjects as? [URL] ?? []
        return ([self] + files).reduce(0) { sum, file in
            let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
            return sum + (values?.isDirectory == true ? 0 : Int64(values?.fileSize ?? 0))
        }
    }
}
