use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{SampleFormat, Stream};

pub struct AudioCapture {
    stream: Option<Stream>,
}

// Stream is created and dropped on the same controller lock
unsafe impl Send for AudioCapture {}

impl AudioCapture {
    pub fn new() -> Self {
        Self { stream: None }
    }

    pub fn start<FSamples, FLevel>(
        &mut self,
        on_samples: FSamples,
        on_level: FLevel,
    ) -> Result<(), String>
    where
        FSamples: Fn(Vec<f32>) + Send + 'static,
        FLevel: Fn(f32) + Send + 'static,
    {
        self.stop();

        let host = cpal::default_host();
        let device = host
            .default_input_device()
            .ok_or_else(|| "میکروفون پیش‌فرض پیدا نشد.".to_string())?;
        let config = device
            .default_input_config()
            .map_err(|e| format!("خطا در خواندن تنظیمات میکروفون: {e}"))?;

        let channels = config.channels() as usize;
        let in_rate = config.sample_rate().0;
        let sample_format = config.sample_format();
        let stream_config: cpal::StreamConfig = config.into();

        let err_fn = |err| eprintln!("[AudioCapture] stream error: {err}");

        let stream = match sample_format {
            SampleFormat::F32 => device.build_input_stream(
                &stream_config,
                move |data: &[f32], _| {
                    process_mono_resample(data, channels, in_rate, &on_samples, &on_level);
                },
                err_fn,
                None,
            ),
            SampleFormat::I16 => device.build_input_stream(
                &stream_config,
                move |data: &[i16], _| {
                    let f32_buf: Vec<f32> = data.iter().map(|&s| s as f32 / 32768.0).collect();
                    process_mono_resample(&f32_buf, channels, in_rate, &on_samples, &on_level);
                },
                err_fn,
                None,
            ),
            SampleFormat::U16 => device.build_input_stream(
                &stream_config,
                move |data: &[u16], _| {
                    let f32_buf: Vec<f32> =
                        data.iter().map(|&s| (s as f32 - 32768.0) / 32768.0).collect();
                    process_mono_resample(&f32_buf, channels, in_rate, &on_samples, &on_level);
                },
                err_fn,
                None,
            ),
            other => return Err(format!("فرمت صوتی پشتیبانی نشده: {other:?}")),
        }
        .map_err(|e| format!("خطا در شروع ضبط میکروفون: {e}"))?;

        stream
            .play()
            .map_err(|e| format!("خطا در فعال‌سازی میکروفون: {e}"))?;

        self.stream = Some(stream);
        Ok(())
    }

    pub fn stop(&mut self) {
        self.stream = None;
    }
}

fn process_mono_resample<FSamples, FLevel>(
    interleaved: &[f32],
    channels: usize,
    in_rate: u32,
    on_samples: &FSamples,
    on_level: &FLevel,
) where
    FSamples: Fn(Vec<f32>),
    FLevel: Fn(f32),
{
    if interleaved.is_empty() || channels == 0 {
        return;
    }

    let frames = interleaved.len() / channels;
    let mut mono = Vec::with_capacity(frames);
    for f in 0..frames {
        let mut sum = 0.0f32;
        for c in 0..channels {
            sum += interleaved[f * channels + c];
        }
        mono.push(sum / channels as f32);
    }

    let resampled = if in_rate == 16_000 {
        mono
    } else {
        linear_resample(&mono, in_rate, 16_000)
    };

    if resampled.is_empty() {
        return;
    }

    let sum_sq: f32 = resampled.iter().map(|s| s * s).sum();
    let rms = (sum_sq / resampled.len() as f32).sqrt();
    let level = (rms * 6.0).clamp(0.0, 1.0);

    on_samples(resampled);
    on_level(level);
}

fn linear_resample(input: &[f32], in_rate: u32, out_rate: u32) -> Vec<f32> {
    if input.is_empty() || in_rate == 0 {
        return Vec::new();
    }
    let ratio = in_rate as f64 / out_rate as f64;
    let out_len = ((input.len() as f64) / ratio).floor() as usize;
    let mut out = Vec::with_capacity(out_len);
    for i in 0..out_len {
        let pos = i as f64 * ratio;
        let idx = pos.floor() as usize;
        let frac = (pos - idx as f64) as f32;
        let s0 = input[idx.min(input.len() - 1)];
        let s1 = input[(idx + 1).min(input.len() - 1)];
        out.push(s0 + (s1 - s0) * frac);
    }
    out
}
