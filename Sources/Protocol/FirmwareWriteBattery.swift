import Foundation

/// 车辆电量读取（DIS 寄存器 0xB5，首字节为百分比）。只用于电池档位写入前的核对。
enum FirmwareWriteBattery {
    static let cutoff = 30
    static let register = 0xB5

    enum CheckError: LocalizedError, Equatable {
        case tooLow(Int)
        case unavailable

        var title: String {
            switch self {
            case .tooLow: return "车辆电量不足"
            case .unavailable: return "无法确认车辆电量"
            }
        }

        var errorDescription: String? {
            switch self {
            case .tooLow(let percent):
                return "当前车辆电量为 \(percent)%。请充电至高于 \(FirmwareWriteBattery.cutoff)% 后再设置电池档位。"
            case .unavailable:
                return "未能读取有效的车辆电量，已阻止设置电池档位。请保持车辆蓝牙连接并重新认证后重试。"
            }
        }
    }

    static func checkedPercentage(_ percent: Int?) throws -> Int {
        guard let percent, (0...100).contains(percent) else { throw CheckError.unavailable }
        guard percent > cutoff else { throw CheckError.tooLow(percent) }
        return percent
    }
}
