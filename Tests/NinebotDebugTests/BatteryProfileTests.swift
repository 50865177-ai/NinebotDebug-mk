import XCTest
@testable import NinebotDebug

final class BatteryProfileTests: XCTestCase {
    private func session(_ serial: String = "0PDBI2446J5329") -> VehicleSession {
        VehicleSession(deviceID: UUID(), serial: serial, generation: UUID())
    }

    func testSerialStartingWithNIsReadOnly() {
        XCTAssertTrue(BatteryProfileState.canWrite(session("0PDBI2446J5329")))
        XCTAssertFalse(BatteryProfileState.canWrite(session("N9DFD2331J0242")))
        XCTAssertFalse(BatteryProfileState.canWrite(session("N1DCF2236J0200")))
    }

    func testProfileDecoding() throws {
        let stock = try XCTUnwrap(BfgProfile(raw: 0x30))
        XCTAssertEqual(stock.voltage, 72)
        XCTAssertEqual(stock.capacityMAh, 36_000)
        XCTAssertEqual(BfgProfile(raw: 0x52)?.capacityMAh, 24_500)
        XCTAssertNil(BfgProfile(raw: 0x3F))
    }

    func testSelectingKeepsVoltageWhenCapacityChanges() throws {
        let vehicle = session()
        var state = BatteryProfileState()
        state.record(try XCTUnwrap(BfgProfile(raw: 0x30)), for: vehicle)
        state.select(capacityMAh: 45_000)
        XCTAssertEqual(state.selected?.voltage, 72)
        XCTAssertEqual(state.selected?.capacityMAh, 45_000)
        XCTAssertNotNil(state.target(for: vehicle, restore: false))
    }

    func testWriteRequiresMatchingReadAndKeepsFirstBackup() throws {
        let vehicle = session()
        var state = BatteryProfileState()
        let original = try XCTUnwrap(BfgProfile(raw: 0x30))
        state.record(original, for: vehicle)
        state.select(capacityMAh: 45_000)
        let target = try XCTUnwrap(state.target(for: vehicle, restore: false))
        try state.prepareWrite(actual: original, session: vehicle, connection: vehicle.generation)
        XCTAssertEqual(state.backup, original)
        XCTAssertNil(state.current, "写入前需要清空读数，避免用旧值重复写入")

        try state.verify(target, target: target, session: vehicle, connection: vehicle.generation)
        XCTAssertEqual(state.current, target)
    }

    func testReadbackMismatchIsRejected() throws {
        let vehicle = session()
        var state = BatteryProfileState()
        let original = try XCTUnwrap(BfgProfile(raw: 0x30))
        let target = try XCTUnwrap(BfgProfile(raw: 0x50))
        state.record(original, for: vehicle)
        state.select(capacityMAh: target.capacityMAh)
        XCTAssertThrowsError(
            try state.verify(original, target: target, session: vehicle, connection: vehicle.generation)
        )
    }

    func testChangedVehicleCannotWrite() throws {
        let vehicle = session()
        var state = BatteryProfileState()
        let original = try XCTUnwrap(BfgProfile(raw: 0x30))
        state.record(original, for: vehicle)
        state.select(capacityMAh: 45_000)
        XCTAssertThrowsError(
            try state.prepareWrite(actual: original, session: session(), connection: UUID())
        )
    }
}
