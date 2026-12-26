import Foundation

extension PersistenceController {
    /// An in-memory store with sample data, so previews can show populated screens
    /// (light and dark) instead of the empty states. Each access builds a fresh
    /// store, so changes made in one preview don't leak into the others.
    static var populated: PersistenceController { DemoData.makeStore() }
}
