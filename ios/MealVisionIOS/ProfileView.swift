import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var viewModel: AppViewModel

    @State private var serverURL = ""
    @State private var profileDraft = Profile(
        name: "Guest",
        age: 28,
        weightKg: 72,
        heightCm: 173,
        goal: .fatLoss,
        calorieTarget: 2100,
        proteinTarget: 130,
        carbTarget: 220,
        fatTarget: 70,
        dietaryPreference: "balanced"
    )

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenHeader(
                        eyebrow: "Preferences",
                        title: "Profile",
                        subtitle: "Set your targets and point the app at the backend you want to use."
                    )
                    serverCard
                    profileCard
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.top, 24)
                .padding(.bottom, 120)
            }
            .background(Color.clear)
            .toolbar(.hidden, for: .navigationBar)
            .task {
                hydrate()
            }
            .onChange(of: viewModel.profile?.name) { _, _ in
                hydrate()
            }
        }
    }

    private var serverCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "Backend", subtitle: "Point the app at your running API")

                TextField("Server URL", text: $serverURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white.opacity(0.7))
                    )

                Button("Save Server URL") {
                    Task {
                        await viewModel.updateServerURL(serverURL)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private var profileCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 16) {
                SectionHeader(title: "Goals", subtitle: "Tune the calorie and macro plan")

                Group {
                    labeledField("Name", text: $profileDraft.name)
                    labeledNumberField("Age", value: $profileDraft.age)

                    HStack(spacing: 12) {
                        labeledDecimalField("Weight (kg)", value: $profileDraft.weightKg)
                        labeledDecimalField("Height (cm)", value: $profileDraft.heightCm)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Goal")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppTheme.textSecondary)
                        Picker("Goal", selection: $profileDraft.goal) {
                            ForEach(GoalType.allCases) { goal in
                                Text(goal.title).tag(goal)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    labeledField("Dietary preference", text: $profileDraft.dietaryPreference)

                    HStack(spacing: 12) {
                        labeledNumberField("Calories", value: $profileDraft.calorieTarget)
                        labeledNumberField("Protein", value: $profileDraft.proteinTarget)
                    }

                    HStack(spacing: 12) {
                        labeledNumberField("Carbs", value: $profileDraft.carbTarget)
                        labeledNumberField("Fat", value: $profileDraft.fatTarget)
                    }
                }

                Button("Save Profile") {
                    Task {
                        await viewModel.saveProfile(profileDraft)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private func hydrate() {
        serverURL = viewModel.serverURL
        if let profile = viewModel.profile {
            profileDraft = profile
        }
    }

    private func labeledField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(AppTheme.textSecondary)
            TextField(label, text: text)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white.opacity(0.7))
                )
        }
    }

    private func labeledNumberField(_ label: String, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(AppTheme.textSecondary)
            TextField(label, value: value, format: .number)
                .keyboardType(.numberPad)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white.opacity(0.7))
                )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func labeledDecimalField(_ label: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(AppTheme.textSecondary)
            TextField(label, value: value, format: .number)
                .keyboardType(.decimalPad)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white.opacity(0.7))
                )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold, design: .rounded))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [AppTheme.orange, AppTheme.orangeLight],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            )
            .opacity(configuration.isPressed ? 0.86 : 1)
    }
}
