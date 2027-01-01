import XCTest
@testable import FitnessApp
import FitnessContracts
import FitnessData

@MainActor
final class LogWorkoutViewModelEquipmentAndCooldownTests: XCTestCase {
    func testNoneEquipmentIsMutuallyExclusive() async {
        let store = PreviewLocalStore()
        let vm = LogWorkoutViewModel(store: store)
        vm.load()

        await vm.toggleEquipment(.dumbbells)
        XCTAssertTrue(vm.selectedEquipment.contains(.dumbbells))
        XCTAssertFalse(vm.selectedEquipment.contains(.none))

        await vm.toggleEquipment(.none)
        XCTAssertEqual(vm.selectedEquipment, [.none])
    }

    func testGuidedWorkoutSetsCooldownAndHidesPlan() {
        let store = PreviewLocalStore()
        let vm = LogWorkoutViewModel(store: store)
        vm.load()

        let loggedId = vm.logGuidedWorkout(durationMinutes: 20)
        XCTAssertNotNil(loggedId)
        XCTAssertNotNil(vm.guidedWorkoutCooldownUntil)
        XCTAssertNil(vm.todayWorkoutPlan)
    }
}
