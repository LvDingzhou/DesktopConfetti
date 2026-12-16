import Cocoa
import QuartzCore

struct Stage {
    let windows: [DCRect]
    let dock: DCRect
    var piles: [Double]

    init(windows: [CGRect], dock: CGRect, width: CGFloat) {
        func bounds(_ rect: CGRect) -> DCRect {
            if rect.isNull { return DCRect() }
            return DCRect(left: rect.minX, low: rect.minY, right: rect.maxX, high: rect.maxY)
        }
        self.windows = windows.map(bounds)
        self.dock = bounds(dock)
        self.piles = Array(repeating: 0, count: Int(width / 12) + 1)
    }

    static func snapshot(_ screen: NSScreen) -> Stage {
        let frame = screen.frame, visible = screen.visibleFrame
        let desktopTop = NSScreen.screens[0].frame.maxY
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
        var windows = [CGRect]()
        for item in list where item[kCGWindowLayer as String] as? Int == 0 {
            guard let dict = item[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation:dict), rect.width >= 120, rect.height >= 70 else { continue }
            let local = CGRect(x:rect.minX-frame.minX,y:desktopTop-rect.maxY-frame.minY,width:rect.width,height:rect.height)
            if local.intersects(CGRect(origin:.zero,size:frame.size)) { windows.append(local) }
        }
        return Stage(windows: windows, dock: dockRect(frame,visible), width: frame.width)
    }

    static func dockRect(_ frame: CGRect, _ visible: CGRect) -> CGRect {
        let left = visible.minX-frame.minX, right = frame.maxX-visible.maxX
        let bottom = visible.minY-frame.minY
        guard max(left,right,bottom) > 10 else { return .null }
        // Use the Dock's accessibility frame when access is already available.
        if AXIsProcessTrusted(), let dock = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.dock").first {
            let app = AXUIElementCreateApplication(dock.processIdentifier)
            AXUIElementSetMessagingTimeout(app,0.05)
            var children: CFTypeRef?
            AXUIElementCopyAttributeValue(app,kAXChildrenAttribute as CFString,&children)
            if let list = (children as? [AXUIElement])?.first {
                var pos: CFTypeRef?, size: CFTypeRef?
                var pt = CGPoint.zero, dim = CGSize.zero
                if AXUIElementCopyAttributeValue(list,kAXPositionAttribute as CFString,&pos) == .success,
                   AXUIElementCopyAttributeValue(list,kAXSizeAttribute as CFString,&size) == .success,
                   let pos, let size, AXValueGetValue(pos as! AXValue,.cgPoint,&pt),
                   AXValueGetValue(size as! AXValue,.cgSize,&dim) {
                    let r = CGRect(x:pt.x-frame.minX,y:NSScreen.screens[0].frame.maxY-pt.y-dim.height-frame.minY,
                                   width:dim.width,height:dim.height)
                    if CGRect(origin:.zero,size:frame.size).contains(r) { return r }
                }
            }
        }
        let side = max(left,right) > bottom
        let thickness = max(left,right,bottom)
        let prefs = UserDefaults.standard.persistentDomain(forName:"com.apple.dock") ?? [:]
        let icons = ["persistent-apps","persistent-others","recent-apps"].reduce(2) { $0 + ((prefs[$1] as? [Any])?.count ?? 0) }
        let span = CGFloat(icons) * (max(16,thickness-20) + 11) + 36
        if side {
            let height = min(visible.height-40,span)
            return CGRect(x:left > right ? 4 : frame.width-right+2,y:visible.midY-frame.minY-height/2,width:thickness-6,height:height)
        }
        let width = min(frame.width-40,span)
        return CGRect(x:(frame.width-width)/2,y:3,width:width,height:bottom-5)
    }

}

struct Flight {
    let points: [CGPoint]
    let angles, flips: [Double]
    let start, duration: Double
    let landed, docked: Int?

    init(stage: inout Stage, width: Double, height: Double, origin: Int, index: Int,
         radius: Double, start: Double, seconds: Double, wind: Double, paper: Bool) {
        var samples = Array(repeating: DCPoint(), count: Int(DC_POSITIONS))
        var rotations = Array(repeating: 0.0, count: Int(DC_SPINS))
        var scales = rotations
        var timing = DCTiming()
        let bins = Int32(stage.piles.count)
        let result = dc_flight(width, height, stage.dock, stage.windows, Int32(stage.windows.count),
            &stage.piles, bins, Int32(origin), Int32(index), radius, seconds, wind, paper ? 1 : 0,
            UInt32.random(in: 0...UInt32.max), &samples, &rotations, &scales, &timing)
        precondition(result == 1)
        points = samples.map { CGPoint(x: $0.x, y: $0.y) }
        angles = rotations
        flips = scales
        self.start = start + timing.delay
        duration = timing.duration
        landed = Int(timing.landed) < samples.count ? Int(timing.landed) : nil
        docked = Int(timing.docked) < samples.count ? Int(timing.docked) : nil
    }

    func position(at time: Double) -> CGPoint? {
        let fraction = (time-start)/duration
        guard fraction >= 0 && fraction < 1 else { return nil }
        let value = fraction*Double(points.count-1)
        let i = min(Int(value),points.count-2), a = points[i], b = points[i+1]
        return CGPoint(x:a.x+(b.x-a.x)*(value-Double(i)),y:a.y+(b.y-a.y)*(value-Double(i)))
    }
}

final class Breeze {
    var hasTargets = false
    private var previousTime: Double?
    var tracks: [(CALayer, Flight, CGImage?)] = []
    private var cursor = NSEvent.mouseLocation
    private var timer: Timer?
    func begin(_ frame: CGRect) {
        let timer = Timer(timeInterval:1.0/30,repeats:true) { [weak self] _ in
            guard let self else { return }
            let p = NSEvent.mouseLocation
            guard self.hasTargets || hypot(p.x-self.cursor.x,p.y-self.cursor.y) > 2 else { return }
            let old = self.cursor
            self.cursor = p
            self.sweep(from:CGPoint(x:old.x-frame.minX,y:old.y-frame.minY),
                       to:CGPoint(x:p.x-frame.minX,y:p.y-frame.minY),at:CACurrentMediaTime())
        }
        timer.tolerance = 0.005
        RunLoop.main.add(timer,forMode:.common)
        self.timer = timer
    }
    func stop() { timer?.invalidate(); timer = nil; tracks.removeAll() }
    func sweep(from a: CGPoint,to b: CGPoint,at time: Double) {
        let dx = b.x-a.x, dy = b.y-a.y
        let square = dx*dx+dy*dy
        let last = max(previousTime ?? time,time-0.1)
        previousTime = time
        guard hasTargets || square > 4 else { return }
        func point(_ input: CGPoint) -> DCPoint { DCPoint(x: input.x, y: input.y) }
        var samples = Array(repeating: DCPoint(), count: Int(DC_SWEEP))
        var rotation = 0.0
        for i in tracks.indices.reversed() {
            let (layer,flight,hitImage) = tracks[i]
            guard let p = flight.position(at:time) else { continue }
            let old = flight.position(at:max(last,flight.start)) ?? p
            let glyph = layer.bounds.isEmpty ? (layer.sublayers?.last ?? layer) : layer
            let response = dc_sweep(point(a), point(b), point(old), point(p),
                hitImage == nil ? 0 : glyph.bounds.width, &samples, &rotation)
            guard response > 0 else { continue }
            if let hitImage {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                layer.removeAnimation(forKey:"burst")
                layer.sublayers?.first(where: { $0.name == "trail" })?.removeFromSuperlayer()
                glyph.mask = nil
                glyph.backgroundColor = nil
                glyph.contents = hitImage
                layer.position = CGPoint(x: samples[0].x, y: samples[0].y)
                let pop = CAKeyframeAnimation(keyPath:"transform.scale")
                pop.values = [0.85,1.95,1.45,1.6]
                pop.keyTimes = [0,0.2,0.43,1]
                let fade = CAKeyframeAnimation(keyPath:"opacity")
                fade.values = [1,1,0]
                fade.keyTimes = [0,0.55,1]
                let effect = CAAnimationGroup()
                effect.duration = 0.52
                pop.duration = effect.duration
                fade.duration = effect.duration
                effect.animations = [pop,fade]
                layer.add(effect,forKey:"contact")
                CATransaction.commit()
                tracks.remove(at:i)
                continue
            }
            let path = CAKeyframeAnimation(keyPath:"position")
            path.values = samples.map { NSValue(point: CGPoint(x: $0.x, y: $0.y)) }
            let fade = CAKeyframeAnimation(keyPath:"opacity")
            fade.values = [1,1,0]; fade.keyTimes = [0,0.55,1]
            let spin = CABasicAnimation(keyPath:"transform.rotation.z")
            spin.fromValue = layer.presentation()?.value(forKeyPath:"transform.rotation.z") ?? 0
            spin.toValue = rotation
            let group = CAAnimationGroup()
            group.duration = min(0.85,flight.start+flight.duration-time)
            for a in [path,fade,spin] { a.duration = group.duration }
            group.animations = [path,fade,spin]
            layer.sublayers?.first(where: { $0.name == "trail" })?.removeFromSuperlayer()
            layer.add(group,forKey:"burst")
            tracks.remove(at:i)
        }
    }
}
