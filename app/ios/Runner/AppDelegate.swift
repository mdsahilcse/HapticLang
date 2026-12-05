import CoreHaptics
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var haptics: HapticChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HapticLangHaptics") {
      haptics = HapticChannel(messenger: registrar.messenger())
    }
  }
}

/// Native side of `dev.hapticlang/haptics` using Core Haptics.
///
/// Kept in this file so it is compiled by the existing Runner target without
/// editing project.pbxproj by hand.
///
/// The Dart timing plan arrives as waveform timings (leading zero-length off,
/// then alternating on/off). Each "on" entry becomes one continuous haptic
/// event with the requested intensity and perceptual sharpness. Sharpness is
/// not a carrier frequency in Hz.
///
/// Cancel is token-scoped: a stale token never stops a newer cue.
final class HapticChannel {
  private static let channelName = "dev.hapticlang/haptics"
  private static let maxEntries = 129
  private static let maxSegmentMs = 2000
  private static let maxTotalMs = 30000
  private static let defaultSharpness: Float = 0.5

  private let channel: FlutterMethodChannel
  private var engine: CHHapticEngine?
  private var player: CHHapticAdvancedPatternPlayer?

  /// Token of the cue currently playing. Only touched on the main queue.
  /// Cleared on cancel, on natural completion and when reported as
  /// interrupted, so a late engine event never names a finished cue.
  private var currentToken: Int?
  private var resignObserver: NSObjectProtocol?

  private var isSimulator: Bool {
    #if targetEnvironment(simulator)
      return true
    #else
      return false
    #endif
  }

  private var supportsHaptics: Bool {
    !isSimulator && CHHapticEngine.capabilitiesForHardware().supportsHaptics
  }

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    // Foreground-only feature: stop output when the app resigns active.
    resignObserver = NotificationCenter.default.addObserver(
      forName: UIApplication.willResignActiveNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in self?.cancel(token: nil) }
  }

  deinit {
    if let observer = resignObserver {
      NotificationCenter.default.removeObserver(observer)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "capabilities":
      result(capabilities())
    case "play":
      play(call.arguments, result: result)
    case "cancel":
      let args = call.arguments as? [String: Any]
      cancel(token: (args?["token"] as? NSNumber)?.intValue)
      result(nil)
    case "storageDirectory":
      result(storageDirectory())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func capabilities() -> [String: Any] {
    let supported = supportsHaptics
    return [
      "platform": "ios",
      "hasVibrator": supported,
      // Core Haptics exposes event intensity and sharpness on all
      // supporting hardware.
      "amplitudeControl": supported,
      "sharpnessControl": supported,
      "isSimulator": isSimulator,
      "osVersion": "iOS \(UIDevice.current.systemVersion)",
    ]
  }

  private func storageDirectory() -> String? {
    guard
      let url = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask
      ).first
    else { return nil }
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url.path
  }

  private func play(_ arguments: Any?, result: @escaping FlutterResult) {
    guard supportsHaptics else {
      result([
        "status": "unsupported",
        "detail": isSimulator ? "Simulator has no Taptic Engine." : "Core Haptics unavailable.",
      ])
      return
    }
    guard
      let args = arguments as? [String: Any],
      let token = (args["token"] as? NSNumber)?.intValue,
      let timings = (args["timings"] as? [NSNumber])?.map({ $0.intValue })
    else {
      result(FlutterError(code: "invalid_waveform", message: "Missing arguments.", details: nil))
      return
    }
    if let problem = validate(timings) {
      result(FlutterError(code: "invalid_waveform", message: problem, details: nil))
      return
    }
    let intensity = clamp01((args["intensity"] as? NSNumber)?.floatValue ?? 0.8)
    let sharpness = clamp01((args["sharpness"] as? NSNumber)?.floatValue ?? Self.defaultSharpness)
    // Optional per-pulse values (full HapticLang messages). One entry per
    // "on" pulse; a missing or short array falls back to the scalar.
    let intensities = (args["intensities"] as? [NSNumber])?.map { clamp01($0.floatValue) }
    let sharpnesses = (args["sharpnesses"] as? [NSNumber])?.map { clamp01($0.floatValue) }

    do {
      let engine = try readyEngine()
      try? player?.stop(atTime: CHHapticTimeImmediate)
      let pattern = try CHHapticPattern(
        events: events(
          timings, intensity: intensity, sharpness: sharpness,
          intensities: intensities, sharpnesses: sharpnesses),
        parameters: [])
      let next = try engine.makeAdvancedPlayer(with: pattern)
      next.completionHandler = { [weak self] _ in
        DispatchQueue.main.async { self?.finished(token: token) }
      }
      player = next
      currentToken = token
      try next.start(atTime: CHHapticTimeImmediate)
      result([
        "status": "requested",
        "applied": "coreHaptics",
        "detail": String(
          format: "Core Haptics, intensity %.2f, sharpness %.2f", intensity, sharpness),
      ])
    } catch {
      result(
        FlutterError(code: "playback_failed", message: error.localizedDescription, details: nil))
    }
  }

  private func clamp01(_ v: Float) -> Float { min(max(v, 0), 1) }

  private func validate(_ timings: [Int]) -> String? {
    if timings.count < 2 || timings.count > Self.maxEntries { return "Bad entry count." }
    if timings.contains(where: { $0 < 0 || $0 > Self.maxSegmentMs }) {
      return "Segment out of bounds."
    }
    if timings.reduce(0, +) > Self.maxTotalMs { return "Waveform too long." }
    return nil
  }

  /// Even indices are "off" entries, odd indices are "on" pulses.
  private func events(
    _ timings: [Int], intensity: Float, sharpness: Float,
    intensities: [Float]? = nil, sharpnesses: [Float]? = nil
  ) -> [CHHapticEvent] {
    var events: [CHHapticEvent] = []
    var elapsedMs = 0
    var pulse = 0
    for (i, ms) in timings.enumerated() {
      if i % 2 == 1 && ms > 0 {
        let level = (intensities != nil && pulse < intensities!.count)
          ? intensities![pulse] : intensity
        let sharp = (sharpnesses != nil && pulse < sharpnesses!.count)
          ? sharpnesses![pulse] : sharpness
        pulse += 1
        events.append(
          CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
              CHHapticEventParameter(parameterID: .hapticIntensity, value: level),
              CHHapticEventParameter(parameterID: .hapticSharpness, value: sharp),
            ],
            relativeTime: Double(elapsedMs) / 1000,
            duration: Double(ms) / 1000))
      }
      elapsedMs += ms
    }
    return events
  }

  private func readyEngine() throws -> CHHapticEngine {
    if let engine = engine {
      try engine.start()
      return engine
    }
    let created = try CHHapticEngine()
    created.playsHapticsOnly = true
    // Both handlers may run on a background queue. Hop to the main queue,
    // where the token and player are owned, then tell Dart which cue was
    // cut short so it is never scored as completed.
    created.stoppedHandler = { [weak self] reason in
      DispatchQueue.main.async {
        self?.interrupted(reason: Self.describe(reason))
      }
    }
    created.resetHandler = { [weak self] in
      DispatchQueue.main.async {
        guard let self = self else { return }
        self.interrupted(reason: "The haptic engine was reset.")
        // Restart so the next cue can play.
        try? self.engine?.start()
      }
    }
    try created.start()
    engine = created
    return created
  }

  /// Natural end of the pattern for `token`.
  private func finished(token: Int) {
    guard currentToken == token else { return }
    currentToken = nil
    player = nil
  }

  /// The system stopped output. Reports only the cue still playing.
  private func interrupted(reason: String) {
    player = nil
    guard let token = currentToken else { return }
    currentToken = nil
    channel.invokeMethod(
      "playbackInterrupted", arguments: ["token": token, "reason": reason])
  }

  private static func describe(_ reason: CHHapticEngine.StoppedReason) -> String {
    switch reason {
    case .audioSessionInterrupt: return "Another app or a call interrupted vibration."
    case .applicationSuspended: return "The app was suspended."
    case .idleTimeout: return "The haptic engine went idle."
    case .systemError: return "The haptic engine stopped with a system error."
    default: return "The phone stopped the vibration."
    }
  }

  /// Stops output for `token`, or everything when `token` is nil.
  func cancel(token: Int?) {
    if let token = token, token != currentToken { return }
    try? player?.stop(atTime: CHHapticTimeImmediate)
    player = nil
    currentToken = nil
  }
}
