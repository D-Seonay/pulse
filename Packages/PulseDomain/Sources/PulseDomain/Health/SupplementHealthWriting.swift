import Foundation

/// An intake to write to Apple Health: the quantity is already in the type's unit (µg, mg or g, spec M5 §6).
public struct SupplementHealthEntry: Sendable, Equatable {
    public var intakeID: UUID
    public var type: SupplementHealthType
    public var amount: Double
    public var date: Date

    public init(intakeID: UUID, type: SupplementHealthType, amount: Double, date: Date) {
        self.intakeID = intakeID
        self.type = type
        self.amount = amount
        self.date = date
    }
}

/// Writing supplement intakes to Apple Health (spec M5 §6), behind a protocol for tests.
public protocol SupplementHealthWriting: Sendable {
    /// Write access to the four types: granted as soon as one type is.
    func supplementWriteAccess() async -> HealthWriteAccess
    /// Shows the system prompt if it was never shown, then returns the state.
    func requestSupplementWriteAccess() async -> HealthWriteAccess
    /// Writes the intake and returns the Apple Health identifier of the sample.
    func save(_ entry: SupplementHealthEntry) async throws -> UUID
    /// Deletes the sample written by Pulse; does nothing if it no longer exists.
    func deleteSupplementSample(id: UUID) async throws
}

/// In-memory fake: access can be set, written and deleted samples are kept.
public actor StubSupplementHealthWriter: SupplementHealthWriting {
    public private(set) var access: HealthWriteAccess
    private let grantedOnRequest: HealthWriteAccess
    public private(set) var requestCount = 0
    public private(set) var saved: [UUID: SupplementHealthEntry] = [:]
    public private(set) var deleted: [UUID] = []
    private var failsOnSave: Bool

    public init(access: HealthWriteAccess = .authorized, grantedOnRequest: HealthWriteAccess = .authorized,
                failsOnSave: Bool = false) {
        self.access = access
        self.grantedOnRequest = grantedOnRequest
        self.failsOnSave = failsOnSave
    }

    /// Writing fails while `fails` is true, like on a locked iPhone.
    public func setFailsOnSave(_ fails: Bool) {
        failsOnSave = fails
    }

    public func supplementWriteAccess() async -> HealthWriteAccess {
        access
    }

    public func requestSupplementWriteAccess() async -> HealthWriteAccess {
        requestCount += 1
        if access == .notDetermined { access = grantedOnRequest }
        return access
    }

    public struct Failure: Error {}

    public func save(_ entry: SupplementHealthEntry) async throws -> UUID {
        if failsOnSave { throw Failure() }
        let id = UUID()
        saved[id] = entry
        return id
    }

    public func deleteSupplementSample(id: UUID) async throws {
        saved[id] = nil
        deleted.append(id)
    }
}
