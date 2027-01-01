import Foundation
import SwiftUI
import FitnessContracts

@MainActor
@Observable
public final class WeeklyWeighInViewModel {
    private let store: any LocalStore
    private let todayProvider: @Sendable () -> LocalDay
    private var lastLoadedDay: LocalDay

    public var selectedDate: Date
    public var weightText: String = ""
    public private(set) var weighIns: [WeighInEntry] = []
    public private(set) var inlineError: String?

    public init(
        store: any LocalStore,
        todayProvider: @escaping @Sendable () -> LocalDay = { .from(Date()) }
    ) {
        self.store = store
        self.todayProvider = todayProvider
        let today = todayProvider()
        self.lastLoadedDay = today
        self.selectedDate = today.toDate() ?? Date()
    }

    public var maxSelectableDate: Date {
        todayProvider().toDate() ?? Date()
    }

    public func load() {
        let today = todayProvider()
        if today != lastLoadedDay {
            selectedDate = today.toDate() ?? Date()
            lastLoadedDay = today
        }
        inlineError = nil
        do {
            let loaded = try store.loadWeighIns()
            weighIns = loaded.sorted {
                if $0.day != $1.day { return $0.day > $1.day }
                return $0.createdAt > $1.createdAt
            }
        } catch {
            inlineError = error.localizedDescription
        }
    }

    @discardableResult
    public func saveWeighIn() -> Bool {
        guard let value = Self.parseWeight(weightText) else {
            inlineError = "Enter a valid weight greater than 0."
            return false
        }

        let chosenDay = LocalDay.from(selectedDate)
        let entry = WeighInEntry(
            day: chosenDay,
            weightKg: value,
            enteredUnit: .kg
        )

        do {
            try store.saveWeighIn(entry)
            weightText = ""
            inlineError = nil
            load()
            return true
        } catch {
            inlineError = error.localizedDescription
            return false
        }
    }

    public func deleteWeighIn(id: UUID) {
        do {
            try store.deleteWeighIn(id: id)
            inlineError = nil
            load()
        } catch {
            inlineError = error.localizedDescription
        }
    }

    public func formattedWeight(for entry: WeighInEntry) -> String {
        String(format: "%.1f kg", entry.weightKg)
    }

    public static func parseWeight(_ raw: String, locale: Locale = .current) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Reject mixed or repeated decimal separators such as "72,5.1" or "1,2,3".
        let commaCount = trimmed.filter { $0 == "," }.count
        let dotCount = trimmed.filter { $0 == "." }.count
        if commaCount + dotCount > 1 {
            return nil
        }

        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value > 0 else {
            return nil
        }
        return value
    }
}
