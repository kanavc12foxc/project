import Foundation
import LocalAuthentication
import SwiftUI

public enum BiometricAuthError: LocalizedError, Sendable, Equatable {
    case unavailable(String)
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .unavailable(let message), .failed(let message):
            return message
        }
    }
}

public protocol BiometricAuthenticating: Sendable {
    func authenticate(reason: String) async -> Result<Void, BiometricAuthError>
}

public struct LocalAuthenticationBiometricAuthenticator: BiometricAuthenticating {
    public init() {}

    public func authenticate(reason: String) async -> Result<Void, BiometricAuthError> {
        let context = LAContext()
        var policyError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &policyError) else {
            let message = policyError?.localizedDescription
                ?? "Face ID and device passcode authentication are unavailable on this device."
            return .failure(.unavailable(message))
        }

        do {
            let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            if success {
                return .success(())
            }
            return .failure(.failed("Authentication did not complete. Please try again."))
        } catch {
            return .failure(.failed(error.localizedDescription))
        }
    }
}

@MainActor
@Observable
public final class AppLockController {
    private let authenticator: any BiometricAuthenticating

    public private(set) var isLockEnabled: Bool
    public private(set) var isUnlocked: Bool
    public private(set) var isAuthenticating = false
    public private(set) var errorMessage: String?

    public init(
        isLockEnabled: Bool = false,
        authenticator: any BiometricAuthenticating = LocalAuthenticationBiometricAuthenticator()
    ) {
        self.authenticator = authenticator
        self.isLockEnabled = isLockEnabled
        self.isUnlocked = !isLockEnabled
    }

    public func setLockEnabled(_ enabled: Bool, unlocked: Bool = true) {
        isLockEnabled = enabled
        errorMessage = nil
        isUnlocked = enabled ? unlocked : true
    }

    public func handleScenePhase(_ phase: ScenePhase) {
        guard isLockEnabled else { return }
        if phase == .background {
            isUnlocked = false
            errorMessage = nil
        }
    }

    public func unlock() async {
        guard isLockEnabled else {
            isUnlocked = true
            return
        }
        guard !isAuthenticating else { return }
        isAuthenticating = true
        errorMessage = nil

        let result = await authenticator.authenticate(
            reason: "Unlock your fitness data on this iPhone."
        )
        isAuthenticating = false

        switch result {
        case .success:
            isUnlocked = true
        case .failure(let error):
            isUnlocked = false
            errorMessage = error.localizedDescription
        }
    }
}

public struct AppLockOverlayView: View {
    @Bindable private var controller: AppLockController

    public init(controller: AppLockController) {
        self.controller = controller
    }

    public var body: some View {
        ZStack {
            ThemeColors.canvas
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: ThemeSpacing.xl) {
                Spacer()

                IconBadgeView(systemName: "lock.fill", size: 52)

                VStack(alignment: .leading, spacing: ThemeSpacing.sm) {
                    Text("SECURITY")
                        .font(ThemeTypography.captionStrong)
                        .foregroundStyle(ThemeColors.accentVolt)

                    Text("LOCKED")
                        .font(ThemeTypography.heroDisplay)
                        .foregroundStyle(ThemeColors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Text("Your health, activity, workout, and weight data is masked on this iPhone until you unlock.")
                        .font(ThemeTypography.bodyMD)
                        .foregroundStyle(ThemeColors.textSecondary)
                }

                if let errorMessage = controller.errorMessage {
                    Text(errorMessage)
                        .font(ThemeTypography.captionMD)
                        .foregroundStyle(ThemeColors.errorOnDark)
                }

                Button {
                    Task {
                        await controller.unlock()
                    }
                } label: {
                    if controller.isAuthenticating {
                        ProgressView()
                            .tint(ThemeColors.textPrimary)
                    } else {
                        Text("Unlock with Face ID or Passcode")
                    }
                }
                .buttonStyle(PrimaryPillButtonStyle())
                .disabled(controller.isAuthenticating)

                Spacer()
            }
            .padding(.horizontal, ThemeSpacing.lg)
            .padding(.vertical, ThemeSpacing.xl)
        }
        .accessibilityElement(children: .contain)
    }
}

#Preview("Locked") {
    AppLockOverlayView(
        controller: AppLockController(isLockEnabled: true)
    )
}
