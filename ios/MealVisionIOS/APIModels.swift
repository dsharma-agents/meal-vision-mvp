import Foundation

enum MealType: String, Codable, CaseIterable, Identifiable {
    case breakfast
    case lunch
    case dinner
    case snack

    var id: String { rawValue }

    var title: String {
        rawValue.capitalized
    }
}

enum GoalType: String, Codable, CaseIterable, Identifiable {
    case fatLoss = "fat_loss"
    case maintenance
    case muscleGain = "muscle_gain"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fatLoss:
            return "Fat Loss"
        case .maintenance:
            return "Maintenance"
        case .muscleGain:
            return "Muscle Gain"
        }
    }
}

struct MacroTotals: Codable {
    let calories: Int
    let proteinG: Double
    let carbsG: Double
    let fatG: Double
}

struct FoodItem: Codable, Identifiable {
    let name: String
    let estimatedPortion: String
    let calories: Int
    let proteinG: Double
    let carbsG: Double
    let fatG: Double
    let confidence: Double

    var id: String {
        "\(name)-\(estimatedPortion)-\(calories)"
    }
}

struct MealAnalysis: Codable {
    let summary: String
    let items: [FoodItem]
    let totals: MacroTotals
    let assumptions: [String]
    let source: String
}

struct Profile: Codable {
    var name: String
    var age: Int
    var weightKg: Double
    var heightCm: Double
    var goal: GoalType
    var calorieTarget: Int
    var proteinTarget: Int
    var carbTarget: Int
    var fatTarget: Int
    var dietaryPreference: String
}

struct StoredMeal: Codable, Identifiable {
    let id: Int
    let mealType: MealType
    let consumedAt: Date
    let imagePath: String
    let analysis: MealAnalysis
}

struct Recommendation: Codable, Identifiable {
    let title: String
    let reason: String
    let mealIdeas: [String]

    var id: String {
        title
    }
}

struct Streaks: Codable {
    let loggingDays: Int
    let onTargetDays: Int
}

struct DashboardResponse: Codable {
    let date: String
    let profile: Profile
    let totals: MacroTotals
    let meals: [StoredMeal]
    let streaks: Streaks
    let recommendations: [Recommendation]
    let remaining: MacroTotals
}

struct AnalyzeMealResponse: Codable {
    let meal: StoredMeal
    let dashboard: DashboardResponse
}
