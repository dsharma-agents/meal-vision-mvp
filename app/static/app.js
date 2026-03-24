const api = {
  async getHealth() {
    return fetch("/api/health").then((res) => res.json());
  },
  async getProfile() {
    return fetch("/api/profile").then((res) => res.json());
  },
  async saveProfile(payload) {
    return fetch("/api/profile", {
      method: "PUT",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload),
    }).then((res) => res.json());
  },
  async getDashboard(day) {
    const query = day ? `?day=${day}` : "";
    return fetch(`/api/dashboard${query}`).then((res) => res.json());
  },
  async analyzeMeal(formData) {
    return fetch("/api/meals/analyze", {
      method: "POST",
      body: formData,
    }).then(async (res) => {
      if (!res.ok) {
        const payload = await res.json();
        throw new Error(payload.detail || "Meal analysis failed");
      }
      return res.json();
    });
  },
};

const els = {
  healthCard: document.querySelector("#health-card"),
  profileForm: document.querySelector("#profile-form"),
  mealForm: document.querySelector("#meal-form"),
  imageInput: document.querySelector('input[name="image"]'),
  imagePreview: document.querySelector("#image-preview"),
  mealStatus: document.querySelector("#meal-status"),
  totals: document.querySelector("#totals"),
  streaks: document.querySelector("#streaks"),
  recommendations: document.querySelector("#recommendations"),
  meals: document.querySelector("#meals"),
  dayPicker: document.querySelector("#day-picker"),
};

function todayLocalDate() {
  return new Date().toISOString().slice(0, 10);
}

function fillForm(form, data) {
  Object.entries(data).forEach(([key, value]) => {
    const input = form.elements.namedItem(key);
    if (input) input.value = value;
  });
}

function metricCard(label, value) {
  return `<div class="metric"><span>${label}</span><strong>${value}</strong></div>`;
}

function renderDashboard(data) {
  els.totals.innerHTML = [
    metricCard("Calories", `${data.totals.calories}`),
    metricCard("Protein", `${Math.round(data.totals.protein_g)} g`),
    metricCard("Carbs", `${Math.round(data.totals.carbs_g)} g`),
    metricCard("Fat", `${Math.round(data.totals.fat_g)} g`),
    metricCard("Remaining kcal", `${data.remaining.calories}`),
    metricCard("Remaining protein", `${Math.round(data.remaining.protein_g)} g`),
    metricCard("Remaining carbs", `${Math.round(data.remaining.carbs_g)} g`),
    metricCard("Remaining fat", `${Math.round(data.remaining.fat_g)} g`),
  ].join("");

  els.streaks.innerHTML = `
    <div class="streak-chip">Logging streak: <strong>${data.streaks.logging_days} days</strong></div>
    <div class="streak-chip">On-target streak: <strong>${data.streaks.on_target_days} days</strong></div>
  `;

  els.recommendations.innerHTML = data.recommendations
    .map(
      (rec) => `
        <article class="recommendation">
          <h3>${rec.title}</h3>
          <p>${rec.reason}</p>
          <ul class="item-list">
            ${rec.meal_ideas.map((idea) => `<li>${idea}</li>`).join("")}
          </ul>
        </article>
      `
    )
    .join("");

  els.meals.innerHTML = data.meals.length
    ? data.meals
        .map(
          (meal) => `
            <article class="meal-card">
              <img src="${meal.image_path}" alt="${meal.meal_type}" />
              <div>
                <h3>${capitalize(meal.meal_type)} • ${new Date(meal.consumed_at).toLocaleString()}</h3>
                <p>${meal.analysis.summary}</p>
                <p><strong>${meal.analysis.totals.calories} kcal</strong> • ${Math.round(meal.analysis.totals.protein_g)}g protein • ${Math.round(meal.analysis.totals.carbs_g)}g carbs • ${Math.round(meal.analysis.totals.fat_g)}g fat</p>
                <ul class="item-list">
                  ${meal.analysis.items
                    .map(
                      (item) =>
                        `<li>${item.name}: ${item.estimated_portion}, ${item.calories} kcal</li>`
                    )
                    .join("")}
                </ul>
                <p class="subtle">Source: ${meal.analysis.source}. ${meal.analysis.assumptions.join(" ")}</p>
              </div>
            </article>
          `
        )
        .join("")
    : `<p class="subtle">No meals logged for this day yet.</p>`;
}

function capitalize(value) {
  return value.charAt(0).toUpperCase() + value.slice(1);
}

async function loadHealth() {
  const health = await api.getHealth();
  els.healthCard.innerHTML = `
    <div>
      <span class="pill">${health.openai_enabled ? "OpenAI analysis enabled" : "Demo analysis mode"}</span>
      <p class="subtle">Model: ${health.model}</p>
    </div>
  `;
}

async function loadProfile() {
  const profile = await api.getProfile();
  fillForm(els.profileForm, profile);
}

async function loadDashboard(day = todayLocalDate()) {
  els.dayPicker.value = day;
  const dashboard = await api.getDashboard(day);
  renderDashboard(dashboard);
}

els.profileForm.addEventListener("submit", async (event) => {
  event.preventDefault();
  const formData = new FormData(els.profileForm);
  const payload = Object.fromEntries(formData.entries());
  ["age", "calorie_target", "protein_target", "carb_target", "fat_target"].forEach((key) => {
    payload[key] = Number(payload[key]);
  });
  ["weight_kg", "height_cm"].forEach((key) => {
    payload[key] = Number(payload[key]);
  });

  await api.saveProfile(payload);
  await loadDashboard(els.dayPicker.value || todayLocalDate());
});

els.imageInput.addEventListener("change", () => {
  const file = els.imageInput.files[0];
  if (!file) {
    els.imagePreview.hidden = true;
    return;
  }
  els.imagePreview.src = URL.createObjectURL(file);
  els.imagePreview.hidden = false;
});

els.mealForm.addEventListener("submit", async (event) => {
  event.preventDefault();
  els.mealStatus.textContent = "Analyzing image and updating your dashboard...";
  const formData = new FormData(els.mealForm);

  try {
    const result = await api.analyzeMeal(formData);
    renderDashboard(result.dashboard);
    els.mealStatus.textContent = `Saved ${result.meal.meal_type} with ${result.meal.analysis.totals.calories} kcal.`;
    els.mealForm.reset();
    els.imagePreview.hidden = true;
  } catch (error) {
    els.mealStatus.textContent = error.message;
  }
});

els.dayPicker.addEventListener("change", async () => {
  await loadDashboard(els.dayPicker.value);
});

async function bootstrap() {
  await loadHealth();
  await loadProfile();
  await loadDashboard();
}

bootstrap();
