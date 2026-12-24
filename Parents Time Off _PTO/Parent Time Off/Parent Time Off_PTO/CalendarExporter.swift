//
//  CalendarExporter.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import EventKit
import Foundation

/// Adds events and accepted requests to the phone's own Calendar app.
///
/// Uses write-only access: the app can add events but can't read anything already
/// in the person's calendar. Because it can't read the calendar back, it remembers
/// what it has added so the same item isn't added twice.
enum CalendarExporter {
    enum ExportError: LocalizedError {
        case accessDenied
        case noCalendar

        var errorDescription: String? {
            switch self {
            case .accessDenied:
                "Calendar access is off. You can turn it on for this app in Settings."
            case .noCalendar:
                "There's no calendar to add events to."
            }
        }
    }

    private static let addedKey = "itemsAddedToCalendar"

    /// Whether this item was already added.
    static func hasAdded(_ key: String) -> Bool {
        (UserDefaults.standard.stringArray(forKey: addedKey) ?? []).contains(key)
    }

    private static func markAdded(_ key: String) {
        var added = UserDefaults.standard.stringArray(forKey: addedKey) ?? []
        added.append(key)
        UserDefaults.standard.set(added, forKey: addedKey)
    }

    /// Adds one event to the default calendar, asking for permission the first time.
    static func add(
        key: String,
        title: String,
        notes: String,
        start: Date,
        end: Date,
        isAllDay: Bool
    ) async throws {
        let store = EKEventStore()
        guard try await store.requestWriteOnlyAccessToEvents() else {
            throw ExportError.accessDenied
        }
        guard let calendar = store.defaultCalendarForNewEvents else {
            throw ExportError.noCalendar
        }

        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = title
        event.notes = notes.isEmpty ? nil : notes
        event.startDate = start
        event.endDate = end
        event.isAllDay = isAllDay
        try store.save(event, span: .thisEvent)

        markAdded(key)
    }
}
