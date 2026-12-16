import SwiftUI

struct InteractionPolicy {
    static let modes = ["quiet","reserved","natural","lively","custom"]
    static let labels = ["Quiet","Reserved","Natural","Lively","Custom"]
    static let events = ["breakthrough","discovery","complete","fixed","milestone","attention","blocked","thanks","fun"]
    static let titles = ["Breakthrough","Discovery","Long task done","Hard bug fixed","Milestone","Needs approval","Needs help","Thank you","Playful moment"]
    static let natural = ["breakthrough","discovery","complete","fixed","thanks"]
    static let defaults: [String:Any] = ["localAgents":false,"interactionMode":"natural","cooldown":300,"customEvents":natural.joined(separator:",")]
    let localAgents: Bool
    let mode: String
    let cooldown: Int
    let custom: [String]
    let remaining: Int

    init(_ d: UserDefaults = .standard, now: Double = Date().timeIntervalSince1970) {
        localAgents = d.bool(forKey:"localAgents")
        mode = d.string(forKey:"interactionMode") ?? "natural"
        cooldown = d.object(forKey:"cooldown") as? Int ?? 300
        custom = (d.string(forKey:"customEvents") ?? Self.natural.joined(separator:",")).split(separator:",").map(String.init)
        remaining = Int(dc_remaining(Int32(clamping: cooldown), now - d.double(forKey:"lastReaction")))
    }
    var allowed: [String] {
        let mask = Self.events.enumerated().reduce(Int32(0)) { flags, entry in
            custom.contains(entry.element) ? flags | (1 << entry.offset) : flags
        }
        let allowed = dc_events(Int32(Self.modes.firstIndex(of: mode) ?? 0), mask)
        return Self.events.indices.compactMap { (allowed & (1 << $0)) != 0 ? Self.events[$0] : nil }
    }
    var info: [String:Any] {
        ["localAgents":localAgents,"mode":mode,"events":allowed,"cooldown":cooldown,"remaining":remaining]
    }
    func skip(_ event: String, local: Bool = false) -> String? {
        if local && !localAgents { return "localAgents" }
        if !allowed.contains(event) { return "mode" }
        return remaining > 0 ? "cooldown" : nil
    }
    static func changes(_ args: inout [String:String]) throws -> [String:Any] {
        var changes: [String:Any] = [:]
        if let value = args.removeValue(forKey:"mode") {
            guard modes.contains(value) else { throw Options.Invalid("Unknown interaction mode.") }
            changes["interactionMode"] = value
        }
        if let value = args.removeValue(forKey:"cooldown") {
            guard let seconds = Int(value), (0...86400).contains(seconds) else { throw Options.Invalid("Cooldown must be between 0 and 86400 seconds.") }
            changes["cooldown"] = seconds
        }
        if let value = args.removeValue(forKey:"events") {
            let choices = value.split(separator:",").map(String.init)
            guard choices.allSatisfy(events.contains) else { throw Options.Invalid("Unknown event.") }
            changes["customEvents"] = events.filter(choices.contains).joined(separator:",")
        }
        return changes
    }
}

struct InteractionControls: View {
    @AppStorage("interactionMode") var mode = "natural"
    @AppStorage("cooldown") var cooldown = 300
    @AppStorage("customEvents") var choices = InteractionPolicy.natural.joined(separator:",")
    @State private var details = false
    private typealias Policy = InteractionPolicy

    var body: some View {
        HStack {
            Text("AI mode").frame(width:64,alignment:.leading)
            Picker("AI mode",selection:$mode) {
                ForEach(Policy.modes.indices,id:\.self) { i in Text(Policy.labels[i]).tag(Policy.modes[i]) }
            }.labelsHidden().pickerStyle(.segmented)
            Button { details.toggle() } label: { Image(systemName:"slider.horizontal.3") }
                .help("Events and cooldown").accessibilityLabel("Interaction settings")
                .popover(isPresented:$details) { preferences }
        }.onChange(of:mode) { _,value in if value == "custom" { details = true } }
    }
    private var preferences: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Automatic effects").font(.headline)
            if mode == "quiet" {
                Text("Only manual playback and keyboard shortcuts are enabled.")
            } else {
                if mode == "custom" {
                    LazyVGrid(columns:[GridItem(.flexible(),alignment:.leading),GridItem(.flexible(),alignment:.leading)],spacing:10) {
                        ForEach(Policy.events.indices,id:\.self) { i in
                            let event = Policy.events[i]
                            Toggle(Policy.titles[i],isOn:Binding(
                                get:{ choices.split(separator:",").contains(Substring(event)) },
                                set:{ on in
                                    var current = Set(choices.split(separator:",").map(String.init))
                                    if on { current.insert(event) } else { current.remove(event) }
                                    choices = Policy.events.filter(current.contains).joined(separator:",")
                                }))
                        }
                    }
                } else {
                    Text(Policy.events.indices.filter { InteractionPolicy().allowed.contains(Policy.events[$0]) }
                        .map { Policy.titles[$0] }.joined(separator:", ")).fixedSize(horizontal:false,vertical:true)
                }
                Divider()
                Picker("Cooldown",selection:$cooldown) {
                    ForEach(Array(Set([0,30,60,120,300,600,1800,3600,cooldown])).sorted(),id:\.self) { n in
                        Text(n == 0 ? "None" : n%60 == 0 ? "\(n/60) min" : "\(n) sec").tag(n)
                    }
                }
                Text("Manual playback is always available.").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(16).frame(width:346)
    }
}
