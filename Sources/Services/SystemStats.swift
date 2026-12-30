import Foundation
import IOKit.ps

@MainActor @Observable final class SystemStats {
    static let shared = SystemStats()
    struct Reading: Equatable { var cpu: Int, memory: Int, used: Double, total: Double, disk: Disk?, battery: Battery?, uptime: TimeInterval }
    struct Disk: Equatable { var free: Double, total: Double }
    struct Battery: Equatable { var percent: Int, plugged: Bool }
    private(set) var now: Reading?
    @ObservationIgnored private var last: (busy: UInt64, all: UInt64)?
    @ObservationIgnored private var slowAt = Date.distantPast
    @ObservationIgnored private var disk: Disk?
    @ObservationIgnored private var battery: Battery?
    private let host = mach_host_self()

    #if DEBUG
    private var sampling = false
    func sample() { sampling = true; now = Reading(cpu: 23, memory: 61, used: 9.8 * 1_073_741_824, total: 16 * 1_073_741_824, disk: Disk(free: 212e9, total: 494e9), battery: Battery(percent: 64, plugged: false), uptime: 277_200) }
    #endif
    func read(force: Bool = false) {
        #if DEBUG
        if sampling { return }
        #endif
        guard force || now == nil else { return }
        if Date.now.timeIntervalSince(slowAt) > 30 { slowAt = .now; disk = Self.readDisk(); battery = Self.readBattery() }
        let total = Double(ProcessInfo.processInfo.physicalMemory), used = min(total, memory())
        // Whole minutes, so an idle Mac does not redraw for the uptime.
        var boot = timeval(), size = MemoryLayout<timeval>.size; sysctlbyname("kern.boottime", &boot, &size, nil, 0)
        let up = ((Date.now.timeIntervalSince1970 - Double(boot.tv_sec)) / 60).rounded(.down) * 60
        let r = Reading(cpu: cpu(), memory: Int((100 * used / total).rounded()), used: (used / 1e8).rounded() * 1e8, total: total, disk: disk, battery: battery, uptime: up)
        if r != now { now = r }
    }
    private func cpu() -> Int {
        var count: natural_t = 0, info: processor_info_array_t?, n: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &n) == KERN_SUCCESS, let info else { return 0 }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(n) * vm_size_t(MemoryLayout<integer_t>.stride)) }
        var busy: UInt64 = 0, all: UInt64 = 0
        for c in 0..<Int(count) { for s in 0..<Int(CPU_STATE_MAX) { let v = UInt64(UInt32(bitPattern: info[c * Int(CPU_STATE_MAX) + s])); all += v; if s != Int(CPU_STATE_IDLE) { busy += v } } }
        defer { last = (busy, all) }
        guard let last, all > last.all, busy >= last.busy else { return 0 }
        return Int((100 * Double(busy - last.busy) / Double(all - last.all)).rounded())
    }
    /// Active, wired and compressed pages.
    private func memory() -> Double {
        var s = vm_statistics64(), n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let ok = withUnsafeMutablePointer(to: &s) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(host, HOST_VM_INFO64, $0, &n) } }
        return ok == KERN_SUCCESS ? Double(UInt64(s.active_count) + UInt64(s.wire_count) + UInt64(s.compressor_page_count)) * Double(vm_kernel_page_size) : 0
    }
    private static func readDisk() -> Disk? {
        guard let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]), let f = v.volumeAvailableCapacityForImportantUsage, let t = v.volumeTotalCapacity else { return nil }
        return Disk(free: Double(f), total: Double(t))
    }
    private static func readBattery() -> Battery? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for s in list {
            guard let d = IOPSGetPowerSourceDescription(blob, s)?.takeUnretainedValue() as? [String: Any], d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType, let c = d[kIOPSCurrentCapacityKey] as? Int, let m = d[kIOPSMaxCapacityKey] as? Int, m > 0 else { continue }
            return Battery(percent: 100 * c / m, plugged: d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }
}
