import Foundation

/// 蓝牙设备、认证序列号和本次连接必须同时匹配。
struct VehicleSession: Hashable {
    let deviceID: UUID
    let serial: String
    let generation: UUID
}
