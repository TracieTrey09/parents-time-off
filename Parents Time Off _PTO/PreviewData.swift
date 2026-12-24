#if DEBUG
import Foundation

extension PersistenceController {
    /// An in-memory store with sample data, so previews can show populated screens
    /// (light and dark) instead of the empty states.
    static let populated = DemoData.makeStore()
}
#endif
