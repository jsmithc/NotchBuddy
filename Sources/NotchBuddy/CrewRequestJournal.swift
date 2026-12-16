import Foundation

/// Durable reconciliation references only. No prompts, replies or credentials.
actor CrewRequestJournal {
    static let shared = CrewRequestJournal()
    struct Record: Codable {
        let key: String
        let model: String
        let created: Date
        var requestID = ""
        var state = "prepared"
    }
    private let file: URL
    private var records: [Record]
    private let unreadable: Bool
    init(file: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchBuddy/crew-requests.json")) {
        self.file = file
        let decoded = (try? JSONDecoder().decode([Record].self, from: Data(contentsOf: file)))
        unreadable = FileManager.default.fileExists(atPath: file.path) && decoded == nil
        records = decoded ?? []
    }
    func begin(key: String, model: String) throws {
        guard !unreadable else { throw NSError(domain: "NotchBuddyCrew", code: 1, userInfo: [NSLocalizedDescriptionKey: "Crew request history could not be read. Preserve crew-requests.json before repairing it."]) }
        records.append(Record(key: key, model: model, created: Date()))
        try save()
    }
    func mark(key: String, id: String = "", state: String) {
        guard let index = records.firstIndex(where: { $0.key == key }) else { return }
        if !id.isEmpty { records[index].requestID = id }
        records[index].state = state
        try? save() // The pre-submission key remains durable even if this update fails.
    }
    private func save() throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(records).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
