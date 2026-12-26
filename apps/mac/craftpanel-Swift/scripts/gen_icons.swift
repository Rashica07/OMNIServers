#!/usr/bin/env swift
// Builds the Mac app's icons from the same Lucide path data the Windows/Linux app draws.
//
//   xcrun swift gen_icons.swift                 writes Assets.xcassets/Lucide
//   xcrun swift gen_icons.swift --out <folder>  writes somewhere else (to try a change)
//
// In:  apps/desktop/src/CraftPanel.App/Controls/IconData.cs and IconDataExtra.cs (the one source of truth), icon-map.json
// Out: Lucide/<name>.symbolset, one custom symbol per icon. They are symbols, not pictures, so
//      `.font(.system(size:))` sizes them and they work in menus and labels.
//
// Lucide icons are 24x24 with a 2px round line. A symbol can't hold lines, only filled shapes, so each line is
// turned into its outline here. To add an icon: add it to IconDataExtra.cs, then run this again.

import CoreGraphics
import Foundation

// MARK: Sizes (template units: a 100pt font)

/// Width of the 24-unit Lucide box at 100pt. About what Apple's own symbols take.
let boxSize: CGFloat = 109
let unit = boxSize / 24
/// Height of a capital letter in the system font. Symbols are centred on the middle of it.
let capHeight: CGFloat = 70.459
/// Small, medium and large, in the same proportions Apple's symbols use.
let variants: [(name: String, scale: CGFloat, baseline: CGFloat)] = [("S", 0.79, 696), ("M", 1, 1126), ("L", 1.28, 1556)]
let centreX: CGFloat = 1450

// MARK: Files

let scripts = URL(fileURLWithPath: #filePath).standardizedFileURL.deletingLastPathComponent()
let mac = scripts.deletingLastPathComponent()
let controls = mac.deletingLastPathComponent().deletingLastPathComponent().appending(path: "desktop/src/CraftPanel.App/Controls")
var out = mac.appending(path: "craftpanel-Swift/Assets.xcassets/Lucide")
if let i = CommandLine.arguments.firstIndex(of: "--out"), CommandLine.arguments.count > i + 1 {
    out = URL(fileURLWithPath: CommandLine.arguments[i + 1])
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("gen_icons: \(message)\n".utf8))
    exit(1)
}

/// The `["name"] = "path",` lines of a C# icon file.
func readIcons(_ file: String) -> [(String, String)] {
    guard let text = try? String(contentsOf: controls.appending(path: file), encoding: .utf8) else { fail("can't read \(file)") }
    return text.matches(of: #/\["([^"]+)"\]\s*=\s*"([^"]*)"/#).map { (String($0.1), String($0.2)) }
}

// MARK: SVG path data -> CGPath

struct PathReader {
    private let s: [UInt8]
    private var i = 0
    let icon: String

    init(_ d: String, icon: String) { s = Array(d.utf8); self.icon = icon }

    private mutating func skipSeparators() {
        while i < s.count, s[i] == 32 || s[i] == 44 || (9...13).contains(s[i]) { i += 1 }
    }

    private mutating func atNumber() -> Bool {
        skipSeparators()
        guard i < s.count else { return false }
        return (48...57).contains(s[i]) || s[i] == 45 || s[i] == 43 || s[i] == 46
    }

    /// Numbers may touch: "1.5.5" is 1.5 and .5, "3-4" is 3 and -4.
    private mutating func number() -> CGFloat {
        guard atNumber() else { fail("\(icon): number expected at \(i)") }
        let start = i
        if s[i] == 45 || s[i] == 43 { i += 1 }
        while i < s.count, (48...57).contains(s[i]) { i += 1 }
        if i < s.count, s[i] == 46 {
            i += 1
            while i < s.count, (48...57).contains(s[i]) { i += 1 }
        }
        if i < s.count, s[i] == 101 || s[i] == 69 {
            i += 1
            if i < s.count, s[i] == 45 || s[i] == 43 { i += 1 }
            while i < s.count, (48...57).contains(s[i]) { i += 1 }
        }
        guard let v = Double(String(decoding: s[start..<i], as: UTF8.self)) else { fail("\(icon): bad number at \(start)") }
        return v
    }

    /// Arc flags are a single 0 or 1 and may touch what follows: "a2 2 0 012 2".
    private mutating func flag() -> Bool {
        skipSeparators()
        guard i < s.count, s[i] == 48 || s[i] == 49 else { fail("\(icon): arc flag expected at \(i)") }
        i += 1
        return s[i - 1] == 49
    }

    mutating func path() -> CGPath {
        let p = CGMutablePath()
        var at = CGPoint.zero, start = CGPoint.zero
        var lastCubic: CGPoint?, lastQuad: CGPoint?
        var command: UInt8 = 0
        while true {
            skipSeparators()
            guard i < s.count else { break }
            if (65...90).contains(s[i]) || (97...122).contains(s[i]) {
                command = s[i]
                i += 1
            } else if command == 0 || command == 90 || command == 122 {
                fail("\(icon): command expected at \(i)")
            }
            let relative = command >= 97
            let base = relative ? at : .zero
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: base.x + x, y: base.y + y) }
            var cubic: CGPoint?, quad: CGPoint?
            switch command & 0xDF {   // upper case
            case UInt8(ascii: "M"):
                at = point(number(), number())
                start = at
                p.move(to: at)
                command = relative ? UInt8(ascii: "l") : UInt8(ascii: "L")   // further pairs are lines
            case UInt8(ascii: "L"):
                at = point(number(), number())
                p.addLine(to: at)
            case UInt8(ascii: "H"):
                at.x = base.x + number()
                p.addLine(to: at)
            case UInt8(ascii: "V"):
                at.y = base.y + number()
                p.addLine(to: at)
            case UInt8(ascii: "C"), UInt8(ascii: "S"):
                let c1 = command & 0xDF == UInt8(ascii: "C") ? point(number(), number())
                    : lastCubic.map { CGPoint(x: 2 * at.x - $0.x, y: 2 * at.y - $0.y) } ?? at
                let c2 = point(number(), number())
                at = point(number(), number())
                p.addCurve(to: at, control1: c1, control2: c2)
                cubic = c2
            case UInt8(ascii: "Q"), UInt8(ascii: "T"):
                let c = command & 0xDF == UInt8(ascii: "Q") ? point(number(), number())
                    : lastQuad.map { CGPoint(x: 2 * at.x - $0.x, y: 2 * at.y - $0.y) } ?? at
                at = point(number(), number())
                p.addQuadCurve(to: at, control: c)
                quad = c
            case UInt8(ascii: "A"):
                let rx = number(), ry = number(), turn = number(), large = flag(), sweep = flag()
                let end = point(number(), number())
                Self.addArc(p, from: at, to: end, rx: rx, ry: ry, turn: turn * .pi / 180, large: large, sweep: sweep)
                at = end
            case UInt8(ascii: "Z"):
                p.closeSubpath()
                at = start
            default:
                fail("\(icon): unknown command \(Character(UnicodeScalar(command)))")
            }
            lastCubic = cubic
            lastQuad = quad
        }
        return p
    }

    /// SVG arc -> curves of at most 90 degrees (SVG 1.1, appendix F.6).
    private static func addArc(_ p: CGMutablePath, from a: CGPoint, to b: CGPoint, rx: CGFloat, ry: CGFloat, turn: CGFloat, large: Bool, sweep: Bool) {
        var rx = abs(rx), ry = abs(ry)
        if a == b { return }
        if rx == 0 || ry == 0 { p.addLine(to: b); return }
        let c = cos(turn), s = sin(turn)
        let dx = (a.x - b.x) / 2, dy = (a.y - b.y) / 2
        let x = c * dx + s * dy, y = -s * dx + c * dy
        let tooSmall = (x * x) / (rx * rx) + (y * y) / (ry * ry)
        if tooSmall > 1 { rx *= tooSmall.squareRoot(); ry *= tooSmall.squareRoot() }
        let bottom = rx * rx * y * y + ry * ry * x * x
        let k = (large == sweep ? -1 : 1) * (max(0, rx * rx * ry * ry - bottom) / bottom).squareRoot()
        let cx = k * rx * y / ry, cy = -k * ry * x / rx
        let centre = CGPoint(x: c * cx - s * cy + (a.x + b.x) / 2, y: s * cx + c * cy + (a.y + b.y) / 2)
        let from = atan2((y - cy) / ry, (x - cx) / rx)
        var sweepAngle = atan2((-y - cy) / ry, (-x - cx) / rx) - from
        if sweep, sweepAngle < 0 { sweepAngle += 2 * .pi }
        if !sweep, sweepAngle > 0 { sweepAngle -= 2 * .pi }
        let pieces = max(1, Int((abs(sweepAngle) / (.pi / 2) - 1e-9).rounded(.up)))
        let step = sweepAngle / CGFloat(pieces), h = 4 / 3 * tan(step / 4)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: centre.x + c * rx * x - s * ry * y, y: centre.y + s * rx * x + c * ry * y) }
        for n in 0..<pieces {
            let t = from + CGFloat(n) * step, u = t + step
            p.addCurve(to: n == pieces - 1 ? b : at(cos(u), sin(u)),
                       control1: at(cos(t) - h * sin(t), sin(t) + h * cos(t)),
                       control2: at(cos(u) + h * sin(u), sin(u) - h * cos(u)))
        }
    }
}

// MARK: Lines -> filled outline

/// The icon as one filled shape around (0, 0) = left edge of the box on the baseline, y pointing down.
func outline(_ data: String, icon: String, scale: CGFloat) -> CGPath {
    let k = unit * scale
    // Sized up before outlining, so tiny round dots keep a smooth edge.
    let place = CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: 0, ty: -12 * k - capHeight / 2)
    var shape: CGPath?
    for part in data.split(separator: "|") {   // each part is its own path, so a leading "m" starts from zero
        var reader = PathReader(String(part), icon: icon)
        let line = CGMutablePath()
        line.addPath(reader.path(), transform: place)
        var filled = line.copy(strokingWithWidth: 2 * k, lineCap: .round, lineJoin: .round, miterLimit: 4).normalized(using: .winding)
        // CoreGraphics leaves a hole in a loop smaller than the pen (the dots in "palette"), but the pen covers its middle.
        let loop = line.boundingBoxOfPath
        if loop.width <= 2 * k, loop.height <= 2 * k {
            filled = filled.union(CGPath(ellipseIn: CGRect(x: loop.midX - k, y: loop.midY - k, width: 2 * k, height: 2 * k), transform: nil), using: .winding)
        }
        shape = shape.map { $0.union(filled, using: .winding) } ?? filled
    }
    guard let shape, !shape.isEmpty else { fail("\(icon): empty icon") }
    return shape.normalized(using: .winding)
}

func number(_ v: CGFloat) -> String {
    let r = (v * 1000).rounded() / 1000
    return r == r.rounded() ? String(Int(r)) : String(Double(r))
}

func svg(_ path: CGPath) -> String {
    var d: [String] = []
    path.applyWithBlock { e in
        let p = e.pointee.points
        func at(_ n: Int) -> String { "\(number(p[n].x)) \(number(p[n].y))" }
        switch e.pointee.type {
        case .moveToPoint: d.append("M\(at(0))")
        case .addLineToPoint: d.append("L\(at(0))")
        case .addQuadCurveToPoint: d.append("Q\(at(0)) \(at(1))")
        case .addCurveToPoint: d.append("C\(at(0)) \(at(1)) \(at(2))")
        case .closeSubpath: d.append("Z")
        @unknown default: break
        }
    }
    return d.joined()
}

// MARK: Apple's symbol template

func symbol(_ data: String, icon: String) -> String {
    let guide = "fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;"
    var guides = "", symbols = ""
    for v in variants {
        let width = boxSize * v.scale, left = centreX - width / 2, right = centreX + width / 2
        let shape = outline(data, icon: icon, scale: v.scale)
        let cap = v.baseline - capHeight
        guides += """
          <line id="Baseline-\(v.name)" style="\(guide)" x1="263" x2="3036" y1="\(number(v.baseline))" y2="\(number(v.baseline))"/>
          <line id="Capline-\(v.name)" style="\(guide)" x1="263" x2="3036" y1="\(number(cap))" y2="\(number(cap))"/>
          <line id="left-margin-Regular-\(v.name)" style="\(guide)" x1="\(number(left))" x2="\(number(left))" y1="\(number(cap - 25))" y2="\(number(v.baseline + 25))"/>
          <line id="right-margin-Regular-\(v.name)" style="\(guide)" x1="\(number(right))" x2="\(number(right))" y1="\(number(cap - 25))" y2="\(number(v.baseline + 25))"/>

        """
        symbols += """
          <g id="Regular-\(v.name)" transform="matrix(1 0 0 1 \(number(left)) \(number(v.baseline)))">
           <path d="\(svg(shape))"/>
          </g>

        """
    }
    return """
    <?xml version="1.0" encoding="UTF-8"?>
    <!-- Lucide "\(icon)" (ISC, see Resources/Lucide-LICENSE.txt). Made by scripts/gen_icons.swift, don't edit by hand. -->
    <svg version="1.1" xmlns="http://www.w3.org/2000/svg" width="3300" height="2200">
     <g id="Notes">
      <rect height="2200" id="artboard" style="fill:white;opacity:1" width="3300" x="0" y="0"/>
      <text id="template-version" style="stroke:none;fill:black;font-family:sans-serif;font-size:13;text-anchor:end;" transform="matrix(1 0 0 1 3036 1933)">Template v.3.0</text>
     </g>
     <g id="Guides">
    \(guides) </g>
     <g id="Symbols">
    \(symbols) </g>
    </svg>

    """
}

// MARK: Write

let fm = FileManager.default
var icons: [String: String] = [:]
for file in ["IconData.cs", "IconDataExtra.cs"] {
    let found = readIcons(file)
    if found.isEmpty { fail("no icons in \(file)") }
    for (name, data) in found where icons.updateValue(data, forKey: name) != nil { fail("\"\(name)\" is there twice") }
}
let mapFile = scripts.appending(path: "icon-map.json")
guard let json = try? Data(contentsOf: mapFile), let map = try? JSONDecoder().decode([String: String].self, from: json) else { fail("can't read icon-map.json") }
let missing = Set(map.values).subtracting(icons.keys).sorted()
if !missing.isEmpty { fail("icon-map.json uses icons that are not in the C# files: \(missing.joined(separator: ", "))") }

func write(_ text: String, _ file: URL) throws {
    // Unchanged files are left alone, so a second run changes nothing.
    if let old = try? String(contentsOf: file, encoding: .utf8), old == text { return }
    try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try text.write(to: file, atomically: true, encoding: .utf8)
}

do {
    try write("""
    {
      "info" : { "author" : "xcode", "version" : 1 },
      "properties" : { "provides-namespace" : true }
    }

    """, out.appending(path: "Contents.json"))
    for (name, data) in icons.sorted(by: { $0.key < $1.key }) {
        let folder = out.appending(path: "\(name).symbolset")
        try write(symbol(data, icon: name), folder.appending(path: "\(name).svg"))
        try write("""
        {
          "info" : { "author" : "xcode", "version" : 1 },
          "properties" : { "symbol-rendering-intent" : "template" },
          "symbols" : [ { "filename" : "\(name).svg", "idiom" : "universal" } ]
        }

        """, folder.appending(path: "Contents.json"))
    }
    // Icons that were taken out of the C# files.
    for old in try fm.contentsOfDirectory(at: out, includingPropertiesForKeys: nil)
    where old.pathExtension == "symbolset" && icons[old.deletingPathExtension().lastPathComponent] == nil {
        try fm.removeItem(at: old)
        print("removed \(old.lastPathComponent)")
    }
    print("\(icons.count) icons in \(out.path)")
} catch {
    fail(error.localizedDescription)
}
