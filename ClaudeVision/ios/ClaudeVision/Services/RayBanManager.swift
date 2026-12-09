import Foundation
import Combine
import UIKit
import MWDATCore
import MWDATCamera

@MainActor
class RayBanManager: NSObject, ObservableObject, FrameSource {

    // MARK: - FrameSource Protocol

    @Published var latestFrame: Data?
    @Published var latestImage: UIImage?
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var connectionStatus: FrameSourceStatus = .disconnected
    @Published var frameCount: Int = 0

    let sourceType: FrameSourceType = .rayBan

    // MARK: - State

    @Published var glassesName: String = "Not Connected"
    @Published var hasActiveDevice: Bool = false
    @Published var registrationState: String = "unregistered"
    @Published var isRegistered: Bool = false

    /// Optional reply card on Ray-Ban Display glasses. Shares our DeviceSession, does nothing
    /// on glasses without a display.
    let displayCard = DisplayCardManager()

    // DAT SDK 1.x: DeviceSession -> Camera -> Stream
    private var deviceSession: DeviceSession?
    private var camera: MWDATCamera.Camera?
    private var deviceSelector: AutoDeviceSelector?
    private var sessionStateToken: AnyListenerToken?
    private var sessionErrorToken: AnyListenerToken?
    private var stateToken: AnyListenerToken?
    private var frameToken: AnyListenerToken?
    private var errorToken: AnyListenerToken?
    private var deviceMonitorTask: Task<Void, Never>?
    private var registrationTask: Task<Void, Never>?
    private var startTask: Task<Void, Never>?

    private var frameInterval: TimeInterval = 1.0
    private var jpegQuality: CGFloat = 0.5
    private var lastCaptureTime: Date = .distantPast

    // MARK: - Configuration

    func configure(frameInterval: TimeInterval = 1.0, jpegQuality: CGFloat = 0.5) {
        self.frameInterval = frameInterval
        self.jpegQuality = jpegQuality
    }

    // MARK: - Registration (MUST complete before streaming)

    func startMonitoringRegistration() {
        let wearables = Wearables.shared
        registrationTask = Task { @MainActor in
            for await state in wearables.registrationStateStream() {
                switch state {
                case .registered:
                    self.registrationState = "registered"
                    self.isRegistered = true
                    print("[RayBan] Registration complete")
                case .registering:
                    self.registrationState = "registering"
                    print("[RayBan] Registration in progress...")
                case .available, .unavailable:
                    self.registrationState = "unregistered"
                    self.isRegistered = false
                    print("[RayBan] Not registered")
                @unknown default:
                    break
                }
            }
        }

        // Check current state
        let currentState = wearables.registrationState
        switch currentState {
        case .registered:
            isRegistered = true
            registrationState = "registered"
        case .registering:
            registrationState = "registering"
        case .available, .unavailable:
            registrationState = "unregistered"
        @unknown default:
            break
        }
    }

    func register() async {
        guard !isRegistered else {
            print("[RayBan] Already registered")
            return
        }

        do {
            print("[RayBan] Starting registration with Meta AI...")
            connectionStatus = .connecting
            try await Wearables.shared.startRegistration()
        } catch {
            // 1.1.0 can throw RegistrationError.unauthorized (without opening Meta AI)
            print("[RayBan] Registration error: \(error)")
            connectionStatus = .error("Registration failed: \(error.localizedDescription)")
        }
    }

    // MARK: - FrameSource Implementation

    func start() throws {
        guard !isRunning, startTask == nil, deviceSession == nil else { return }

        // Re-check registration state directly from SDK
        let currentState = Wearables.shared.registrationState
        if currentState == .registered {
            isRegistered = true
            registrationState = "registered"
        }

        guard isRegistered else {
            print("[RayBan] Not registered (state: \(currentState)) — starting registration first")
            connectionStatus = .error("Tap 'Connect Glasses' in Settings to register with Meta AI first")
            Task { await register() }
            return
        }

        connectionStatus = .connecting
        print("[RayBan] Starting device session...")

        let wearables = Wearables.shared
        let selector = AutoDeviceSelector(wearables: wearables)
        self.deviceSelector = selector

        // Monitor device availability
        deviceMonitorTask = Task { @MainActor in
            for await device in selector.activeDeviceStream() {
                self.hasActiveDevice = device != nil
                if device != nil {
                    self.glassesName = "Ray-Ban Meta"
                    print("[RayBan] Device active")
                } else {
                    self.glassesName = "No Device"
                    print("[RayBan] No active device")
                }
            }
        }

        // Camera permission first (may open Meta AI), THEN create and start the session.
        startTask = Task { @MainActor [weak self] in
            guard let self else { return }
            if await self.ensureCameraPermission() {
                guard !Task.isCancelled else { return }
                self.startDeviceSession(selector: selector)
            }
            if !Task.isCancelled { self.startTask = nil }
        }
    }

    /// Returns true if camera permission is granted, or if the check itself failed
    /// (Developer Mode may bypass permissions, so we still try to start).
    private func ensureCameraPermission() async -> Bool {
        let wearables = Wearables.shared
        do {
            print("[RayBan] Checking camera permission...")
            let status = try await wearables.checkPermissionStatus(.camera)
            print("[RayBan] Camera permission status: \(status)")
            if status == .granted { return true }

            print("[RayBan] Requesting camera permission (will open Meta AI)...")
            let result = try await wearables.requestPermission(.camera)
            print("[RayBan] Permission result: \(result)")
            if result == .granted { return true }

            print("[RayBan] Camera permission denied by user")
            stop()
            connectionStatus = .error("Camera permission denied. Grant in Meta AI app.")
            return false
        } catch {
            print("[RayBan] Permission error: \(error)")
            print("[RayBan] Attempting session start despite permission error...")
            return true
        }
    }

    private func startDeviceSession(selector: AutoDeviceSelector) {
        do {
            // Throws DeviceSessionError.notRegistered if the app is not registered (1.1.0).
            let session = try Wearables.shared.createSession(deviceSelector: selector)
            deviceSession = session
            // Subscribe before start() so no initial state transitions are missed.
            observeSession(session)
            try session.start()
            print("[RayBan] Session start() returned, state: \(session.state)")
        } catch {
            let msg: String
            if let sessionError = error as? DeviceSessionError {
                msg = formatSessionError(sessionError)
            } else {
                msg = error.localizedDescription
            }
            print("[RayBan] Session start failed: \(msg)")
            stop()
            connectionStatus = .error(msg)
        }
    }

    func stop() {
        startTask?.cancel()
        startTask = nil
        // Stopping the camera detaches it; stopping the session is terminal.
        displayCard.unbind()
        camera?.stop()
        deviceSession?.stop()
        resetState(preserveError: false)
    }

    /// Drops every SDK reference and listener and resets published state.
    private func resetState(preserveError: Bool) {
        sessionStateToken = nil
        sessionErrorToken = nil
        displayCard.unbind()
        stateToken = nil
        frameToken = nil
        errorToken = nil
        deviceMonitorTask?.cancel()
        deviceMonitorTask = nil
        camera = nil
        deviceSession = nil
        deviceSelector = nil
        isRunning = false
        if preserveError, case .error = connectionStatus {
            // keep the error message visible
        } else {
            connectionStatus = .disconnected
        }
        latestFrame = nil
        latestImage = nil
        glassesName = "Not Connected"
        hasActiveDevice = false
    }

    func consumeFrame() -> Data? {
        return latestFrame
    }

    func cleanup() {
        stop()
        registrationTask?.cancel()
        registrationTask = nil
    }

    // MARK: - Session observation

    private func observeSession(_ session: DeviceSession) {
        let sessionID = ObjectIdentifier(session)
        sessionStateToken = session.statePublisher.listen { [weak self] (state: DeviceSessionState) in
            Task { @MainActor [weak self] in
                self?.handleSessionState(state, sessionID: sessionID)
            }
        }
        sessionErrorToken = session.errorPublisher.listen { [weak self] (error: DeviceSessionError) in
            Task { @MainActor [weak self] in
                self?.handleSessionError(error)
            }
        }
    }

    private func handleSessionState(_ state: DeviceSessionState, sessionID: ObjectIdentifier) {
        // Ignore events from a session we already dropped.
        guard let session = deviceSession, ObjectIdentifier(session) == sessionID else { return }
        print("[RayBan] Session state: \(state)")
        switch state {
        case .started:
            beginCamera(on: session)
            // Same session, extra capability. No-op unless the device has a display.
            displayCard.bind(session: session, deviceIdentifier: deviceSelector?.activeDevice)
        case .stopped:
            // Terminal. The SDK cascades the stop to the camera and stream.
            camera?.stop()
            resetState(preserveError: true)
        case .starting, .paused:
            if !isRunning { connectionStatus = .connecting }
        case .idle, .stopping:
            break
        @unknown default:
            break
        }
    }

    private func handleSessionError(_ error: DeviceSessionError) {
        print("[RayBan] Session error: \(error)")
        if case .dwaOutOfStuRange = error {
            // Not blocking per Meta docs: the session continues. Just log it.
            return
        }
        connectionStatus = .error(formatSessionError(error))
    }

    // MARK: - Camera / stream

    /// Adds the Camera capability to a started session and starts its stream.
    private func beginCamera(on session: DeviceSession) {
        guard camera == nil else { return }

        // Stream at 30fps, high resolution (720x1280)
        let config = StreamConfiguration(
            videoCodec: .raw,
            resolution: .high,
            frameRate: 30
        )

        do {
            guard let newCamera = try session.addCamera(config: config) else {
                connectionStatus = .error("Couldn't create the camera. Try again.")
                return
            }
            camera = newCamera
            // Subscribe before start() so no initial state transitions are missed.
            setupStreamListeners(for: newCamera.stream)
            newCamera.stream.start()
            print("[RayBan] Stream start() called")
        } catch {
            camera = nil
            print("[RayBan] addCamera failed: \(error)")
            connectionStatus = .error(error.localizedDescription)
        }
    }

    private func setupStreamListeners(for stream: MWDATCamera.Stream) {
        // State changes
        stateToken = stream.statePublisher.listen { [weak self] (state: StreamState) in
            Task { @MainActor [weak self] in
                guard let self else { return }
                print("[RayBan] Stream state: \(state)")
                switch state {
                case .streaming:
                    self.isRunning = true
                    self.connectionStatus = .connected
                case .stopped:
                    // Terminal. Detach the camera so a new one can be added later.
                    self.isRunning = false
                    self.camera?.stop()
                    self.camera = nil
                    self.stateToken = nil
                    self.frameToken = nil
                    self.errorToken = nil
                    if case .error = self.connectionStatus {
                        // keep the error message visible
                    } else {
                        self.connectionStatus = .disconnected
                    }
                case .waitingForDevice, .starting, .stopping, .paused:
                    self.connectionStatus = .connecting
                @unknown default:
                    break
                }
            }
        }

        // Video frames
        frameToken = stream.videoFramePublisher.listen { [weak self] (videoFrame: VideoFrame) in
            Task { @MainActor [weak self] in
                guard let self else { return }

                guard let uiImage = videoFrame.makeUIImage() else { return }

                // Always update preview
                self.latestImage = uiImage
                self.frameCount += 1

                // Throttle JPEG for Claude
                let now = Date()
                if now.timeIntervalSince(self.lastCaptureTime) >= self.frameInterval {
                    self.lastCaptureTime = now
                    if let jpegData = uiImage.jpegData(compressionQuality: self.jpegQuality) {
                        self.latestFrame = jpegData
                        print("[RayBan] Captured JPEG frame (\(jpegData.count) bytes)")
                    }
                }
            }
        }

        // Errors
        errorToken = stream.errorPublisher.listen { [weak self] (error: StreamError) in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let msg = self.formatError(error)
                print("[RayBan] Stream error: \(msg)")
                self.connectionStatus = .error(msg)
            }
        }
    }

    // MARK: - Error Formatting

    private func formatError(_ error: StreamError) -> String {
        switch error {
        case .deviceNotConnected: return "Glasses disconnected. Check Bluetooth, Wi-Fi and Local Network permissions."
        case .permissionDenied: return "Camera permission denied. Grant in Meta AI app Settings."
        case .hingesClosed: return "Open the glasses hinges to stream."
        case .thermalHot: return "Glasses too hot. Streaming paused."
        case .batteryLow: return "Glasses battery too low to stream."
        case .peakPowerLimit: return "Glasses at their power limit. Try again in a moment."
        case .timeout: return "Connection timed out. Try again."
        case .videoStreamingError: return "Video stream failed. Restart app."
        case .audioStreamingError: return "Audio stream failed. Restart app."
        case .photoCaptureFailed: return "Photo capture failed. Try again."
        default: return error.localizedDescription
        }
    }

    private func formatSessionError(_ error: DeviceSessionError) -> String {
        switch error {
        case .noEligibleDevice: return "Glasses not found. Power on, put them on and open the hinges."
        case .notRegistered: return "Not registered with Meta AI. Tap 'Connect Glasses' in Settings."
        case .insufficientSDKVersion: return "This app version is too old for your glasses. Update VisionClaude."
        case .datAppOnTheGlassesUpdateRequired: return "Glasses app needs an update. Open Meta AI > App connections to update it."
        default: return error.localizedDescription
        }
    }
}
