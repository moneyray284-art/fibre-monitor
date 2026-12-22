import UIKit

/// Asks iOS to keep the app running briefly after it backgrounds, so the router logout can finish.
/// Without it the app can be suspended first, which leaves the router's only web session occupied.
@MainActor
final class BackgroundTimeAssertion {
    private var identifier = UIBackgroundTaskIdentifier.invalid

    init(name: String) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            // iOS calls this on the main thread when the extra time runs out.
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
