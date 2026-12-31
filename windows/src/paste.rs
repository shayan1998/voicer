pub const SYNTHETIC_TAG: usize = 0x564F4943; // "VOIC"

#[cfg(target_os = "windows")]
pub fn capture_foreground_hwnd() -> isize {
    use windows_sys::Win32::UI::WindowsAndMessaging::GetForegroundWindow;
    unsafe { GetForegroundWindow() as isize }
}

#[cfg(not(target_os = "windows"))]
pub fn capture_foreground_hwnd() -> isize {
    0
}

#[cfg(target_os = "windows")]
pub fn restore_foreground_hwnd(hwnd: isize) {
    use windows_sys::Win32::Foundation::HWND;
    use windows_sys::Win32::UI::WindowsAndMessaging::SetForegroundWindow;
    if hwnd != 0 {
        unsafe {
            SetForegroundWindow(hwnd as HWND);
        }
    }
}

#[cfg(not(target_os = "windows"))]
pub fn restore_foreground_hwnd(_hwnd: isize) {}

#[cfg(target_os = "windows")]
pub fn send_backspace() {
    use windows_sys::Win32::UI::Input::KeyboardAndMouse::{
        SendInput, INPUT, INPUT_0, INPUT_KEYBOARD, KEYBDINPUT, KEYEVENTF_KEYUP, VK_BACK,
    };

    let make = |flags: u32| INPUT {
        r#type: INPUT_KEYBOARD,
        Anonymous: INPUT_0 {
            ki: KEYBDINPUT {
                wVk: VK_BACK,
                wScan: 0,
                dwFlags: flags,
                time: 0,
                dwExtraInfo: SYNTHETIC_TAG,
            },
        },
    };

    let inputs = [make(0), make(KEYEVENTF_KEYUP)];
    unsafe {
        SendInput(
            inputs.len() as u32,
            inputs.as_ptr(),
            std::mem::size_of::<INPUT>() as i32,
        );
    }
}

#[cfg(not(target_os = "windows"))]
pub fn send_backspace() {}

pub fn paste_text_into(text: String, target_hwnd: isize) {
    let trimmed = text.trim().to_string();
    if trimmed.is_empty() {
        return;
    }

    std::thread::spawn(move || {
        let saved = arboard::Clipboard::new()
            .ok()
            .and_then(|mut cb| cb.get_text().ok());

        if let Ok(mut cb) = arboard::Clipboard::new() {
            let _ = cb.set_text(trimmed);
        }

        restore_foreground_hwnd(target_hwnd);
        std::thread::sleep(std::time::Duration::from_millis(120));
        send_ctrl_v();

        if let Some(prev) = saved {
            std::thread::sleep(std::time::Duration::from_millis(350));
            if let Ok(mut cb) = arboard::Clipboard::new() {
                let _ = cb.set_text(prev);
            }
        }
    });
}

#[cfg(target_os = "windows")]
fn send_ctrl_v() {
    use windows_sys::Win32::UI::Input::KeyboardAndMouse::{
        SendInput, INPUT, INPUT_0, INPUT_KEYBOARD, KEYBDINPUT, KEYEVENTF_KEYUP, VK_CONTROL,
    };
    const VK_V: u16 = 0x56;

    let make = |vk: u16, flags: u32| INPUT {
        r#type: INPUT_KEYBOARD,
        Anonymous: INPUT_0 {
            ki: KEYBDINPUT {
                wVk: vk,
                wScan: 0,
                dwFlags: flags,
                time: 0,
                dwExtraInfo: SYNTHETIC_TAG,
            },
        },
    };

    let inputs = [
        make(VK_CONTROL, 0),
        make(VK_V, 0),
        make(VK_V, KEYEVENTF_KEYUP),
        make(VK_CONTROL, KEYEVENTF_KEYUP),
    ];
    unsafe {
        SendInput(
            inputs.len() as u32,
            inputs.as_ptr(),
            std::mem::size_of::<INPUT>() as i32,
        );
    }
}

#[cfg(not(target_os = "windows"))]
fn send_ctrl_v() {}
