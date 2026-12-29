use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::thread::{self, JoinHandle};
use std::time::Duration;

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
    _stream: Option<Stream>,
    stop_flag: Option<Arc<AtomicBool>>,
    worker: Option<JoinHandle<()>>,
}

impl Drop for ActiveAudioCapture {
    fn drop(&mut self) {
        if let Some(flag) = self.stop_flag.take() {
            flag.store(true, Ordering::Relaxed);
        }
        if let Some(handle) = self.worker.take() {
            let _ = handle.join();
        }
    }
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
        #[cfg(windows)]
        if loopback {
            return Self::start_windows_wasapi_loopback(ring, device_name);
        }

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

        Ok(Self {
            _stream: Some(stream),
            stop_flag: None,
            worker: None,
        })
    }

    /// Polling-mode Windows WASAPI loopback capture.
    ///
    /// `cpal 0.15` combines `AUDCLNT_STREAMFLAGS_LOOPBACK` with event-driven
    /// callbacks, which silently delivers 0 frames on many Windows drivers
    /// (such as Intel SST / Synaptics ISST). Using a 10ms polling loop via
    /// `wasapi` avoids the event-callback deadlock and streams directly into
    /// our wait-free `SpscAudioRingBuffer`.
    #[cfg(windows)]
    fn start_windows_wasapi_loopback(
        ring: Arc<SpscAudioRingBuffer>,
        device_name: Option<&str>,
    ) -> Result<Self, String> {
        let stop_flag = Arc::new(AtomicBool::new(false));
        let stop_worker = Arc::clone(&stop_flag);
        let desired_name = device_name.map(|s| s.to_string());
        let (init_tx, init_rx) = std::sync::mpsc::channel::<Result<(), String>>();

        let handle = thread::spawn(move || {
            let setup = (|| -> Result<(wasapi::AudioClient, wasapi::AudioCaptureClient, usize), String> {
                let _ = wasapi::initialize_mta();
                let device = if let Some(ref target) = desired_name {
                    let collection = wasapi::DeviceCollection::new(&wasapi::Direction::Render)
                        .map_err(|e| format!("WASAPI render devices error: {e:?}"))?;
                    let mut found = None;
                    for i in 0..collection.get_nbr_devices().unwrap_or(0) {
                        if let Ok(dev) = collection.get_device_at_index(i) {
                            if dev.get_friendlyname().ok().as_deref() == Some(target.as_str()) {
                                found = Some(dev);
                                break;
                            }
                        }
                    }
                    found.ok_or_else(|| format!("WASAPI loopback device not found: {target}"))?
                } else {
                    wasapi::get_default_device(&wasapi::Direction::Render)
                        .map_err(|e| format!("Default WASAPI render device error: {e:?}"))?
                };

                let mut audio_client = device
                    .get_iaudioclient()
                    .map_err(|e| format!("Get IAudioClient failed: {e:?}"))?;

                // Request 16 kHz mono 16-bit PCM with Windows automatic format conversion
                let desired_format = wasapi::WaveFormat::new(
                    16,
                    16,
                    &wasapi::SampleType::Int,
                    16_000,
                    1,
                    None,
                );
                let (_def_time, min_time) = audio_client
                    .get_periods()
                    .map_err(|e| format!("Get periods failed: {e:?}"))?;
                let buffer_hns = min_time.max(200_000); // >= 20ms

                audio_client
                    .initialize_client(
                        &desired_format,
                        buffer_hns,
                        &wasapi::Direction::Capture,
                        &wasapi::ShareMode::Shared,
                        true, // autoconvert PCM -> 16kHz mono i16
                    )
                    .map_err(|e| format!("WASAPI loopback initialize failed: {e:?}"))?;

                let capture_client = audio_client
                    .get_audiocaptureclient()
                    .map_err(|e| format!("Get IAudioCaptureClient failed: {e:?}"))?;

                audio_client
                    .start_stream()
                    .map_err(|e| format!("WASAPI loopback start_stream failed: {e:?}"))?;

                Ok((audio_client, capture_client, desired_format.get_blockalign() as usize))
            })();

            let (audio_client, capture_client, block_align) = match setup {
                Ok(v) => {
                    let _ = init_tx.send(Ok(()));
                    v
                }
                Err(err) => {
                    let _ = init_tx.send(Err(err));
                    return;
                }
            };

            let mut byte_queue = std::collections::VecDeque::<u8>::with_capacity(16_384);
            let mut float_buf = Vec::<f32>::with_capacity(4096);

            while !stop_worker.load(Ordering::Relaxed) {
                match capture_client.get_next_nbr_frames() {
                    Ok(Some(frames)) if frames > 0 => {
                        byte_queue.clear();
                        if capture_client
                            .read_from_device_to_deque(&mut byte_queue)
                            .is_ok()
                        {
                            let bytes = byte_queue.make_contiguous();
                            float_buf.clear();
                            for chunk in bytes.chunks_exact(block_align.max(2)) {
                                let sample = i16::from_le_bytes([chunk[0], chunk[1]]);
                                float_buf.push(sample as f32 / 32768.0);
                            }
                            if !float_buf.is_empty() {
                                ring.push_slice(&float_buf);
                            }
                        }
                    }
                    _ => {
                        thread::sleep(Duration::from_millis(10));
                    }
                }
            }

            let _ = audio_client.stop_stream();
        });

        match init_rx.recv() {
            Ok(Ok(())) => Ok(Self {
                _stream: None,
                stop_flag: Some(stop_flag),
                worker: Some(handle),
            }),
            Ok(Err(e)) => {
                let _ = handle.join();
                Err(e)
            }
            Err(_) => {
                let _ = handle.join();
                Err("WASAPI loopback worker exited unexpectedly".to_string())
            }
        }
    }
}
