import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    // NSApplication.delegate é weak: mantém o delegate vivo durante o run loop.
    withExtendedLifetime(delegate) { app.run() }
}
