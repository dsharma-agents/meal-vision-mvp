import Foundation
import SwiftUI

@MainActor
final class AppViewModel: ObservableObject {
    @Published var dashboard: DashboardResponse?
    @Published var profile: Profile?
    @Published var isLoading = false
    @Published var isSubmittingMeal = false
    @Published var mealDraft: AnalyzeMealDraftResponse?
    @Published var errorMessage: String?
    @Published var serverURL: String

    private let client = APIClient()
    private let defaults = UserDefaults.standard

    init() {
        self.serverURL = defaults.string(forKey: "mealvision.serverURL") ?? "http://127.0.0.1:8000"
        Task {
            await bootstrap()
        }
    }

    func bootstrap() async {
        isLoading = true
        defer { isLoading = false }
        await loadProfile()
        await loadDashboard()
    }

    func loadProfile() async {
        do {
            profile = try await client.fetchProfile(baseURL: serverURL)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadDashboard(day: String? = nil) async {
        do {
            dashboard = try await client.fetchDashboard(day: day, baseURL: serverURL)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveProfile(_ profile: Profile) async {
        isLoading = true
        defer { isLoading = false }

        do {
            let saved = try await client.updateProfile(profile, baseURL: serverURL)
            self.profile = saved
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func updateServerURL(_ value: String) async {
        let normalized = normalizeServerURL(value)
        serverURL = normalized
        defaults.set(normalized, forKey: "mealvision.serverURL")
        await bootstrap()
    }

    func analyzeMeal(imageData: Data, mealType: MealType, consumedAt: Date) async {
        isSubmittingMeal = true
        defer { isSubmittingMeal = false }

        do {
            let draft = try await client.analyzeMeal(
                baseURL: serverURL,
                imageData: imageData,
                fileName: "meal.jpg",
                mealType: mealType,
                consumedAt: consumedAt
            )
            mealDraft = draft
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveMealDraft(_ draft: AnalyzeMealDraftResponse) async {
        isSubmittingMeal = true
        defer { isSubmittingMeal = false }

        do {
            let response = try await client.saveMeal(
                SaveMealRequest(
                    mealType: draft.mealType,
                    consumedAt: draft.consumedAt,
                    imagePath: draft.imagePath,
                    analysis: draft.analysis
                ),
                baseURL: serverURL
            )
            dashboard = response.dashboard
            mealDraft = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func discardMealDraft() {
        mealDraft = nil
    }

    func imageURL(for path: String) -> URL? {
        guard let base = URL(string: serverURL) else { return nil }
        return URL(string: path, relativeTo: base)
    }

    private func normalizeServerURL(_ rawValue: String) -> String {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "http://127.0.0.1:8000" }
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return trimmed
        }
        return "http://\(trimmed)"
    }
}
