import SwiftUI

struct RootTabView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @State private var selectedTab: AppTab = .home

    var body: some View {
        ZStack(alignment: .bottom) {
            WarmBackground()

            TabView(selection: $selectedTab) {
                DashboardView()
                    .tag(AppTab.home)

                LogMealView()
                    .tag(AppTab.logMeal)

                ProfileView()
                    .tag(AppTab.profile)
            }
            .toolbar(.hidden, for: .tabBar)

            FloatingTabBar(selectedTab: $selectedTab)
                .padding(.horizontal, 18)
                .padding(.bottom, 10)
        }
        .tint(AppTheme.orange)
        .alert("Something went wrong", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { newValue in
                if !newValue {
                    viewModel.errorMessage = nil
                }
            }
        )) {
            Button("OK", role: .cancel) {
                viewModel.errorMessage = nil
            }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
}

private enum AppTab: CaseIterable {
    case home
    case logMeal
    case profile

    var title: String {
        switch self {
        case .home:
            "Home"
        case .logMeal:
            "Log"
        case .profile:
            "Profile"
        }
    }

    var icon: String {
        switch self {
        case .home:
            "house.fill"
        case .logMeal:
            "camera.fill"
        case .profile:
            "person.fill"
        }
    }
}

private struct FloatingTabBar: View {
    @Binding var selectedTab: AppTab

    var body: some View {
        HStack(spacing: 10) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 15, weight: .bold))
                        if selectedTab == tab {
                            Text(tab.title)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                        }
                    }
                    .foregroundStyle(selectedTab == tab ? .white : AppTheme.textPrimary)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity)
                    .background(
                        Capsule(style: .continuous)
                            .fill(selectedTab == tab ? AppTheme.textPrimary : Color.clear)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(
            Capsule(style: .continuous)
                .fill(AppTheme.surface)
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Color.white.opacity(0.75), lineWidth: 1)
                )
        )
        .shadow(color: AppTheme.shadow, radius: 18, x: 0, y: 10)
    }
}
