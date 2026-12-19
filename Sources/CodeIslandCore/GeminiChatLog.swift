import Foundation

/// The JSONL chat log Gemini CLI writes since 0.39: one record per line, with edits and
/// rewinds replayed on top of earlier messages. Ported from `wxtsky/CodeIsland` (MIT).
public enum GeminiChatLog {
    public struct Chat {
        public let sessionId: String?
        public let messages: [[String: Any]]
    }

    /// A long log is read from its first line (which names the session) and its tail.
    public static func read(path: String, tailBytes: UInt64 = 256 * 1024) -> Chat? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        let size = handle.seekToEndOfFile()

        var chunks: [Data] = []
        if size <= tailBytes {
            handle.seek(toFileOffset: 0)
            chunks.append(handle.readDataToEndOfFile())
        } else {
            handle.seek(toFileOffset: 0)
            let head = handle.readData(ofLength: 64 * 1024)
            if let newline = head.firstIndex(of: 0x0A) { chunks.append(Data(head[head.startIndex..<newline])) }
            handle.seek(toFileOffset: size - tailBytes)
            let tail = handle.readDataToEndOfFile()
            // The window starts inside a record: skip to the next line.
            if let newline = tail.firstIndex(of: 0x0A) { chunks.append(Data(tail[tail.index(after: newline)...])) }
        }
        return replay(chunks)
    }

    private static func replay(_ chunks: [Data]) -> Chat {
        var sessionId: String?
        var order: [String] = []
        var byId: [String: [String: Any]] = [:]

        func add(_ message: [String: Any]) {
            guard let id = message["id"] as? String, message["$patch"] == nil else { return }
            if byId[id] == nil { order.append(id) }
            byId[id] = message
        }
        func patch(_ change: [String: Any]) {
            guard let id = change["id"] as? String, var message = byId[id] else { return }
            if let content = change["content"] { message["content"] = content }
            byId[id] = message
        }

        for chunk in chunks {
            for line in chunk.split(separator: 0x0A) {
                guard let record = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any] else { continue }
                if let target = record["$rewindTo"] as? String {
                    if let index = order.firstIndex(of: target) {
                        for id in order[index...] { byId[id] = nil }
                        order.removeSubrange(index...)
                    } else {
                        order = []
                        byId = [:]
                    }
                } else if let change = record["$patch"] as? [String: Any] {
                    patch(change)
                    for case let update as [String: Any] in change["updates"] as? [Any] ?? [] { patch(update) }
                    for case let id as String in change["removeIds"] as? [Any] ?? [] {
                        byId[id] = nil
                        order.removeAll { $0 == id }
                    }
                    if let orderIds = change["orderIds"] as? [Any] {
                        let moved = orderIds.compactMap { $0 as? String }.filter { byId[$0] != nil }
                        let movedSet = Set(moved)
                        order = order.filter { !movedSet.contains($0) } + moved
                    }
                } else if record["id"] is String {
                    add(record)
                } else if let set = record["$set"] as? [String: Any] {
                    if let id = set["sessionId"] as? String { sessionId = id }
                    if let messages = set["messages"] as? [Any] {
                        order = []
                        byId = [:]
                        for case let message as [String: Any] in messages { add(message) }
                    }
                } else if let id = record["sessionId"] as? String, record["projectHash"] is String {
                    sessionId = id
                    for case let message as [String: Any] in record["messages"] as? [Any] ?? [] { add(message) }
                }
            }
        }
        return Chat(sessionId: sessionId, messages: order.compactMap { byId[$0] })
    }
}
