import AppKit

/// Bends a live window, glass and shadow included, through SkyLight; nothing public can.
@MainActor
enum WindowWarp {
    private typealias Connection = @convention(c) () -> Int32
    private typealias SetWarp =
        @convention(c) (Int32, UInt32, Int32, Int32, UnsafeRawPointer?) -> Int32

    /// SkyLight reads each vertex as four floats: a point in the window, then one on the display.
    private struct Vertex {
        let localX: Float
        let localY: Float
        let globalX: Float
        let globalY: Float
    }

    /// Fine enough that a tight curl shows no facets.
    private static let side = 28

    private static let symbols: (connection: Connection, setWarp: SetWarp)? = {
        guard
            let skyLight = dlopen(
                "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
            let connection = dlsym(skyLight, "SLSMainConnectionID"),
            let setWarp = dlsym(skyLight, "SLSSetWindowWarp")
        else { return nil }
        return (
            unsafeBitCast(connection, to: Connection.self), unsafeBitCast(setWarp, to: SetWarp.self)
        )
    }()

    static var isAvailable: Bool { symbols != nil }

    /// SkyLight measures down from the primary display's top, AppKit up from its bottom.
    static func flipped(_ rect: CGRect) -> CGRect {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    }

    static func apply(to window: NSWindow, _ place: (_ u: Double, _ v: Double) -> CGPoint) {
        guard let symbols, window.windowNumber > 0 else { return }
        let size = window.frame.size
        let last = Double(side - 1)
        var mesh: [Vertex] = []
        mesh.reserveCapacity(side * side)
        for row in 0..<side {
            for column in 0..<side {
                let u = Double(column) / last
                let v = Double(row) / last
                let point = place(u, v)
                mesh.append(
                    Vertex(
                        localX: Float(u * size.width), localY: Float(v * size.height),
                        globalX: Float(point.x), globalY: Float(point.y)))
            }
        }
        _ = symbols.setWarp(
            symbols.connection(), UInt32(window.windowNumber), Int32(side), Int32(side), mesh)
    }

    static func reset(_ window: NSWindow) {
        guard let symbols, window.windowNumber > 0 else { return }
        _ = symbols.setWarp(symbols.connection(), UInt32(window.windowNumber), 0, 0, nil)
    }
}
