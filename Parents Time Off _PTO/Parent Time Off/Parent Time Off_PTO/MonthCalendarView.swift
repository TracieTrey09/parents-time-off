//
//  MonthCalendarView.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import SwiftUI

/// A month calendar that marks days with something on them: a blue dot for
/// calendar events and a green dot for accepted PTO requests. The standard date
/// picker can't show markers, so this draws its own grid.
struct MonthCalendarView: View {
    @Binding var selectedDate: Date
    /// Days (as start-of-day dates) that have at least one event.
    let eventDays: Set<Date>
    /// Days that have at least one accepted request.
    let requestDays: Set<Date>

    @State private var displayedMonth: Date

    // Cell sizes grow with the text size.
    @ScaledMetric private var dayCircle = 34.0
    @ScaledMetric private var cellHeight = 48.0

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    init(selectedDate: Binding<Date>, eventDays: Set<Date>, requestDays: Set<Date>) {
        _selectedDate = selectedDate
        self.eventDays = eventDays
        self.requestDays = requestDays
        _displayedMonth = State(initialValue: selectedDate.wrappedValue)
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            weekdayLabels
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day)
                    } else {
                        Color.clear.frame(height: cellHeight)
                    }
                }
            }
            // Seven columns only fit so much text; very large sizes stop growing here.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)

            legend
        }
        .padding(.vertical, 4)
        // Follow the selection if it moves to another month.
        .onChange(of: selectedDate) { _, newDate in
            if !calendar.isDate(newDate, equalTo: displayedMonth, toGranularity: .month) {
                displayedMonth = newDate
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        // At large text sizes the month name goes on its own line above the buttons.
        ViewThatFits(in: .horizontal) {
            HStack {
                monthTitle
                Spacer(minLength: 8)
                headerButtons
            }
            VStack(alignment: .leading, spacing: 8) {
                monthTitle
                headerButtons
            }
        }
    }

    private var monthTitle: some View {
        Text(displayedMonth.formatted(.dateTime.month(.wide).year()))
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    private var headerButtons: some View {
        HStack(spacing: 16) {
            Button("Today") {
                selectedDate = .now
                displayedMonth = .now
            }
            .font(.subheadline)
            .buttonStyle(.borderless)

            Button("Previous Month", systemImage: "chevron.left") {
                moveMonth(by: -1)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)

            Button("Next Month", systemImage: "chevron.right") {
                moveMonth(by: 1)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }
    }

    private var weekdayLabels: some View {
        HStack(spacing: 0) {
            ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { legendItems }
            VStack(alignment: .leading, spacing: 4) { legendItems }
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var legendItems: some View {
        Label("Event", systemImage: "circle.fill")
            .foregroundStyle(.secondary)
            .labelStyle(LegendLabelStyle(color: .brandTeal))
        Label("Accepted request", systemImage: "circle.fill")
            .foregroundStyle(.secondary)
            .labelStyle(LegendLabelStyle(color: .brandOrange))
    }

    // MARK: - Days

    private func dayCell(_ day: Date) -> some View {
        let isSelected = calendar.isDate(day, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(day)
        let dayStart = calendar.startOfDay(for: day)
        let hasEvent = eventDays.contains(dayStart)
        let hasRequest = requestDays.contains(dayStart)

        return Button {
            selectedDate = day
        } label: {
            VStack(spacing: 3) {
                Text(day.formatted(.dateTime.day()))
                    .font(.body)
                    .fontWeight(isToday ? .bold : .regular)
                    .foregroundStyle(isSelected ? Color.white : (isToday ? Color.accentColor : Color.primary))
                    .frame(width: dayCircle, height: dayCircle)
                    .background {
                        if isSelected {
                            Circle().fill(Color.accentColor)
                        }
                    }

                // One dot per kind of thing on this day.
                HStack(spacing: 3) {
                    if hasEvent {
                        Circle().fill(Color.brandTeal).frame(width: 5, height: 5)
                    }
                    if hasRequest {
                        Circle().fill(Color.brandOrange).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity)
            .frame(height: cellHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(for: day, hasEvent: hasEvent, hasRequest: hasRequest))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func accessibilityLabel(for day: Date, hasEvent: Bool, hasRequest: Bool) -> String {
        var label = day.formatted(.dateTime.weekday(.wide).month(.wide).day())
        if hasEvent { label += ", has events" }
        if hasRequest { label += ", has an accepted request" }
        return label
    }

    /// The days to draw: blanks for the days before the 1st, then the month.
    private var days: [Date?] {
        guard
            let range = calendar.range(of: .day, in: .month, for: displayedMonth),
            let firstOfMonth = calendar.date(
                from: calendar.dateComponents([.year, .month], from: displayedMonth)
            )
        else { return [] }

        let weekday = calendar.component(.weekday, from: firstOfMonth)
        let blanks = (weekday - calendar.firstWeekday + 7) % 7

        var result: [Date?] = Array(repeating: nil, count: blanks)
        result += range.compactMap {
            calendar.date(byAdding: .day, value: $0 - 1, to: firstOfMonth)
        }
        return result
    }

    /// One-letter weekday names, starting from the locale's first day of the week.
    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }

    private func moveMonth(by months: Int) {
        if let newMonth = calendar.date(byAdding: .month, value: months, to: displayedMonth) {
            displayedMonth = newMonth
        }
    }
}

/// A small coloured dot followed by text, for the legend under the calendar.
private struct LegendLabelStyle: LabelStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
                .font(.system(size: 6))
                .foregroundStyle(color)
            configuration.title
        }
    }
}

#Preview {
    @Previewable @State var date = Date()
    MonthCalendarView(
        selectedDate: $date,
        eventDays: [Calendar.current.startOfDay(for: .now)],
        requestDays: [Calendar.current.startOfDay(for: .now)]
    )
    .padding()
}

#Preview("Large text") {
    @Previewable @State var date = Date()
    MonthCalendarView(
        selectedDate: $date,
        eventDays: [Calendar.current.startOfDay(for: .now)],
        requestDays: [Calendar.current.startOfDay(for: .now)]
    )
    .padding()
    .environment(\.dynamicTypeSize, .accessibility3)
}
