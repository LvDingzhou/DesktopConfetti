import Foundation

let suite = "confetti.tests." + UUID().uuidString
let d = UserDefaults(suiteName:suite)!
defer { d.removePersistentDomain(forName:suite) }
d.register(defaults:InteractionPolicy.defaults)
let initial = InteractionPolicy(d)
precondition(initial.mode == "natural" && initial.cooldown == 300 && initial.remaining == 0)
precondition(initial.allowed == ["breakthrough","discovery","complete","fixed","thanks"])
for (mode,count) in ["quiet":0,"reserved":1,"natural":5,"lively":9,"custom":2] {
    var args = ["mode":mode,"events":"fun,fixed,fun"]
    for (key,value) in try InteractionPolicy.changes(&args) { d.set(value,forKey:key) }
    precondition(InteractionPolicy(d).allowed.count == count)
}
d.set("custom",forKey:"interactionMode")
d.set(1000.0,forKey:"lastReaction")
precondition(InteractionPolicy(d,now:1299.9).skip("fun") == "cooldown")
precondition(InteractionPolicy(d,now:1300).skip("fixed") == nil)
precondition(InteractionPolicy(d,now:1300).skip("thanks") == "mode")
d.set("quiet",forKey:"interactionMode")
precondition(InteractionPolicy(d,now:1301).skip("fixed") == "mode")
for invalid in [["mode":"bad"],["cooldown":"86401"],["events":"fun,bad"]] {
    var args = invalid
    precondition((try? InteractionPolicy.changes(&args)) == nil)
}
print("Policy tests passed")

let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? fm.removeItem(at:root) }
let bundle = URL(fileURLWithPath:"build/DesktopConfetti.app/Contents")
let codex = root.appendingPathComponent(".codex")
let installer = AgentInstaller(home:root,codex:codex,resources:bundle.appendingPathComponent("Resources"),tool:bundle.appendingPathComponent("MacOS/confetti"))
let rules = codex.appendingPathComponent("AGENTS.md")
let skill = codex.appendingPathComponent("skills/desktop-confetti/SKILL.md")
let command = root.appendingPathComponent(".local/bin/confetti")
func verify(_ result: Bool) { precondition(result) }
try verify(installer.install())
try verify(!installer.install())
verify(fm.isExecutableFile(atPath:command.path))
try verify(Data(contentsOf:skill) == Data(contentsOf:URL(fileURLWithPath:"skills/desktop-confetti/SKILL.md")))
try verify(String(contentsOf:rules,encoding:.utf8).contains("--on-open"))
try "My preferences".write(to:rules,atomically:true,encoding:.utf8)
try "old".write(to:skill,atomically:true,encoding:.utf8)
try verify(installer.install())
try verify(!installer.install())
try verify(String(contentsOf:rules,encoding:.utf8).hasPrefix("My preferences\n\n"))
try verify(fm.contentsOfDirectory(atPath:codex.path).contains { $0.hasSuffix(".bak") })
try fm.removeItem(at:command)
try "other".write(to:command,atomically:true,encoding:.utf8)
verify((try? installer.install()) == nil)
try verify(String(contentsOf:command,encoding:.utf8) == "other")
print("Installer tests passed")

try fm.removeItem(at:command)
verify(Set(Client.all.map(\.id)).count == Client.all.count)
for client in Client.all.dropFirst() {
    let base = root.appendingPathComponent(client.folder)
    let file = base.appendingPathComponent("skills/desktop-confetti/SKILL.md")
    try verify(installer.install(client))
    try verify(!installer.install(client))
    try verify(String(contentsOf:file,encoding:.utf8).contains("react --event"))
    if let rule = client.rule {
        let text = try String(contentsOf:base.appendingPathComponent(rule),encoding:.utf8)
        verify(text.contains("localAgents") && !text.contains("CODEX_THREAD_ID"))
        verify(text.components(separatedBy:"desktop-confetti:begin").count == 2)
    } else {
        try verify(fm.contentsOfDirectory(atPath:base.path) == ["skills"])
    }
}
d.set("natural",forKey:"interactionMode")
verify(InteractionPolicy(d,now:1400).skip("fixed",local:true) == "localAgents")
d.set(true,forKey:"localAgents")
verify(InteractionPolicy(d,now:1400).skip("fixed",local:true) == nil)
verify(InteractionPolicy(d,now:1200).skip("fixed",local:true) == "cooldown")
d.set("quiet",forKey:"interactionMode")
verify(InteractionPolicy(d,now:1400).skip("fixed",local:true) == "mode")
print("Multi-client tests passed", Client.all.count)
