import Cocoa
import Carbon
import QuartzCore

import SwiftUI

let symbols = ["", "⭐️", "❤️", "🌸", "🎈", "✨"]
let names = ["Confetti","Stars","Hearts","Flowers","Balloons","Sparkles","Custom"]
final class Shortcut: ObservableObject {
    static let standard = [kVK_Space, controlKey | optionKey | cmdKey]
    private let names: [Int:String] = {
        var keys = [kVK_Space:"Space", kVK_Return:"↩", kVK_Tab:"⇥", kVK_Delete:"⌫",
                    kVK_LeftArrow:"←", kVK_RightArrow:"→", kVK_UpArrow:"↑", kVK_DownArrow:"↓"]
        for (code, char) in zip([0,1,2,3,4,5,6,7,8,9,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,37,38,39,40,41,42,43,44,45,46,47,50], "ASDFHGZXCVBQWERYT123465=97-80]OU[IPLJ'K;\\,/NM.`") { keys[code] = String(char) }
        for (i,code) in [122,120,99,118,96,97,98,100,101,109,103,111].enumerated() { keys[code] = "F\(i+1)" }
        return keys
    }()
    private let modifiers: [(NSEvent.ModifierFlags, Int, String)] = [
        (.control,controlKey,"⌃"),(.option,optionKey,"⌥"),(.shift,shiftKey,"⇧"),(.command,cmdKey,"⌘")]
    private var current: [Int] = []
    private var ref: EventHotKeyRef?
    private var monitor: Any?
    weak var menuItem: NSMenuItem?
    @Published var label = "Not set"
    @Published var recording = false
    @Published var message = ""

    func apply(_ pair: [Int]) {
        cancel()
        message = ""
        guard pair != current else { return }
        guard pair.count == 2, let key = names[pair[0]], let mask = UInt32(exactly:pair[1]) else { return }
        var next: EventHotKeyRef?
        let code = RegisterEventHotKey(UInt32(pair[0]),mask,
            EventHotKeyID(signature:0x434F4E46,id:UInt32(pair[0]) | (mask << 8)),
            GetApplicationEventTarget(),0,&next)
        guard code == noErr else {
            message = "Shortcut unavailable. Try another combination."
            return
        }
        if let old = ref { UnregisterEventHotKey(old) }
        ref = next
        current = pair
        label = modifiers.filter { pair[1] & $0.1 != 0 }.map { $0.2 }.joined() + key
        menuItem?.title = "Play   " + label
        UserDefaults.standard.set(pair,forKey:"shortcut")
    }
    func setFromCLI(_ value: String) throws {
        if value == "default" { apply(Self.standard) }
        else {
            let parts = value.uppercased().split(separator:"+").map(String.init)
            let flags = ["CTRL":controlKey,"OPT":optionKey,"ALT":optionKey,"SHIFT":shiftKey,"CMD":cmdKey]
            let special = ["SPACE":"Space","RETURN":"↩","TAB":"⇥","DELETE":"⌫","LEFT":"←","RIGHT":"→","UP":"↑","DOWN":"↓"]
            guard let last = parts.last, let key = names.first(where: { $0.value == (special[last] ?? last) }),
                  parts.dropLast().allSatisfy({ flags[$0] != nil }) else { throw Options.Invalid("Example shortcut: ctrl+opt+cmd+space") }
            let mask = parts.dropLast().reduce(0) { $0 | (flags[$1] ?? 0) }
            guard mask & (controlKey | optionKey | cmdKey) != 0 else { throw Options.Invalid("Include at least one of ctrl, opt or cmd.") }
            apply([key.key,mask])
        }
        if !message.isEmpty { throw Options.Invalid(message) }
    }

    func cancel() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        message = ""
    }
    func record() {
        recording = true
        message = "Press a new shortcut or Esc to cancel."
        monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] e in
            guard let self else { return e }
            if e.keyCode == kVK_Escape { self.cancel(); return nil }
            let flags = e.modifierFlags
            let mask = self.modifiers.reduce(0) { flags.contains($1.0) ? $0 | $1.1 : $0 }
            guard mask & (controlKey | optionKey | cmdKey) != 0, self.names[Int(e.keyCode)] != nil else {
                self.message = "Combine ⌃, ⌥ or ⌘ with a key such as a letter, digit or Space."
                return nil
            }
            self.apply([Int(e.keyCode),mask])
            return nil
        }
    }
}

private extension NSColor {
    static func textInk(_ rgb: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((rgb >> 16) & 255)/255,
                green: CGFloat((rgb >> 8) & 255)/255,
                blue: CGFloat(rgb & 255)/255, alpha: 1)
    }

    var packedRGB: Int? {
        guard let c = usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> Int { Int((min(1,max(0,v))*255).rounded()) }
        return (byte(c.redComponent) << 16) | (byte(c.greenComponent) << 8) | byte(c.blueComponent)
    }
}

private let pairs = [("💣","💥"),("🥚","🐣"),("🌱","🌸"),("🐛","🦋"),("💔","❤️"),("😐","😍")]

private struct IconPicker: View {
    let label: String
    @Binding var selection: String
    @State private var showing = false
    private static let icons = pairs.flatMap { [$0.0,$0.1] } +
        ["🎉","🎈","✨","⭐️","🌟","🎆","🍀","🌈","🌙","☀️","🔥","❄️",
         "🐱","🐶","🐰","🐼","🐥","🐸","🍓","🍒","🍎","🍑","🍉","🍬"]

    var body: some View {
        Button { showing.toggle() } label: {
            Image(systemName:"face.smiling").font(.system(size:15))
        }
        .fixedSize()
        .help(label).accessibilityLabel(label)
        .popover(isPresented:$showing) {
            VStack(alignment:.leading,spacing:10) {
                Text(label).font(.headline)
                LazyVGrid(columns:Array(repeating:GridItem(.fixed(36)),count:6),spacing:6) {
                    ForEach(Self.icons,id: \.self) { icon in
                        Button {
                            selection = icon
                            showing = false
                        } label: {
                            Text(icon).font(.system(size:23)).frame(width:36,height:36)
                                .background(RoundedRectangle(cornerRadius:8)
                                    .fill(selection == icon ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.05)))
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(14).frame(width:290)
        }
    }
}

struct Preferences: View {
    @ObservedObject var shortcut: Shortcut
    @AppStorage("selectedPairs") private var pairData = Data()
    private var selected: [String:String] {
        get { (try? JSONDecoder().decode([String:String].self,from:pairData)) ?? [:] }
        nonmutating set { pairData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }
    private func togglePair(_ from: String, _ to: String) {
        if selected[from] == to { selected[from] = nil }
        else { selected[from] = to }
    }
    private var extraPairs: [String] {
        selected.keys.filter { key in !pairs.contains { $0.0 == key && $0.1 == selected[key] } }.sorted()
    }
    @AppStorage("kind") var kind = 0
    @AppStorage("randomInk") var randomInk = false
    @AppStorage("textRGB") var textRGB = 0
    @AppStorage("onHit") var onHit = ""
    @AppStorage("custom") var custom = "🍀"
    @AppStorage("count") var count = 320.0
    @AppStorage("size") var size = 1.0
    @AppStorage("seconds") var seconds = 5.0
    @AppStorage("origin") var origin = 0
    @AppStorage("all") var all = true
    let play: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var measuredHeight: CGFloat = 0
    @State private var revealedHeight: CGFloat = 0
    private var targetHeight: CGFloat { kind == 6 ? measuredHeight : 0 }
    @State private var confirmReset = false
    private let motions = ["Sides","Center","Rain","Fireworks","Meteors","Ring"]

    var body: some View {
        VStack(alignment:.leading, spacing:15) {
            VStack(spacing:0) {
                HStack(spacing:6) {
                    ForEach(names.indices,id: \.self) { i in
                        Button { kind = i } label: {
                            VStack(spacing:5) {
                                if i == 6 {
                                    Image(systemName:"slider.horizontal.3").font(.system(size:19))
                                        .frame(height:28)
                                } else {
                                    Text(i == 0 ? "🎉" : symbols[i]).font(.system(size:23)).frame(height:28)
                                }
                                Text(names[i]).font(.system(size:12,weight:kind == i ? .semibold : .regular))
                            }
                            .frame(maxWidth:.infinity,minHeight:62)
                            .background(tile(kind == i))
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel(names[i])
                         .accessibilityAddTraits(kind == i ? .isSelected : [])
                    }
                }
                customEditor
                    .padding(.top,15)
                    .fixedSize(horizontal:false,vertical:true)
                    .onGeometryChange(for:CGFloat.self) { $0.size.height } action: { measuredHeight = $0 }
                    .opacity(min(1,Double(revealedHeight/max(1,measuredHeight))*1.3))
                    .frame(height:revealedHeight,alignment:.top)
                    .clipped()
                    .disabled(kind != 6)
                    .accessibilityHidden(kind != 6)
                    .task(id:targetHeight) { await resizeEditor(to:targetHeight) }
            }
            Picker("Effect",selection:$origin) {
                ForEach(motions.indices,id: \.self) { i in Text(motions[i]).tag(i) }
            }.labelsHidden().pickerStyle(.segmented).controlSize(.large).frame(maxWidth:.infinity)
            Divider()
            VStack(spacing:11) {
                row("Per screen",$count,10...600,10,"\(Int(count))")
                row("Size",$size,0.5...2.5,0.1,"\(Int((size*100).rounded()))%")
                row("Duration",$seconds,1...10,0.5,String(format:"%g s",seconds))
                HStack {
                    Text("Displays").frame(width:64,alignment:.leading)
                    Picker("Displays",selection:$all) {
                        Text("All").tag(true)
                        Text("Under pointer").tag(false)
                    }.labelsHidden().pickerStyle(.segmented).fixedSize()
                    Spacer()
                    Button("Reset all settings") { confirmReset = true }.buttonStyle(.link).foregroundStyle(.secondary)
                        .confirmationDialog("Reset all settings and clear your selected pairs?",isPresented:$confirmReset,titleVisibility:.visible) {
                            Button("Reset",role:.destructive) {
                                InteractionPolicy.defaults.keys.forEach { UserDefaults.standard.removeObject(forKey:$0) }
                                shortcut.apply(Shortcut.standard)
                                kind = 0; selected = [:]; custom = "🍀"; onHit = ""; textRGB = 0; randomInk = false
                                count = 320; size = 1; seconds = 5; origin = 0; all = true
                            }
                            Button("Cancel",role:.cancel) {}
                        }
                }
            }
            InteractionControls()
            AgentInstallRow()
            Divider()
            if !shortcut.message.isEmpty { Text(shortcut.message).font(.caption).foregroundStyle(.secondary) }
            HStack(spacing:8) {
                Text("Shortcut").foregroundStyle(.secondary)
                Button {
                    if shortcut.recording { shortcut.cancel() } else { shortcut.record() }
                } label: {
                    HStack(spacing:6) {
                        Text(shortcut.recording ? "Cancel" : shortcut.label).fontWeight(.medium)
                        if !shortcut.recording { Image(systemName:"pencil").foregroundStyle(.secondary) }
                    }
                }.help("Change global shortcut")
                Button { shortcut.apply(Shortcut.standard) } label: {
                    Image(systemName:"arrow.counterclockwise")
                }.buttonStyle(.borderless).help("Reset shortcut").accessibilityLabel("Reset shortcut")
                Spacer()
                Button(action:play) {
                    Label("Play now",systemImage:"party.popper.fill").frame(minWidth:100)
                }.buttonStyle(.borderedProminent).controlSize(.large)
            }
        }.padding(.horizontal,20).padding(.vertical,18).frame(width:592).fixedSize(horizontal:false,vertical:true)
    }

    // Publish intermediate layout sizes so AppKit follows the reveal without jumping.
    private func resizeEditor(to target: CGFloat) async {
        let initial = revealedHeight
        let delta = target - initial
        guard abs(delta) > 1 else { revealedHeight = target; return }
        let duration = min(reduceMotion ? 0.18 : 0.23, 0.10 + Double(abs(delta))*0.0009)
        let start = CACurrentMediaTime()
        while !Task.isCancelled {
            let t = min(1,(CACurrentMediaTime()-start)/duration)
            revealedHeight = initial + delta * (t*t*(3-2*t))
            if t == 1 { break }
            try? await Task.sleep(for:.milliseconds(12))
        }
    }

    private func tile(_ active: Bool) -> some View {
        RoundedRectangle(cornerRadius:10).fill(active ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.045))
            .overlay(RoundedRectangle(cornerRadius:10).stroke(active ? Color.accentColor : .clear,lineWidth:1.4))
    }

    private var customEditor: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(selected.isEmpty ? "Hover pairs" : "Random mix · \(selected.count) selected").font(.headline)
                Spacer()
                Button("Select presets") {
                    var updated = selected
                    for pair in pairs { updated[pair.0] = pair.1 }
                    selected = updated
                }.buttonStyle(.link)
                Button("Clear selection") { selected = [:] }.buttonStyle(.link).disabled(selected.isEmpty)
            }
            HStack(spacing:6) {
                ForEach(pairs.indices,id: \.self) { i in
                    let pair = pairs[i]
                    let active = selected[pair.0] == pair.1
                    Button { togglePair(pair.0,pair.1) } label: {
                        Text(pair.0 + " → " + pair.1).font(.system(size:16)).lineLimit(1)
                            .frame(maxWidth:.infinity,minHeight:35).background(tile(active)).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            if !extraPairs.isEmpty {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(extraPairs,id: \.self) { key in
                            Button(key + " → " + (selected[key] ?? "") + " ×") { selected[key] = nil }
                        }
                    }
                }.frame(height:30)
            }
            HStack(spacing:7) {
                TextField("Text or emoji",text:$custom).textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Particle text")
                IconPicker(label:"Choose a particle",selection:$custom)
                Image(systemName:"arrow.right").foregroundStyle(.secondary)
                TextField("On hover (optional)",text:$onHit).textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Change on hover")
                    .onChange(of:onHit) { _,value in
                        if value.count > 1 { onHit = String(value.prefix(1)) }
                    }
                    .overlay(alignment:.trailing) {
                        if !onHit.isEmpty {
                            Button { onHit = "" } label: { Image(systemName:"xmark.circle.fill") }
                                .buttonStyle(.borderless).foregroundStyle(.secondary).padding(.trailing,5)
                                .accessibilityLabel("Clear hover icon")
                        }
                    }
                IconPicker(label:"Choose a hover icon",selection:$onHit)
                Button("Add pair") { selected[custom] = onHit }
                    .disabled(custom.count != 1 || onHit.count != 1 || custom.first?.isWhitespace != false ||
                              onHit.first?.isWhitespace != false || selected[custom] == onHit ||
                              (selected.count >= 32 && selected[custom] == nil))
            }
            HStack(spacing:12) {
                ColorPicker("Text color",selection:Binding(
                    get: { Color(nsColor:.textInk(textRGB)) },
                    set: { if let rgb = NSColor($0).packedRGB { textRGB = rgb } }
                ),supportsOpacity:false).fixedSize().disabled(randomInk)
                Toggle("Random colors",isOn:$randomInk).toggleStyle(.checkbox).fixedSize()
                Spacer()
                if !selected.isEmpty { Text("Using selected pairs only").foregroundStyle(.secondary).font(.caption) }
            }
        }
    }
    func row(_ title:String,_ value:Binding<Double>,_ range:ClosedRange<Double>,_ step:Double,_ label:String) -> some View {
        HStack {
            Text(title).frame(width:64,alignment:.leading)
            Slider(value:Binding(get:{value.wrappedValue},set:{value.wrappedValue = ($0/step).rounded()*step}),in:range).accessibilityLabel(title)
            Text(label).monospacedDigit().frame(width:52,alignment:.trailing)
            Stepper(title,value:value,in:range,step:step).labelsHidden().controlSize(.small)
        }
    }
}

final class Confetti: NSObject, NSApplicationDelegate {
    let shortcut = Shortcut()
    func applicationDidResignActive(_ notification: Notification) { shortcut.cancel() }
    func trigger() {
        if shortcut.recording { shortcut.cancel() } else { play() }
    }
    var icon: NSStatusItem!

    private var configPort: CFMessagePort?
    func startConfiguration() {
        guard let port = CFMessagePortCreateLocal(nil,"local.ldz.desktopconfetti.config" as CFString, { _,_,data,_ in
            guard let data, let app = NSApp.delegate as? Confetti else { return nil }
            let result: [String:Any]
            do {
                let args = try JSONDecoder().decode([String:String].self,from:data as Data)
                result = try app.configure(args)
            } catch { result = ["error":String(describing:error)] }
            guard let bytes = try? JSONSerialization.data(withJSONObject:result,options:.sortedKeys) else { return nil }
            return Unmanaged.passRetained(bytes as CFData)
        },nil,nil) else { return }
        configPort = port
        CFMessagePortSetDispatchQueue(port,.main)
    }

    func configure(_ request: [String:String]) throws -> [String:Any] {
        var args = request
        let action = args.removeValue(forKey:"action")
        let d = UserDefaults.standard
        let policy = InteractionPolicy(d)
        if action == "policy" && args.isEmpty { return policy.info }
        if action == "check" || action == "react" || action == "localReact" {
            guard let event = args.removeValue(forKey:"event"), InteractionPolicy.events.contains(event) else {
                throw Options.Invalid("Unknown event. See confetti --help.")
            }
            if let reason = policy.skip(event,local:action == "localReact") {
                return ["ok":true,"played":false,"skipped":reason,"remaining":policy.remaining]
            }
            let options = try Options(args)
            if action == "check" { return ["allowed":true] }
            guard !NSScreen.screens.isEmpty else { throw Options.Invalid("No displays available.") }
            if NSApp.isHidden { NSApp.unhideWithoutActivation() }
            burst(options)
            d.set(Date().timeIntervalSince1970,forKey:"lastReaction")
            return ["ok":true,"played":true,"bursts":1]
        }
        if action == "reset" && args.isEmpty {
            try shortcut.setFromCLI("default")
            InteractionPolicy.defaults.keys.forEach { d.removeObject(forKey:$0) }
            for key in ["kind","custom","onHit","selectedPairs","textRGB","randomInk","count","seconds","size","origin","all"] {
                d.removeObject(forKey:key)
            }
        } else if action == "set" && !args.isEmpty {
            let updates = try InteractionPolicy.changes(&args)
            let hotkey = args.removeValue(forKey:"shortcut")
            let o = try Options(args)
            if args["count"] != nil && o.count < 10 {
                throw Options.Invalid("Saved counts must be 10–600. One-time effects can use as few as 1.")
            }
            if let hotkey { try shortcut.setFromCLI(hotkey) }
            for (key,value) in updates { d.set(value,forKey:key) }
            if args["count"] != nil { d.set(o.count,forKey:"count") }
            if args["duration"] != nil { d.set(o.seconds,forKey:"seconds") }
            if args["size"] != nil { d.set(o.size,forKey:"size") }
            if args["origin"] != nil { d.set(o.origin,forKey:"origin") }
            if args["screen"] != nil { d.set(o.all,forKey:"all") }
            if args["color"] != nil {
                d.set(o.rgb,forKey:"textRGB")
                d.set(o.randomInk,forKey:"randomInk")
            }
            if args["emoji"] != nil || args["on-hit"] != nil || args["pairs"] != nil {
                d.set(o.custom,forKey:"custom")
                d.set(o.onHit,forKey:"onHit")
                d.set(try JSONEncoder().encode(Dictionary(uniqueKeysWithValues:o.mix.map { ($0.key,$0.value) })),forKey:"selectedPairs")
            }
            if !args.isEmpty { d.set(o.kind,forKey:"kind") }
        } else if action != "show" || !args.isEmpty { throw Options.Invalid("Usage: confetti config show, set or reset") }
        let o = try Options([:])
        let pairs = d.data(forKey:"selectedPairs").flatMap { try? JSONDecoder().decode([String:String].self,from:$0) } ?? [:]
        return ["interaction":InteractionPolicy(d).info,"type":Options.types[o.kind],"origin":Options.origins[o.origin],"emoji":o.custom,
                "on-hit":o.onHit,"pairs":pairs,"count":o.count,"duration":o.seconds,"size":o.size,
                "screen":o.all ? "all" : "cursor","color":o.randomInk ? "random" : "fixed",
                "textRGB":String(format:"#%06X",o.rgb),"shortcut":shortcut.label]
    }

    var panel: NSWindow?
    @objc func settings() {
        NSApp.setActivationPolicy(.regular)
        if panel == nil {
            let controller = NSHostingController(rootView: Preferences(shortcut:shortcut) { [weak self] in self?.play() })
            controller.sizingOptions = [.preferredContentSize, .minSize, .maxSize]
            let window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled,.closable,.miniaturizable]
            window.title = "Desktop Confetti"
            window.isReleasedWhenClosed = false
            NotificationCenter.default.addObserver(forName:NSWindow.willCloseNotification,object:window,queue:.main) { [weak self] _ in self?.shortcut.cancel() }
            window.center()
            panel = window
        }
        NSApp.activate(ignoringOtherApps:true)
        panel?.deminiaturize(nil)
        panel?.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings()
        return false
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults:InteractionPolicy.defaults)
        UserDefaults.standard.register(defaults:["kind":0,"count":320,"size":1.0,"seconds":5.0,"origin":0,"all":true,"custom":"🍀"])
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let handler = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            (NSApp.delegate as? Confetti)?.trigger()
            return noErr
        }, 1, &event, nil, nil)
        icon = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        icon.button?.image = NSImage(systemSymbolName: "party.popper", accessibilityDescription: "Desktop Confetti")
        let menu = NSMenu()
        shortcut.menuItem = menu.addItem(withTitle:"Play",action:#selector(play),keyEquivalent:"")
        shortcut.menuItem?.target = self
        if handler == noErr {
            shortcut.apply(UserDefaults.standard.array(forKey:"shortcut") as? [Int] ?? Shortcut.standard)
        } else { shortcut.message = "Could not start the shortcut service." }
        menu.addItem(withTitle: "Quit Desktop Confetti", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        menu.insertItem(withTitle:"Settings…", action:#selector(settings), keyEquivalent:",", at:1).target = self
        icon.menu = menu
        let bar = NSMenu()
        let item = NSMenuItem()
        bar.addItem(item)
        let main = NSMenu()
        item.submenu = main
        main.addItem(withTitle:"About Desktop Confetti", action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        main.addItem(withTitle:"Show Main Window",action:#selector(settings),keyEquivalent:",").target = self
        main.addItem(.separator())
        main.addItem(withTitle:"Hide Desktop Confetti",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        main.addItem(withTitle:"Close Window",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        main.addItem(withTitle:"Quit Desktop Confetti",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let edit = NSMenuItem()
        bar.addItem(edit)
        let edits = NSMenu(title:"Edit")
        edit.submenu = edits
        for (title, action, key) in [("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edits.addItem(withTitle:title,action:NSSelectorFromString(action),keyEquivalent:key)
        }
        let windowItem = NSMenuItem()
        bar.addItem(windowItem)
        let windows = NSMenu(title:"Window")
        windowItem.submenu = windows
        windows.addItem(withTitle:"Minimize",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        windows.addItem(withTitle:"Desktop Confetti",action:#selector(settings),keyEquivalent:"").target = self
        NSApp.windowsMenu = windows
        NSApp.mainMenu = bar
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(agentPlay(_:)),
            name:Notification.Name("local.ldz.desktopconfetti.play"),object:nil,suspensionBehavior:.deliverImmediately)
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(agentReady(_:)),
            name:Notification.Name("local.ldz.desktopconfetti.ping"),object:nil,suspensionBehavior:.deliverImmediately)
        startConfiguration()
        let files = FileManager.default
        let bin = files.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin")
        if let tool = Bundle.main.url(forAuxiliaryExecutable:"confetti"), !files.fileExists(atPath:bin.appendingPathComponent("confetti").path) {
            try? files.createDirectory(at:bin,withIntermediateDirectories:true)
            try? files.createSymbolicLink(at:bin.appendingPathComponent("confetti"),withDestinationURL:tool)
        }
        if !CommandLine.arguments.contains("--background") { settings() }
    }

    @objc func agentReady(_ notification: Notification) {
        guard let token = notification.object as? String, UUID(uuidString:token) != nil else { return }
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("local.ldz.desktopconfetti.ready"),object:token,userInfo:nil,deliverImmediately:true)
    }

    @objc func agentPlay(_ notification: Notification) {
        guard let token = notification.object as? String, UUID(uuidString:token) != nil,
              !NSScreen.screens.isEmpty else { return }
        guard let args = (notification.userInfo ?? [:]) as? [String:String],
              let options = try? Options(args) else { return }
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        burst(options)
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("local.ldz.desktopconfetti.played"),object:token,userInfo:nil,deliverImmediately:true)
    }

    @objc func play() {
        if let options = try? Options([:]) { burst(options) }
    }

    func burst(_ options: Options) {
        let seconds = options.seconds
        let screens = options.all ? NSScreen.screens : [NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main].compactMap { $0 }
        for screen in screens {
            let win = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            win.isOpaque = false
            win.backgroundColor = .clear
            win.hasShadow = false
            win.ignoresMouseEvents = true
            win.level = .statusBar
            win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
            let view = win.contentView!
            view.wantsLayer = true
            let layer = view.layer!
            layer.isGeometryFlipped = false
            win.orderFrontRegardless()

            let breeze = Breeze()
            var stage = Stage.snapshot(screen)
            scatter(layer, screen.frame.width, screen.frame.height, options, &stage, breeze)
            breeze.begin(screen.frame)
            DispatchQueue.main.asyncAfter(deadline:.now()+seconds+0.1) {
                breeze.stop()
                win.orderOut(nil)
            }
        }
    }
    func scatter(_ host: CALayer, _ w: Double, _ h: Double, _ options: Options, _ stage: inout Stage, _ breeze: Breeze) {
        let seconds = options.seconds
        let kind = options.kind
        let origin = options.origin
        let scale = options.size
        let custom = options.custom.filter { !$0.isWhitespace }.prefix(32)
        let mix = options.mix
        let glyphs = !mix.isEmpty ? mix.map { $0.key } : kind == 6 ? (custom.isEmpty ? ["🍀"] : custom.map { String($0) }) : [symbols[kind]]
        let ink = kind == 6 ? NSColor.textInk(options.rgb) : .black
        let tintable = glyphs.map { glyph in
            kind == 6 && options.randomInk && !glyph.unicodeScalars.contains {
                $0.properties.isEmojiPresentation || $0.value == 0xfe0f || $0.value == 0x20e3
            }
        }
        let firstHue = Double.random(in:0..<1)
        func render(_ glyph: String) -> CGImage? {
            let image = NSImage(size:NSSize(width:128,height:128))
            image.lockFocus()
            let label = NSAttributedString(string:glyph,attributes:[.font:NSFont.systemFont(ofSize:88),.foregroundColor:ink])
            label.draw(at:NSPoint(x:64-label.size().width/2,y:64-label.size().height/2))
            image.unlockFocus()
            return image.cgImage(forProposedRect:nil, context:nil, hints:nil)
        }
        let images = glyphs.map(render)
        let targets = mix.map { render($0.value) }
        let single = kind == 6 && mix.isEmpty && options.onHit.first?.isWhitespace == false
            ? render(String(options.onHit.prefix(1))) : nil
        breeze.hasTargets = !mix.isEmpty || single != nil
        var bag = [Int]()
        let start = CACurrentMediaTime()
        let palette: [NSColor] = [.systemPink,.systemYellow,.systemTeal,.systemOrange,.systemPurple,.systemBlue,.systemGreen]
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let count = options.count
        let wind = Double.random(in:0...6.28)
        if origin == 5 {
            let glow = CAGradientLayer()
            glow.type = .radial
            glow.startPoint = CGPoint(x:0.5,y:0.5)
            glow.endPoint = CGPoint(x:1,y:1)
            let diameter = min(w,h)*0.46
            glow.bounds.size = CGSize(width:diameter,height:diameter)
            glow.position = CGPoint(x:w/2,y:h*0.53)
            glow.colors = [NSColor.white.cgColor,NSColor.systemYellow.withAlphaComponent(0.55).cgColor,
                           NSColor.systemOrange.withAlphaComponent(0).cgColor]
            glow.opacity = 0
            host.addSublayer(glow)
            let pulse = CAKeyframeAnimation(keyPath:"opacity")
            pulse.values = [0,0.88,0]
            pulse.keyTimes = [0,0.17,1]
            let expand = CABasicAnimation(keyPath:"transform.scale")
            expand.fromValue = 0.08
            expand.toValue = 1
            expand.timingFunction = CAMediaTimingFunction(name:.easeOut)
            for animation in [pulse,expand] {
                animation.duration = min(0.42,seconds*0.3)
                animation.beginTime = start
                glow.add(animation,forKey:animation.keyPath)
            }
        }
        for i in 0..<count {
            if !mix.isEmpty && bag.isEmpty { bag = Array(mix.indices).shuffled() }
            let index = mix.isEmpty ? i % images.count : bag.removeLast()
            let piece = CALayer()
            let s = Double.random(in: 5...11)*scale
            piece.bounds.size = CGSize(width:s,height:i%8 == 0 ? s : s*1.85)
            piece.cornerRadius = i%8 == 0 ? s/2 : 1
            piece.backgroundColor = palette[i%palette.count].cgColor
            if kind != 0 {
                piece.backgroundColor = nil
                piece.bounds.size = CGSize(width:s*4,height:s*4)
                if tintable[index], let image = images[index] {
                    // Reuse the glyph alpha and space successive hues around the color wheel.
                    let mask = CALayer()
                    mask.frame = piece.bounds
                    mask.contents = image
                    piece.mask = mask
                    let hue = (firstHue + Double(i)*0.61803398875).truncatingRemainder(dividingBy:1)
                    piece.backgroundColor = NSColor(hue:hue,saturation:0.82,brightness:0.96,alpha:1).cgColor
                } else {
                    piece.contents = images[index]
                }
            }
            piece.opacity = 0
            let flight = Flight(stage:&stage,width:w,height:h,origin:origin,index:i,
                                radius:kind == 0 ? s*0.6 : s*1.45,start:start,seconds:seconds,wind:wind)
            let particle: CALayer
            if origin == 4 {
                particle = CALayer()
                particle.opacity = 0
                let tail = CAGradientLayer()
                tail.name = "trail"
                let tint = piece.backgroundColor ?? palette[i % palette.count].cgColor
                tail.colors = [tint.copy(alpha:0.82)!,tint.copy(alpha:0.28)!,tint.copy(alpha:0)!]
                tail.locations = [0,0.26,1]
                tail.startPoint = CGPoint(x:0,y:0.5)
                tail.endPoint = CGPoint(x:1,y:0.5)
                tail.bounds.size = CGSize(width:min(h*0.19,s*Double.random(in:9...21)),height:min(5,s*0.36))
                tail.anchorPoint = CGPoint(x:0,y:0.5)
                let delta = flight.points[1]
                let angle = atan2(flight.points[0].y-delta.y,flight.points[0].x-delta.x)
                tail.setAffineTransform(CGAffineTransform(rotationAngle:angle))
                particle.addSublayer(tail)
                piece.opacity = 1
                if kind == 0 { piece.cornerRadius = s/2; piece.bounds.size.height = s }
                particle.addSublayer(piece)
                if let stop = flight.landed ?? flight.docked {
                    tail.opacity = 0
                    let shrink = CABasicAnimation(keyPath:"opacity")
                    shrink.fromValue = 1
                    shrink.toValue = 0
                    shrink.fillMode = .backwards
                    shrink.beginTime = flight.start + flight.duration*Double(stop)/90
                    shrink.duration = 0.08
                    tail.add(shrink,forKey:"stop")
                }
            } else { particle = piece }
            host.addSublayer(particle)
            breeze.tracks.append((particle,flight,mix.isEmpty ? single : targets[index]))
            let duration = flight.duration
            let path = CAKeyframeAnimation(keyPath:"position")
            path.values = flight.points.map { NSValue(point:$0) }
            let spin = CAKeyframeAnimation(keyPath:"transform.rotation.z")
            let flip = CAKeyframeAnimation(keyPath:"transform.scale.x")
            let phase = Double.random(in:0...6.28)
            let turns = kind == 0 ? Double.random(in:-16...16) : Double.random(in:-1.3...1.3)
            let rate = Double.random(in:12...42)
            var angles = [Double](), scales = [Double]()
            var angle = kind == 0 ? phase : 0
            for j in 0...45 {
                let t = Double(j)/45
                let pause = j*2 >= (flight.landed ?? 100) && j*2 <= (flight.release ?? 91)
                if pause || j*2 >= (flight.docked ?? 100) {
                    let goal = kind == 0 ? (round((angle-Double.pi/2)/Double.pi)+0.5)*Double.pi : 0
                    angle += (goal-angle)*0.48
                    scales.append(1)
                } else {
                    angle += turns*(1+0.6*sin(phase+13*t))/45
                    scales.append(0.12+0.88*abs(cos(phase+rate*t+sin(phase+8*t))))
                }
                angles.append(angle)
            }
            spin.values = angles
            flip.values = scales
            let fade = CAKeyframeAnimation(keyPath:"opacity")
            fade.values = [1,1,0]
            fade.keyTimes = [0,0.88,1]
            for a in [path,spin,flip,fade] { a.duration = duration }
            let group = CAAnimationGroup()
            group.animations = kind == 0 ? [path,spin,flip,fade] : [path,spin,fade]
            if origin == 4 { group.animations = [path,fade] }
            group.duration = duration
            group.beginTime = flight.start
            particle.add(group, forKey:"burst")
        }
        CATransaction.commit()
    }
}
let app = NSApplication.shared
let delegate = Confetti()
app.delegate = delegate
app.run()
