use serde::Serialize;
use std::path::{Path, PathBuf};
use std::sync::mpsc::{self, Sender};
use std::thread;
use tinyasr::{lid, Event, Models, Session, Word};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LanguageMode {
    Auto,
    Persian,
    English,
}

impl LanguageMode {
    pub fn from_str(s: &str) -> Self {
        match s {
            "fa" => Self::Persian,
            "en" => Self::English,
            _ => Self::Auto,
        }
    }

    pub fn as_str(&self) -> &'static str {
        match self {
            Self::Auto => "auto",
            Self::Persian => "fa",
            Self::English => "en",
        }
    }
}

#[derive(Clone, Debug, Serialize)]
pub struct TranscriptPayload {
    pub committed: String,
    pub partial: String,
    pub full_text: String,
    pub detected_lang: Option<String>,
    pub is_committed: bool,
}

pub enum AsrCommand {
    StartSession(LanguageMode),
    PushAudio(Vec<f32>),
    FinishSession,
    CancelSession,
}

pub struct AsrEngine {
    tx: Sender<AsrCommand>,
}

impl AsrEngine {
    pub fn spawn<FStatus, FUpdate>(on_status: FStatus, on_update: FUpdate) -> Self
    where
        FStatus: Fn(Result<(), String>) + Send + 'static,
        FUpdate: Fn(TranscriptPayload) + Send + 'static,
    {
        let (tx, rx) = mpsc::channel::<AsrCommand>();
        thread::Builder::new()
            .name("voicer-asr".into())
            .spawn(move || run_worker(rx, on_status, on_update))
            .expect("failed to spawn ASR thread");
        Self { tx }
    }

    pub fn start_session(&self, mode: LanguageMode) {
        let _ = self.tx.send(AsrCommand::StartSession(mode));
    }

    pub fn push_audio(&self, samples: Vec<f32>) {
        if !samples.is_empty() {
            let _ = self.tx.send(AsrCommand::PushAudio(samples));
        }
    }

    pub fn finish_session(&self) {
        let _ = self.tx.send(AsrCommand::FinishSession);
    }

    pub fn cancel_session(&self) {
        let _ = self.tx.send(AsrCommand::CancelSession);
    }
}

fn locate_models_dir() -> Option<PathBuf> {
    let mut candidates = Vec::new();
    if let Ok(exe) = std::env::current_exe() {
        if let Some(dir) = exe.parent() {
            candidates.push(dir.join("models"));
            candidates.push(dir.join("resources").join("models"));
        }
    }
    if let Ok(cwd) = std::env::current_dir() {
        candidates.push(cwd.join("models"));
        if let Some(parent) = cwd.parent() {
            candidates.push(parent.join("models"));
        }
    }

    for dir in candidates {
        let vad = dir.join("silero_vad.onnx");
        let en_fa = dir.join("en-fa.tzf");
        let fa = dir.join("fa.tzf");
        if vad.exists() && (en_fa.exists() || fa.exists()) {
            return Some(dir);
        }
    }
    None
}

fn load_model_with_threads(asr_path: &Path, vad_path: &Path) -> Option<Models> {
    if !asr_path.exists() {
        return None;
    }
    match Models::load_file(asr_path, vad_path) {
        Ok(mut m) => {
            let threads = thread::available_parallelism()
                .map(|n| n.get().min(4))
                .unwrap_or(2);
            m.set_threads(threads);
            Some(m)
        }
        Err(e) => {
            eprintln!("[TinyASR] Failed to load {}: {}", asr_path.display(), e);
            None
        }
    }
}

fn run_worker<FStatus, FUpdate>(
    rx: mpsc::Receiver<AsrCommand>,
    on_status: FStatus,
    on_update: FUpdate,
) where
    FStatus: Fn(Result<(), String>),
    FUpdate: Fn(TranscriptPayload),
{
    let dir = match locate_models_dir() {
        Some(d) => d,
        None => {
            on_status(Err("مدل‌های TinyASR در پوشه models پیدا نشدند.".into()));
            return;
        }
    };

    let vad_path = dir.join("silero_vad.onnx");
    let fa_model = load_model_with_threads(&dir.join("fa.tzf"), &vad_path);
    let en_fa_model = load_model_with_threads(&dir.join("en-fa.tzf"), &vad_path);

    let lid_model = std::fs::read(dir.join("tinylid.bin"))
        .ok()
        .and_then(|bytes| lid::Model::from_bytes(&bytes).ok())
        .map(|mut lid| {
            if let Ok(vad_bytes) = std::fs::read(&vad_path) {
                let _ = lid.set_vad(&vad_bytes);
            }
            let threads = thread::available_parallelism()
                .map(|n| n.get().min(4))
                .unwrap_or(2);
            lid.set_threads(threads);
            lid
        });

    if fa_model.is_none() && en_fa_model.is_none() {
        on_status(Err("خطا در بارگذاری فایل‌های مدل TinyASR.".into()));
        return;
    }

    on_status(Ok(()));

    let mut session: Option<Session<'_>> = None;
    let mut mode = LanguageMode::Auto;
    let mut active_lang: Option<String> = None;
    let mut auto_buffer: Vec<f32> = Vec::new();
    let mut last_auto_check: usize = 0;
    let mut committed: Vec<Word> = Vec::new();
    let mut partial: Vec<Word> = Vec::new();

    let open_session = |lang: &str| -> Option<Session<'_>> {
        let model = if lang == "fa" {
            fa_model.as_ref().or(en_fa_model.as_ref())
        } else {
            en_fa_model.as_ref().or(fa_model.as_ref())
        }?;
        Session::new(model, lang, Default::default()).ok()
    };

    while let Ok(cmd) = rx.recv() {
        match cmd {
            AsrCommand::StartSession(new_mode) => {
                session = None;
                mode = new_mode;
                active_lang = None;
                auto_buffer.clear();
                last_auto_check = 0;
                committed.clear();
                partial.clear();

                match mode {
                    LanguageMode::Persian => {
                        session = open_session("fa");
                        active_lang = Some("fa".into());
                    }
                    LanguageMode::English => {
                        session = open_session("en");
                        active_lang = Some("en".into());
                    }
                    LanguageMode::Auto => {
                        if lid_model.is_none() {
                            session = open_session("fa");
                            active_lang = Some("fa".into());
                        }
                    }
                }
            }

            AsrCommand::PushAudio(samples) => {
                if let Some(ref mut s) = session {
                    let events = s.push(&samples);
                    if apply_events(&events, &mut committed, &mut partial) {
                        on_update(make_payload(&committed, &partial, active_lang.clone()));
                    }
                    continue;
                }

                if mode != LanguageMode::Auto {
                    continue;
                }

                auto_buffer.extend_from_slice(&samples);
                let min_samples = 16_000; // 1.0s
                let step_samples = 6_400; // 0.4s
                let max_samples = 40_000; // 2.5s

                if auto_buffer.len() < min_samples
                    || auto_buffer.len().saturating_sub(last_auto_check) < step_samples
                {
                    continue;
                }
                last_auto_check = auto_buffer.len();

                let detected = lid_model
                    .as_ref()
                    .and_then(|lid| lid.detect(&auto_buffer, &["fa", "en"]))
                    .map(|(lang, _)| if lang.starts_with("en") { "en" } else { "fa" });

                let chosen = match detected {
                    Some(l) => Some(l),
                    None if auto_buffer.len() >= max_samples => Some("fa"),
                    None => None,
                };

                if let Some(lang) = chosen {
                    active_lang = Some(lang.into());
                    session = open_session(lang);
                    if let Some(ref mut s) = session {
                        let events = s.push(&auto_buffer);
                        apply_events(&events, &mut committed, &mut partial);
                        on_update(make_payload(&committed, &partial, active_lang.clone()));
                    }
                    auto_buffer.clear();
                }
            }

            AsrCommand::FinishSession => {
                if session.is_none() && !auto_buffer.is_empty() {
                    let lang = lid_model
                        .as_ref()
                        .and_then(|lid| lid.detect(&auto_buffer, &["fa", "en"]))
                        .map(|(l, _)| if l.starts_with("en") { "en" } else { "fa" })
                        .unwrap_or("fa");
                    active_lang = Some(lang.into());
                    session = open_session(lang);
                    if let Some(ref mut s) = session {
                        let events = s.push(&auto_buffer);
                        apply_events(&events, &mut committed, &mut partial);
                    }
                    auto_buffer.clear();
                }

                if let Some(mut s) = session.take() {
                    let events = s.finish();
                    apply_events(&events, &mut committed, &mut partial);
                    on_update(make_payload(&committed, &partial, active_lang.clone()));
                }
            }

            AsrCommand::CancelSession => {
                session = None;
                auto_buffer.clear();
                committed.clear();
                partial.clear();
            }
        }
    }
}

fn apply_events(events: &[Event], committed: &mut Vec<Word>, partial: &mut Vec<Word>) -> bool {
    let mut changed = false;
    for ev in events {
        match ev {
            Event::Commit(words) if !words.is_empty() => {
                committed.extend(words.iter().cloned());
                partial.clear();
                changed = true;
            }
            Event::Replace(words) => {
                *committed = words.clone();
                partial.clear();
                changed = true;
            }
            Event::Partial { open, tail } => {
                partial.clear();
                partial.extend(open.iter().cloned());
                partial.extend(tail.iter().cloned());
                changed = true;
            }
            _ => {}
        }
    }
    changed
}

fn join_words(words: &[Word]) -> String {
    let mut out = String::new();
    for w in words {
        if w.text.is_empty() {
            continue;
        }
        if out.is_empty() || w.join || out.ends_with('\n') {
            out.push_str(&w.text);
        } else {
            out.push(' ');
            out.push_str(&w.text);
        }
    }
    out.trim().to_string()
}

fn make_payload(
    committed: &[Word],
    partial: &[Word],
    detected_lang: Option<String>,
) -> TranscriptPayload {
    let c = join_words(committed);
    let p = join_words(partial);
    let full_text = if c.is_empty() {
        p.clone()
    } else if p.is_empty() {
        c.clone()
    } else {
        format!("{c} {p}")
    };
    let is_committed = p.is_empty() && !c.is_empty();
    TranscriptPayload {
        committed: c,
        partial: p,
        full_text,
        detected_lang,
        is_committed,
    }
}
