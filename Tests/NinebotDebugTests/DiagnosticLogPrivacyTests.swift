import XCTest
@testable import NinebotDebug

final class DiagnosticLogPrivacyTests: XCTestCase {
    func testSerialIsMasked() {
        let text = DiagnosticLogPrivacy.redact("[ID] SN=0PDBI2446J5329 savedKey=true 认证参数长度 16")
        XCTAssertFalse(text.contains("0PDBI2446J5329"))
        XCTAssertTrue(text.contains("****"))
    }

    func testSessionKeyIsMasked() {
        let text = DiagnosticLogPrivacy.redact("sessionKey=FE801CB2D1EF41A6A41731F5A06824F0 SHA-256 ok")
        XCTAssertFalse(text.contains("FE801CB2D1EF41A6A41731F5A06824F0"))
        XCTAssertTrue(text.contains("SHA-256 ok"), "已知字段之后的校验信息应保留")
    }

    func testFrameHeaderOnlyIsKept() {
        let tx = DiagnosticLogPrivacy.redact("TX 5A A5 06 01 3E 02 10 33 44 55")
        XCTAssertTrue(tx.hasPrefix("TX 5A A5 06"))
        XCTAssertFalse(tx.contains("44 55"))
        let tft = DiagnosticLogPrivacy.redact("RX 5A A5 06 23 3E 04 E3 11 22")
        XCTAssertTrue(tft.hasPrefix("RX 5A A5 06"))
        XCTAssertFalse(tft.contains("11 22"))
    }

    func testBroadcastNameIsDropped() {
        let text = DiagnosticLogPrivacy.redact("[BLE] 直连 Ninebot-ABC123 (7F3A)")
        XCTAssertEqual(text, "[BLE] 直连 ****")
    }

    func testOrdinaryLineIsUntouched() {
        let text = "===== 传输及校验完成，已发送重启请求 ====="
        XCTAssertEqual(DiagnosticLogPrivacy.redact(text), text)
    }
}
