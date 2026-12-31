#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod asr;
mod audio;
mod commands;
mod hotkey;
mod paste;

use asr::{AsrEngine, LanguageMode};
use audio::AudioCapture;
use commands::{match_command, VoiceCommand};
use hotkey::ShortcutMode;
use serde::Serialize;
use std::sync::{Arc, Mutex};
use tauri::menu::{CheckMenuItem, Menu, MenuItem, PredefinedMenuItem, Submenu};
use tauri::tray::TrayIconBuilder;
use tauri::{AppHandle, Emitter, Manager, State};

#[derive(Clone, Serialize)]
struct UiStatePayload {
    text: String,
    is_recording: bool,
    is_model_loaded: bool,
    language_mode: String,
    detected_lang: Option<String>,
    voice_commands_enabled: bool,
    error: Option<String>,
}

struct SharedState {
    text: String,
    base_text: String,
    is_recording: bool,
    is_model_loaded: bool,
    language_mode: LanguageMode,
    detected_lang: Option<String>,
    voice_commands_enabled: bool,
    error: Option<String>,
    previous_hwnd: isize,
    command_gen: u64,
    audio: AudioCapture,
}

struct AppState {
    inner: Arc<Mutex<SharedState>>,
    asr: Arc<AsrEngine>,
}

fn emit_state(app: &AppHandle, st: &SharedState) {
    let payload = UiStatePayload {
        text: st.text.clone(),
        is_recording: st.is_recording,
        is_model_loaded: st.is_model_loaded,
        language_mode: st.language_mode.as_str().into(),
        detected_lang: st.detected_lang.clone(),
        voice_commands_enabled: st.voice_commands_enabled,
        error: st.error.clone(),
    };
    let _ = app.emit("voicer-state", payload);
}

fn open_popup_and_record(app: &AppHandle, state: &AppState) {
    let hwnd = paste::capture_foreground_hwnd();
    {
        let mut st = state.inner.lock().unwrap();
        st.previous_hwnd = hwnd;
        st.text.clear();
        st.base_text.clear();
        st.detected_lang = None;
        st.error = None;
        st.command_gen = st.command_gen.wrapping_add(1);
        emit_state(app, &st);
    }

    if let Some(win) = app.get_webview_window("main") {
        let _ = win.center();
        let _ = win.show();
        let _ = win.set_focus();
        hotkey::set_popup_visible(true);
    }

    start_recording_impl(app, state);
}

fn start_recording_impl(app: &AppHandle, state: &AppState) {
    let mut st = state.inner.lock().unwrap();
    if !st.is_model_loaded {
        st.error = Some("مدل‌ها هنوز در حال بارگذاری هستند...".into());
        emit_state(app, &st);
        return;
    }

    st.error = None;
    st.base_text = st.text.trim().to_string();
    st.detected_lang = None;
    st.command_gen = st.command_gen.wrapping_add(1);

    let asr_clone = Arc::clone(&state.asr);
    let app_clone = app.clone();
    let mode = st.language_mode;
    asr_clone.start_session(mode);

    match st.audio.start(
        move |samples| {
            asr_clone.push_audio(samples);
        },
        move |level| {
            let _ = app_clone.emit("voicer-level", level);
        },
    ) {
        Ok(()) => {
            st.is_recording = true;
        }
        Err(e) => {
            st.error = Some(e);
            st.is_recording = false;
        }
    }
    emit_state(app, &st);
}

fn stop_recording_impl(app: &AppHandle, state: &AppState) {
    let mut st = state.inner.lock().unwrap();
    st.command_gen = st.command_gen.wrapping_add(1);
    if st.is_recording {
        st.audio.stop();
        st.is_recording = false;
        st.base_text = st.text.trim().to_string();
        state.asr.finish_session();
    }
    let _ = app.emit("voicer-level", 0.0f32);
    emit_state(app, &st);
}

fn close_popup_window(app: &AppHandle) {
    hotkey::set_popup_visible(false);
    if let Some(win) = app.get_webview_window("main") {
        let _ = win.hide();
    }
}

fn execute_confirm_and_paste(app: &AppHandle, state: &AppState, override_text: Option<String>) {
    let (final_text, target_hwnd) = {
        let mut st = state.inner.lock().unwrap();
        st.command_gen = st.command_gen.wrapping_add(1);
        st.audio.stop();
        st.is_recording = false;
        state.asr.cancel_session();
        let txt = override_text.unwrap_or_else(|| st.text.clone());
        let hwnd = st.previous_hwnd;
        emit_state(app, &st);
        (txt, hwnd)
    };
    let _ = app.emit("voicer-level", 0.0f32);
    close_popup_window(app);
    paste::paste_text_into(final_text, target_hwnd);
}

fn execute_cancel(app: &AppHandle, state: &AppState) {
    let target_hwnd = {
        let mut st = state.inner.lock().unwrap();
        st.command_gen = st.command_gen.wrapping_add(1);
        st.audio.stop();
        st.is_recording = false;
        state.asr.cancel_session();
        let hwnd = st.previous_hwnd;
        emit_state(app, &st);
        hwnd
    };
    let _ = app.emit("voicer-level", 0.0f32);
    close_popup_window(app);
    paste::restore_foreground_hwnd(target_hwnd);
}

// MARK: - Tauri IPC Commands

#[tauri::command]
fn get_state(state: State<'_, AppState>) -> UiStatePayload {
    let st = state.inner.lock().unwrap();
    UiStatePayload {
        text: st.text.clone(),
        is_recording: st.is_recording,
        is_model_loaded: st.is_model_loaded,
        language_mode: st.language_mode.as_str().into(),
        detected_lang: st.detected_lang.clone(),
        voice_commands_enabled: st.voice_commands_enabled,
        error: st.error.clone(),
    }
}

#[tauri::command]
fn toggle_recording(app: AppHandle, state: State<'_, AppState>) {
    let is_rec = state.inner.lock().unwrap().is_recording;
    if is_rec {
        stop_recording_impl(&app, &state);
    } else {
        start_recording_impl(&app, &state);
    }
}

#[tauri::command]
fn set_language(app: AppHandle, state: State<'_, AppState>, mode: String) {
    let new_mode = LanguageMode::from_str(&mode);
    let mut st = state.inner.lock().unwrap();
    st.language_mode = new_mode;
    st.detected_lang = None;
    st.command_gen = st.command_gen.wrapping_add(1);
    if st.is_recording {
        st.base_text = st.text.trim().to_string();
        state.asr.start_session(new_mode);
    }
    emit_state(&app, &st);
}

#[tauri::command]
fn toggle_voice_commands(app: AppHandle, state: State<'_, AppState>) {
    let mut st = state.inner.lock().unwrap();
    st.voice_commands_enabled = !st.voice_commands_enabled;
    st.command_gen = st.command_gen.wrapping_add(1);
    emit_state(&app, &st);
}

#[tauri::command]
fn update_text(state: State<'_, AppState>, text: String) {
    let mut st = state.inner.lock().unwrap();
    st.text = text;
    if !st.is_recording {
        st.base_text = st.text.trim().to_string();
    }
}

#[tauri::command]
fn clear_text(app: AppHandle, state: State<'_, AppState>) {
    let mut st = state.inner.lock().unwrap();
    st.command_gen = st.command_gen.wrapping_add(1);
    st.text.clear();
    st.base_text.clear();
    st.detected_lang = None;
    if st.is_recording {
        state.asr.start_session(st.language_mode);
    }
    emit_state(&app, &st);
}

#[tauri::command]
fn confirm_and_paste(app: AppHandle, state: State<'_, AppState>, text: Option<String>) {
    execute_confirm_and_paste(&app, &state, text);
}

#[tauri::command]
fn cancel_popup(app: AppHandle, state: State<'_, AppState>) {
    execute_cancel(&app, &state);
}

fn main() {
    let shared = Arc::new(Mutex::new(SharedState {
        text: String::new(),
        base_text: String::new(),
        is_recording: false,
        is_model_loaded: false,
        language_mode: LanguageMode::Auto,
        detected_lang: None,
        voice_commands_enabled: true,
        error: None,
        previous_hwnd: 0,
        command_gen: 0,
        audio: AudioCapture::new(),
    }));

    tauri::Builder::default()
        .setup(move |app| {
            let handle = app.handle().clone();
            let shared_status = Arc::clone(&shared);
            let handle_status = handle.clone();

            let shared_update = Arc::clone(&shared);
            let handle_update = handle.clone();

            let asr = Arc::new(AsrEngine::spawn(
                move |res| {
                    let mut st = shared_status.lock().unwrap();
                    match res {
                        Ok(()) => {
                            st.is_model_loaded = true;
                            st.error = None;
                        }
                        Err(e) => {
                            st.is_model_loaded = false;
                            st.error = Some(e);
                        }
                    }
                    emit_state(&handle_status, &st);
                },
                move |payload| {
                    let maybe_cmd = {
                        let mut st = shared_update.lock().unwrap();
                        st.detected_lang = payload.detected_lang.clone();
                        let live = &payload.full_text;
                        if st.base_text.is_empty() {
                            st.text = live.clone();
                        } else if live.is_empty() {
                            st.text = st.base_text.clone();
                        } else if st.base_text.ends_with('\n') {
                            st.text = format!("{}{}", st.base_text, live);
                        } else {
                            st.text = format!("{} {}", st.base_text, live);
                        }
                        emit_state(&handle_update, &st);

                        if st.voice_commands_enabled && st.is_recording {
                            if let Some(m) = match_command(live) {
                                st.command_gen = st.command_gen.wrapping_add(1);
                                let gen = st.command_gen;
                                let combined = if st.base_text.is_empty() {
                                    m.cleaned_text
                                } else if m.cleaned_text.is_empty() {
                                    st.base_text.clone()
                                } else if st.base_text.ends_with('\n') {
                                    format!("{}{}", st.base_text, m.cleaned_text)
                                } else {
                                    format!("{} {}", st.base_text, m.cleaned_text)
                                };
                                Some((gen, m.command, combined, payload.is_committed))
                            } else {
                                st.command_gen = st.command_gen.wrapping_add(1);
                                None
                            }
                        } else {
                            None
                        }
                    };

                    if let Some((gen, cmd, cleaned, is_committed)) = maybe_cmd {
                        let h = handle_update.clone();
                        let delay_ms = if is_committed { 150 } else { 650 };
                        std::thread::spawn(move || {
                            std::thread::sleep(std::time::Duration::from_millis(delay_ms));
                            let app_state = h.state::<AppState>();
                            let valid = {
                                let st = app_state.inner.lock().unwrap();
                                st.is_recording && st.voice_commands_enabled && st.command_gen == gen
                            };
                            if !valid {
                                return;
                            }

                            let _ = h.emit("voicer-toast", cmd.toast_message());
                            match cmd {
                                VoiceCommand::ConfirmAndSend => {
                                    {
                                        let mut st = app_state.inner.lock().unwrap();
                                        st.text = cleaned.clone();
                                        emit_state(&h, &st);
                                    }
                                    std::thread::sleep(std::time::Duration::from_millis(160));
                                    execute_confirm_and_paste(&h, &app_state, Some(cleaned));
                                }
                                VoiceCommand::ClearAll => {
                                    let mut st = app_state.inner.lock().unwrap();
                                    st.text.clear();
                                    st.base_text.clear();
                                    st.detected_lang = None;
                                    app_state.asr.start_session(st.language_mode);
                                    emit_state(&h, &st);
                                }
                                VoiceCommand::DeleteLastWord => {
                                    let mut st = app_state.inner.lock().unwrap();
                                    let mut words: Vec<&str> = cleaned.split_whitespace().collect();
                                    words.pop();
                                    let updated = words.join(" ");
                                    st.text = updated.clone();
                                    st.base_text = updated;
                                    app_state.asr.start_session(st.language_mode);
                                    emit_state(&h, &st);
                                }
                                VoiceCommand::NewLine => {
                                    let mut st = app_state.inner.lock().unwrap();
                                    let updated = if cleaned.is_empty() {
                                        String::new()
                                    } else {
                                        format!("{cleaned}\n")
                                    };
                                    st.text = updated.clone();
                                    st.base_text = updated;
                                    app_state.asr.start_session(st.language_mode);
                                    emit_state(&h, &st);
                                }
                                VoiceCommand::Cancel => {
                                    std::thread::sleep(std::time::Duration::from_millis(140));
                                    execute_cancel(&h, &app_state);
                                }
                            }
                        });
                    }
                },
            ));

            app.manage(AppState {
                inner: Arc::clone(&shared),
                asr,
            });

            // Build System Tray Menu
            let open_item = MenuItem::with_id(app, "open", "شروع گفتار به متن (Z + Space)", true, None::<&str>)?;
            let sc_zspace = CheckMenuItem::with_id(app, "sc_zspace", "Z + Space", true, true, None::<&str>)?;
            let sc_altspace = CheckMenuItem::with_id(app, "sc_altspace", "Alt + Space", true, false, None::<&str>)?;
            let sc_altz = CheckMenuItem::with_id(app, "sc_altz", "Alt + Z", true, false, None::<&str>)?;
            let sc_ctrlspace = CheckMenuItem::with_id(app, "sc_ctrlspace", "Ctrl + Space", true, false, None::<&str>)?;
            let sc_menu = Submenu::with_items(
                app,
                "شورت‌کات",
                true,
                &[&sc_zspace, &sc_altspace, &sc_altz, &sc_ctrlspace],
            )?;
            let quit_item = MenuItem::with_id(app, "quit", "خروج از Voicer", true, None::<&str>)?;

            let tray_menu = Menu::with_items(
                app,
                &[
                    &open_item,
                    &PredefinedMenuItem::separator(app)?,
                    &sc_menu,
                    &PredefinedMenuItem::separator(app)?,
                    &quit_item,
                ],
            )?;

            let mut tray_builder = TrayIconBuilder::new()
                .menu(&tray_menu)
                .tooltip("Voicer (Z + Space)");
            if let Some(icon) = app.default_window_icon() {
                tray_builder = tray_builder.icon(icon.clone());
            }

            let sc_items = (sc_zspace, sc_altspace, sc_altz, sc_ctrlspace);
            tray_builder
                .on_menu_event(move |app, event| match event.id.as_ref() {
                    "open" => {
                        let st = app.state::<AppState>();
                        open_popup_and_record(app, &st);
                    }
                    "sc_zspace" => {
                        hotkey::set_shortcut_mode(ShortcutMode::ZSpace);
                        let _ = sc_items.0.set_checked(true);
                        let _ = sc_items.1.set_checked(false);
                        let _ = sc_items.2.set_checked(false);
                        let _ = sc_items.3.set_checked(false);
                    }
                    "sc_altspace" => {
                        hotkey::set_shortcut_mode(ShortcutMode::AltSpace);
                        let _ = sc_items.0.set_checked(false);
                        let _ = sc_items.1.set_checked(true);
                        let _ = sc_items.2.set_checked(false);
                        let _ = sc_items.3.set_checked(false);
                    }
                    "sc_altz" => {
                        hotkey::set_shortcut_mode(ShortcutMode::AltZ);
                        let _ = sc_items.0.set_checked(false);
                        let _ = sc_items.1.set_checked(false);
                        let _ = sc_items.2.set_checked(true);
                        let _ = sc_items.3.set_checked(false);
                    }
                    "sc_ctrlspace" => {
                        hotkey::set_shortcut_mode(ShortcutMode::CtrlSpace);
                        let _ = sc_items.0.set_checked(false);
                        let _ = sc_items.1.set_checked(false);
                        let _ = sc_items.2.set_checked(false);
                        let _ = sc_items.3.set_checked(true);
                    }
                    "quit" => {
                        app.exit(0);
                    }
                    _ => {}
                })
                .build(app)?;

            // Start Global Hotkey Hook (Z + Space default)
            let hk_handle = handle.clone();
            hotkey::start_global_hook(move || {
                let app_state = hk_handle.state::<AppState>();
                let is_vis = hk_handle
                    .get_webview_window("main")
                    .and_then(|w| w.is_visible().ok())
                    .unwrap_or(false);
                if is_vis {
                    let is_rec = app_state.inner.lock().unwrap().is_recording;
                    if is_rec {
                        stop_recording_impl(&hk_handle, &app_state);
                    } else {
                        start_recording_impl(&hk_handle, &app_state);
                    }
                } else {
                    open_popup_and_record(&hk_handle, &app_state);
                }
            });

            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            get_state,
            toggle_recording,
            set_language,
            toggle_voice_commands,
            update_text,
            clear_text,
            confirm_and_paste,
            cancel_popup
        ])
        .run(tauri::generate_context!())
        .expect("error while running Voicer");
}
