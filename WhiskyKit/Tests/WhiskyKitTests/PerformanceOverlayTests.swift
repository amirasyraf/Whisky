//
//  PerformanceOverlayTests.swift
//  WhiskyKitTests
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

import Foundation
import Testing
@testable import WhiskyKit

@Suite("Performance overlay")
struct PerformanceOverlayTests {
    @Test("CPU usage is busy ticks over all ticks across cores")
    func cpuUsage() {
        let before = [
            SystemSensors.CPUTicks(busy: 100, total: 1000),
            SystemSensors.CPUTicks(busy: 0, total: 1000)
        ]
        let after = [
            SystemSensors.CPUTicks(busy: 200, total: 1100),
            SystemSensors.CPUTicks(busy: 50, total: 1100)
        ]
        #expect(SystemSensors.CPUTicks.usage(from: before, to: after) == 0.75)
        #expect(SystemSensors.CPUTicks.usage(from: before, to: before) == nil)
        #expect(SystemSensors.CPUTicks.usage(from: before, to: Array(after.prefix(1))) == nil)
    }

    @Test("Temperatures average plausible readings only")
    func temperature() {
        #expect(SystemSensors.temperature([70, 80, 0, -1, 200]) == 75)
        #expect(SystemSensors.temperature([0, 0]) == nil)
        #expect(SystemSensors.temperature([]) == nil)
    }

    @Test("SMC keys are picked by prefix")
    func smcKeys() {
        let keys = SMCKeys.select(from: [
            "Tp01", "Te00", "Tg05", "TB0T", "F1Ac", "F0Ac", "F0Mx", "FNum", "PSTR", "PDTR"
        ])
        #expect(keys.cpuTemperatures == ["Tp01", "Te00"])
        #expect(keys.gpuTemperatures == ["Tg05"])
        #expect(keys.fans == ["F0Ac", "F1Ac"])
        #expect(keys.systemPower == "PSTR")
    }

    @Test("SMC key names round-trip through their four-character codes")
    func smcCodes() {
        #expect(SMC.code("#KEY") == 0x234B_4559)
        #expect(SMC.name(SMC.code("F0Ac")) == "F0Ac")
    }

    @Test("The SMC parameter struct matches AppleSMC's 80-byte layout")
    func smcLayout() {
        #expect(MemoryLayout<SMCParameters>.stride == 80)
        #expect(MemoryLayout<SMCParameters>.offset(of: \.keyInfo) == 28)
        #expect(MemoryLayout<SMCParameters>.offset(of: \.result) == 40)
        #expect(MemoryLayout<SMCParameters>.offset(of: \.command) == 42)
        #expect(MemoryLayout<SMCParameters>.offset(of: \.index) == 44)
        #expect(MemoryLayout<SMCParameters>.offset(of: \.bytes) == 48)
    }

    @Test("Overlay text shows what the Mac reports and skips the rest")
    func lines() {
        var sample = PerformanceSample()
        sample.cpuUsage = 0.453
        sample.cpuTemperature = 81.4
        sample.gpuUsage = 0.99
        sample.gpuTemperature = 85.6
        sample.gpuMemoryBytes = 5_687_263_232
        sample.memoryUsedBytes = 22_548_578_304
        sample.memoryTotalBytes = 34_359_738_368
        sample.fanRPMs = [2095.7, 2253.1]
        sample.systemPowerWatts = 53.1
        sample.thermalState = .serious
        #expect(PerformanceOverlay.lines(for: sample) == [
            "CPU    45%  81°C",
            "GPU    99%  86°C  5.3 GB",
            "RAM   21.0 GB / 32.0 GB",
            "FAN   2096 / 2253 rpm",
            "PWR   53 W  thermal: THROTTLING"
        ])

        #expect(PerformanceOverlay.lines(for: PerformanceSample()) == [
            "CPU     –%",
            "GPU     –%"
        ])
    }

    @Test("The setting defaults to off and survives a round trip")
    func setting() throws {
        let legacy = try PropertyListEncoder().encode(["gameMode": true])
        let decoded = try PropertyListDecoder().decode(BottlePerformanceConfig.self, from: legacy)
        #expect(decoded.performanceOverlay == false)

        var config = BottlePerformanceConfig()
        config.performanceOverlay = true
        let roundTrip = try PropertyListDecoder().decode(
            BottlePerformanceConfig.self, from: PropertyListEncoder().encode(config)
        )
        #expect(roundTrip.performanceOverlay)
    }
}
