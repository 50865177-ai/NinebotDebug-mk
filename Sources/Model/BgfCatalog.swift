import Foundation

/// BGF 容量档 / 电压档编码，移植自网页版 ninebotdebug.netlify.app。
/// 档位字节：高半字节 = 容量档，低半字节 = 电压档。
enum BgfCatalog {
    /// 容量档表（下标 = 容量档，值 = mAh）
    static let capacityTable = [
        20_000, 10_500, 18_000, 36_000, 10_500, 26_000, 14_000, 38_000,
        13_000, 22_000, 39_000, 45_000, 46_000, 55_000, 52_000, 18_000,
    ]

    /// 电压档（下标 = 电压档，值 = V）
    static let voltageTable = [72, 60, 48]

    struct Option: Identifiable, Equatable {
        var id: Int { capacityIndex }
        var capacityIndex: Int
        var profile: Int
        var mah: Int
        var voltage: Int
        var label: String { "\(mah / 1000) Ah · \(voltage)V" }
    }

    /// 拼成档位字节：高半字节 = 容量档，低半字节 = 电压档。
    static func profile(capacityIndex: Int, voltageIndex: Int) -> Int {
        ((capacityIndex & 15) << 4) | (voltageIndex & 15)
    }

    /// 档位字节对应的容量（mAh）。特殊：容量档 5 + 电压档 2 = 24500。
    static func capacityMah(_ profile: Int) -> Int {
        let voltageIndex = profile & 15
        let capacityIndex = (profile >> 4) & 15
        if voltageIndex > 2 { return -1 }
        if capacityIndex == 5 && voltageIndex == 2 { return 24_500 }
        guard capacityIndex < capacityTable.count else { return -1 }
        return capacityTable[capacityIndex]
    }

    /// 档位字节对应的电压（V）。
    static func voltage(_ profile: Int) -> Int {
        let voltageIndex = profile & 15
        return voltageIndex < voltageTable.count ? voltageTable[voltageIndex] : -1
    }

    /// 固定电压下的全部容量选项。
    static func options(voltageIndex: Int) -> [Option] {
        capacityTable.indices.map { n in
            let p = profile(capacityIndex: n, voltageIndex: voltageIndex)
            return Option(capacityIndex: n, profile: p,
                          mah: capacityMah(p), voltage: voltageTable[voltageIndex])
        }
    }
}
