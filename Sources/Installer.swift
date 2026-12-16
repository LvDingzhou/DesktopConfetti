import SwiftUI

struct Client: Identifiable {
    let id: String
    let folder: String
    let rule: String?
    init(_ name: String, _ folder: String, _ rule: String? = nil) {
        self.id = name
        self.folder = folder
        self.rule = rule
    }
    static let codex = Client("Codex",".codex","AGENTS.md")
    static let all: [Client] = [
        .codex,
        Client("Claude Code",".claude","CLAUDE.md"),
        Client("Gemini CLI",".gemini","GEMINI.md"),
        Client("GitHub Copilot · CLI / VS Code",".copilot","copilot-instructions.md"),
        Client("OpenCode",".config/opencode","AGENTS.md"),
        Client("Google Antigravity",".gemini/config","GEMINI.md"),
        Client("Kiro",".kiro","steering/desktop-confetti.md"),
        Client("Windsurf",".codeium/windsurf","memories/global_rules.md"),
        Client("Qwen Code",".qwen","QWEN.md"),
        Client("Kimi Code",".kimi-code","AGENTS.md"),
        Client("Pi",".pi/agent","AGENTS.md"),
        Client("Cursor",".cursor"),
        Client("TRAE China",".trae-cn"),
        Client("TRAE Global",".trae"),
        Client("Cline",".cline"),
        Client("OpenClaw",".openclaw"),
        Client("Hermes Agent",".hermes"),
        Client("Devin",".config/devin"),
        Client("Shared Agent Skills",".agents")
    ]
}

struct AgentInstaller {
    let home: URL
    let codex: URL
    let resources: URL
    let tool: URL
    private let files = FileManager.default
    private let begin = "<!-- desktop-confetti:begin -->"
    private let end = "<!-- desktop-confetti:end -->"

    struct Conflict: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func bundled() throws -> Self {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let root = ProcessInfo.processInfo.environment["CODEX_HOME"].flatMap {
            $0.isEmpty ? nil : URL(fileURLWithPath:$0)
        } ?? home.appendingPathComponent(".codex")
        guard let resources = Bundle.main.resourceURL,
              let tool = Bundle.main.url(forAuxiliaryExecutable:"confetti") else {
            throw Conflict("App resources are missing. Reinstall Desktop Confetti.")
        }
        return Self(home:home,codex:root,resources:resources,tool:tool)
    }

    func root(_ client: Client) -> URL {
        client.id == Client.codex.id ? codex : home.appendingPathComponent(client.folder)
    }

    private func ruleUpdate(_ path: URL, codexClient: Bool) throws -> (URL,Data)? {
        let name = codexClient ? "Interaction.md" : "LocalInteraction.md"
        let rules = try String(contentsOf:resources.appendingPathComponent(name),encoding:.utf8)
        let target = path.resolvingSymlinksInPath()
        let original = files.fileExists(atPath:target.path) ? try String(contentsOf:target,encoding:.utf8) : ""
        var updated = original
        let block = begin + "\n" + rules + end
        if original.contains(begin) || original.contains(end) {
            guard let a = original.range(of:begin), let b = original.range(of:end),
                  a.upperBound <= b.lowerBound, original.components(separatedBy:begin).count == 2,
                  original.components(separatedBy:end).count == 2 else {
                throw Conflict("Missing or duplicate rule markers in " + path.path)
            }
            updated.replaceSubrange(a.lowerBound..<b.upperBound,with:block)
        } else if !original.contains(rules.trimmingCharacters(in:.newlines)) {
            if original.contains("desktop-confetti") {
                throw Conflict("Custom confetti rules found. Review " + path.path)
            }
            updated += (original.isEmpty ? "" : "\n\n") + block + "\n"
        }

        return updated == original ? nil : (target,Data(updated.utf8))
    }

    func install(_ client: Client = .codex) throws -> Bool {
        let link = home.appendingPathComponent(".local/bin/confetti")
        guard files.isExecutableFile(atPath:tool.path) else { throw Conflict("The confetti executable is missing.") }
        let base = root(client)
        let codexClient = client.id == Client.codex.id
        var writes: [(URL,Data)] = []
        let names = codexClient ? ["SKILL.md","agents/openai.yaml"] : ["SKILL.md"]
        for file in names {
            let name = "desktop-confetti/" + file
            let data = try Data(contentsOf:resources.appendingPathComponent(name))
            let dest = base.appendingPathComponent("skills/" + name).resolvingSymlinksInPath()
            if files.fileExists(atPath:dest.path), try Data(contentsOf:dest) == data { continue }
            writes.append((dest,data))
        }
        if let rule = client.rule {
            let override = base.appendingPathComponent("AGENTS.override.md")
            let path = codexClient && files.fileExists(atPath:override.path) ? override : base.appendingPathComponent(rule)
            if let change = try ruleUpdate(path,codexClient:codexClient) { writes.append(change) }
        }
        var changed = false
        if link.resolvingSymlinksInPath() != tool.resolvingSymlinksInPath() {
            let old = try? files.destinationOfSymbolicLink(atPath:link.path)
            if let old, old.hasSuffix(".app/Contents/MacOS/confetti"), old.contains("DesktopConfetti.app/") {
                let temp = link.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
                try files.createSymbolicLink(at:temp,withDestinationURL:tool)
                defer { try? files.removeItem(at:temp) }
                guard rename(temp.path,link.path) == 0 else { throw Conflict("Could not update " + link.path) }
            } else if old != nil || files.fileExists(atPath:link.path) {
                throw Conflict("Another command already exists at " + link.path + ". The original file was preserved.")
            } else {
                try files.createDirectory(at:link.deletingLastPathComponent(),withIntermediateDirectories:true)
                try files.createSymbolicLink(at:link,withDestinationURL:tool)
            }
            changed = true
        }
        for (url,data) in writes {
            try files.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
            if files.fileExists(atPath:url.path) {
                try files.copyItem(at:url,to:url.appendingPathExtension(UUID().uuidString + ".bak"))
            }
            try data.write(to:url,options:.atomic)
            changed = true
        }
        return changed
    }
}

struct AgentInstallRow: View {
    @State private var showing = false
    @State private var selected: Set<String> = []
    @State private var results: [String:String] = [:]
    @State private var errors: [String] = []
    @AppStorage("localAgents") private var localAgents = false
    var body: some View {
        HStack {
            Text("Agents").frame(width:64,alignment:.leading)
            Text("Codex, Claude Code, Cursor and more").font(.callout).foregroundStyle(.secondary)
            Spacer()
            Button("Install skills and rules") { showing.toggle() }
                .popover(isPresented:$showing,arrowEdge:.trailing) { panel }
        }
    }

    private func row(_ client: Client) -> some View {
        let location = "~/" + client.folder + "/skills/desktop-confetti" + (client.rule.map { "  ·  ~/" + client.folder + "/" + $0 } ?? "")
        return HStack {
            Toggle(client.id,isOn:Binding(get:{ selected.contains(client.id) },set:{ on in
                if on { selected.insert(client.id) } else { selected.remove(client.id) }
            })).toggleStyle(.checkbox)
            Spacer()
            Text(results[client.id] ?? (client.rule == nil ? "Skill only" : "Skill and rules"))
                .font(.caption).foregroundStyle(.secondary)
        }.help(location)
    }

    private var panel: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("Local agents").font(.headline)
                Spacer()
                Button("Select detected") {
                    if let installer = try? AgentInstaller.bundled() {
                        selected = Set(Client.all.filter {
                            FileManager.default.fileExists(atPath:installer.root($0).path) && $0.folder != ".agents"
                        }.map(\.id))
                    }
                }.help("Select agents with existing settings folders. Review before installing.")
                Button(selected.count == Client.all.count ? "Clear" : "Select all") {
                    selected = selected.count == Client.all.count ? [] : Set(Client.all.map(\.id))
                }
            }
            ScrollView {
                VStack(spacing:8) {
                    ForEach(Client.all) { client in
                        row(client)
                    }
                }.padding(.trailing,10)
            }.frame(height:238)
            Divider()
            Toggle("Allow instant effects from other agents",isOn:$localAgents).toggleStyle(.checkbox)
            Text("Codex waits for the active chat. Other agents may play effects in the background. Skill-only clients decide when to load the skill.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                Text(results.isEmpty ? "Files are backed up before updates." : "Restart updated agents.").font(.caption)
                Spacer()
                Button("Done") { showing = false }
                Button("Install (\(selected.count))") { install() }
                    .disabled(selected.isEmpty).buttonStyle(.borderedProminent)
            }
        }.padding(16).frame(width:436)
        .alert("Some installations failed",isPresented:Binding(get:{ !errors.isEmpty },set:{ if !$0 { errors = [] } })) {
            Button("OK") { errors = [] }
        } message: { Text(errors.joined(separator:"\n")) }
    }

    private func install() {
        errors = []
        for client in Client.all where selected.contains(client.id) {
            do {
                results[client.id] = try AgentInstaller.bundled().install(client) ? "Installed" : "Up to date"
            } catch {
                results[client.id] = "Failed"
                errors.append(client.id + " · " + error.localizedDescription)
            }
        }
    }
}
