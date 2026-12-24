//
//  PermissionRow.swift
//  Main window module: The three display states a permission row can be in — the shared.
//

import SwiftUI

/// The three display states a permission row can be in — the shared
/// component's contract (`docs/ui.md` "Settings › Permissions"). Computed by the
/// owning view model; the view renders it without further logic.
public enum PermissionRowState: Equatable, Sendable {

    /// Trusted — green check + "Granted" + the tiny settings link.
    case granted
    /// Missing — amber "Needed" badge + bordered fix button.
    case needed
    /// Refused — red "Denied" badge + bordered settings button.
    case denied

    /// Maps `MicrophonePermission` onto the row states: `.notDetermined`
    /// is "needed" (the prompt still works), `.denied`/`.restricted` are
    /// "denied" (only System Settings can change them).
    public static func state(microphone: MicrophonePermission) -> PermissionRowState {
        switch microphone {
        case .granted: .granted
        case .notDetermined: .needed
        case .denied, .restricted: .denied
        }
    }

    /// Maps `AccessibilityPermission` — AX has no denied variant, only
    /// trusted / not trusted.
    public static func state(accessibility: AccessibilityPermission) -> PermissionRowState {
        accessibility == .trusted ? .granted : .needed
    }

}

/// Everything `PermissionRow` renders — produced by the owning view model
/// (Settings › Permissions or onboarding), so the row itself stays logic-free.
public struct PermissionRowModel: Equatable, Sendable {

    /// Which permission the row is about (also picks icon + tint).
    public let kind: PermissionKind
    /// Row title — "Microphone" / "Accessibility".
    public let title: String
    /// One-line "why" under the title.
    public let why: String
    /// Optional tertiary helper line (the AX relaunch hint).
    public let hint: String?
    /// Granted / needed / denied.
    public let state: PermissionRowState
    /// The bordered fix button's label — `nil` when granted.
    public let actionTitle: String?

    /// Creates a row description.
    public init(
        kind: PermissionKind,
        title: String,
        why: String,
        hint: String? = nil,
        state: PermissionRowState,
        actionTitle: String? = nil
    ) {
        self.kind = kind
        self.title = title
        self.why = why
        self.hint = hint
        self.state = state
        self.actionTitle = actionTitle
    }

}

public extension PermissionRowModel {

    /// The relaunch hint every untrusted-Accessibility surface shows.
    static let accessibilityRelaunchHint =
        "Switched it on in System Settings? It updates here in a second."

    /// The microphone row for `permission`: "Allow…" while undetermined,
    /// "Open System Settings" when denied/restricted, no button when
    /// granted.
    static func microphone(
        _ permission: MicrophonePermission,
        title: String,
        why: String
    ) -> PermissionRowModel {
        PermissionRowModel(
            kind: .microphone,
            title: title,
            why: why,
            state: PermissionRowState.state(microphone: permission),
            actionTitle: permission == .granted
                ? nil
                : (permission == .notDetermined ? "Allow…" : "Open System Settings")
        )
    }

    /// The Accessibility row: "Allow…" + the relaunch hint while
    /// untrusted, nothing when trusted.
    static func accessibility(
        _ permission: AccessibilityPermission,
        title: String,
        why: String
    ) -> PermissionRowModel {
        PermissionRowModel(
            kind: .accessibility,
            title: title,
            why: why,
            hint: permission == .trusted ? nil : accessibilityRelaunchHint,
            state: PermissionRowState.state(accessibility: permission),
            actionTitle: permission == .trusted ? nil : "Allow…"
        )
    }

}

/// One permission row: tinted icon circle, title + why (+ optional hint),
/// and a per-state trailing column (`docs/ui.md` "Settings › Permissions",
/// "Onboarding"). Shared by Settings › Permissions and onboarding.
///
/// - granted: green `checkmark.circle.fill` + green "Granted", tiny
///   tertiary "Open System Settings" link beneath;
/// - needed: amber "Needed" capsule + bordered action button;
/// - denied: red "Denied" capsule + bordered "Open System Settings".
public struct PermissionRow: View {

    private let model: PermissionRowModel
    private let action: (() -> Void)?
    private let isOnboarding: Bool
    private let openSettings: () -> Void

    /// Creates the row.
    /// - Parameters:
    ///   - action: the needed/denied button's handler — `nil` hides the
    ///     button (granted rows typically pass `nil`).
    ///   - isOnboarding: draw the 22 pt `OnboardingStepIcon` slot that
    ///     shares the step number's midline instead of the 20 pt
    ///     Settings icon.
    ///   - openSettings: handler for the granted-state's tiny deep link
    ///     (and available to `action` implementations).
    public init(
        model: PermissionRowModel,
        action: (() -> Void)? = nil,
        isOnboarding: Bool = false,
        openSettings: @escaping () -> Void
    ) {
        self.model = model
        self.action = action
        self.isOnboarding = isOnboarding
        self.openSettings = openSettings
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if isOnboarding {
                OnboardingStepIcon(systemName: Self.symbol(for: model.kind))
            } else {
                Image(systemName: Self.symbol(for: model.kind))
                    .accessibilityHidden(true)
                    .foregroundStyle(.secondary)
                    .frame(width: 20, alignment: .top)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(model.title)
                    .font(.body)
                    .fontWeight(.semibold)
                Text(model.why)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let hint = model.hint {
                    Text(hint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
    }

    /// The trailing status — green "Allowed", red "Not allowed", red
    /// "Turned off" (`docs/ui.md` "Settings › Permissions").
    private var statusBadge: some View {
        switch model.state {
        case .granted:
            Label("Allowed", systemImage: "checkmark.circle.fill")
                .font(.callout)
                .foregroundStyle(.green)
        case .needed:
            Label("Not allowed", systemImage: "xmark.circle.fill")
                .font(.callout)
                .foregroundStyle(Color.red)
        case .denied:
            Label("Turned off", systemImage: "xmark.circle.fill")
                .font(.callout)
                .foregroundStyle(Color.red)
        }
    }

    private static func symbol(for kind: PermissionKind) -> String {
        switch kind {
        case .microphone: "mic.fill"
        case .accessibility: "hand.raised.fill"
        }
    }

    /// Allowed / Not allowed / Turned off (`docs/copy.md`
    /// "Permissions").
    private var trailing: some View {
        VStack(alignment: .trailing, spacing: 6) {
            statusBadge
            switch model.state {
            case .granted:
                Menu {
                    Button("Open System Settings", action: openSettings)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .pointingHand()
            case .needed:
                actionButton
            case .denied:
                Button("Open System Settings", action: openSettings)
                    .pointingHand()
            }
        }
    }

    /// The "Allow…" fix button — prominent (`docs/copy.md`).
    @ViewBuilder
    private var actionButton: some View {
        if let title = model.actionTitle, let action {
            Button(title, action: action)
                .primaryAction()
                .pointingHand()
        }
    }

}
