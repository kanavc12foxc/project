import Foundation
import FitnessContracts

/// Idempotent Milestone 1 / Milestone 2 -> Milestone 3 schema migrator.
public struct SchemaMigrator: Sendable {
    public static let currentSchemaVersion = 3

    private let store: any LocalStore & Milestone2Store & Milestone3Store
    private let nowProvider: @Sendable () -> Date

    public init(
        store: any LocalStore & Milestone2Store & Milestone3Store,
        nowProvider: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.nowProvider = nowProvider
    }

    /// Verifies M1/M2 files decode cleanly without modifying or deleting them,
    /// then records schema version 3 in `schema_version.json`.
    public func migrateIfNeeded() throws {
        if let metadata = try store.loadSchemaMetadata() {
            if metadata.schemaVersion >= Self.currentSchemaVersion {
                return
            }
            if metadata.schemaVersion < 1 {
                throw FitnessError.migrationFailed(
                    detail: "Unsupported schema version \(metadata.schemaVersion)."
                )
            }
        }

        _ = try store.loadWorkouts()
        _ = try store.loadCheckIn(for: LocalDay(year: 1970, month: 1, day: 1))
        _ = try store.loadWeighIns()
        _ = try store.loadProfile()
        _ = try store.loadGoals()
        _ = try store.loadFeedback()
        _ = try store.loadProgressionState()
        _ = try store.loadTemplateHistory()

        let migrated = SchemaMetadata(
            schemaVersion: Self.currentSchemaVersion,
            migratedAt: nowProvider()
        )
        try store.saveSchemaMetadata(migrated)
    }
}
