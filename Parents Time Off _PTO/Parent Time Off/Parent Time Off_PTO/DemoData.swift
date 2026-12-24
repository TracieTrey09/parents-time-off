//
//  DemoData.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import CoreData
import Foundation

/// A sample village, used by demo mode and by previews.
enum DemoData {
    /// Name of the village member the demo switches to when you view it as one.
    static let memberName = "Maria"

    /// A new in-memory store filled with sample data. Nothing is written to disk or
    /// iCloud, so each call starts fresh and dropping the store wipes it.
    static func makeStore() -> PersistenceController {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.viewContext
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        func time(dayOffset: Int, hour: Int) -> Date {
            let day = calendar.date(byAdding: .day, value: dayOffset, to: today) ?? today
            return calendar.date(byAdding: .hour, value: hour, to: day) ?? day
        }

        ParentProfile.create(in: context, name: "Alex")

        let maria = VillageMember.create(in: context, name: memberName)
        maria.hoursGiven = 8
        let james = VillageMember.create(in: context, name: "James")
        james.hoursGiven = 4
        let priya = VillageMember.create(in: context, name: "Priya")
        priya.hoursGiven = 6

        CalendarEvent.create(
            in: context,
            title: "Parent-teacher conference",
            notes: "Bring the report card.",
            startDate: time(dayOffset: 0, hour: 15),
            endDate: time(dayOffset: 0, hour: 16),
            isAllDay: false,
            attendees: [Attendee(name: memberName)]
        )

        // Accepted by Maria, so it shows on the calendar and uses her hours.
        let dateNight = CareRequest.create(
            in: context,
            name: "Date night",
            notes: "Home by 10.",
            startDate: time(dayOffset: 0, hour: 17),
            endDate: time(dayOffset: 0, hour: 21),
            recipients: [maria, james, priya]
        )
        dateNight.responses.first { $0.memberName == memberName }?.status = .accepted

        // Still waiting for answers, with a question in the conversation.
        let doctor = CareRequest.create(
            in: context,
            name: "Doctor appointment",
            notes: "Morning appointment, about two hours.",
            startDate: time(dayOffset: 1, hour: 9),
            endDate: time(dayOffset: 1, hour: 11),
            recipients: [maria, james, priya]
        )
        RequestMessage.create(
            in: context,
            request: doctor,
            senderName: "James",
            senderRole: .villageMember,
            text: "Could you do a bit later in the morning?"
        )

        controller.saveIfNeeded()
        return controller
    }
}
