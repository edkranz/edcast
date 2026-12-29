import AppKit
// `@preconcurrency` downgrades AX diagnostics: the attribute keys are constant C globals.
@preconcurrency import ApplicationServices

/// Which apps have a badge in the Dock. Only that there is one, never what it says.
/// No actor state, so it runs off the main actor.
enum DockBadgeReader {
    private static let messagingTimeout: Float = 0.2

    /// Nil when the Dock can't be read, which is not the same as no badges.
    static func badgedApps() -> [String]? {
        guard Permissions.isAccessibilityTrusted(),
            let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        else { return nil }
        let application = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(application, messagingTimeout)
        guard let lists = attribute(application, kAXChildrenAttribute) as? [AXUIElement] else { return nil }
        let items = lists.flatMap { attribute($0, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
        return items.compactMap { item in
            guard let label = attribute(item, "AXStatusLabel") as? String, !label.isEmpty,
                let url = attribute(item, kAXURLAttribute) as? URL
            else { return nil }
            return Bundle(url: url)?.bundleIdentifier
        }.sorted()
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(element, messagingTimeout)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success
        else { return nil }
        return value
    }
}
