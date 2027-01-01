import XCTest
@testable import FitnessData
import FitnessContracts

final class EquipmentMatcherTests: XCTestCase {
    func testExactAndSynonymMatches() {
        XCTAssertEqual(EquipmentMatcher.match("dumbbells"), [.dumbbells])
        XCTAssertEqual(EquipmentMatcher.match("hand weights"), [.dumbbells])
        XCTAssertEqual(EquipmentMatcher.match("resistance band"), [.resistanceBand])
        XCTAssertEqual(EquipmentMatcher.match("swiss ball"), [.stabilityBall])
        XCTAssertEqual(EquipmentMatcher.match("kettlebell"), [.kettlebell])
    }

    func testTypoTolerance() {
        XCTAssertEqual(EquipmentMatcher.match("dumbell"), [.dumbbells])
        XCTAssertEqual(EquipmentMatcher.match("ketelbell"), [.kettlebell])
    }

    func testNoMatchReturnsEmpty() {
        XCTAssertTrue(EquipmentMatcher.match("peloton bike").isEmpty)
        XCTAssertTrue(EquipmentMatcher.match("   ").isEmpty)
    }

    func testResolvedItemsMapping() {
        XCTAssertEqual(EquipmentMatcher.resolvedItems(access: .gym), Set(EquipmentItem.allCases))
        XCTAssertEqual(EquipmentMatcher.resolvedItems(access: .homeNoEquipment), [.none])
        XCTAssertEqual(
            EquipmentMatcher.resolvedItems(access: .other, confirmedOtherItems: [.dumbbells]),
            [.none, .dumbbells]
        )
        XCTAssertEqual(
            EquipmentMatcher.resolvedItems(access: .other, confirmedOtherItems: []),
            [.none]
        )
    }
}
