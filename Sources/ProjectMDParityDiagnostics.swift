import Foundation
import CryptoKit
import Metal

/// Debug-only support for the item-14 differential probe.  The production
/// renderer never calls this file unless PROJECTMD_PARITY_DIAGNOSTICS=1 is
/// present in the process environment.
struct ProjectMDParityDiagnosticVariant {
    let name: String
    let source: String
}

struct ProjectMDParityDiagnosticSupport {
    static let probeWidth = 64
    static let probeHeight = 64

    static func isEnabled() -> Bool {
        ProcessInfo.processInfo.environment["PROJECTMD_PARITY_DIAGNOSTICS"] == "1"
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256File(_ url: URL?) -> String {
        guard let url, let data = try? Data(contentsOf: url) else { return "unavailable" }
        return sha256(data)
    }

    static func outputDirectory() -> URL? {
        guard let documents = FileManager.default.urls(
            for: .documentDirectory, in: .userDomainMask
        ).first else { return nil }
        let directory = documents.appendingPathComponent("ProjectMD-Parity", isDirectory: true)
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true
            )
            return directory
        } catch {
            return nil
        }
    }

    static func writeText(_ text: String, to url: URL) {
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    static func writeJSON(_ object: Any, to url: URL) {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(
                withJSONObject: object, options: [.prettyPrinted, .sortedKeys]
              ) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func appendJSONLine(_ object: Any, to url: URL) {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object),
              let line = String(data: data, encoding: .utf8)?.appending("\n") else {
            return
        }
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: url.path),
           let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            try? handle.write(contentsOf: Data(line.utf8))
            handle.closeFile()
        } else {
            try? Data(line.utf8).write(to: url, options: .atomic)
        }
    }

    /// Return a copy of the generated fragment source with one named
    /// intermediate returned as a float value.  These are intentionally
    /// source-level probes: they preserve the translator's actual
    /// expression lowering and resource ABI rather than reimplementing the
    /// shader on the CPU.
    static func variants(for source: String) -> [ProjectMDParityDiagnosticVariant] {
        var variants = [ProjectMDParityDiagnosticVariant]()

        func addAfter(_ name: String, _ needle: String, _ expression: String) {
            guard let range = source.range(of: needle) else { return }
            let replacement = needle + "\n    return float4(" + expression + ", 1.0);"
            var mutated = source
            mutated.replaceSubrange(range, with: replacement)
            variants.append(ProjectMDParityDiagnosticVariant(name: name, source: mutated))
        }

        func addBefore(_ name: String, _ needle: String, _ statement: String) {
            guard let range = source.range(of: needle) else { return }
            let replacement = statement + "\n    " + needle
            var mutated = source
            mutated.replaceSubrange(range, with: replacement)
            variants.append(ProjectMDParityDiagnosticVariant(name: name, source: mutated))
        }

        addAfter("uv", "float2 uv = in.uv;", "float3(uv, 0.0)")
        addAfter("uv_orig", "float2 uv_orig = in.uvOrig;", "float3(uv_orig, 0.0)")
        addAfter("texsize", "float3 ret = float3(0.0);", "texsize.xyz")
        addAfter("hue_shader", "float3 hue_shader = in.color.rgb;", "hue_shader")
        addAfter("initial_ret", "float3 ret = float3(0.0);", "ret")
        addAfter("d", "float2 d = texsize.zw*8;", "float3(d, 0.0)")
        addAfter("dx", "float dx = ( projectmd_get_blur1(uv.yx+float2(1.0,0.0)*d.xy).y-projectmd_get_blur1(uv-float2(1.0,0.0)*d.xy).y );", "float3(dx, 0.0, 0.0)")
        addAfter("dy", "float dy = ( projectmd_get_blur1(uv.yx+float2(0.0,1.0)*d.xy).y-projectmd_get_blur1(uv-float2(0.0,1.0)*d.xy).y );", "float3(dy, 0.0, 0.0)")
        addAfter("uv_y", "float2 uv_y = uv+float2(dy,dx)*0.55;", "float3(uv_y, 0.0)")
        addAfter("uv_y2", "float2 uv_y2 = (uv_y*1.25)-.125;", "float3(uv_y2, 0.0)")
        addAfter("comp_20", "ret = mix(ret,1-ret,.7*projectmd_get_blur1(uv_y.xy)+.2*projectmd_get_pixel(uv.yx));", "ret")
        addAfter("comp_21", "ret = mix(ret, ret-.1*projectmd_get_blur3(uv_y.xy)+.1*projectmd_get_blur1(uv_y2.xy)+.42*projectmd_get_pixel(uv_y.xy), float3(.25));", "ret")
        addAfter("comp_23", "ret *= saturate(projectmd_length(ret-0.5)*5);", "ret")
        addAfter("luminance", "ret = lum(ret);", "ret")
        addAfter("plus_1_25", "ret += 1.25;", "ret")
        addAfter("pre_mask_quadratic", "ret *= ret*.45;", "ret")
        addBefore("blur3", "float3 mask =", "return float4(projectmd_get_blur3((uv).xy), 1.0);")
        addBefore("blur1", "float3 mask =", "return float4(projectmd_get_blur1((uv).xy), 1.0);")
        addBefore("blur2_at_uv_y", "float3 mask =", "return float4(projectmd_get_blur2(uv_y.xy), 1.0);")
        addAfter("mask", "float3 mask = projectmd_get_blur3((uv).xy)-projectmd_get_blur1((uv).xy)-.25*projectmd_get_blur2(uv_y.xy);", "mask")
        addBefore("hue_power", "ret *= mix(ret,1.3*ret*mask,projectmd_pow(hue_shader.zxy,ret));", "return float4(projectmd_pow(hue_shader.zxy, ret), 1.0);")
        addBefore("lerp_factor", "ret *= mix(ret,1.3*ret*mask,projectmd_pow(hue_shader.zxy,ret));", "float3 projectmd_debug_lerp_factor = projectmd_pow(hue_shader.zxy, ret);\n    return float4(projectmd_debug_lerp_factor, 1.0);")
        addAfter("post_comp_29", "ret *= mix(ret,1.3*ret*mask,projectmd_pow(hue_shader.zxy,ret));", "ret")

        let cellsLoop = "for(int i=0;i<5;i++)"
        let cellsContributionEnd = "       samples[i].y*(1/texsize.y))).xyz*0.2;"
        let cellsCoordinate = "ret.xy*0.1+float2(samples[i].x*(1/texsize.x), samples[i].y*(1/texsize.y))"
        for index in 0..<5 {
            let sample = "projectmd_sample_0(\(cellsCoordinate)).xyz"
            func addCellVariant(_ name: String, _ expression: String) {
                guard let loopRange = source.range(of: cellsLoop),
                      source.range(of: cellsContributionEnd) != nil else { return }
                var mutated = source
                mutated.replaceSubrange(
                    loopRange,
                    with: cellsLoop + " {\n      if (i == \(index)) { return float4(\(expression), 1.0); }"
                )
                // Find the contribution terminator again after the loop
                // opening replacement and close the diagnostic loop body.
                guard let mutatedEndRange = mutated.range(of: cellsContributionEnd) else { return }
                mutated.replaceSubrange(
                    mutatedEndRange,
                    with: cellsContributionEnd + "\n    }"
                )
                variants.append(ProjectMDParityDiagnosticVariant(name: name, source: mutated))
            }
            addCellVariant("cells_\(index)_uv_and_sample", sample)
            // The previous variant returns the sampled color.  Keep a
            // separate coordinate-only variant for each tap so a sampler
            // mismatch can be distinguished from a coordinate mismatch.
            addCellVariant("cells_\(index)_uv", cellsCoordinate)
            addCellVariant("cells_\(index)_weighted", "samples[i].w * \(sample) * 0.2")
        }
        addAfter("cells_accumulated", "ret = a_varaible;", "ret")
        addAfter("comp_40", "ret = (ret  - 4*(1 - ret)*ret + projectmd_get_blur3((uv).xy)*1);", "ret")
        return variants
    }

    static func floatImageStatistics(buffer: MTLBuffer, width: Int, height: Int) -> [String: Any] {
        let count = width * height * 4
        let values = buffer.contents().assumingMemoryBound(to: Float32.self)
        var channels = [[Float]](repeating: [], count: 4)
        for channel in 0..<4 {
            channels[channel].reserveCapacity(width * height)
        }
        for pixel in 0..<(width * height) {
            for channel in 0..<4 {
                channels[channel].append(values[pixel * 4 + channel])
            }
        }
        var result = [String: Any](minimumCapacity: 5)
        result["float_count"] = count
        for channel in 0..<4 {
            let samples = channels[channel]
            let finite = samples.filter { $0.isFinite }.sorted()
            let nanCount = samples.filter { $0.isNaN }.count
            let infinityCount = samples.filter { !$0.isNaN && !$0.isFinite }.count
            let finiteSum = finite.reduce(Float(0), +)
            func percentile(_ value: Double) -> Float {
                guard !finite.isEmpty else { return .nan }
                let index = min(
                    finite.count - 1,
                    max(0, Int((value * Double(finite.count - 1)).rounded()))
                )
                return finite[index]
            }
            let finiteMin = finite.first ?? .nan
            let finiteMax = finite.last ?? .nan
            let belowZero = samples.filter { $0.isFinite && $0 < 0 }.count
            let aboveOne = samples.filter { $0.isFinite && $0 > 1 }.count
            let center = ((height / 2) * width + (width / 2)) * 4 + channel
            let quarter = ((height / 4) * width + (width / 4)) * 4 + channel
            func jsonFloat(_ value: Float) -> Any {
                value.isFinite ? value : NSNull()
            }
            result["channel_\(channel)"] = [
                "min": jsonFloat(finiteMin),
                "max": jsonFloat(finiteMax),
                "mean": jsonFloat(finite.isEmpty ? Float.nan : finiteSum / Float(finite.count)),
                "p01": jsonFloat(percentile(0.01)),
                "p50": jsonFloat(percentile(0.50)),
                "p99": jsonFloat(percentile(0.99)),
                "below_zero_fraction": Float(belowZero) / Float(max(samples.count, 1)),
                "above_one_fraction": Float(aboveOne) / Float(max(samples.count, 1)),
                "nan_count": nanCount,
                "infinity_count": infinityCount,
                "center": jsonFloat(values[center]),
                "quarter": jsonFloat(values[quarter])
            ]
        }
        return result
    }

    static func byteImageHash(
        buffer: MTLBuffer,
        width: Int,
        height: Int,
        bytesPerRow: Int,
        bytesPerPixel: Int = 4
    ) -> String {
        let rowBytes = width * bytesPerPixel
        let source = buffer.contents().assumingMemoryBound(to: UInt8.self)
        var data = Data()
        data.reserveCapacity(rowBytes * height)
        for row in 0..<height {
            data.append(source.advanced(by: row * bytesPerRow), count: rowBytes)
        }
        return sha256(data)
    }

    static func byteImageStatistics(
        buffer: MTLBuffer,
        width: Int,
        height: Int,
        bytesPerRow: Int,
        bytesPerPixel: Int = 4
    ) -> [String: Any] {
        let source = buffer.contents().assumingMemoryBound(to: UInt8.self)
        var result = [String: Any](minimumCapacity: 5)
        for channel in 0..<min(bytesPerPixel, 4) {
            var samples = [Float]()
            samples.reserveCapacity(width * height)
            for row in 0..<height {
                let rowPointer = source.advanced(by: row * bytesPerRow)
                for column in 0..<width {
                    samples.append(Float(rowPointer[column * bytesPerPixel + channel]) / 255.0)
                }
            }
            let sorted = samples.sorted()
            func percentile(_ value: Double) -> Float {
                let index = min(
                    sorted.count - 1,
                    max(0, Int((value * Double(sorted.count - 1)).rounded()))
                )
                return sorted[index]
            }
            let center = ((height / 2) * bytesPerRow) + ((width / 2) * bytesPerPixel) + channel
            let quarter = ((height / 4) * bytesPerRow) + ((width / 4) * bytesPerPixel) + channel
            result["channel_\(channel)"] = [
                "min": sorted.first ?? 0,
                "max": sorted.last ?? 0,
                "mean": samples.reduce(Float(0), +) / Float(max(samples.count, 1)),
                "p01": percentile(0.01),
                "p50": percentile(0.50),
                "p99": percentile(0.99),
                "below_zero_fraction": 0,
                "above_one_fraction": 0,
                "nan_count": 0,
                "infinity_count": 0,
                "center": Float(source[center]) / 255.0,
                "quarter": Float(source[quarter]) / 255.0
            ]
        }
        return result
    }
}
