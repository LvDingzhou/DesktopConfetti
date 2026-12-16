import Foundation

struct Options {
    static let types = ["confetti","star","heart","flower","balloon","sparkle","custom"]
    static let origins = ["sides","center","top","fireworks","meteor","ring"]
    static let valid = ["type","emoji","count","size","duration","origin","screen","color","on-hit","pairs"]
    let rgb: Int
    let kind, origin, count: Int
    let size, seconds: Double
    let all, randomInk: Bool
    let custom, onHit: String
    let mix: [(key: String, value: String)]

    struct Invalid: Error, CustomStringConvertible {
        let description: String
        init(_ text: String) { description = text }
    }

    init(_ args: [String:String], prefs: UserDefaults = .standard) throws {
        if let key = args.keys.first(where:{ !Self.valid.contains($0) }) { throw Invalid("Unknown option --" + key) }
        func index(_ key: String, _ choices: [String], _ fallback: Int) throws -> Int {
            guard let value = args[key] else { return fallback }
            guard let i = choices.firstIndex(of:value) else { throw Invalid("--" + key + " must be one of: " + choices.joined(separator:", ")) }
            return i
        }
        func number(_ key: String, _ range: ClosedRange<Double>, _ fallback: Double) throws -> Double {
            guard let value = args[key] else { return fallback }
            guard let n = Double(value), range.contains(n) else { throw Invalid("--" + key + " must be in the range " + String(describing:range)) }
            return n
        }
        var requested: [String:String]?
        if let raw = args["pairs"] {
            guard args["emoji"] == nil, args["on-hit"] == nil,
                  args["type"] == nil || args["type"] == "custom",
                  raw.utf8.count <= 16384,
                  let map = try? JSONDecoder().decode([String:String].self, from:Data(raw.utf8)),
                  map.count <= 32, map.allSatisfy({ pair in
                      [pair.key,pair.value].allSatisfy { $0.count == 1 && $0.first?.isWhitespace == false }
                  }) else { throw Invalid("--pairs requires a JSON object with up to 32 single-character mappings. Do not combine it with --emoji or --on-hit.") }
            requested = map
        }
        if let emoji = args["emoji"] {
            guard emoji.utf8.count <= 1024, (1...32).contains(emoji.count),
                  !emoji.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                  args["type"] == nil || args["type"] == "custom" else {
                throw Invalid("--emoji takes 1–32 characters and requires the custom type.")
            }
        }
        custom = args["emoji"] ?? prefs.string(forKey:"custom") ?? "🍀"
        kind = try index("type",Self.types,args["emoji"] == nil && requested == nil && args["on-hit"] == nil ? prefs.integer(forKey:"kind") : 6)
        if let hit = args["on-hit"] {
            guard kind == 6, hit.isEmpty || (hit.count == 1 && hit.utf8.count <= 256 && hit.first?.isWhitespace == false) else {
                throw Invalid("--on-hit takes one character or emoji and requires a custom pattern.")
            }
            onHit = hit
        } else {
            onHit = args["emoji"] == nil ? (prefs.string(forKey:"onHit") ?? "") : ""
        }
        if let requested {
            mix = requested.sorted { $0.key < $1.key }
        } else if kind == 6, args["emoji"] == nil, args["on-hit"] == nil,
           let data = prefs.data(forKey:"selectedPairs"),
           let pairs = try? JSONDecoder().decode([String:String].self,from:data) {
            mix = pairs.sorted { $0.key < $1.key }
        } else { mix = [] }
        origin = try index("origin",Self.origins,prefs.integer(forKey:"origin"))
        all = try index("screen",["all","cursor"],prefs.bool(forKey:"all") ? 0 : 1) == 0
        if let color = args["color"], color.hasPrefix("#") {
            guard color.count == 7, color.dropFirst().allSatisfy({ $0.isHexDigit }),
                  let value = Int(color.dropFirst(),radix:16) else { throw Invalid("Use #RRGGBB for text colors.") }
            rgb = value
            randomInk = false
        } else {
            rgb = prefs.integer(forKey:"textRGB")
            randomInk = try index("color",["fixed","random"],prefs.bool(forKey:"randomInk") ? 1 : 0) == 1
        }
        size = try number("size",0.5...2.5,prefs.double(forKey:"size"))
        seconds = try number("duration",1...10,prefs.double(forKey:"seconds"))
        if let value = args["count"] {
            guard let n = Int(value), (1...600).contains(n) else { throw Invalid("--count must be an integer from 1 to 600.") }
            count = n
        } else { count = prefs.integer(forKey:"count") }
    }
}
