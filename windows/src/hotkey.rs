use std::sync::atomic::{AtomicBool, AtomicU8, Ordering};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum ShortcutMode {
    ZSpace = 0,
    AltSpace = 1,
    AltZ = 2,
    CtrlSpace = 3,
}

impl ShortcutMode {
    pub fn from_u8(v: u8) -> Self {
        match v {
            1 => Self::AltSpace,
            2 => Self::AltZ,
            3 => Self::CtrlSpace,
            _ => Self::ZSpace,
        }
    }

    pub fn from_str(s: &str) -> Self {
        match s {
            "alt+space" => Self::AltSpace,
            "alt+z" => Self::AltZ,
            "ctrl+space" => Self::CtrlSpace,
            _ => Self::ZSpace,
        }
    }
}

static ACTIVE_SHORTCUT: AtomicU8 = AtomicU8::new(0);
static POPUP_VISIBLE: AtomicBool = AtomicBool::new(false);

pub fn set_shortcut_mode(mode: ShortcutMode) {
    ACTIVE_SHORTCUT.store(mode as u8, Ordering::SeqCst);
}

pub fn set_popup_visible(visible: bool) {
    POPUP_VISIBLE.store(visible, Ordering::SeqCst);
}

#[cfg(target_os = "windows")]
pub fn start_global_hook<F: Fn() + Send + Sync + 'static>(on_trigger: F) {
    use std::sync::OnceLock;
    use std::time::Instant;
    use windows_sys::Win32::Foundation::{LPARAM, LRESULT, WPARAM};
    use windows_sys::Win32::System::LibraryLoader::GetModuleHandleW;
    use windows_sys::Win32::UI::Input::KeyboardAndMouse::{
        GetAsyncKeyState, VK_CONTROL, VK_MENU, VK_SHIFT, VK_SPACE,
    };
    use windows_sys::Win32::UI::WindowsAndMessaging::{
        CallNextHookEx, DispatchMessageW, GetMessageW, SetWindowsHookExW, TranslateMessage,
        KBDLLHOOKSTRUCT, MSG, WH_KEYBOARD_LL, WM_KEYDOWN, WM_KEYUP, WM_SYSKEYDOWN, WM_SYSKEYUP,
    };

    const VK_Z: u32 = 0x5A;
    static CALLBACK: OnceLock<Box<dyn Fn() + Send + Sync>> = OnceLock::new();
    let _ = CALLBACK.set(Box::new(on_trigger));

    static IS_Z_DOWN: AtomicBool = AtomicBool::new(false);
    static SWALLOWED_Z_CHORD: AtomicBool = AtomicBool::new(false);
    static Z_DOWN_MS: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);
    static START_TIME: OnceLock<Instant> = OnceLock::new();
    let _ = START_TIME.set(Instant::now());

    unsafe extern "system" fn hook_proc(code: i32, wparam: WPARAM, lparam: LPARAM) -> LRESULT {
        if code >= 0 {
            let kb = &*(lparam as *const KBDLLHOOKSTRUCT);
            // Ignore synthetic events injected by PasteHelper
            if kb.dwExtraInfo == crate::paste::SYNTHETIC_TAG {
                return CallNextHookEx(std::ptr::null_mut(), code, wparam, lparam);
            }

            let vk = kb.vkCode;
            let is_down = wparam as u32 == WM_KEYDOWN || wparam as u32 == WM_SYSKEYDOWN;
            let is_up = wparam as u32 == WM_KEYUP || wparam as u32 == WM_SYSKEYUP;

            let ctrl = (GetAsyncKeyState(VK_CONTROL as i32) as u16 & 0x8000) != 0;
            let alt = (GetAsyncKeyState(VK_MENU as i32) as u16 & 0x8000) != 0;
            let shift = (GetAsyncKeyState(VK_SHIFT as i32) as u16 & 0x8000) != 0;
            let no_mods = !ctrl && !alt && !shift;

            let mode = ShortcutMode::from_u8(ACTIVE_SHORTCUT.load(Ordering::SeqCst));

            match mode {
                ShortcutMode::ZSpace => {
                    if vk == VK_Z {
                        if is_down {
                            if SWALLOWED_Z_CHORD.load(Ordering::SeqCst) {
                                return 1;
                            }
                            if no_mods && !IS_Z_DOWN.load(Ordering::SeqCst) {
                                IS_Z_DOWN.store(true, Ordering::SeqCst);
                                let now = START_TIME
                                    .get()
                                    .map(|t| t.elapsed().as_millis() as u64)
                                    .unwrap_or(0);
                                Z_DOWN_MS.store(now, Ordering::SeqCst);
                            }
                        } else if is_up {
                            IS_Z_DOWN.store(false, Ordering::SeqCst);
                            if SWALLOWED_Z_CHORD.swap(false, Ordering::SeqCst) {
                                return 1;
                            }
                        }
                    } else if vk == VK_SPACE as u32 {
                        if is_down && no_mods && IS_Z_DOWN.load(Ordering::SeqCst) {
                            let now = START_TIME
                                .get()
                                .map(|t| t.elapsed().as_millis() as u64)
                                .unwrap_or(0);
                            let elapsed = now.saturating_sub(Z_DOWN_MS.load(Ordering::SeqCst));
                            if elapsed < 650 {
                                SWALLOWED_Z_CHORD.store(true, Ordering::SeqCst);
                                let was_visible = POPUP_VISIBLE.load(Ordering::SeqCst);
                                std::thread::spawn(move || {
                                    if !was_visible {
                                        crate::paste::send_backspace();
                                    }
                                    if let Some(cb) = CALLBACK.get() {
                                        cb();
                                    }
                                });
                                return 1;
                            }
                        } else if is_up && SWALLOWED_Z_CHORD.load(Ordering::SeqCst) {
                            return 1;
                        }
                    }
                }
                ShortcutMode::AltSpace => {
                    if is_down && vk == VK_SPACE as u32 && alt && !ctrl && !shift {
                        std::thread::spawn(|| {
                            if let Some(cb) = CALLBACK.get() {
                                cb();
                            }
                        });
                        return 1;
                    }
                }
                ShortcutMode::AltZ => {
                    if is_down && vk == VK_Z && alt && !ctrl && !shift {
                        std::thread::spawn(|| {
                            if let Some(cb) = CALLBACK.get() {
                                cb();
                            }
                        });
                        return 1;
                    }
                }
                ShortcutMode::CtrlSpace => {
                    if is_down && vk == VK_SPACE as u32 && ctrl && !alt && !shift {
                        std::thread::spawn(|| {
                            if let Some(cb) = CALLBACK.get() {
                                cb();
                            }
                        });
                        return 1;
                    }
                }
            }
        }
        CallNextHookEx(std::ptr::null_mut(), code, wparam, lparam)
    }

    std::thread::Builder::new()
        .name("voicer-hotkey".into())
        .spawn(|| unsafe {
            let hmod = GetModuleHandleW(std::ptr::null());
            let hook = SetWindowsHookExW(WH_KEYBOARD_LL, Some(hook_proc), hmod, 0);
            if hook.is_null() {
                eprintln!("[Hotkey] Failed to install WH_KEYBOARD_LL hook");
                return;
            }
            let mut msg: MSG = std::mem::zeroed();
            while GetMessageW(&mut msg, std::ptr::null_mut(), 0, 0) > 0 {
                TranslateMessage(&msg);
                DispatchMessageW(&msg);
            }
        })
        .expect("failed to spawn hotkey thread");
}

#[cfg(not(target_os = "windows"))]
pub fn start_global_hook<F: Fn() + Send + Sync + 'static>(_on_trigger: F) {}
