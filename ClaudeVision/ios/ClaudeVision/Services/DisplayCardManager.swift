import Foundation
import MWDATCore
import MWDATDisplay
import MWDATInputs

// NOTE: this file must NOT import SwiftUI. MWDATDisplay has its own `Text`, `Button` and
// `Image` types and they clash with SwiftUI's (DAT 1.0.0 changelog).

/// Shows a short text version of Claude's reply on Meta Ray-Ban Display glasses.
///
/// This only does something when all of these are true:
///   - the "Show replies in lens" setting is on
///   - a DAT device session is running (RayBanManager owns it, we reuse it)
///   - the connected device says `supportsDisplay()`
///   - the glasses accept the Display capability
/// In every other case every method here is a quiet no-op, so audio and the camera keep
/// working on Ray-Ban Meta and Oakley glasses, or when the display can't be reached.
/// Nothing in here throws out to callers and nothing blocks: sends run in a Task.
///
/// Session model (DAT 1.1.0): one DeviceSession per device, capabilities are added to it.
/// RayBanManager already makes the session for the camera, so we call `addDisplay()` on that
/// same session. No second session is created. Display needs no user permission prompt in
/// the docs (only camera and microphone have `Permission` values). The glasses can still
/// decline the capability, which shows up as a thrown error from `addDisplay()`; we log it
/// and move on.
@MainActor
final class DisplayCardManager {

    /// The glasses display is 600x600 and small. About 200 characters is a few lines of body text.
    static let maxCharacters = 200
    /// The glasses dim after 20s and sleep at 25s, so we also clear the card around then.
    static let autoDismissSeconds: UInt64 = 20

    private(set) var isEnabled = true
    private(set) var neuralBandDismissEnabled = false

    private var session: DeviceSession?
    private var deviceHasDisplay = false
    private var display: Display?
    private var displayStateToken: AnyListenerToken?
    private var sendTask: Task<Void, Never>?
    private var dismissTask: Task<Void, Never>?

    // Neural Band dismiss (BETA, see startNeuralBandDismissIfNeeded)
    private var inputs: Inputs?
    private var inputsEventsTask: Task<Void, Never>?
    private var inputsStateToken: AnyListenerToken?
    private var inputsErrorToken: AnyListenerToken?

    // MARK: - Settings

    func configure(enabled: Bool, neuralBandDismiss: Bool) {
        let wasEnabled = isEnabled
        isEnabled = enabled
        neuralBandDismissEnabled = neuralBandDismiss

        if !neuralBandDismiss { stopNeuralBandDismiss() }
        if !enabled && wasEnabled { clear() }
        if enabled && !wasEnabled { attachDisplayIfNeeded() }
    }

    // MARK: - Session binding (called by RayBanManager)

    /// Call once the shared DeviceSession is `.started`.
    func bind(session: DeviceSession, deviceIdentifier: DeviceIdentifier?) {
        unbind()
        self.session = session
        if let deviceIdentifier, let device = Wearables.shared.deviceForIdentifier(deviceIdentifier) {
            deviceHasDisplay = device.supportsDisplay()
        } else {
            deviceHasDisplay = false
        }
        print("[DisplayCard] Bound to session, device has display: \(deviceHasDisplay)")
        attachDisplayIfNeeded()
    }

    /// Call when the session stops or is dropped. Safe to call many times.
    func unbind() {
        sendTask?.cancel()
        sendTask = nil
        dismissTask?.cancel()
        dismissTask = nil
        stopNeuralBandDismiss()
        displayStateToken = nil
        display?.stop()
        display = nil
        session = nil
        deviceHasDisplay = false
    }

    // MARK: - Public API

    /// Shows a trimmed version of `text` on the glasses. Fire and forget.
    func showReply(_ text: String) {
        guard isEnabled else { return }
        attachDisplayIfNeeded()
        guard let display else { return }

        let card = Self.cardText(from: text)
        guard !card.isEmpty else { return }

        sendTask?.cancel()
        dismissTask?.cancel()
        sendTask = Task { [weak self] in
            await self?.deliver(card, on: display)
        }
    }

    /// Takes the card off the display, if there is one.
    func clear() {
        sendTask?.cancel()
        sendTask = nil
        dismissTask?.cancel()
        dismissTask = nil
        stopNeuralBandDismiss()
        guard let display, display.state == .started else { return }
        Task {
            try? await display.clearDisplay()
        }
    }

    // MARK: - Display

    private func attachDisplayIfNeeded() {
        guard isEnabled, deviceHasDisplay, display == nil, let session else { return }
        do {
            let newDisplay = try session.addDisplay()
            display = newDisplay
            displayStateToken = newDisplay.statePublisher.listen { [weak self] (state: DisplayState) in
                Task { @MainActor [weak self] in
                    self?.handleDisplayState(state)
                }
            }
            newDisplay.start()
            print("[DisplayCard] Display capability added")
        } catch {
            // Includes the glasses declining the capability. Audio carries on without it.
            print("[DisplayCard] addDisplay failed (continuing without display): \(error)")
            display = nil
        }
    }

    private func handleDisplayState(_ state: DisplayState) {
        print("[DisplayCard] Display state: \(state)")
        if state == .stopped {
            // Glasses ended it (for example the Back gesture). The card is gone, so drop the
            // dismiss helpers. We keep the Display object and call start() again on the next reply.
            dismissTask?.cancel()
            dismissTask = nil
            stopNeuralBandDismiss()
        }
    }

    private func deliver(_ card: String, on display: Display) async {
        // Wake the display if it went away since the last reply (up to ~5s, never blocks the UI).
        if display.state == .stopped { display.start() }
        var waited = 0
        while display.state != .started && waited < 50 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            if Task.isCancelled { return }
            waited += 1
        }
        guard display.state == .started, !Task.isCancelled else {
            print("[DisplayCard] Display not ready, skipping card")
            return
        }

        do {
            try await display.send(Self.view(for: card))
        } catch {
            print("[DisplayCard] send failed: \(error)")
            return
        }
        if Task.isCancelled { return }

        startNeuralBandDismissIfNeeded()
        scheduleAutoDismiss()
    }

    private func scheduleAutoDismiss() {
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.autoDismissSeconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.clear()
        }
    }

    // MARK: - Neural Band dismiss (BETA)

    // WARNING: MWDATInputs (the Inputs capability and Neural Band events) is BETA / experimental
    // in DAT 1.1.0. Meta does not let you publish an app that uses beta features, and Inputs is
    // only available on the development and beta release channels. The setting is OFF by default.
    // Keep it off for any release build. If you ship, consider removing this section and the
    // MWDATInputs product from the target.
    //
    // We only add Inputs while a card is showing, and remove it when the card goes away, so the
    // input surfaces on the glasses are released as soon as we don't need them.
    // `consumeBack: false` so we never take over the Back gesture from the system.
    // Inputs needs no permission prompt. `addInputs` returns nil if the session isn't started
    // and throws if one is already attached.
    private func startNeuralBandDismissIfNeeded() {
        guard neuralBandDismissEnabled, inputs == nil, let session else { return }
        do {
            let configuration = InputsConfiguration(sources: [.neuralBand], consumeBack: false)
            guard let attached = try session.addInputs(configuration: configuration) else { return }
            inputs = attached

            // Register listeners right away, the publishers don't replay.
            inputsStateToken = attached.statePublisher.listen { (state: InputsState) in
                print("[DisplayCard] Inputs state: \(state)")
            }
            inputsErrorToken = attached.errorPublisher.listen { [weak self] (error: InputsError) in
                print("[DisplayCard] Inputs error: \(error)")
                // Docs: after an error the capability stays attached, so remove it.
                Task { @MainActor [weak self] in
                    self?.stopNeuralBandDismiss()
                }
            }

            let events = attached.events
            inputsEventsTask = Task { [weak self] in
                for await event in events {
                    if case .select = event, event.source == .neuralBand {
                        self?.clear()
                        return
                    }
                }
            }
        } catch {
            print("[DisplayCard] addInputs failed (Neural Band dismiss off): \(error)")
            inputs = nil
        }
    }

    private func stopNeuralBandDismiss() {
        inputsEventsTask?.cancel()
        inputsEventsTask = nil
        inputsStateToken = nil
        inputsErrorToken = nil
        if inputs != nil {
            try? session?.removeInputs()
            inputs = nil
        }
    }

    // MARK: - Content

    private static func view(for card: String) -> FlexBox {
        FlexBox(direction: .column, spacing: 8, padding: EdgeInsets(all: 16)) {
            Text("Claude", style: .meta, color: .secondary)
            Text(card, style: .body)
        }
    }

    /// Plain text, whitespace collapsed, a few markdown marks removed, cut near
    /// `maxCharacters` on a word boundary.
    static func cardText(from reply: String) -> String {
        let stripped = reply.replacingOccurrences(of: "[*`#]", with: "", options: .regularExpression)
        let collapsed = stripped
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        guard collapsed.count > maxCharacters else { return collapsed }

        let cut = collapsed.prefix(maxCharacters)
        if let lastSpace = cut.lastIndex(of: " "),
           cut.distance(from: cut.startIndex, to: lastSpace) > maxCharacters / 2 {
            return String(cut[..<lastSpace]) + "..."
        }
        return String(cut) + "..."
    }
}
