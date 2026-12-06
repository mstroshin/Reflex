import Observation

/// Calls `render` now and again after every change to an observable property it read.
///
/// AppKit has no `updateProperties()` that tracks observation for us, unlike UIKit on iOS 26. The
/// closure should capture its owner weakly: once the owner is gone it reads nothing, and tracking ends.
@MainActor
func trackChanges(_ render: @escaping @MainActor () -> Void) {
    withObservationTracking(render) {
        Task { @MainActor in trackChanges(render) }
    }
}
