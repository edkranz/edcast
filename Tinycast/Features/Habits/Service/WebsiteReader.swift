import Foundation
// `@preconcurrency` downgrades AX diagnostics: the attribute keys are constant C globals.
@preconcurrency import ApplicationServices

/// Finds the address of the page in front and keeps only its host. Reads no text from the page.
/// No actor state, so it runs off the main actor.
enum WebsiteReader {
    static let messagingTimeout: Float = 0.2
    private static let budget: Duration = .milliseconds(300)
    private static let searchLimit = 150

    static func site(pid: pid_t) -> String? {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, messagingTimeout)
        guard let window = element(application, kAXFocusedWindowAttribute),
            !WebsitePolicy.isPrivate(title: string(window, kAXTitleAttribute) ?? "")
        else { return nil }
        // Most browsers name the page on its window, which spares searching for it.
        if let address = string(window, kAXDocumentAttribute) {
            return URL(string: address).flatMap(WebsitePolicy.site)
        }
        // Chromium builds its tree only once something asks the app for its role.
        _ = string(application, kAXRoleAttribute)
        let deadline = ContinuousClock.now.advanced(by: budget)
        let focused = element(application, kAXFocusedUIElementAttribute)
        let page = page(around: focused, deadline) ?? page(in: window, deadline)
        return page.flatMap { attribute($0, "AXURL") as? URL }.flatMap(WebsitePolicy.site)
    }

    /// Up from the focus, which is cheap when the page has it.
    private static func page(around focused: AXUIElement?, _ deadline: ContinuousClock.Instant) -> AXUIElement? {
        var current = focused
        var outermost: AXUIElement?
        // The outermost one: the innermost can be an embedded frame with its own address.
        for _ in 0..<40 {
            guard let candidate = current, ContinuousClock.now < deadline else { break }
            AXUIElementSetMessagingTimeout(candidate, messagingTimeout)
            let role = string(candidate, kAXRoleAttribute)
            if role == "AXWebArea" { outermost = candidate }
            if role == kAXWindowRole { break }
            current = element(candidate, kAXParentAttribute)
        }
        return outermost
    }

    private static func page(in window: AXUIElement, _ deadline: ContinuousClock.Instant) -> AXUIElement? {
        var queue = [window]
        var next = 0
        while next < queue.count, next < searchLimit, ContinuousClock.now < deadline {
            let candidate = queue[next]
            next += 1
            AXUIElementSetMessagingTimeout(candidate, messagingTimeout)
            if string(candidate, kAXRoleAttribute) == "AXWebArea" { return candidate }
            queue += attribute(candidate, kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        return nil
    }

    // MARK: - Primitives

    private static func string(_ element: AXUIElement, _ name: String) -> String? {
        attribute(element, name) as? String
    }

    private static func element(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(element, name), CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        // swiftlint:disable:next force_cast - CFGetTypeID confirms AXUIElement.
        return (value as! AXUIElement)
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success
        else { return nil }
        return value
    }
}
