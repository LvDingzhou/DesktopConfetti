import Cocoa

func fail(_ reason: String) -> Never {
    FileHandle.standardError.write(Data((reason + "\n").utf8))
    exit(1)
}
let help = """
confetti [play] [options]    Play once using saved settings plus any overrides.
  --on-open ID          Wait up to 24 hours for this Codex thread to be active.
  --type confetti|star|heart|flower|balloon|sparkle|custom
  --emoji "🌸✨"        Use 1–32 characters as custom particles.
  --on-hit "💥"         Change to one character on hover. Use '' to clear.
  --count 1..600        Particles per display (integer).
  --duration 1..10      Seconds.
  --size 0.5..2.5       Scale factor.
  --origin sides|center|top|fireworks|meteor|ring
  --color fixed|random|'#FF3366'   Use the saved text color, random colors or hex.
  --pairs '{"🥚":"🐣","🌱":"🌸"}'   Mix up to 32 hover pairs. Use '{}' to clear.
  Do not mix --pairs with --emoji or --on-hit. --emoji alone clears hover effects.
  --screen all|cursor   All displays or the display under the pointer.
  confetti play --type heart --count 100
  confetti play --emoji "🌸" --origin top --duration 3 --screen cursor

confetti policy         Show mode, allowed events, cooldown and remaining seconds.
confetti react --event EVENT [options]   Instant local agent effect (opt in first).
confetti play --event EVENT [options]    Apply event and shared cooldown rules.
  Events: breakthrough, discovery, complete, fixed, milestone, attention,
          blocked, thanks, fun
  With --on-open, the event defaults to breakthrough.

confetti config show    Print saved settings as JSON.
confetti config set [options]   Save without playing. Excludes --on-open and --event.
  --mode quiet|reserved|natural|lively|custom    Default: natural.
  --cooldown 0..86400   Seconds between automatic effects. Default: 300.
  --events complete,thanks,fun   Events for custom mode.
  --shortcut ctrl+opt+cmd+space   Use default to reset the shortcut.
  confetti config set --type star --origin ring --count 200
confetti config reset   Restore defaults and clear all pairs.
"""
guard let binary = Bundle.main.executableURL?.resolvingSymlinksInPath() else { fail("Cannot locate the command path.") }
let url = binary.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
var args = Array(CommandLine.arguments.dropFirst())
var config: String?
if args == ["policy"] { config = "policy"; args = [] }
if args.first == "config" {
    args.removeFirst()
    if args.first != "--help" && args.first != "-h" {
        config = args.isEmpty ? "show" : args.removeFirst()
        guard ["show","set","reset","help"].contains(config!) else { fail("Usage: confetti config show, set or reset") }
        if config == "help" { print(help); exit(0) }
    }
}
let worker = args.first == "wait-for-codex"
var session: SessionGate?
if worker {
    guard args.count >= 2 else { fail("Missing thread ID.") }
    args.removeFirst()
    do { session = try SessionGate(args.removeFirst()) } catch { fail(String(describing:error)) }
}
let localReact = config == nil && !worker && args.first == "react"
if localReact || args.first == "play" { args.removeFirst() }
if args == ["--help"] || args == ["-h"] || args == ["help"] { print(help); exit(0) }
var options: [String:String] = [:]
while !args.isEmpty {
    let flag = args.removeFirst()
    guard flag.hasPrefix("--"), !args.isEmpty else { fail("Missing or invalid argument. See confetti --help.") }
    let key = String(flag.dropFirst(2))
    guard options[key] == nil else { fail("Duplicate option " + flag) }
    options[key] = args.removeFirst()
}
let target = options.removeValue(forKey:"on-open")
var event: String?
do {
    if let config {
        guard (config == "set") == !options.isEmpty, options["action"] == nil, target == nil else {
            fail("Usage: confetti config show, set --option value or reset")
        }
    }
    if config == nil {
        if localReact && (target != nil || options["event"] == nil) { fail("react requires --event and does not accept --on-open.") }
        event = options.removeValue(forKey:"event") ?? (target == nil && !worker ? nil : "breakthrough")
        _ = try Options(options)
        if let event {
            options["event"] = event
            config = localReact ? "localReact" : (target == nil ? "react" : "check")
        }
    }
    session?.acquireLock()
} catch { fail(String(describing:error)) }
let id = "local.ldz.desktopconfetti"
func runningApp() -> NSRunningApplication? {
    NSRunningApplication.runningApplications(withBundleIdentifier:id).first { $0.bundleURL?.path == url.path && !$0.isTerminated }
}
let deadline = Date(timeIntervalSinceNow:86400)
while true {
    session?.waitForFocus(until:deadline)
    if runningApp() == nil {
        let launch = Process()
        launch.executableURL = URL(fileURLWithPath:"/usr/bin/open")
        launch.arguments = ["-g",url.path,"--args","--background"]
        do { try launch.run() } catch { fail(error.localizedDescription) }
        launch.waitUntilExit()
        guard launch.terminationStatus == 0 else { fail("Could not launch Desktop Confetti.") }
    }
    func waitUntil(_ ready: () -> Bool) {
        let end = Date(timeIntervalSinceNow:5)
        while !ready() && Date() < end { RunLoop.main.run(until:Date(timeIntervalSinceNow:0.025)) }
    }
    let token = UUID().uuidString
    let center = DistributedNotificationCenter.default()
    var ready = false
    let probe = center.addObserver(forName:Notification.Name(id+".ready"),object:token,queue:.main) { _ in ready = true }
    for _ in 0..<50 {
        center.postNotificationName(Notification.Name(id+".ping"),object:token,userInfo:nil,deliverImmediately:true)
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.1))
        if ready { break }
    }
    center.removeObserver(probe)
    guard ready else { fail("Desktop Confetti timed out during startup.") }
    if let config {
        if let session, !session.visible() { continue }
        options["action"] = config
        guard let port = CFMessagePortCreateRemote(nil,"local.ldz.desktopconfetti.config" as CFString),
              let payload = try? JSONEncoder().encode(options) else { fail("Settings unavailable. Restart Desktop Confetti.") }
        var reply: Unmanaged<CFData>?
        let status = CFMessagePortSendRequest(port,1,payload as CFData,2,3,CFRunLoopMode.defaultMode.rawValue,&reply)
        guard status == 0, let bytes = reply?.takeRetainedValue() as Data?,
              let json = try? JSONSerialization.jsonObject(with:bytes) as? [String:Any] else { fail("No confirmation received for the request.") }
        if let reason = json["error"] as? String { fail(reason) }
        if let target, json["allowed"] as? Bool == true {
            options.removeValue(forKey:"action")
            do {
                let gate = try SessionGate(target)
                try gate.schedule(options.flatMap { ["--" + $0.key, $0.value] })
            } catch { fail(String(describing:error)) }
            print(#"{"ok":true,"scheduled":true}"#)
            exit(0)
        }
        print(String(decoding:bytes,as:UTF8.self))
        exit(0)
    }
    var confirmed = false
    let observer = center.addObserver(forName:Notification.Name(id+".played"),object:token,queue:.main) { _ in confirmed = true }
    if let session, !session.visible() { center.removeObserver(observer); continue }
    center.postNotificationName(Notification.Name(id+".play"),object:token,userInfo:options,deliverImmediately:true)
    waitUntil { confirmed }
    center.removeObserver(observer)
    guard confirmed else { fail("No confirmation received. Playback status unknown.") }
    print("{\"ok\":true,\"bursts\":1}")
    break
}
