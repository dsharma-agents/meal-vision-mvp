import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var viewModel: AppViewModel

    private var dashboard: DashboardResponse? { viewModel.dashboard }
    private var profile: Profile? { dashboard?.profile ?? viewModel.profile }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    heroHeader
                    intakeHeroCard
                    targetPacingSection
                    streakSection
                    recommendationsSection
                    mealsSection
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.top, 24)
                .padding(.bottom, 120)
            }
            .background(Color.clear)
            .toolbar(.hidden, for: .navigationBar)
            .refreshable {
                await viewModel.loadDashboard()
            }
        }
    }

    private var heroHeader: some View {
        ScreenHeader(
            eyebrow: Date.now.formatted(.dateTime.weekday(.wide)),
            title: "Meal Vision",
            subtitle: "A live snapshot of intake, target pacing, and the meals shaping the rest of the day."
        )
    }

    private var intakeHeroCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Daily intake")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppTheme.textSecondary)

                        Text(profile?.name ?? "Guest")
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .foregroundStyle(AppTheme.textPrimary)
                    }

                    Spacer()

                    Text(profile?.goal.title ?? "Fat Loss")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(AppTheme.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            Capsule(style: .continuous)
                                .fill(AppTheme.orangeLight.opacity(0.22))
                        )
                }

                HStack(alignment: .bottom, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(dashboard?.totals.calories ?? 0)")
                            .font(.system(size: 48, weight: .heavy, design: .rounded))
                            .foregroundStyle(AppTheme.textPrimary)
                        Text("kcal consumed today")
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(AppTheme.textSecondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 8) {
                        Text("\(dashboard?.remaining.calories ?? 0)")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle((dashboard?.remaining.calories ?? 0) < 0 ? AppTheme.textPrimary : AppTheme.orange)

                        Text((dashboard?.remaining.calories ?? 0) < 0 ? "over target" : "remaining")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AppTheme.textSecondary)

                        Text(dayStatusText)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(dayStatusColor)
                            )
                    }
                }

                HStack(spacing: 12) {
                    MacroPill(
                        label: "Protein",
                        value: "\(Int((dashboard?.totals.proteinG ?? 0).rounded()))g",
                        tint: AppTheme.green
                    )
                    MacroPill(
                        label: "Carbs",
                        value: "\(Int((dashboard?.totals.carbsG ?? 0).rounded()))g",
                        tint: AppTheme.orangeLight
                    )
                    MacroPill(
                        label: "Fat",
                        value: "\(Int((dashboard?.totals.fatG ?? 0).rounded()))g",
                        tint: AppTheme.orange
                    )
                }

                Text(summaryLine)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
    }

    private var targetPacingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Target pacing", subtitle: "How today is tracking against your plan")

            VStack(spacing: 12) {
                ProgressMetricCard(
                    label: "Calories",
                    consumed: Double(dashboard?.totals.calories ?? 0),
                    target: Double(profile?.calorieTarget ?? 0),
                    remainingLabel: remainingText(remaining: Double(dashboard?.remaining.calories ?? 0), unit: "kcal"),
                    tint: AppTheme.orange
                )

                ProgressMetricCard(
                    label: "Protein",
                    consumed: dashboard?.totals.proteinG ?? 0,
                    target: Double(profile?.proteinTarget ?? 0),
                    remainingLabel: remainingText(remaining: dashboard?.remaining.proteinG ?? 0, unit: "g"),
                    tint: AppTheme.green
                )

                ProgressMetricCard(
                    label: "Carbs",
                    consumed: dashboard?.totals.carbsG ?? 0,
                    target: Double(profile?.carbTarget ?? 0),
                    remainingLabel: remainingText(remaining: dashboard?.remaining.carbsG ?? 0, unit: "g"),
                    tint: AppTheme.orangeLight
                )

                ProgressMetricCard(
                    label: "Fat",
                    consumed: dashboard?.totals.fatG ?? 0,
                    target: Double(profile?.fatTarget ?? 0),
                    remainingLabel: remainingText(remaining: dashboard?.remaining.fatG ?? 0, unit: "g"),
                    tint: AppTheme.textPrimary
                )
            }
        }
    }

    private var streakSection: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Momentum", subtitle: "Consistency matters more than perfect days")

                HStack(spacing: 12) {
                    StreakCard(
                        title: "Logging",
                        value: "\(dashboard?.streaks.loggingDays ?? 0) days",
                        tint: AppTheme.orange
                    )
                    StreakCard(
                        title: "On target",
                        value: "\(dashboard?.streaks.onTargetDays ?? 0) days",
                        tint: AppTheme.green
                    )
                }
            }
        }
    }

    private var recommendationsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Next moves", subtitle: "Recommendations based on what you have already eaten")

            if let recommendations = dashboard?.recommendations, !recommendations.isEmpty {
                ForEach(recommendations) { recommendation in
                    GlassCard {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(recommendation.title)
                                        .font(.system(size: 22, weight: .bold, design: .rounded))
                                        .foregroundStyle(AppTheme.textPrimary)

                                    Text(recommendation.reason)
                                        .foregroundStyle(AppTheme.textSecondary)
                                }

                                Spacer()

                                Image(systemName: "sparkles")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(AppTheme.orange)
                                    .padding(12)
                                    .background(
                                        Circle()
                                            .fill(AppTheme.orangeLight.opacity(0.18))
                                    )
                            }

                            ForEach(recommendation.mealIdeas, id: \.self) { idea in
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "leaf.fill")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(AppTheme.green)
                                        .padding(.top, 4)
                                    Text(idea)
                                        .foregroundStyle(AppTheme.textPrimary)
                                }
                            }
                        }
                    }
                }
            } else {
                placeholderCard(text: "Log your first meal to unlock evening and morning recommendations.")
            }
        }
    }

    private var mealsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Meal timeline", subtitle: "The plates that make up today")

            if let meals = dashboard?.meals, !meals.isEmpty {
                ForEach(meals) { meal in
                    MealCard(meal: meal)
                }
            } else {
                placeholderCard(text: "No meals logged yet.")
            }
        }
    }

    private var summaryLine: String {
        let mealCount = dashboard?.meals.count ?? 0
        let target = profile?.calorieTarget ?? 0
        let consumed = dashboard?.totals.calories ?? 0
        return "\(mealCount) meals logged. \(consumed) of \(target) kcal accounted for today."
    }

    private var dayStatusText: String {
        let ratio = completionRatio(consumed: Double(dashboard?.totals.calories ?? 0), target: Double(profile?.calorieTarget ?? 0))
        switch ratio {
        case ..<0.75:
            return "Under"
        case 0.75..<1.05:
            return "On Track"
        case 1.05..<1.2:
            return "High"
        default:
            return "Over"
        }
    }

    private var dayStatusColor: Color {
        switch dayStatusText {
        case "On Track":
            return AppTheme.green
        case "Under":
            return AppTheme.orangeLight
        default:
            return AppTheme.textPrimary
        }
    }

    private func completionRatio(consumed: Double, target: Double) -> Double {
        guard target > 0 else { return 0 }
        return consumed / target
    }

    private func remainingText(remaining: Double, unit: String) -> String {
        let rounded = Int(remaining.rounded())
        if rounded >= 0 {
            return "\(rounded)\(unit) left"
        }
        return "\(-rounded)\(unit) over"
    }

    private func placeholderCard(text: String) -> some View {
        GlassCard {
            Text(text)
                .foregroundStyle(AppTheme.textSecondary)
        }
    }
}

private struct ProgressMetricCard: View {
    let label: String
    let consumed: Double
    let target: Double
    let remainingLabel: String
    let tint: Color

    private var progress: Double {
        guard target > 0 else { return 0 }
        return min(consumed / target, 1.25)
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(label)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AppTheme.textPrimary)
                        Text(remainingLabel)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppTheme.textSecondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        Text("\(Int(consumed.rounded()))")
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .foregroundStyle(tint)
                        Text("of \(Int(target.rounded()))")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.55))

                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [tint.opacity(0.82), tint],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(proxy.size.width * progress, 18))
                    }
                }
                .frame(height: 14)
            }
        }
    }
}

private struct StreakCard: View {
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AppTheme.textSecondary)
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(tint.opacity(0.12))
        )
    }
}

private struct MealCard: View {
    @EnvironmentObject private var viewModel: AppViewModel
    let meal: StoredMeal

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 16) {
                if let url = viewModel.imageURL(for: meal.imagePath) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                        default:
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(AppTheme.orangeLight.opacity(0.16))
                                .overlay {
                                    Image(systemName: "fork.knife.circle.fill")
                                        .font(.system(size: 36))
                                        .foregroundStyle(AppTheme.orange)
                                }
                        }
                    }
                    .frame(height: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                }

                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(meal.mealType.title)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(AppTheme.textPrimary)

                        Text(meal.consumedAt.formatted(date: .abbreviated, time: .shortened))
                            .foregroundStyle(AppTheme.textSecondary)

                        HStack(spacing: 8) {
                            nutrientBadge("\(Int(meal.analysis.totals.proteinG.rounded()))g P", tint: AppTheme.green)
                            nutrientBadge("\(Int(meal.analysis.totals.carbsG.rounded()))g C", tint: AppTheme.orangeLight)
                            nutrientBadge("\(Int(meal.analysis.totals.fatG.rounded()))g F", tint: AppTheme.orange)
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 6) {
                        Text("\(meal.analysis.totals.calories) kcal")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(AppTheme.orange)

                        Text(meal.analysis.source.uppercased())
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }

                Text(meal.analysis.summary)
                    .foregroundStyle(AppTheme.textPrimary)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(meal.analysis.items) { item in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                                    .foregroundStyle(AppTheme.textPrimary)

                                Text(item.estimatedPortion)
                                    .foregroundStyle(AppTheme.textSecondary)
                            }

                            Spacer()

                            Text("\(item.calories) kcal")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(AppTheme.textPrimary)
                        }
                    }
                }

                if !meal.analysis.assumptions.isEmpty {
                    Text(meal.analysis.assumptions.joined(separator: " "))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppTheme.textSecondary)
                }
            }
        }
    }

    private func nutrientBadge(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(AppTheme.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.16))
            )
    }
}
