import Cocoa

struct SessionGate {
    let id: String
    let index: URL
    init(_ id: String) throws {
        guard UUID(uuidString:id) != nil else { throw Options.Invalid("A valid Codex thread ID is required.") }
        self.id = id.lowercased()
        let home = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath:$0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        index = home.appendingPathComponent("session_index.jsonl")
    }

    static func uniqueTitle(_ id: String, in data: String) -> String? {
        struct Entry: Decodable { let id, thread_name: String }
        let decoder = JSONDecoder()
        var names = [String:String]()
        for line in data.split(separator:"\n") {
            guard let entry = try? decoder.decode(Entry.self,from:Data(line.utf8)) else { return nil }
            names[entry.id] = entry.thread_name
        }
        guard let title = names[id], !title.isEmpty, names.values.filter({$0 == title}).count == 1 else { return nil }
        return title
    }

    func visible() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == "com.openai.codex" else { return false }
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        var window: CFTypeRef?, title: CFTypeRef?
        guard AXUIElementCopyAttributeValue(ax,kAXFocusedWindowAttribute as CFString,&window) == .success,
              let window, AXUIElementCopyAttributeValue(window as! AXUIElement,kAXTitleAttribute as CFString,&title) == .success,
              let focused = title as? String, let data = try? String(contentsOf:index,encoding:.utf8) else { return false }
        return Self.uniqueTitle(id,in:data) == focused
    }

    func schedule(_ flags: [String]) throws {
        guard AXIsProcessTrusted() else { throw Options.Invalid("Cannot read the active Codex window title. No effect was scheduled.") }
        guard FileManager.default.isReadableFile(atPath:index.path) else { throw Options.Invalid("The local Codex session index is unavailable.") }
        let worker = Process()
        worker.executableURL = Bundle.main.executableURL?.resolvingSymlinksInPath()
        worker.arguments = ["wait-for-codex",id] + flags
        worker.standardInput = FileHandle.nullDevice
        worker.standardOutput = FileHandle.nullDevice
        worker.standardError = FileHandle.nullDevice
        try worker.run()
    }

    func acquireLock() {
        let lock = FileManager.default.temporaryDirectory.appendingPathComponent("desktop-confetti-" + id)
        let fd = open(lock.path,O_CREAT | O_RDWR | O_NOFOLLOW,0o600)
        guard fd >= 0, flock(fd, LOCK_EX | LOCK_NB) == 0 else { exit(0) }
    }

    func waitForFocus(until deadline: Date) {
        while Date() < deadline {
            if autoreleasepool(invoking:visible) {
                Thread.sleep(forTimeInterval:0.25)
                if visible() { return }
            }
            RunLoop.main.run(until:Date(timeIntervalSinceNow:0.7))
        }
        exit(0)
    }
}
