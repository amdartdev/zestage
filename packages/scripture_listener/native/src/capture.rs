use std::sync::{Arc, Mutex};

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{SampleFormat, Stream, StreamConfig};

use crate::resampler::StreamingMonoResampler;
use crate::ring_buffer::SpscAudioRingBuffer;

#[derive(Clone, Debug)]
pub struct AudioDeviceInfo {
    pub name: String,
    pub is_default: bool,
    pub is_loopback: bool,
    pub sample_rate: u32,
    pub channels: u16,
}

fn json_escape(input: &str) -> String {
    let mut out = String::with_capacity(input.len() + 4);
    for ch in input.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push(' '),
            c => out.push(c),
        }
    }
    out
}

/// Lists available microphone inputs and (on Windows WASAPI) output loopback
/// devices as a JSON array.
pub fn list_audio_devices_json(include_loopback: bool) -> String {
    let host = cpal::default_host();
    let default_in = host
        .default_input_device()
        .and_then(|d| d.name().ok());
    let default_out = host
        .default_output_device()
        .and_then(|d| d.name().ok());

    let mut devices = Vec::<AudioDeviceInfo>::new();

    if let Ok(inputs) = host.input_devices() {
        for dev in inputs {
            if let Ok(name) = dev.name() {
                if let Ok(cfg) = dev.default_input_config() {
                    devices.push(AudioDeviceInfo {
                        is_default: default_in.as_deref() == Some(name.as_str()),
                        name,
                        is_loopback: false,
                        sample_rate: cfg.sample_rate().0,
                        channels: cfg.channels(),
                    });
                }
            }
        }
    }

    if include_loopback {
        if let Ok(outputs) = host.output_devices() {
            for dev in outputs {
                if let Ok(name) = dev.name() {
                    if let Ok(cfg) = dev.default_output_config() {
                        devices.push(AudioDeviceInfo {
                            is_default: default_out.as_deref() == Some(name.as_str()),
                            name,
                            is_loopback: true,
                            sample_rate: cfg.sample_rate().0,
                            channels: cfg.channels(),
                        });
                    }
                }
            }
        }
    }

    let mut json = String::from("[");
    for (idx, d) in devices.iter().enumerate() {
        if idx > 0 {
            json.push(',');
        }
        json.push_str(&format!(
            "{{\"name\":\"{}\",\"isDefault\":{},\"isLoopback\":{},\"sampleRate\":{},\"channels\":{}}}",
            json_escape(&d.name),
            d.is_default,
            d.is_loopback,
            d.sample_rate,
            d.channels,
        ));
    }
    json.push(']');
    json
}

/// Owns an active OS audio capture stream pushing resampled 16 kHz mono float
/// samples directly into the wait-free [SpscAudioRingBuffer].
pub struct ActiveAudioCapture {
    _stream: Stream,
}

// SAFETY: Stream is only started/stopped/dropped under the engine's control on
// the owner thread and never shared concurrently across threads.
unsafe impl Send for ActiveAudioCapture {}

impl ActiveAudioCapture {
    pub fn start(
        ring: Arc<SpscAudioRingBuffer>,
        device_name: Option<&str>,
        loopback: bool,
    ) -> Result<Self, String> {
        let host = cpal::default_host();

        let (device, supported_config) = if loopback {
            let dev = if let Some(target) = device_name {
                host.output_devices()
                    .map_err(|e| e.to_string())?
                    .find(|d| d.name().ok().as_deref() == Some(target))
                    .ok_or_else(|| format!("Loopback device not found: {target}"))?
            } else {
                host.default_output_device()
                    .ok_or_else(|| "No default output device for loopback capture".to_string())?
            };
            let cfg = dev
                .default_output_config()
                .map_err(|e| format!("Output config error: {e}"))?;
            (dev, cfg)
        } else {
            let dev = if let Some(target) = device_name {
                host.input_devices()
                    .map_err(|e| e.to_string())?
                    .find(|d| d.name().ok().as_deref() == Some(target))
                    .ok_or_else(|| format!("Input device not found: {target}"))?
            } else {
                host.default_input_device()
                    .ok_or_else(|| "No default microphone input device".to_string())?
            };
            let cfg = dev
                .default_input_config()
                .map_err(|e| format!("Input config error: {e}"))?;
            (dev, cfg)
        };

        let sample_rate = supported_config.sample_rate().0;
        let channels = supported_config.channels();
        let stream_config: StreamConfig = supported_config.clone().into();
        let resampler = Arc::new(Mutex::new((
            StreamingMonoResampler::new(sample_rate, 16_000, channels),
            Vec::<f32>::with_capacity(4096),
            Vec::<i16>::with_capacity(4096),
        )));

        let err_fn = |err| {
            eprintln!("[scripture_listener_native] audio stream error: {err}");
        };

        let stream = match supported_config.sample_format() {
            SampleFormat::F32 => {
                let ring_cb = Arc::clone(&ring);
                let res_cb = Arc::clone(&resampler);
                device
                    .build_input_stream(
                        &stream_config,
                        move |data: &[f32], _| {
                            if let Ok(mut guard) = res_cb.try_lock() {
                                let (ref mut res, ref mut out_f32, ref mut tmp_i16) = *guard;
                                tmp_i16.clear();
                                tmp_i16.extend(
                                    data.iter()
                                        .map(|&s| (s.clamp(-1.0, 1.0) * 32767.0) as i16),
                                );
                                out_f32.clear();
                                res.push_interleaved_pcm16(tmp_i16, out_f32);
                                ring_cb.push_slice(out_f32);
                            }
                        },
                        err_fn,
                        None,
                    )
                    .map_err(|e| format!("Failed to build f32 input stream: {e}"))?
            }
            SampleFormat::I16 => {
                let ring_cb = Arc::clone(&ring);
                let res_cb = Arc::clone(&resampler);
                device
                    .build_input_stream(
                        &stream_config,
                        move |data: &[i16], _| {
                            if let Ok(mut guard) = res_cb.try_lock() {
                                let (ref mut res, ref mut out_f32, _) = *guard;
                                out_f32.clear();
                                res.push_interleaved_pcm16(data, out_f32);
                                ring_cb.push_slice(out_f32);
                            }
                        },
                        err_fn,
                        None,
                    )
                    .map_err(|e| format!("Failed to build i16 input stream: {e}"))?
            }
            SampleFormat::U16 => {
                let ring_cb = Arc::clone(&ring);
                let res_cb = Arc::clone(&resampler);
                device
                    .build_input_stream(
                        &stream_config,
                        move |data: &[u16], _| {
                            if let Ok(mut guard) = res_cb.try_lock() {
                                let (ref mut res, ref mut out_f32, ref mut tmp_i16) = *guard;
                                tmp_i16.clear();
                                tmp_i16.extend(data.iter().map(|&s| (s as i32 - 32768) as i16));
                                out_f32.clear();
                                res.push_interleaved_pcm16(tmp_i16, out_f32);
                                ring_cb.push_slice(out_f32);
                            }
                        },
                        err_fn,
                        None,
                    )
                    .map_err(|e| format!("Failed to build u16 input stream: {e}"))?
            }
            other => {
                return Err(format!("Unsupported sample format: {other:?}"));
            }
        };

        stream
            .play()
            .map_err(|e| format!("Failed to start audio capture stream: {e}"))?;

        Ok(Self { _stream: stream })
    }
}
