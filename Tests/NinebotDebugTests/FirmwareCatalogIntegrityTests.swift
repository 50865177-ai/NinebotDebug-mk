import XCTest
@testable import NinebotDebug

/// 内置固件完整性：清单里的每一份都要能在 App 包里找到，
/// 大小、明文 SHA-256 与重新加密后的 SHA-256 必须和清单完全一致。
final class FirmwareCatalogIntegrityTests: XCTestCase {
    private var allAssets: [FirmwareAsset] {
        var seen = Set<String>()
        var result: [FirmwareAsset] = []
        for profile in FirmwareProfile.allCases {
            for asset in FirmwareCatalog.assets(for: profile) where seen.insert(asset.fileName).inserted {
                result.append(asset)
            }
        }
        return result
    }

    func testEveryBundledAssetMatchesManifest() throws {
        XCTAssertGreaterThan(allAssets.count, 40, "内置固件数量异常")
        for asset in allAssets {
            XCTAssertNoThrow(try FirmwareCatalog.validate(asset), "校验失败：\(asset.fileName)")
        }
    }

    func testFirmwareWritePayloadRoundTrips() throws {
        for asset in allAssets {
            let payload = try FirmwareCatalog.load(asset)
            XCTAssertEqual(payload.count, asset.size, "\(asset.fileName) 写入长度不符")
        }
    }

    func testProfileFirmwareCounts() {
        let nz = FirmwareCatalog.assets(for: .nzmix).map(\.fileName)
        XCTAssertEqual(nz, [
            "NZMIX_DIS_v314_stock.bin",
            "NZMIX_DIS_v314_displayv4.bin",
            "NZMIX_DIS_v314_lamp_breath.bin",
            "NZMIX_DIS_v314_lamp_triple_voltage.bin",
        ])
        let f90 = FirmwareCatalog.assets(for: .f90m).map(\.fileName)
        XCTAssertEqual(f90, [
            "F90M_DIS_v2_5_11_stock.bin",
            "F90M_DIS_v2_5_11_speed.bin",
            "F90M_DIS_v2_5_11_triple_nitro.bin",
            "F90M_DIS_v2_5_11_triple_boost.bin",
        ])
    }

    func testRemovedSwitchPackagesAreGone() {
        let names = Set(allAssets.map(\.fileName))
        XCTAssertFalse(names.contains("NZMIX_DIS_v314_lamp_breath_boost_voltage.bin"))
        XCTAssertFalse(names.contains("F90M_DIS_v2_5_11_lamp_breath_boost_voltage.bin"))
    }

    func testNewPackageLabelsHaveNoUntestedTag() {
        for asset in FirmwareCatalog.assets(for: .nzmix) + FirmwareCatalog.assets(for: .f90m) {
            XCTAssertFalse(asset.label.contains("未实车验证"), "\(asset.fileName) 不应再带未实车验证标注")
        }
    }

    func testSerialPrefixesMapToManualProfiles() {
        XCTAssertEqual(VehicleModelCatalog.firmwareProfiles(for: "0PDBI2446J5329"), [.nzmix])
        XCTAssertEqual(VehicleModelCatalog.firmwareProfiles(for: "N9DFD2331J0242"), [.f90m])
        XCTAssertEqual(VehicleModelCatalog.firmwareProfiles(for: "0KDAF2451J0248"), [.f2z110])
        XCTAssertEqual(VehicleModelCatalog.displayName("0PDBI2446J5329"), "Nz MIX")
        XCTAssertEqual(VehicleModelCatalog.displayName("N9DFD2331J0242"), "F90/老款FZ")
        XCTAssertEqual(VehicleModelCatalog.displayName("0KDAF2451J0248"), "F2z 110")
    }
}
