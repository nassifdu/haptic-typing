import Foundation

public protocol HapticOutput: AnyObject {
    func open() -> Bool
    /// Returns false when the pulse didn't reach a trackpad.
    func play(_ pulse: Pulse, strength: Double) -> Bool
    func reset()
}

/// The trackpad's haptic motor, through the private MultitouchSupport framework. Apple's public API only has
/// three fixed taps. Not thread-safe: `Engine` only touches it from its own queue.
public final class Motor: HapticOutput {
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias GetID = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias IsBuiltIn = @convention(c) (UnsafeMutableRawPointer) -> Bool
    private typealias ActuatorCreate = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
    private typealias ActuatorCall = @convention(c) (CFTypeRef) -> Int32
    private typealias ActuationCreate = @convention(c) (CFDictionary, Int32) -> Unmanaged<CFTypeRef>?
    /// actuation, actuator, flags, strength multiplier, length multiplier (0 leaves lengths as written).
    private typealias Actuate = @convention(c) (CFTypeRef, CFTypeRef, UInt32, Float, Float) -> Int32

    private struct API {
        let list: CreateList, id: GetID, builtIn: IsBuiltIn, create: ActuatorCreate
        let open: ActuatorCall, close: ActuatorCall, actuation: ActuationCreate, actuate: Actuate

        init?() {
            guard let lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW) else { return nil }
            func sym<T>(_ name: String, _: T.Type) -> T? { dlsym(lib, name).map { unsafeBitCast($0, to: T.self) } }
            guard let list = sym("MTDeviceCreateList", CreateList.self),
                  let id = sym("MTDeviceGetDeviceID", GetID.self),
                  let builtIn = sym("MTDeviceIsBuiltIn", IsBuiltIn.self),
                  let create = sym("MTActuatorCreateFromDeviceID", ActuatorCreate.self),
                  let open = sym("MTActuatorOpen", ActuatorCall.self),
                  let close = sym("MTActuatorClose", ActuatorCall.self),
                  let actuation = sym("MTActuationCreateFromDictionary", ActuationCreate.self),
                  let actuate = sym("MTActuationActuate", Actuate.self) else { return nil }
            (self.list, self.id, self.builtIn, self.create) = (list, id, builtIn, create)
            (self.open, self.close, self.actuation, self.actuate) = (open, close, actuation, actuate)
        }
    }

    private let api = API()
    private var actuator: CFTypeRef?
    private var compiled: [Pulse: CFTypeRef] = [:]
    private var retryAfter: TimeInterval = 0

    public init() {}
    deinit { reset() }

    public func reset() {
        if let actuator, let api { _ = api.close(actuator) }
        actuator = nil
        retryAfter = 0
    }

    /// Opens the built-in trackpad, or an external one if there's no built-in.
    public func open() -> Bool {
        if actuator != nil { return true }
        let now = ProcessInfo.processInfo.systemUptime
        guard let api, now >= retryAfter else { return false }
        if let list = api.list()?.takeRetainedValue() {
            var found: [(id: UInt64, builtIn: Bool)] = []
            for i in 0..<CFArrayGetCount(list) {
                guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
                let device = UnsafeMutableRawPointer(mutating: raw)
                var id: UInt64 = 0
                if api.id(device, &id) == 0 { found.append((id, api.builtIn(device))) }
            }
            for device in found.sorted(by: { $0.builtIn && !$1.builtIn }) {
                if let candidate = api.create(device.id)?.takeRetainedValue(), api.open(candidate) == 0 {
                    actuator = candidate
                    return true
                }
            }
        }
        retryAfter = now + 2
        return false
    }

    public func play(_ pulse: Pulse, strength: Double) -> Bool {
        guard strength > 0 else { return true }
        if attempt(pulse, strength) { return true }
        // The connection goes stale after sleep or when a trackpad is swapped: reopen once.
        guard actuator != nil else { return false }
        reset()
        return attempt(pulse, strength)
    }

    private func attempt(_ pulse: Pulse, _ strength: Double) -> Bool {
        guard open(), let api, let actuator, let actuation = compile(pulse) else { return false }
        return api.actuate(actuation, actuator, 0, Float(min(strength, pulse.maxStrength)), 0) == 0
    }

    private func compile(_ pulse: Pulse) -> CFTypeRef? {
        var key = pulse
        key.at = 0
        if let done = compiled[key] { return done }
        let shape: [String: Any] = [
            "BaseWaveform": ["Type": "Gaussian", "Amplitude": pulse.thump, "DurationMS": pulse.thumpMS] as [String: Any],
            "Tones": pulse.tones.map {
                ["Type": $0.shape.rawValue, "Amplitude": $0.amp, "DurationMS": $0.ms, "DelayMS": $0.delay,
                 "FrequencykHz": $0.hz / 1000] as [String: Any]
            },
        ]
        guard let made = api?.actuation(shape as CFDictionary, 0)?.takeRetainedValue() else { return nil }
        compiled[key] = made
        return made
    }
}
