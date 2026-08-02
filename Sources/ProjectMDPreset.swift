import simd

/// Original, bundled renderer parameters. This is a Metal adaptation fixture,
/// not a third-party MilkDrop preset or a claim of projectM preset support.
struct ProjectMDPreset {
    let identifier: String
    let displayName: String
    let version: Int
    let zoom: Float
    let rotation: Float
    let decay: Float
    let warp: Float
    let ringFrequency: Float
    let ringSpeed: Float
    let orbitFrequency: Float
    let orbitSpeed: Float
    let tint: SIMD4<Float>

    static let concentricFeedback = ProjectMDPreset(
        identifier: "projectmd.concentric-feedback",
        displayName: "Concentric Feedback",
        version: 1,
        zoom: 1.0,
        rotation: 0.9,
        decay: 0.985,
        warp: 0.004,
        ringFrequency: 26.0,
        ringSpeed: 2.2,
        orbitFrequency: 3.0,
        orbitSpeed: 1.3,
        tint: SIMD4<Float>(0.03, 0.08, 0.18, 1.0)
    )

    func frameUniforms(time: Float, pulse: Float, aspect: Float) -> ProjectMDFrameUniforms {
        ProjectMDFrameUniforms(
            timing: SIMD4<Float>(time, pulse, aspect, zoom),
            motion: SIMD4<Float>(rotation, decay, warp, ringFrequency),
            pattern: SIMD4<Float>(ringSpeed, orbitFrequency, orbitSpeed, 0),
            tint: tint
        )
    }
}

struct ProjectMDFrameUniforms {
    var timing: SIMD4<Float>
    var motion: SIMD4<Float>
    var pattern: SIMD4<Float>
    var tint: SIMD4<Float>
}
