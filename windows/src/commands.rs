#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum VoiceCommand {
    ConfirmAndSend,
    ClearAll,
    DeleteLastWord,
    NewLine,
    Cancel,
}

impl VoiceCommand {
    pub fn toast_message(&self) -> &'static str {
        match self {
            Self::ConfirmAndSend => "✨ ارسال و درج...",
            Self::ClearAll => "✨ متن پاک شد",
            Self::DeleteLastWord => "✨ کلمه آخر حذف شد",
            Self::NewLine => "✨ خط جدید",
            Self::Cancel => "✨ لغو شد",
        }
    }
}

pub struct VoiceCommandMatch {
    pub command: VoiceCommand,
    pub cleaned_text: String,
}

const RULES: &[(&[&str], VoiceCommand)] = &[
    (
        &[
            "همه رو پاک کن",
            "همه را پاک کن",
            "پاکش کن",
            "پاک کن",
            "clear all",
            "delete all",
            "clear text",
        ],
        VoiceCommand::ClearAll,
    ),
    (
        &[
            "کلمه آخر رو پاک کن",
            "کلمه اخر رو پاک کن",
            "حذف کلمه آخر",
            "delete last word",
            "undo",
        ],
        VoiceCommand::DeleteLastWord,
    ),
    (
        &[
            "ارسال کن",
            "تایید کن",
            "تأیید کن",
            "بفرست",
            "بنویس",
            "send it",
            "paste it",
            "submit",
        ],
        VoiceCommand::ConfirmAndSend,
    ),
    (
        &["برو خط بعد", "خط جدید", "خط بعدی", "new line"],
        VoiceCommand::NewLine,
    ),
    (
        &["لغو کن", "کنسل کن", "ببند", "cancel", "close window"],
        VoiceCommand::Cancel,
    ),
];

fn is_punct(c: char) -> bool {
    c.is_whitespace() || ".,!?;:،؛؟…\"'«»()".contains(c)
}

fn normalize(s: &str) -> String {
    s.trim_matches(is_punct)
        .to_lowercase()
        .replace('ي', "ی")
        .replace('ك', "ک")
        .replace('أ', "ا")
        .replace('إ', "ا")
        .replace('ة', "ه")
        .replace('\u{200C}', " ")
        .trim()
        .to_string()
}

pub fn match_command(text: &str) -> Option<VoiceCommandMatch> {
    let trimmed = text.trim_matches(is_punct);
    if trimmed.is_empty() {
        return None;
    }

    // Collect normalized tokens along with their byte start indices in `trimmed`
    let mut tokens: Vec<(String, usize)> = Vec::new();
    let mut start: Option<usize> = None;
    for (i, ch) in trimmed.char_indices() {
        let is_sep = ch.is_whitespace() || ch == '\u{200C}';
        if is_sep {
            if let Some(s) = start.take() {
                let norm = normalize(&trimmed[s..i]);
                if !norm.is_empty() {
                    tokens.push((norm, s));
                }
            }
        } else if start.is_none() {
            start = Some(i);
        }
    }
    if let Some(s) = start {
        let norm = normalize(&trimmed[s..]);
        if !norm.is_empty() {
            tokens.push((norm, s));
        }
    }

    if tokens.is_empty() {
        return None;
    }

    for &(phrases, cmd) in RULES {
        for &phrase in phrases {
            let phrase_tokens: Vec<String> = normalize(phrase)
                .split_whitespace()
                .map(|s| s.to_string())
                .collect();
            if phrase_tokens.is_empty() || tokens.len() < phrase_tokens.len() {
                continue;
            }
            let tail_start = tokens.len() - phrase_tokens.len();
            let matches = tokens[tail_start..]
                .iter()
                .zip(phrase_tokens.iter())
                .all(|((t, _), p)| t == p);
            if matches {
                let cut_byte = tokens[tail_start].1;
                let cleaned = trimmed[..cut_byte]
                    .trim_end_matches(|c: char| c.is_whitespace() || "،,;".contains(c))
                    .to_string();
                return Some(VoiceCommandMatch {
                    command: cmd,
                    cleaned_text: cleaned,
                });
            }
        }
    }

    None
}
