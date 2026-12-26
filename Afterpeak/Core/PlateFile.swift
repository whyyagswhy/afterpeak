import Foundation

enum PlateFile {
    /// Leave enough bytes for the numbered suffix, even when the name uses multibyte characters.
    static func baseName(_ title: String) -> String {
        var result = ""
        for ch in title where ch != "/" && ch != ":" && !ch.isNewline {
            guard result.utf8.count + ch.utf8.count <= 180 else { break }
            result.append(ch)
        }
        let name = result.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        return name.isEmpty ? "Afterpeak" : name + " · Afterpeak"
    }

    /// Create each file exclusively. Another app might have taken the name
    /// since the user opened the folder picker.
    static func create(_ data: Data, beside folder: URL, title: String) throws -> URL {
        guard folder.isFileURL else { throw FilmError.notLocal }
        let name = baseName(title)
        for i in 1...1000 {
            let suffix = i == 1 ? "" : " \(i)"
            let destination = folder.appendingPathComponent(name + suffix + ".png")
            do {
                try data.write(to: destination, options: .withoutOverwriting)
                return destination
            } catch CocoaError.fileWriteFileExists { continue }
        }
        throw CocoaError(.fileWriteFileExists)
    }
}
