import SwiftUI
import UIKit

@main
struct FitnessAppApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var container = AppContainer()
    @State private var selectedTab: Int = 0
    @State private var showOnboarding: Bool = false
    @State private var didCheckOnboarding: Bool = false

    init() {
        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = ThemeUIColors.canvas
        tabAppearance.shadowColor = ThemeUIColors.divider

        let itemAppearance = UITabBarItemAppearance()
        itemAppearance.normal.iconColor = ThemeUIColors.tabInactive
        itemAppearance.normal.titleTextAttributes = [
            .foregroundColor: ThemeUIColors.tabInactiveLabel
        ]
        itemAppearance.selected.iconColor = UIColor.white
        itemAppearance.selected.titleTextAttributes = [
            .foregroundColor: UIColor.white
        ]

        tabAppearance.stackedLayoutAppearance = itemAppearance
        tabAppearance.inlineLayoutAppearance = itemAppearance
        tabAppearance.compactInlineLayoutAppearance = itemAppearance

        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance

        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = ThemeUIColors.canvas
        navAppearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        navAppearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().tintColor = UIColor.white
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if showOnboarding {
                    OnboardingView(
                        store: container.store,
                        localStore: container.store,
                        onComplete: {
                            showOnboarding = false
                            selectedTab = 0
                        }
                    )
                } else {
                    TabView(selection: $selectedTab) {
                        TodayView(
                            viewModel: container.makeTodayViewModel(),
                            historyViewModel: container.makeHistoryViewModel(),
                            onLogWorkoutTapped: { selectedTab = 1 },
                            onOpenProfileTapped: { selectedTab = 2 }
                        )
                        .tabItem {
                            Label("Today", systemImage: "figure.walk")
                        }
                        .tag(0)

                        LogWorkoutView(viewModel: container.makeLogWorkoutViewModel())
                            .tabItem {
                                Label("Workouts", systemImage: "dumbbell")
                            }
                            .tag(1)

                        ProfileGoalsView(viewModel: container.makeProfileGoalsViewModel())
                            .tabItem {
                                Label("Profile", systemImage: "person.crop.circle")
                            }
                            .tag(2)
                    }
                    .tint(ThemeColors.accentVolt)
                    .sensoryFeedback(.selection, trigger: selectedTab)
                }

                if container.appLockController.isLockEnabled && !container.appLockController.isUnlocked {
                    AppLockOverlayView(controller: container.appLockController)
                }
            }
            .preferredColorScheme(.dark)
            .onAppear {
                if !didCheckOnboarding {
                    didCheckOnboarding = true
                    let profile = try? container.store.loadProfile()
                    showOnboarding = !(profile?.hasCompletedOnboarding ?? false)
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                container.appLockController.handleScenePhase(newPhase)
            }
        }
    }
}
