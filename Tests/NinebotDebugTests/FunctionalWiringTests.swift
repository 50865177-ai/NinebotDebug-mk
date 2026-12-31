import XCTest
@testable import NinebotDebug

/// 功能走向的回归网：文案、版本、车型锁定、协议帧、固件可达性。
/// 这些断言不碰蓝牙，但能挡住「功能被改坏 / 入口丢文案 / 协议帧拼错」这类问题。
final class FunctionalWiringTests: XCTestCase {
    func testVersionAndBundleIdentity() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        XCTAssertEqual(info["CFBundleShortVersionString"] as? String, "2.9.2")
        XCTAssertEqual(info["CFBundleVersion"] as? String, "100")
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, "com.reawork.tftpatcher")
    }

    func testDisclaimerKeepsMKSignatureLast() {
        XCTAssertEqual(DisclaimerCopy.points.count, 6)
        XCTAssertEqual(DisclaimerCopy.points.last, "如有使用问题，请联系 MK电驱。")
    }

    func testVehicleSpecificLock() {
        XCTAssertEqual(VehicleModelCatalog.firmwareProfiles(for: "0PDBI2446J5329"), [.nzmix])
        XCTAssertEqual(VehicleModelCatalog.firmwareProfiles(for: "N9DFD2331J0242"), [.f90m])
        XCTAssertEqual(VehicleModelCatalog.firmwareProfiles(for: "47DBE2626A0128"), [.mz1_30])
        XCTAssertEqual(VehicleModelCatalog.firmwareProfiles(for: "0KDAF2451J0248"), [.f2z110])
        XCTAssertTrue(VehicleModelCatalog.isKnownSerial("0KDAF2451J0248"))
        XCTAssertTrue(VehicleModelCatalog.isKnownSerial("47DBE2626A0128"))
        XCTAssertEqual(VehicleModelCatalog.firmwareProfiles(for: "0WDAXXXXXXXXXX"), [.mzmix2024, .untested])
        XCTAssertTrue(VehicleModelCatalog.firmwareProfiles(for: "ZZZZXXXXXXXXXX").isEmpty)
        XCTAssertTrue(VehicleModelCatalog.isKnownSerial("0PDBI2446J5329"))
        XCTAssertFalse(VehicleModelCatalog.isKnownSerial("ZZZZ12345678"))
    }

    func testEveryProfileHasWritableStockAndSpeed() {
        for profile in FirmwareProfile.allCases {
            XCTAssertNotNil(FirmwareCatalog.stock(for: profile), "\(profile.rawValue) 缺少原厂恢复包")
            let assets = FirmwareCatalog.assets(for: profile)
            XCTAssertFalse(assets.isEmpty, "\(profile.rawValue) 固件清单为空")
            for asset in assets {
                XCTAssertNoThrow(try FirmwareCatalog.validate(asset), "\(profile.rawValue) 的 \(asset.fileName) 校验失败")
            }
        }
    }

    func testBatteryProfileFrames() throws {
        XCTAssertEqual(BfgProfileProtocol.readRequest, Data([0x5A, 0xA5, 1, 0x3E, 0x10, 1, 0, 2]))
        let target = try XCTUnwrap(BfgProfile(raw: 0x30))
        XCTAssertEqual(BfgProfileProtocol.writeRequest(target), Data([0x5A, 0xA5, 1, 0x3E, 0x10, 2, 0, 0x30]))

        // 计量模块可能只回 1 字节档位，也可能回 2 字节
        let shortReply = Data([0x5A, 0xA5, 1, 0x10, 0x3E, 4, 0, 0x30])
        XCTAssertTrue(BfgProfileProtocol.matchesRead(shortReply))
        XCTAssertEqual(try BfgProfileProtocol.decode(shortReply), target)

        let longReply = Data([0x5A, 0xA5, 2, 0x10, 0x3E, 4, 0, 0x30, 0x00])
        XCTAssertTrue(BfgProfileProtocol.matchesRead(longReply))

        let writeAck = Data([0x5A, 0xA5, 0, 0x10, 0x3E, 5, 0])
        XCTAssertTrue(BfgProfileProtocol.matchesWrite(writeAck))
        XCTAssertFalse(BfgProfileProtocol.matchesWrite(shortReply))
    }

    func testBatteryProfileRejectsUnsupportedVoltageCode() throws {
        let reply = Data([0x5A, 0xA5, 1, 0x10, 0x3E, 4, 0, 0x3F])
        XCTAssertThrowsError(try BfgProfileProtocol.decode(reply))
    }

    func testBatteryCapacityOptionsCoverAllVoltages() {
        for voltage in BfgProfile.voltages {
            let options = BfgProfile.options(voltage: voltage)
            XCTAssertFalse(options.isEmpty)
            XCTAssertEqual(Set(options.map(\.capacityMAh)).count, options.count, "同一电压下容量档不应重复")
            XCTAssertEqual(options, options.sorted { $0.capacityMAh < $1.capacityMAh })
        }
        XCTAssertEqual(BfgProfile.voltages, [72, 60, 48])
    }

    func testBatteryWriteGateUsesThirtyPercent() throws {
        XCTAssertEqual(FirmwareWriteBattery.cutoff, 30)
        XCTAssertThrowsError(try FirmwareWriteBattery.checkedPercentage(nil))
        XCTAssertThrowsError(try FirmwareWriteBattery.checkedPercentage(30))
        XCTAssertEqual(try FirmwareWriteBattery.checkedPercentage(31), 31)
        XCTAssertThrowsError(try FirmwareWriteBattery.checkedPercentage(120))
    }

    func testKeepAliveFrameIsAValidDiagnosticFrame() {
        // sendDiagnostic 的准入条件：>=7 字节、5A A5 开头、长度字节自洽、协议号为 0x3E
        let frame = BfgProfileProtocol.readRequest
        XCTAssertGreaterThanOrEqual(frame.count, 7)
        XCTAssertTrue(frame.starts(with: [0x5A, 0xA5]))
        XCTAssertEqual(Int(frame.u8(2)) + 7, frame.count)
        XCTAssertEqual(frame.u8(3), 0x3E)
    }

    func testFirmwareInventorySize() {
        let files = (try? FileManager.default.contentsOfDirectory(
            atPath: Bundle.main.bundlePath + "/Firmware"
        )) ?? []
        XCTAssertEqual(files.count, 51, "内置固件数量应为 51 份")
    }
}
