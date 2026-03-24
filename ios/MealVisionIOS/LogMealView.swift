import PhotosUI
import SwiftUI
import UIKit

struct LogMealView: View {
    @EnvironmentObject private var viewModel: AppViewModel

    @State private var selectedMealType: MealType = .lunch
    @State private var consumedAt = Date()
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var imageData: Data?
    @State private var previewImage: Image?

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenHeader(
                        eyebrow: "Camera first",
                        title: "Log a plate",
                        subtitle: "Pick a meal photo, set the time, and push it straight through analysis."
                    )
                    mealControls
                    uploadCard
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.top, 24)
                .padding(.bottom, 120)
            }
            .background(Color.clear)
            .toolbar(.hidden, for: .navigationBar)
        }
        .task(id: selectedPhoto) {
            await loadSelectedPhoto()
        }
    }

    private var mealControls: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Meal type", selection: $selectedMealType) {
                    ForEach(MealType.allCases) { type in
                        Text(type.title).tag(type)
                    }
                }
                .pickerStyle(.segmented)

                DatePicker("Consumed at", selection: $consumedAt)
                    .datePickerStyle(.compact)
                    .foregroundStyle(AppTheme.textPrimary)

                Text("Best results come from a clear overhead or 45-degree shot with the full plate visible.")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
    }

    private var uploadCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 16) {
                Text("Meal image")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(AppTheme.textPrimary)

                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(AppTheme.orangeLight.opacity(0.18))
                        .frame(maxWidth: .infinity)
                        .frame(height: 220)
                        .overlay {
                            if let previewImage {
                                previewImage
                                    .resizable()
                                    .scaledToFill()
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            } else {
                                VStack(spacing: 10) {
                                    Image(systemName: "photo.badge.plus")
                                        .font(.system(size: 42))
                                        .foregroundStyle(AppTheme.orange)
                                    Text("Pick a meal image")
                                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                                        .foregroundStyle(AppTheme.textPrimary)
                                    Text("Works with the OpenAI meal analysis backend or the built-in demo mode.")
                                        .multilineTextAlignment(.center)
                                        .foregroundStyle(AppTheme.textSecondary)
                                        .padding(.horizontal, 22)
                                }
                            }
                        }
                }
                .buttonStyle(.plain)

                Button {
                    Task {
                        guard let imageData else {
                            viewModel.errorMessage = "Pick a meal image first."
                            return
                        }
                        await viewModel.submitMeal(
                            imageData: imageData,
                            mealType: selectedMealType,
                            consumedAt: consumedAt
                        )
                    }
                } label: {
                    HStack {
                        if viewModel.isSubmittingMeal {
                            ProgressView()
                                .tint(.white)
                        }
                        Text(viewModel.isSubmittingMeal ? "Analyzing..." : "Analyze Meal")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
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
                    .foregroundStyle(.white)
                }
                .disabled(imageData == nil || viewModel.isSubmittingMeal)
            }
        }
    }

    private func loadSelectedPhoto() async {
        guard let selectedPhoto else { return }
        do {
            if let data = try await selectedPhoto.loadTransferable(type: Data.self) {
                imageData = data
                if let uiImage = UIImage(data: data) {
                    previewImage = Image(uiImage: uiImage)
                }
            }
        } catch {
            viewModel.errorMessage = error.localizedDescription
        }
    }
}
