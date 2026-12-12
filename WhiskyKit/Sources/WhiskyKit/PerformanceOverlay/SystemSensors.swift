//
//  SystemSensors.swift
//  WhiskyKit
//
//  This file is part of Whisky.
//
//  Whisky is free software: you can redistribute it and/or modify it under the terms
//  of the GNU General Public License as published by the Free Software Foundation,
//  either version 3 of the License, or (at your option) any later version.
//
//  Whisky is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
//  without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
//  See the GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License along with Whisky.
//  If not, see https://www.gnu.org/licenses/.
//

import Darwin
import Foundation
import IOKit

/// One reading of the Mac's load, temperatures, fans and power for ``PerformanceOverlay``.
/// Values a Mac doesn't report stay `nil`.
struct PerformanceSample: Equatable {
    var cpuUsage: Double?
    var cpuTemperature: Double?
    var gpuUsage: Double?
    var gpuTemperature: Double?
    var gpuMemoryBytes: UInt64?
    var memoryUsedBytes: UInt64?
    var memoryTotalBytes: UInt64?
    var fanRPMs: [Double] = []
    var systemPowerWatts: Double?
    var thermalState: ProcessInfo.ThermalState = .nominal
}

/// Reads ``PerformanceSample``s without admin rights: CPU ticks from Mach,
/// GPU load from the IOAccelerator registry entry, memory from the VM
/// statistics, and temperatures, fans and power from the SMC, the same
/// sources Activity Monitor and menu bar monitors use.
final class SystemSensors {
    private let smc = SMC()
    private var previousTicks: [CPUTicks]?
    private var keys = SMCKeys()

    init() {
        if let smc {
            keys = SMCKeys.select(from: smc.allKeys())
        }
    }

    func sample() -> PerformanceSample {
        var sample = PerformanceSample()
        let ticks = Self.cpuTicks()
        if let previousTicks, let ticks {
            sample.cpuUsage = CPUTicks.usage(from: previousTicks, to: ticks)
        }
        previousTicks = ticks

        let gpu = Self.gpuStatistics()
        sample.gpuUsage = gpu.usage
        sample.gpuMemoryBytes = gpu.memory
        sample.memoryUsedBytes = Self.memoryUsed()
        sample.memoryTotalBytes = ProcessInfo.processInfo.physicalMemory
        sample.thermalState = ProcessInfo.processInfo.thermalState

        if let smc {
            sample.cpuTemperature = Self.temperature(keys.cpuTemperatures.compactMap { smc.readFloat($0) })
            sample.gpuTemperature = Self.temperature(keys.gpuTemperatures.compactMap { smc.readFloat($0) })
            sample.fanRPMs = keys.fans.compactMap { smc.readFloat($0) }.map(Double.init)
            sample.systemPowerWatts = keys.systemPower.flatMap { smc.readFloat($0) }.map(Double.init)
        }
        return sample
    }

    /// Average of the plausible sensor readings; unused sensors report 0 or junk.
    static func temperature(_ readings: [Float]) -> Double? {
        let valid = readings.filter { $0 > 5 && $0 < 130 }
        guard !valid.isEmpty else { return nil }
        return Double(valid.reduce(0, +)) / Double(valid.count)
    }

    // MARK: - CPU

    struct CPUTicks: Equatable {
        var busy: UInt64
        var total: UInt64

        /// Share of ticks spent busy across all cores between two readings, 0–1.
        static func usage(from old: [CPUTicks], to new: [CPUTicks]) -> Double? {
            guard old.count == new.count, !new.isEmpty else { return nil }
            var busy: UInt64 = 0
            var total: UInt64 = 0
            for (before, after) in zip(old, new) where after.total >= before.total && after.busy >= before.busy {
                busy += after.busy - before.busy
                total += after.total - before.total
            }
            guard total > 0 else { return nil }
            return Double(busy) / Double(total)
        }
    }

    static func cpuTicks() -> [CPUTicks]? {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount)
            == KERN_SUCCESS, let info
        else { return nil }
        defer {
            vm_deallocate(
                mach_task_self_, vm_address_t(bitPattern: info),
                vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)
            )
        }
        return (0 ..< Int(count)).map { cpu in
            let base = cpu * Int(CPU_STATE_MAX)
            let user = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            let system = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            let nice = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
            let idle = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            return CPUTicks(busy: user + system + nice, total: user + system + nice + idle)
        }
    }

    // MARK: - GPU and memory

    static func gpuStatistics() -> (usage: Double?, memory: UInt64?) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator)
            == KERN_SUCCESS
        else { return (nil, nil) }
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard let statistics = IORegistryEntryCreateCFProperty(
                entry, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0
            )?.takeRetainedValue() as? [String: Any],
                let utilization = statistics["Device Utilization %"] as? NSNumber
            else { continue }
            let memory = (statistics["In use system memory"] as? NSNumber)?.uint64Value
            return (utilization.doubleValue / 100, memory)
        }
        return (nil, nil)
    }

    /// Memory in use the way Activity Monitor counts it: app memory, wired and compressed.
    static func memoryUsed() -> UInt64? {
        var statistics = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &statistics) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let pages = UInt64(statistics.internal_page_count) - UInt64(statistics.purgeable_count)
            + UInt64(statistics.wire_count) + UInt64(statistics.compressor_page_count)
        return pages * UInt64(getpagesize())
    }
}

// MARK: - SMC

/// The SMC keys the overlay reads, picked once from the keys this Mac has.
/// Key names differ between chips, so they are matched by prefix: `Tp`/`Te`
/// are CPU core temperatures and `Tg` GPU temperatures on Apple silicon,
/// `F<n>Ac` the current speed of fan n, and `PSTR` the whole system's power draw.
struct SMCKeys: Equatable {
    var cpuTemperatures: [String] = []
    var gpuTemperatures: [String] = []
    var fans: [String] = []
    var systemPower: String?

    static func select(from keys: [String]) -> SMCKeys {
        var selected = SMCKeys()
        for key in keys {
            if key.hasPrefix("Tp") || key.hasPrefix("Te") {
                selected.cpuTemperatures.append(key)
            } else if key.hasPrefix("Tg") {
                selected.gpuTemperatures.append(key)
            } else if key.count == 4, key.hasPrefix("F"), key.hasSuffix("Ac"),
                      key.dropFirst().first?.isNumber == true {
                selected.fans.append(key)
            } else if key == "PSTR" {
                selected.systemPower = key
            }
        }
        selected.fans.sort()
        return selected
    }
}

/// Minimal read-only client for the AppleSMC user client, as used by
/// menu bar monitors. Needs no entitlement or admin rights.
struct SMCVersion {
    var major: UInt8 = 0, minor: UInt8 = 0, build: UInt8 = 0, reserved: UInt8 = 0
    var release: UInt16 = 0
}

struct SMCPowerLimits {
    var version: UInt16 = 0, length: UInt16 = 0
    var cpu: UInt32 = 0, gpu: UInt32 = 0, memory: UInt32 = 0
}

struct SMCKeyInfo {
    var dataSize: UInt32 = 0
    var dataType: UInt32 = 0
    var attributes: UInt8 = 0
}

/// The 32-byte value buffer.
struct SMCBytes {
    var first: UInt64 = 0, second: UInt64 = 0, third: UInt64 = 0, fourth: UInt64 = 0
}

/// `SMCParamStruct` from AppleSMC, 80 bytes. Swift packs a nested struct by its
/// size rather than its stride, so `padding` stands in for C's tail padding
/// after the key info and the remaining fields land on C's offsets.
struct SMCParameters {
    var key: UInt32 = 0
    var version = SMCVersion()
    var powerLimits = SMCPowerLimits()
    var keyInfo = SMCKeyInfo()
    var padding: UInt16 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var command: UInt8 = 0
    var index: UInt32 = 0
    var bytes = SMCBytes()
}

final class SMC {
    private typealias Parameters = SMCParameters

    private enum Command: UInt8 {
        case readBytes = 5
        case readIndex = 8
        case readKeyInfo = 9
    }

    private static let handleYPCEvent: UInt32 = 2
    private let connection: io_connect_t
    private var keyInfoCache: [UInt32: SMCKeyInfo] = [:]

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
        self.connection = connection
    }

    deinit {
        IOServiceClose(connection)
    }

    func allKeys() -> [String] {
        guard let count = readBytes("#KEY"), count.bytes.count == 4 else { return [] }
        let total = count.bytes.reduce(0) { $0 << 8 | Int($1) }
        return (0 ..< total).compactMap { index in
            var input = Parameters()
            input.command = Command.readIndex.rawValue
            input.index = UInt32(index)
            return call(&input).map { Self.name($0.key) }
        }
    }

    /// The key's value as a number, for the `flt ` and `ui8 ` types the overlay reads.
    func readFloat(_ key: String) -> Float? {
        guard let value = readBytes(key) else { return nil }
        switch value.type {
        case "flt " where value.bytes.count == 4:
            return value.bytes.withUnsafeBytes { $0.loadUnaligned(as: Float.self) }
        case "ui8 " where value.bytes.count == 1:
            return Float(value.bytes[0])
        default:
            return nil
        }
    }

    private func readBytes(_ key: String) -> (type: String, bytes: [UInt8])? {
        let code = Self.code(key)
        var input = Parameters()
        input.key = code
        let info: SMCKeyInfo
        if let cached = keyInfoCache[code] {
            info = cached
        } else {
            input.command = Command.readKeyInfo.rawValue
            guard let output = call(&input) else { return nil }
            info = output.keyInfo
            keyInfoCache[code] = info
        }
        input.keyInfo.dataSize = info.dataSize
        input.command = Command.readBytes.rawValue
        guard let output = call(&input) else { return nil }
        let bytes = withUnsafeBytes(of: output.bytes) { Array($0.prefix(min(Int(info.dataSize), 32))) }
        return (Self.name(info.dataType), bytes)
    }

    private func call(_ input: inout Parameters) -> Parameters? {
        var output = Parameters()
        var size = MemoryLayout<Parameters>.stride
        let result = IOConnectCallStructMethod(
            connection, Self.handleYPCEvent, &input, MemoryLayout<Parameters>.stride, &output, &size
        )
        return result == kIOReturnSuccess && output.result == 0 ? output : nil
    }

    static func code(_ name: String) -> UInt32 {
        name.utf8.prefix(4).reduce(0) { $0 << 8 | UInt32($1) }
    }

    static func name(_ code: UInt32) -> String {
        String(bytes: [24, 16, 8, 0].map { UInt8((code >> $0) & 0xFF) }, encoding: .ascii) ?? "????"
    }
}
