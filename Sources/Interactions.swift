import Cocoa
import QuartzCore

struct Stage {
    let windows: [CGRect]
    let dock: CGRect
    var piles = [Int:CGFloat]()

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
        return Stage(windows:windows,dock:dockRect(frame,visible))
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

    // Window list order is front to back. A covered edge cannot catch a particle.
    func landing(_ endX: Double, from: Double, to: Double, startX: Double? = nil) -> CGRect? {
        var highest = -Double.infinity
        var result: CGRect?
        for r in windows {
            let ratio = max(0,min(1,(from-r.maxY)/max(0.001,from-to)))
            let x = endX + ((startX ?? endX)-endX)*(1-ratio)
            guard x >= r.minX && x <= r.maxX else { continue }
            if r.maxY <= highest { continue }
            highest = r.maxY
            if from >= highest && to <= highest { result = r }
            if r.minY <= to { break }
        }
        return result
    }

    mutating func pile(_ x: Double, radius: Double) -> Double {
        let bin = Int((x-dock.minX)/12)
        let level = piles[bin,default:0]
        piles[bin] = min(30, level + min(5,radius*0.75))
        return dock.maxY + radius + level
    }
}

struct Flight {
    let points: [CGPoint]
    let start, duration: Double
    let landed: Int?
    let release: Int?
    let docked: Int?

    init(stage: inout Stage, width w: Double, height h: Double, origin: Int, index: Int,
         radius: Double, start: Double, seconds: Double, wind: Double) {
        let rain = origin == 2
        let phase = Double.random(in:0...6.28)
        let frequency = Double.random(in:6...19)
        let sway = min(w*0.06,85)*Double.random(in:0.26...1)
        let reach = w*Double.random(in:0.06...0.91)
        let peak = h*Double.random(in:0.55...1.22)
        let speed = Double.random(in:0.85...1.25)
        let delay: Double
        switch origin {
        case 3: delay = seconds * Double(index % 3) * 0.14
        case 4: delay = seconds * Double.random(in:0...0.69)
        case 5: delay = index.isMultiple(of:2) ? 0 : min(0.22,seconds*0.12)
        default: delay = seconds * Double.random(in:0...(rain ? 0.39 : 0.06))
        }
        self.start = start+delay
        switch origin {
        case 4: duration = min(seconds-delay,seconds*Double.random(in:0.19...0.35))
        case 5: duration = (seconds-delay)*Double.random(in:0.83...1)
        default: duration = min(seconds-delay,seconds*Double.random(in:rain ? 0.54...0.92 : 0.63...0.94))
        }
        let slope = 0.48 + 0.18*speed
        let entry = origin == 4 ? Double.random(in:0...w+h*slope) : 0
        let angle = wind + Double(index/2)*2.39996323 + (index.isMultiple(of:2) ? 0 : 1.2)
        let ringRadius = min(w,h)*(index.isMultiple(of:2) ? 0.433 : 0.29)*(1+0.065*(speed-1))

        let steps = 90
        var path = [CGPoint]()
        path.reserveCapacity(steps+1)
        var x = Double.random(in:0...w), y = h+radius+1
        let sideDock = !stage.dock.isNull && stage.dock.height > stage.dock.width
        if rain && sideDock && index % 24 == 0 {
            x = Double.random(in:stage.dock.minX...stage.dock.maxX)
        }
        var vy = 0.08*h
        var hit: Int?, leave: Int?, rest: Int?
        var surface: CGRect?
        var vx = 0.0, bounce = 0.0
        let dt = duration/Double(steps)
        let catchWindow = (origin == 3 ? index / 3 : index) % 3 == 0
        for j in 0...steps {
            let t = Double(j)/Double(steps)
            let prev = y
            if rest != nil {
                path.append(CGPoint(x:x,y:y)); continue
            }
            if let r = surface, let hit {
                // Keep tangential momentum. Friction limits travel without steering toward a corner.
                let age = Double(j-hit)*dt
                let drag = 2.35
                let damping = exp(-drag*dt)
                x += vx*(1-damping)/drag
                vx *= damping
                let floor = r.maxY + radius
                let offset = max(0,r.minX-x,x-r.maxX)
                let turn = min(1,offset/radius)
                if offset > 0 { vx += (x > r.maxX ? 1 : -1)*620*dt*turn }
                y = floor - radius*(1-sqrt(1-turn*turn)) + bounce*max(0,sin(age*19))*exp(-11*age)
                if offset >= radius {
                    surface = nil
                    leave = j
                    vy = min(210,abs(vx)*0.7)
                }
                path.append(CGPoint(x:x,y:y))
                continue
            } else if let leave {
                let age = Double(j-leave)*dt
                vy += (h*1.4/duration-vy)*(1-exp(-5*dt))
                vx += (36*sin(phase+age*4.5)-vx)*(1-exp(-3*dt))
                y -= vy*dt
                x += vx*dt
            } else if rain {
                let gust = sin(wind+5*t+2*y/h)+0.45*sin(phase+frequency*t*0.53)
                let flutter = sin(phase+frequency*t+0.7*gust)
                let terminal = h*speed*(1.32+0.28*flutter+0.16*cos(phase+23*t))
                vy += (terminal-vy)*0.18
                if j > 0 { y -= vy/Double(steps) }
                x += (sway*frequency*0.48*flutter+min(165,w*0.13)*gust)/Double(steps)
                x = w-abs(w-abs(x))
            } else if origin == 3 {
                let cluster = index % 3
                let spread = min(w*0.31,h*0.41)*(0.34+reach/w)*(1-exp(-8*t))
                let cx = cluster == 0 ? 0.5 : (cluster == 1 ? 0.24 : 0.76)
                x = w*cx + spread*cos(phase) + 24*t*sin(phase+11*t)
                y = h*(cluster == 0 ? 0.62 : 0.50) + spread*sin(phase) - h*0.89*t*t
            } else if origin == 4 {
                let drop = (h+2*radius)*(0.88*t+0.12*t*t)
                x = entry - slope*drop
                y = h+radius-drop
            } else if origin == 5 {
                let u = max(0,(t-0.19)/0.81)
                let expansion = 1-exp(-16*t)
                let distance = ringRadius*expansion*(1+u*(speed-0.74))
                x = w/2 + distance*cos(angle) + u*(sway*sin(phase+10*t)+w*0.06*sin(wind+6*t))
                y = h*0.53 + distance*sin(angle) - h*u*u*(0.8+speed*0.35) + u*sway*cos(phase+9*t)
            } else {
                let dx = reach*(1-exp(-6*t)) + 34*t*sin(phase+17*t)
                y = peak*(1-exp(-13*t)-1.08*pow(t,1.55))
                x = origin == 1 ? w/2 + (index%2 == 0 ? dx : -dx)*0.54 : (index%2 == 0 ? dx : w-dx)
            }
            if j > 0 && y < prev && (origin != 4 || t > 0.1) && (origin != 5 || t > 0.21) {
                let dock = stage.dock
                let overDock = x >= dock.minX && x <= dock.maxX
                let top = overDock ? dock.maxY + stage.piles[Int((x-dock.minX)/12),default:0] : 0
                if overDock && prev-radius >= dock.maxY && y-radius <= top {
                    y = stage.pile(x,radius:radius)
                    rest = j
                } else if catchWindow && hit == nil && t < 0.78,
                          let r = stage.landing(x,from:prev-radius,to:y-radius,startX:path[j-1].x) {
                    let floor = r.maxY+radius
                    let fraction = max(0,min(1,(prev-floor)/(prev-y)))
                    let lastX = path[j-1].x
                    let incoming = (x-lastX)/dt
                    let contact = lastX + (x-lastX)*fraction
                    if contact >= r.minX && contact <= r.maxX {
                        x = contact
                        bounce = min(radius*1.25, (prev-y)/dt*0.032)
                        y = floor
                        vx = max(-340,min(340,incoming*0.89))
                        hit = j
                        surface = r
                    }
                }
            }
            path.append(CGPoint(x:x,y:y))
        }
        points = path
        landed = hit
        release = leave
        docked = rest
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
        let speed = sqrt(square)
        for i in tracks.indices.reversed() {
            let (layer,flight,hitImage) = tracks[i]
            guard let p = flight.position(at:time) else { continue }
            if let hitImage {
                // Test the relative path so fast particles also hit a stationary pointer.
                let old = flight.position(at:max(last,flight.start)) ?? p
                let x = old.x-a.x, y = old.y-a.y
                let vx = dx+old.x-p.x, vy = dy+old.y-p.y
                let t = max(0,min(1,(x*vx+y*vy)/max(0.001,vx*vx+vy*vy)))
                let glyph = layer.bounds.isEmpty ? (layer.sublayers?.last ?? layer) : layer
                guard hypot(x-t*vx,y-t*vy) <= max(7,glyph.bounds.width*0.39) else { continue }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                layer.removeAnimation(forKey:"burst")
                layer.sublayers?.first(where: { $0.name == "trail" })?.removeFromSuperlayer()
                glyph.mask = nil
                glyph.backgroundColor = nil
                glyph.contents = hitImage
                layer.position = CGPoint(x:old.x+(p.x-old.x)*t,y:old.y+(p.y-old.y)*t)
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
            let u = max(0,min(1,((p.x-a.x)*dx+(p.y-a.y)*dy)/square))
            let rx = p.x-a.x-u*dx, ry = p.y-a.y-u*dy
            let distance = hypot(rx,ry)
            guard distance < 95 else { continue }
            let force = (1-distance/95)*min(165,48+speed*3)
            let push = force*(rx/max(1,distance)+0.7*dx/speed)
            let lift = force*(0.85+0.45*ry/max(1,distance)+0.3*dy/speed)
            let path = CAKeyframeAnimation(keyPath:"position")
            path.values = (0...24).map { j -> NSValue in
                let t = Double(j)/24
                return NSValue(point:CGPoint(x:p.x+push*(1-exp(-4*t)),y:p.y+lift*(1-exp(-6*t))-240*t*t))
            }
            let fade = CAKeyframeAnimation(keyPath:"opacity")
            fade.values = [1,1,0]; fade.keyTimes = [0,0.55,1]
            let spin = CABasicAnimation(keyPath:"transform.rotation.z")
            spin.fromValue = layer.presentation()?.value(forKeyPath:"transform.rotation.z") ?? 0
            spin.toValue = push*0.055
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
