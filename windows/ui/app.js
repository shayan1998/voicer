const { invoke } = window.__TAURI__.core;
const { listen } = window.__TAURI__.event;

const card = document.getElementById("card");
const micBtn = document.getElementById("micBtn");
const orbPulse = document.getElementById("orbPulse");
const micIcon = document.getElementById("micIcon");
const stopIcon = document.getElementById("stopIcon");
const statusText = document.getElementById("statusText");
const detectedBadge = document.getElementById("detectedBadge");
const waveBars = Array.from(document.querySelectorAll("#waveform span"));
const langBtns = Array.from(document.querySelectorAll(".lang-btn"));
const vcBtn = document.getElementById("vcBtn");
const closeBtn = document.getElementById("closeBtn");
const errorBanner = document.getElementById("errorBanner");
const transcript = document.getElementById("transcript");
const toast = document.getElementById("toast");
const chipsRow = document.getElementById("chipsRow");
const hintRow = document.getElementById("hintRow");
const clearBtn = document.getElementById("clearBtn");
const confirmBtn = document.getElementById("confirmBtn");

const waveWeights = [0.35, 0.58, 0.82, 0.96, 1.0, 0.96, 0.82, 0.58, 0.35];
let toastTimer = null;

function isPersian(text, langMode, detectedLang) {
  if (detectedLang) return detectedLang === "fa";
  if (langMode === "fa") return true;
  if (langMode === "en") return false;
  return /[\u0600-\u06FF\uFB50-\uFDFF]/.test(text);
}

function applyState(st) {
  card.classList.toggle("recording", st.is_recording);
  micIcon.classList.toggle("hidden", st.is_recording);
  stopIcon.classList.toggle("hidden", !st.is_recording);

  if (!st.is_model_loaded) {
    statusText.textContent = "در حال بارگذاری مدل...";
    transcript.placeholder = "در حال بارگذاری مدل‌های TinyASR...";
  } else if (st.is_recording) {
    statusText.textContent = "در حال گوش دادن...";
    transcript.placeholder = "در حال گوش دادن... صحبت کنید";
  } else {
    statusText.textContent = "آماده تأیید";
    transcript.placeholder = "برای شروع ضبط دکمه میکروفون را بزنید";
  }

  if (st.language_mode === "auto" && st.detected_lang) {
    detectedBadge.textContent = st.detected_lang === "fa" ? "✨ فارسی" : "✨ English";
    detectedBadge.classList.remove("hidden");
  } else {
    detectedBadge.classList.add("hidden");
  }

  langBtns.forEach((btn) => {
    btn.classList.toggle("active", btn.dataset.lang === st.language_mode);
  });

  vcBtn.classList.toggle("active", st.voice_commands_enabled);
  chipsRow.classList.toggle("hidden", !st.voice_commands_enabled);
  hintRow.classList.toggle("hidden", st.voice_commands_enabled);

  if (st.error) {
    errorBanner.textContent = st.error;
    errorBanner.classList.remove("hidden");
  } else {
    errorBanner.classList.add("hidden");
  }

  if (transcript.value !== st.text) {
    transcript.value = st.text;
  }

  const rtl = isPersian(st.text, st.language_mode, st.detected_lang);
  transcript.style.direction = rtl ? "rtl" : "ltr";
  transcript.style.textAlign = rtl ? "right" : "left";

  const hasText = st.text.trim().length > 0;
  clearBtn.classList.toggle("hidden", !hasText);
  confirmBtn.disabled = !hasText;
}

function updateLevel(level) {
  const active = card.classList.contains("recording");
  const scale = 0.85 + level * 0.45;
  orbPulse.style.transform = `scale(${scale.toFixed(2)})`;
  waveBars.forEach((bar, i) => {
    const h = active ? Math.max(3.5, 4 + level * waveWeights[i] * 11) : 3;
    bar.style.height = `${h.toFixed(1)}px`;
  });
}

function showToast(msg) {
  toast.textContent = msg;
  toast.classList.remove("hidden");
  if (toastTimer) clearTimeout(toastTimer);
  toastTimer = setTimeout(() => toast.classList.add("hidden"), 1400);
}

micBtn.addEventListener("click", () => invoke("toggle_recording"));
closeBtn.addEventListener("click", () => invoke("cancel_popup"));
clearBtn.addEventListener("click", () => invoke("clear_text"));
vcBtn.addEventListener("click", () => invoke("toggle_voice_commands"));
confirmBtn.addEventListener("click", () =>
  invoke("confirm_and_paste", { text: transcript.value })
);

langBtns.forEach((btn) => {
  btn.addEventListener("click", () => invoke("set_language", { mode: btn.dataset.lang }));
});

transcript.addEventListener("input", () => {
  const val = transcript.value;
  invoke("update_text", { text: val });
  const hasText = val.trim().length > 0;
  clearBtn.classList.toggle("hidden", !hasText);
  confirmBtn.disabled = !hasText;
});

document.addEventListener("keydown", (e) => {
  if (e.key === "Escape") {
    e.preventDefault();
    invoke("cancel_popup");
  } else if (e.key === "Enter" && !e.shiftKey) {
    e.preventDefault();
    if (transcript.value.trim().length > 0) {
      invoke("confirm_and_paste", { text: transcript.value });
    }
  }
});

(async () => {
  const initial = await invoke("get_state");
  applyState(initial);
  await listen("voicer-state", (e) => applyState(e.payload));
  await listen("voicer-level", (e) => updateLevel(e.payload));
  await listen("voicer-toast", (e) => showToast(e.payload));
})();
