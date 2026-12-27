import CoreData
import Foundation

// MARK: - Shared value types

/// A person's response to an invitation: pending, accepted or declined. A PTO
/// request that the parent cancels marks every response as cancelled.
enum RSVPStatus: String, Codable, CaseIterable {
    case pending
    case accepted
    case declined
    case cancelled

    var label: String {
        switch self {
        case .pending: "Pending"
        case .accepted: "Accepted"
        case .declined: "Declined"
        case .cancelled: "Cancelled"
        }
    }
}

/// A person invited to a calendar event, along with their response. Stored inside
/// the event, since events are small and rarely edited by two people at once.
struct Attendee: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var status: RSVPStatus = .pending
}

/// Where a PTO request stands overall.
enum RequestStatus {
    case pending
    case accepted
    case declined
    /// The parent withdrew it.
    case cancelled
    /// It was accepted and the time has passed.
    case completed
    /// Nobody accepted it before the time passed.
    case expired

    var label: String {
        switch self {
        case .pending: "Pending"
        case .accepted: "Accepted"
        case .declined: "Declined"
        case .cancelled: "Cancelled"
        case .completed: "Completed"
        case .expired: "Expired"
        }
    }
}

extension Double {
    /// e.g. "8 hrs", "1.5 hrs", "1 hr"
    var hoursText: String {
        let number = formatted(.number.precision(.fractionLength(0...1)))
        return "\(number) \(self == 1 ? "hr" : "hrs")"
    }
}

// MARK: - Reading and writing attributes

private extension NSManagedObject {
    /// Reads an attribute, falling back to a default when it hasn't been set.
    func readValue<T>(_ key: String, default fallback: T) -> T {
        willAccessValue(forKey: key)
        defer { didAccessValue(forKey: key) }
        return primitiveValue(forKey: key) as? T ?? fallback
    }

    func writeValue(_ value: Any?, forKey key: String) {
        willChangeValue(forKey: key)
        setPrimitiveValue(value, forKey: key)
        didChangeValue(forKey: key)
    }
}

// MARK: - Village (the root everything hangs off)

/// The village. Everything else (people, requests, events) belongs to one village,
/// so sharing the village with other people shares all of it together.
@objc(Village)
final class Village: NSManagedObject {
    @NSManaged var memberSet: NSSet?
    @NSManaged var requestSet: NSSet?
    @NSManaged var eventSet: NSSet?
    @NSManaged var parentSet: NSSet?

    var createdAt: Date {
        get { readValue("createdAt", default: Date.distantPast) }
        set { writeValue(newValue, forKey: "createdAt") }
    }

    /// The village this device works with. A village someone else shared with this
    /// person takes priority; otherwise it's the person's own, created the first
    /// time it's needed.
    static func current(in context: NSManagedObjectContext) -> Village {
        let fetch = NSFetchRequest<Village>(entityName: "Village")
        fetch.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: true)]
        fetch.fetchLimit = 1

        if let sharedStore = context.sharedStore {
            fetch.affectedStores = [sharedStore]
            if let shared = try? context.fetch(fetch).first {
                return shared
            }
            fetch.affectedStores = nil
        }

        if let existing = try? context.fetch(fetch).first {
            return existing
        }

        let village = Village(context: context)
        village.createdAt = .now
        // With two stores, say which one a new village belongs in.
        if let privateStore = context.privateStore, context.sharedStore != nil {
            context.assign(village, to: privateStore)
        }
        return village
    }

    /// True when this village belongs to someone else and was shared with this
    /// person, which makes them a village member rather than the parent.
    var isSharedWithMe: Bool {
        guard let store = objectID.persistentStore else { return false }
        return store.url?.lastPathComponent == PersistenceController.sharedStoreFile
    }

    /// Whether the app is working with a village someone else shared.
    static func isParticipant(in context: NSManagedObjectContext) -> Bool {
        current(in: context).isSharedWithMe
    }

    /// Puts a new object in the same store as the village. Only matters when the
    /// village lives in a shared store, where everything it contains must too.
    fileprivate func attach(_ object: NSManagedObject) {
        guard
            let context = managedObjectContext,
            let store = objectID.persistentStore,
            (context.persistentStoreCoordinator?.persistentStores.count ?? 1) > 1
        else { return }
        context.assign(object, to: store)
    }
}

// MARK: - Parent profile

@objc(ParentProfile)
final class ParentProfile: NSManagedObject {
    @NSManaged var village: Village?

    var name: String {
        get { readValue("name", default: "") }
        set { writeValue(newValue, forKey: "name") }
    }

    /// Profile photo, stored as JPEG data outside the main database.
    var imageData: Data? {
        get { primitiveValue(forKey: "imageData") as? Data }
        set { writeValue(newValue, forKey: "imageData") }
    }

    /// False after the parent deactivates their account.
    var isActive: Bool {
        get { readValue("isActive", default: true) }
        set { writeValue(newValue, forKey: "isActive") }
    }

    static func create(in context: NSManagedObjectContext, name: String = "") -> ParentProfile {
        let village = Village.current(in: context)
        let profile = ParentProfile(context: context)
        village.attach(profile)
        profile.village = village
        profile.name = name
        profile.isActive = true
        return profile
    }
}

// MARK: - Village member

extension VillageMember: Identifiable {
    public var id: NSManagedObjectID { objectID }
}

/// Checks for the email or phone number a village member needs to be invited.
enum ContactInfo {
    /// Something like name@example.com: no spaces, one @, and a dot in the domain.
    static func isValidEmail(_ text: String) -> Bool {
        let email = text.trimmingCharacters(in: .whitespaces)
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !email.contains(" ") else { return false }
        let domain = parts[1]
        return domain.contains(".") && !domain.hasPrefix(".") && !domain.hasSuffix(".")
    }

    /// At least seven digits, ignoring spaces, dashes, brackets and a leading +.
    static func isValidPhone(_ text: String) -> Bool {
        text.filter(\.isNumber).count >= 7
    }
}

/// A person in the parent's village who can receive requests.
@objc(VillageMember)
final class VillageMember: NSManagedObject {
    @NSManaged var village: Village?

    var name: String {
        get { readValue("name", default: "") }
        set { writeValue(newValue, forKey: "name") }
    }

    /// How the parent reaches this person, so they can be invited to the village.
    var email: String {
        get { readValue("email", default: "") }
        set { writeValue(newValue, forKey: "email") }
    }

    var phone: String {
        get { readValue("phone", default: "") }
        set { writeValue(newValue, forKey: "phone") }
    }

    /// True once there's a valid email or phone number on file.
    var hasContactInfo: Bool {
        ContactInfo.isValidEmail(email) || ContactInfo.isValidPhone(phone)
    }

    /// Hours this person has given the parent to use, like time off.
    var hoursGiven: Double {
        get { readValue("hoursGiven", default: 0.0) }
        set { writeValue(newValue, forKey: "hoursGiven") }
    }

    /// Profile photo, stored as JPEG data outside the main database.
    var imageData: Data? {
        get { primitiveValue(forKey: "imageData") as? Data }
        set { writeValue(newValue, forKey: "imageData") }
    }

    /// False after this person deactivates their account. Deactivated members
    /// stop receiving new requests and their hours no longer count.
    var isActive: Bool {
        get { readValue("isActive", default: true) }
        set { writeValue(newValue, forKey: "isActive") }
    }

    /// Hours every new village member starts with, so TestFlight testers can try
    /// accepting requests right away. Set this back to 0 before the App Store release.
    static let startingHours = 10.0

    @discardableResult
    static func create(
        in context: NSManagedObjectContext,
        name: String,
        email: String = "",
        phone: String = ""
    ) -> VillageMember {
        let village = Village.current(in: context)
        let member = VillageMember(context: context)
        village.attach(member)
        member.village = village
        member.name = name
        member.email = email
        member.phone = phone
        member.hoursGiven = startingHours
        member.isActive = true
        return member
    }

    /// Hours used by requests this person accepted.
    func hoursUsed<S: Sequence>(in requests: S) -> Double where S.Element == CareRequest {
        requests
            .filter { $0.acceptedNames.contains(name) }
            .reduce(0) { $0 + $1.durationHours }
    }

    /// Hours given minus hours used. Calculated from the requests, so clearing
    /// an acceptance or deleting a request returns the hours.
    func availableHours<S: Sequence>(in requests: S) -> Double where S.Element == CareRequest {
        hoursGiven - hoursUsed(in: requests)
    }
}

// MARK: - PTO request

/// A request sent to the village. Each village member who received it has a
/// response (pending, accepted or declined), and there's a shared conversation.
@objc(CareRequest)
final class CareRequest: NSManagedObject {
    @NSManaged var village: Village?
    @NSManaged var responseSet: NSSet?
    @NSManaged var messageSet: NSSet?

    var name: String {
        get { readValue("name", default: "") }
        set { writeValue(newValue, forKey: "name") }
    }

    var notes: String {
        get { readValue("notes", default: "") }
        set { writeValue(newValue, forKey: "notes") }
    }

    var startDate: Date {
        get { readValue("startDate", default: Date.distantPast) }
        set { writeValue(newValue, forKey: "startDate") }
    }

    var endDate: Date {
        get { readValue("endDate", default: Date.distantPast) }
        set { writeValue(newValue, forKey: "endDate") }
    }

    var sentAt: Date {
        get { readValue("sentAt", default: Date.distantPast) }
        set { writeValue(newValue, forKey: "sentAt") }
    }

    /// Bumped whenever a response or message changes. Screens that list requests
    /// only refresh when a request itself changes, so this nudges them.
    var updatedAt: Date {
        get { readValue("updatedAt", default: Date.distantPast) }
        set { writeValue(newValue, forKey: "updatedAt") }
    }

    func touch() {
        updatedAt = .now
    }

    /// Each person's response, in name order.
    var responses: [RequestResponse] {
        ((responseSet as? Set<RequestResponse>) ?? [])
            .sorted { $0.memberName < $1.memberName }
    }

    /// The conversation, oldest first.
    var messages: [RequestMessage] {
        ((messageSet as? Set<RequestMessage>) ?? [])
            .sorted { $0.sentAt < $1.sentAt }
    }

    /// True once the parent has cancelled it.
    var isCancelled: Bool {
        let responses = responses
        return !responses.isEmpty && responses.allSatisfy { $0.status == .cancelled }
    }

    /// True once the request's end time has passed.
    var isPast: Bool {
        endDate < .now
    }

    /// Whether this request's time overlaps the given time range.
    func overlaps(start: Date, end: Date) -> Bool {
        startDate < end && endDate > start
    }

    /// Overall state of the request, shown to the parent.
    var status: RequestStatus {
        if isCancelled {
            return .cancelled
        }
        let responses = responses
        if responses.contains(where: { $0.status == .accepted }) {
            return isPast ? .completed : .accepted
        }
        if isPast {
            return .expired
        }
        if !responses.isEmpty && responses.allSatisfy({ $0.status == .declined }) {
            return .declined
        }
        return .pending
    }

    /// Still in play: pending, accepted or declined, and not over yet.
    var isActive: Bool {
        switch status {
        case .pending, .accepted, .declined: true
        case .cancelled, .completed, .expired: false
        }
    }

    /// The parent can change it until someone accepts.
    var canEdit: Bool {
        status == .pending || status == .declined
    }

    /// Withdraws the request from everyone. It stays as history, and any hours it
    /// used are returned, because a cancelled request has no one who accepted.
    func cancel() {
        for response in responses {
            response.status = .cancelled
        }
        touch()
    }

    /// Sends the request out again after an edit, clearing earlier answers.
    func reopen() {
        for response in responses {
            response.status = .pending
        }
        touch()
    }

    /// Length of the request in hours; this is what gets subtracted from the
    /// accepting person's available hours.
    var durationHours: Double {
        max(0, endDate.timeIntervalSince(startDate) / 3600)
    }

    /// Names of the village members who accepted. The request appears on the
    /// calendar once this is non-empty. A cancelled request has none, which is what
    /// gives the hours back.
    var acceptedNames: [String] {
        responses.filter { $0.status == .accepted }.map(\.memberName)
    }

    /// Creates a request with one pending response per recipient.
    static func create(
        in context: NSManagedObjectContext,
        name: String,
        notes: String,
        startDate: Date,
        endDate: Date,
        recipients: [VillageMember]
    ) -> CareRequest {
        let village = Village.current(in: context)
        let request = CareRequest(context: context)
        village.attach(request)
        request.village = village
        request.name = name
        request.notes = notes
        request.startDate = startDate
        request.endDate = endDate
        request.sentAt = .now
        request.updatedAt = .now

        for recipient in recipients {
            let response = RequestResponse(context: context)
            village.attach(response)
            response.request = request
            response.memberName = recipient.name
            response.statusRaw = RSVPStatus.pending.rawValue
            response.uuid = UUID()
        }
        return request
    }
}

/// One village member's response to a request.
@objc(RequestResponse)
final class RequestResponse: NSManagedObject {
    @NSManaged var request: CareRequest?

    var uuid: UUID {
        get { readValue("uuid", default: UUID()) }
        set { writeValue(newValue, forKey: "uuid") }
    }

    var memberName: String {
        get { readValue("memberName", default: "") }
        set {
            writeValue(newValue, forKey: "memberName")
            request?.touch()
        }
    }

    var statusRaw: String {
        get { readValue("statusRaw", default: RSVPStatus.pending.rawValue) }
        set { writeValue(newValue, forKey: "statusRaw") }
    }

    var status: RSVPStatus {
        get { RSVPStatus(rawValue: statusRaw) ?? .pending }
        set {
            statusRaw = newValue.rawValue
            request?.touch()
        }
    }
}

/// One message in a request's conversation, e.g. a question about the request.
@objc(RequestMessage)
final class RequestMessage: NSManagedObject {
    @NSManaged var request: CareRequest?

    var uuid: UUID {
        get { readValue("uuid", default: UUID()) }
        set { writeValue(newValue, forKey: "uuid") }
    }

    var senderName: String {
        get { readValue("senderName", default: "") }
        set { writeValue(newValue, forKey: "senderName") }
    }

    var senderRole: UserRole {
        get { UserRole(rawValue: readValue("senderRoleRaw", default: UserRole.parent.rawValue)) ?? .parent }
        set { writeValue(newValue.rawValue, forKey: "senderRoleRaw") }
    }

    var text: String {
        get { readValue("text", default: "") }
        set { writeValue(newValue, forKey: "text") }
    }

    var sentAt: Date {
        get { readValue("sentAt", default: Date.distantPast) }
        set { writeValue(newValue, forKey: "sentAt") }
    }

    @discardableResult
    static func create(
        in context: NSManagedObjectContext,
        request: CareRequest,
        senderName: String,
        senderRole: UserRole,
        text: String
    ) -> RequestMessage {
        let village = Village.current(in: context)
        let message = RequestMessage(context: context)
        village.attach(message)
        message.request = request
        message.uuid = UUID()
        message.senderName = senderName
        message.senderRole = senderRole
        message.text = text
        message.sentAt = .now
        request.touch()
        return message
    }
}

// MARK: - Calendar event

/// An event on the shared calendar.
@objc(CalendarEvent)
final class CalendarEvent: NSManagedObject {
    @NSManaged var village: Village?

    var title: String {
        get { readValue("title", default: "") }
        set { writeValue(newValue, forKey: "title") }
    }

    var notes: String {
        get { readValue("notes", default: "") }
        set { writeValue(newValue, forKey: "notes") }
    }

    var startDate: Date {
        get { readValue("startDate", default: Date.distantPast) }
        set { writeValue(newValue, forKey: "startDate") }
    }

    var endDate: Date {
        get { readValue("endDate", default: Date.distantPast) }
        set { writeValue(newValue, forKey: "endDate") }
    }

    var isAllDay: Bool {
        get { readValue("isAllDay", default: false) }
        set { writeValue(newValue, forKey: "isAllDay") }
    }

    /// Whether this event's time overlaps the given time range.
    func overlaps(start: Date, end: Date) -> Bool {
        startDate < end && endDate > start
    }

    /// Invitees and their responses, stored as JSON.
    var attendees: [Attendee] {
        get {
            guard let data = primitiveValue(forKey: "attendeesData") as? Data else { return [] }
            return (try? JSONDecoder().decode([Attendee].self, from: data)) ?? []
        }
        set {
            writeValue(try? JSONEncoder().encode(newValue), forKey: "attendeesData")
        }
    }

    static func create(
        in context: NSManagedObjectContext,
        title: String,
        notes: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool,
        attendees: [Attendee]
    ) -> CalendarEvent {
        let village = Village.current(in: context)
        let event = CalendarEvent(context: context)
        village.attach(event)
        event.village = village
        event.title = title
        event.notes = notes
        event.startDate = startDate
        event.endDate = endDate
        event.isAllDay = isAllDay
        event.attendees = attendees
        return event
    }
}
