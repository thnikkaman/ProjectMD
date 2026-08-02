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

    init(
        identifier: String,
        displayName: String,
        version: Int,
        zoom: Float,
        rotation: Float,
        decay: Float,
        warp: Float,
        ringFrequency: Float,
        ringSpeed: Float,
        orbitFrequency: Float,
        orbitSpeed: Float,
        tint: SIMD4<Float>
    ) {
        self.identifier = identifier
        self.displayName = displayName
        self.version = version
        self.zoom = zoom
        self.rotation = rotation
        self.decay = decay
        self.warp = warp
        self.ringFrequency = ringFrequency
        self.ringSpeed = ringSpeed
        self.orbitFrequency = orbitFrequency
        self.orbitSpeed = orbitSpeed
        self.tint = tint
    }

    init(values: [String: String], fallback: ProjectMDPreset) {
        func firstValue(_ keys: [String]) -> String? {
            keys.lazy.compactMap { values[$0] }.first
        }
        func number(_ key: String, _ defaultValue: Float) -> Float {
            values[key].flatMap(Float.init) ?? defaultValue
        }
        func aliasedNumber(_ defaultValue: Float, _ keys: String...) -> Float {
            firstValue(keys).flatMap(Float.init) ?? defaultValue
        }
        identifier = values["identifier"] ?? fallback.identifier
        displayName = values["display_name"] ?? fallback.displayName
        version = values["version"].flatMap(Int.init) ?? fallback.version
        zoom = aliasedNumber(fallback.zoom, "zoom")
        rotation = aliasedNumber(fallback.rotation, "rotation", "rot")
        decay = aliasedNumber(fallback.decay, "decay", "fDecay", "fdecay")
        warp = aliasedNumber(fallback.warp, "warp")
        ringFrequency = number("ring_frequency", fallback.ringFrequency)
        ringSpeed = number("ring_speed", fallback.ringSpeed)
        orbitFrequency = number("orbit_frequency", fallback.orbitFrequency)
        orbitSpeed = number("orbit_speed", fallback.orbitSpeed)
        tint = SIMD4<Float>(
            aliasedNumber(fallback.tint.x, "tint_r", "wave_r"),
            aliasedNumber(fallback.tint.y, "tint_g", "wave_g"),
            aliasedNumber(fallback.tint.z, "tint_b", "wave_b"),
            fallback.tint.w
        )
    }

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

    static let auroraPulse = ProjectMDPreset(
        identifier: "projectmd.aurora-pulse",
        displayName: "Aurora Pulse",
        version: 1,
        zoom: 1.04,
        rotation: -0.65,
        decay: 0.972,
        warp: 0.009,
        ringFrequency: 18.0,
        ringSpeed: -1.7,
        orbitFrequency: 5.0,
        orbitSpeed: 2.4,
        tint: SIMD4<Float>(0.02, 0.16, 0.13, 1.0)
    )

    static let emberSpiral = ProjectMDPreset(
        identifier: "projectmd.ember-spiral",
        displayName: "Ember Spiral",
        version: 1,
        zoom: 0.98,
        rotation: 1.35,
        decay: 0.978,
        warp: 0.012,
        ringFrequency: 34.0,
        ringSpeed: 1.15,
        orbitFrequency: 2.0,
        orbitSpeed: -1.9,
        tint: SIMD4<Float>(0.20, 0.045, 0.012, 1.0)
    )

    func frameUniforms(time: Float, pulse: Float, aspect: Float) -> ProjectMDFrameUniforms {
        ProjectMDFrameUniforms(
            timing: SIMD4<Float>(time, pulse, aspect, zoom),
            motion: SIMD4<Float>(rotation, decay, warp, ringFrequency),
            pattern: SIMD4<Float>(ringSpeed, orbitFrequency, orbitSpeed, 0),
            tint: tint
        )
    }

    /// The first translated MilkDrop expression subset. These fields mirror
    /// the small set of per-frame values the Metal stage actually evaluates:
    /// time/audio, motion, center/translation, and wave color.
    func milkdropUniforms(
        time: Float,
        bass: Float,
        mid: Float,
        treble: Float,
        transition: Float
    ) -> ProjectMDMilkdropFrameUniforms {
        return ProjectMDMilkdropFrameUniforms(
            timeAudio: SIMD4<Float>(time, min(max(bass, 0), 1), min(max(mid, 0), 1), min(max(treble, 0), 1)),
            motion: SIMD4<Float>(zoom, rotation, decay, warp),
            center: SIMD4<Float>(0.5, 0.5, 0, 0),
            color: SIMD4<Float>(tint.x, tint.y, tint.z, 0.24),
            stages: SIMD4<Float>(min(max(transition, 0), 1), 1, 0, 0)
        )
    }
}

struct ProjectMDFrameUniforms {
    var timing: SIMD4<Float>
    var motion: SIMD4<Float>
    var pattern: SIMD4<Float>
    var tint: SIMD4<Float>
}

struct ProjectMDMilkdropFrameUniforms {
    var timeAudio: SIMD4<Float>
    var motion: SIMD4<Float>
    var center: SIMD4<Float>
    var color: SIMD4<Float>
    var stages: SIMD4<Float>
}
