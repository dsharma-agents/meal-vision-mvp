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
    @State private var draftAnalysis = MealAnalysis(
        summary: "",
        items: [],
        totals: MacroTotals(calories: 0, proteinG: 0, carbsG: 0, fatG: 0),
        assumptions: [],
        source: "draft",
        isFoodImage: true,
        rejectionReason: nil
    )

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenHeader(
                        eyebrow: "Camera first",
                        title: "Log a plate",
                        subtitle: "Pick a meal photo, generate a draft, then tune the nutrition details before saving."
                    )
                    mealControls
                    uploadCard
                    if viewModel.mealDraft != nil {
                        analysisEditorCard
                    }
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
        .onChange(of: viewModel.mealDraft?.imagePath) { _, _ in
            if let draft = viewModel.mealDraft {
                selectedMealType = draft.mealType
                consumedAt = draft.consumedAt
                draftAnalysis = draft.analysis
            }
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
                        await viewModel.analyzeMeal(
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

    private var analysisEditorCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(
                        title: "Review draft",
                        subtitle: "The backend prefilled this meal. Tighten anything that looks off, then save."
                    )

                    draftHero
                }

                TextField("Meal summary", text: $draftAnalysis.summary, axis: .vertical)
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white.opacity(0.72))
                    )

                if !draftAnalysis.assumptions.isEmpty {
                    Text(draftAnalysis.assumptions.joined(separator: " "))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppTheme.textSecondary)
                }

                HStack {
                    Text("Detected items")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(AppTheme.textPrimary)

                    Spacer()

                    Button {
                        draftAnalysis.items.append(
                            FoodItem(
                                name: "",
                                estimatedPortion: "",
                                calories: 0,
                                proteinG: 0,
                                carbsG: 0,
                                fatG: 0,
                                confidence: 1
                            )
                        )
                    } label: {
                        Label("Add Item", systemImage: "plus")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AppTheme.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.white.opacity(0.72))
                            )
                    }
                    .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(draftAnalysis.items.indices, id: \.self) { index in
                        editableItemCard(index: index)
                    }
                }

                totalsRow

                HStack(spacing: 12) {
                    Button("Discard") {
                        viewModel.discardMealDraft()
                    }
                    .buttonStyle(SecondaryButtonStyle())

                    Button {
                        Task {
                            guard var draft = viewModel.mealDraft else { return }
                            draft.mealType = selectedMealType
                            draft.consumedAt = consumedAt
                            draft.analysis = recomputedDraftAnalysis
                            await viewModel.saveMealDraft(draft)
                        }
                    } label: {
                        HStack {
                            if viewModel.isSubmittingMeal {
                                ProgressView()
                                    .tint(.white)
                            }
                            Text(viewModel.isSubmittingMeal ? "Saving..." : "Save Meal")
                        }
                    }
                    .buttonStyle(GradientPrimaryButtonStyle())
                }
            }
        }
    }

    private var draftHero: some View {
        let totals = recomputedDraftAnalysis.totals

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Draft ready")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppTheme.textSecondary)

                    Text("\(totals.calories) kcal")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppTheme.textPrimary)
                }

                Spacer()

                Text(draftAnalysis.source.uppercased())
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AppTheme.textPrimary)
                    )
            }

            HStack(spacing: 10) {
                MacroPill(label: "Protein", value: "\(Int(totals.proteinG.rounded()))g", tint: AppTheme.green)
                MacroPill(label: "Carbs", value: "\(Int(totals.carbsG.rounded()))g", tint: AppTheme.orangeLight)
                MacroPill(label: "Fat", value: "\(Int(totals.fatG.rounded()))g", tint: AppTheme.orange)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.74),
                            AppTheme.cream.opacity(0.94),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
    }

    private func editableItemCard(index: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Item \(index + 1)")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text(confidenceLabel(for: draftAnalysis.items[index].confidence))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppTheme.textSecondary)
                }

                Spacer()

                Button {
                    draftAnalysis.items.remove(at: index)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .padding(10)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.72))
                        )
                }
                .buttonStyle(.plain)
            }

            TextField("Food name", text: $draftAnalysis.items[index].name)
                .textInputAutocapitalization(.words)
                .padding(14)
                .background(inputFill)

            TextField("Estimated portion", text: $draftAnalysis.items[index].estimatedPortion)
                .padding(14)
                .background(inputFill)

            HStack(spacing: 10) {
                editableNumberField("Kcal", value: $draftAnalysis.items[index].calories)
                editableDecimalField("Protein", value: $draftAnalysis.items[index].proteinG)
            }

            HStack(spacing: 10) {
                editableDecimalField("Carbs", value: $draftAnalysis.items[index].carbsG)
                editableDecimalField("Fat", value: $draftAnalysis.items[index].fatG)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.50))
        )
    }

    private var totalsRow: some View {
        let totals = recomputedDraftAnalysis.totals

        return VStack(alignment: .leading, spacing: 10) {
            Text("Updated totals")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AppTheme.textPrimary)

            HStack(spacing: 10) {
                MacroPill(label: "Protein", value: "\(Int(totals.proteinG.rounded()))g", tint: AppTheme.green)
                MacroPill(label: "Carbs", value: "\(Int(totals.carbsG.rounded()))g", tint: AppTheme.orangeLight)
                MacroPill(label: "Fat", value: "\(Int(totals.fatG.rounded()))g", tint: AppTheme.orange)
            }

            Text("\(totals.calories) kcal")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(AppTheme.textPrimary)
        }
    }

    private var recomputedDraftAnalysis: MealAnalysis {
        let items = draftAnalysis.items
        return MealAnalysis(
            summary: draftAnalysis.summary,
            items: items,
            totals: MacroTotals(
                calories: items.reduce(0) { $0 + $1.calories },
                proteinG: items.reduce(0) { $0 + $1.proteinG },
                carbsG: items.reduce(0) { $0 + $1.carbsG },
                fatG: items.reduce(0) { $0 + $1.fatG }
            ),
            assumptions: draftAnalysis.assumptions,
            source: draftAnalysis.source,
            isFoodImage: draftAnalysis.isFoodImage,
            rejectionReason: draftAnalysis.rejectionReason
        )
    }

    private func editableNumberField(_ label: String, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AppTheme.textSecondary)
            TextField(label, value: value, format: .number)
                .keyboardType(.numberPad)
                .padding(14)
                .background(inputFill)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func editableDecimalField(_ label: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AppTheme.textSecondary)
            TextField(label, value: value, format: .number)
                .keyboardType(.decimalPad)
                .padding(14)
                .background(inputFill)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inputFill: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color.white.opacity(0.72))
    }

    private func confidenceLabel(for confidence: Double) -> String {
        switch confidence {
        case ..<0.45:
            return "Low confidence"
        case 0.45..<0.75:
            return "Medium confidence"
        default:
            return "High confidence"
        }
    }

    private func loadSelectedPhoto() async {
        guard let selectedPhoto else { return }
        do {
            if let data = try await selectedPhoto.loadTransferable(type: Data.self) {
                imageData = data
                viewModel.discardMealDraft()
                if let uiImage = UIImage(data: data) {
                    previewImage = Image(uiImage: uiImage)
                }
            }
        } catch {
            viewModel.errorMessage = error.localizedDescription
        }
    }
}

private struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold, design: .rounded))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(AppTheme.textPrimary)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.45 : 0.68))
            )
    }
}

private struct GradientPrimaryButtonStyle: ButtonStyle {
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
