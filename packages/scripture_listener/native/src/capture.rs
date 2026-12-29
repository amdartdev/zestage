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

    /// Pure polling-mode Windows WASAPI loopback capture (NO EVENTCALLBACK, NO AUTOCONVERTPCM).
    ///
    /// Both `cpal 0.15` and `wasapi 0.16` combine `AUDCLNT_STREAMFLAGS_LOOPBACK`
    /// with `AUDCLNT_STREAMFLAGS_EVENTCALLBACK`, which either fails or silently
    /// delivers 0 frames on many Windows drivers (such as Synaptics ISST Audio).
    /// Calling `IAudioClient::Initialize` directly with ONLY
    /// `AUDCLNT_STREAMFLAGS_LOOPBACK` and the device's native `GetMixFormat()`,
    /// then polling `IAudioCaptureClient::GetNextPacketSize` every 10ms, follows
    /// Microsoft's official WASAPI loopback recording pattern and feeds our
    /// wait-free `SpscAudioRingBuffer` via `StreamingMonoResampler`.
    #[cfg(windows)]
    fn start_windows_wasapi_loopback(
        ring: Arc<SpscAudioRingBuffer>,
        device_name: Option<&str>,
    ) -> Result<Self, String> {
        use std::mem::ManuallyDrop;
        use windows::Win32::Devices::FunctionDiscovery::PKEY_Device_FriendlyName;
        use windows::Win32::Media::Audio::{
            eConsole, eMultimedia, eRender, ActivateAudioInterfaceAsync,
            IActivateAudioInterfaceAsyncOperation, IActivateAudioInterfaceCompletionHandler,
            IActivateAudioInterfaceCompletionHandler_Impl, IAudioCaptureClient, IAudioClient,
            IAudioRenderClient, IMMDevice, IMMDeviceEnumerator, MMDeviceEnumerator,
            AUDCLNT_BUFFERFLAGS_SILENT, AUDCLNT_SHAREMODE_SHARED, AUDCLNT_STREAMFLAGS_LOOPBACK,
            AUDIOCLIENT_ACTIVATION_PARAMS, AUDIOCLIENT_ACTIVATION_PARAMS_0,
            AUDIOCLIENT_ACTIVATION_TYPE_PROCESS_LOOPBACK, AUDIOCLIENT_PROCESS_LOOPBACK_PARAMS,
            DEVICE_STATE_ACTIVE, PROCESS_LOOPBACK_MODE_EXCLUDE_TARGET_PROCESS_TREE,
            VIRTUAL_AUDIO_DEVICE_PROCESS_LOOPBACK, WAVEFORMATEX, WAVEFORMATEXTENSIBLE,
            WAVE_FORMAT_PCM,
        };
        use windows::Win32::Media::KernelStreaming::WAVE_FORMAT_EXTENSIBLE;
        use windows::Win32::Media::Multimedia::{
            KSDATAFORMAT_SUBTYPE_IEEE_FLOAT, WAVE_FORMAT_IEEE_FLOAT,
        };
        use windows::Win32::System::Com::StructuredStorage::{
            PropVariantToStringAlloc, PROPVARIANT, PROPVARIANT_0, PROPVARIANT_0_0,
            PROPVARIANT_0_0_0,
        };
        use windows::Win32::System::Com::{
            CoCreateInstance, CoInitializeEx, CoTaskMemFree, IAgileObject, IAgileObject_Impl,
            BLOB, CLSCTX_ALL, COINIT_MULTITHREADED, STGM_READ,
        };
        use windows::Win32::System::Variant::VT_BLOB;
        use windows_core::Interface;

        #[windows_core::implement(IActivateAudioInterfaceCompletionHandler, IAgileObject)]
        struct LoopbackActivationHandler {
            tx: Mutex<Option<std::sync::mpsc::Sender<Result<IAudioClient, String>>>>,
        }

        impl IAgileObject_Impl for LoopbackActivationHandler_Impl {}

        impl IActivateAudioInterfaceCompletionHandler_Impl for LoopbackActivationHandler_Impl {
            fn ActivateCompleted(
                &self,
                activate_operation: windows_core::Ref<'_, IActivateAudioInterfaceAsyncOperation>,
            ) -> windows_core::Result<()> {
                let result = (|| -> Result<IAudioClient, String> {
                    let op = activate_operation
                        .as_ref()
                        .ok_or_else(|| "Missing activation operation".to_string())?;
                    let mut hr = windows_core::HRESULT(0);
                    let mut unk: Option<windows_core::IUnknown> = None;
                    unsafe {
                        op.GetActivateResult(&mut hr, &mut unk)
                            .map_err(|e| format!("GetActivateResult failed: {e}"))?;
                    }
                    hr.ok()
                        .map_err(|e| format!("Process loopback activation HRESULT: {e}"))?;
                    let unk = unk.ok_or_else(|| "Activated interface was null".to_string())?;
                    unk.cast::<IAudioClient>()
                        .map_err(|e| format!("Cast to IAudioClient failed: {e}"))
                })();
                if let Ok(mut guard) = self.tx.lock() {
                    if let Some(tx) = guard.take() {
                        let _ = tx.send(result);
                    }
                }
                Ok(())
            }
        }

        let try_process_loopback = || -> Result<
            (
                IAudioClient,
                Option<IAudioClient>,
                IAudioCaptureClient,
                u32,
                u16,
                bool,
                u16,
            ),
            String,
        > {
            unsafe {
                let mut activation_params = AUDIOCLIENT_ACTIVATION_PARAMS {
                    ActivationType: AUDIOCLIENT_ACTIVATION_TYPE_PROCESS_LOOPBACK,
                    Anonymous: AUDIOCLIENT_ACTIVATION_PARAMS_0 {
                        ProcessLoopbackParams: AUDIOCLIENT_PROCESS_LOOPBACK_PARAMS {
                            TargetProcessId: std::process::id(),
                            ProcessLoopbackMode:
                                PROCESS_LOOPBACK_MODE_EXCLUDE_TARGET_PROCESS_TREE,
                        },
                    },
                };

                let prop_variant = ManuallyDrop::new(PROPVARIANT {
                    Anonymous: PROPVARIANT_0 {
                        Anonymous: ManuallyDrop::new(PROPVARIANT_0_0 {
                            vt: VT_BLOB,
                            wReserved1: 0,
                            wReserved2: 0,
                            wReserved3: 0,
                            Anonymous: PROPVARIANT_0_0_0 {
                                blob: BLOB {
                                    cbSize: std::mem::size_of::<AUDIOCLIENT_ACTIVATION_PARAMS>()
                                        as u32,
                                    pBlobData: (&mut activation_params
                                        as *mut AUDIOCLIENT_ACTIVATION_PARAMS)
                                        as *mut u8,
                                },
                            },
                        }),
                    },
                });

                let (act_tx, act_rx) = std::sync::mpsc::channel();
                let handler: IActivateAudioInterfaceCompletionHandler =
                    LoopbackActivationHandler {
                        tx: Mutex::new(Some(act_tx)),
                    }
                    .into();

                let _op = ActivateAudioInterfaceAsync(
                    VIRTUAL_AUDIO_DEVICE_PROCESS_LOOPBACK,
                    &IAudioClient::IID,
                    Some(&*prop_variant as *const PROPVARIANT),
                    &handler,
                )
                .map_err(|e| format!("ActivateAudioInterfaceAsync failed: {e}"))?;

                let audio_client = act_rx
                    .recv_timeout(Duration::from_secs(3))
                    .map_err(|_| "Process loopback activation timed out".to_string())??;

                // Standard 48 kHz stereo 16-bit PCM (matches Microsoft ApplicationLoopback sample).
                let sample_rate: u32 = 48_000;
                let channels: u16 = 2;
                let bits_per_sample: u16 = 16;
                let block_align = channels * (bits_per_sample / 8);
                let fmt = WAVEFORMATEX {
                    wFormatTag: WAVE_FORMAT_PCM as u16,
                    nChannels: channels,
                    nSamplesPerSec: sample_rate,
                    nAvgBytesPerSec: sample_rate * (block_align as u32),
                    nBlockAlign: block_align,
                    wBitsPerSample: bits_per_sample,
                    cbSize: 0,
                };

                audio_client
                    .Initialize(
                        AUDCLNT_SHAREMODE_SHARED,
                        AUDCLNT_STREAMFLAGS_LOOPBACK,
                        10_000_000,
                        0,
                        &fmt as *const WAVEFORMATEX,
                        None,
                    )
                    .map_err(|e| format!("Process loopback Initialize failed: {e}"))?;

                let capture_client: IAudioCaptureClient = audio_client
                    .GetService()
                    .map_err(|e| format!("Process loopback GetService failed: {e}"))?;

                audio_client
                    .Start()
                    .map_err(|e| format!("Process loopback Start failed: {e}"))?;

                eprintln!(
                    "[scripture_listener_native] Windows Process Loopback active (all system audio excluding self, 48000Hz 2ch 16-bit PCM)"
                );

                Ok((
                    audio_client,
                    None,
                    capture_client,
                    sample_rate,
                    channels,
                    false,
                    bits_per_sample,
                ))
            }
        };

        let stop_flag = Arc::new(AtomicBool::new(false));
        let stop_worker = Arc::clone(&stop_flag);
        let desired_name = device_name.map(|s| s.to_string());
        let (init_tx, init_rx) = std::sync::mpsc::channel::<Result<(), String>>();

        let handle = thread::spawn(move || {
            unsafe {
                let _ = CoInitializeEx(None, COINIT_MULTITHREADED);

                let setup = (|| -> Result<
                    (
                        IAudioClient,
                        Option<IAudioClient>,
                        IAudioCaptureClient,
                        u32,
                        u16,
                        bool,
                        u16,
                    ),
                    String,
                > {
                    if desired_name.is_none() {
                        match try_process_loopback() {
                            Ok(v) => return Ok(v),
                            Err(err) => {
                                eprintln!(
                                    "[scripture_listener_native] Process loopback unavailable ({err}); falling back to endpoint loopback"
                                );
                            }
                        }
                    }

                    let enumerator: IMMDeviceEnumerator =
                        CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL)
                            .map_err(|e| format!("MMDeviceEnumerator failed: {e}"))?;

                    let device: IMMDevice = if let Some(ref target) = desired_name {
                        let collection = enumerator
                            .EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE)
                            .map_err(|e| format!("EnumAudioEndpoints failed: {e}"))?;
                        let count = collection
                            .GetCount()
                            .map_err(|e| format!("Endpoint GetCount failed: {e}"))?;
                        let mut found = None;
                        for idx in 0..count {
                            if let Ok(dev) = collection.Item(idx) {
                                if let Ok(store) = dev.OpenPropertyStore(STGM_READ) {
                                    if let Ok(prop) = store.GetValue(&PKEY_Device_FriendlyName) {
                                        if let Ok(pwstr) = PropVariantToStringAlloc(&prop) {
                                            let name = pwstr.to_string().unwrap_or_default();
                                            CoTaskMemFree(Some(pwstr.0 as _));
                                            if name == *target {
                                                found = Some(dev);
                                                break;
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        found.ok_or_else(|| {
                            format!("WASAPI loopback device not found: {target}")
                        })?
                    } else {
                        enumerator
                            .GetDefaultAudioEndpoint(eRender, eMultimedia)
                            .or_else(|_| enumerator.GetDefaultAudioEndpoint(eRender, eConsole))
                            .map_err(|e| format!("GetDefaultAudioEndpoint failed: {e}"))?
                    };

                    let opened_name = device
                        .OpenPropertyStore(STGM_READ)
                        .ok()
                        .and_then(|store| store.GetValue(&PKEY_Device_FriendlyName).ok())
                        .and_then(|prop| PropVariantToStringAlloc(&prop).ok())
                        .map(|pwstr| {
                            let s = pwstr.to_string().unwrap_or_default();
                            CoTaskMemFree(Some(pwstr.0 as _));
                            s
                        })
                        .unwrap_or_else(|| "<unknown>".to_string());

                    let audio_client: IAudioClient = device
                        .Activate(CLSCTX_ALL, None)
                        .map_err(|e| format!("Activate IAudioClient failed: {e}"))?;

                    let mix_ptr: *mut WAVEFORMATEX = audio_client
                        .GetMixFormat()
                        .map_err(|e| format!("GetMixFormat failed: {e}"))?;
                    if mix_ptr.is_null() {
                        return Err("GetMixFormat returned null".to_string());
                    }

                    let sample_rate = (*mix_ptr).nSamplesPerSec;
                    let channels = (*mix_ptr).nChannels;
                    let bits_per_sample = (*mix_ptr).wBitsPerSample;
                    let format_tag = (*mix_ptr).wFormatTag as u32;

                    let is_float = if format_tag == WAVE_FORMAT_IEEE_FLOAT {
                        true
                    } else if format_tag == WAVE_FORMAT_EXTENSIBLE {
                        let ext = &*(mix_ptr as *const WAVEFORMATEXTENSIBLE);
                        let sub = ext.SubFormat;
                        sub == KSDATAFORMAT_SUBTYPE_IEEE_FLOAT
                    } else if format_tag == WAVE_FORMAT_PCM {
                        false
                    } else {
                        CoTaskMemFree(Some(mix_ptr as _));
                        return Err(format!(
                            "Unsupported WASAPI mix format tag: {format_tag} ({bits_per_sample}-bit)"
                        ));
                    };

                    // OBS Studio keep-alive pattern: open a silent shared-mode render stream
                    // on the same endpoint so Intel SST / Synaptics ISST drivers keep the
                    // Windows software audio engine active and feeding loopback packets.
                    let render_keepalive: Option<IAudioClient> = (|| {
                        let render_client: IAudioClient = device.Activate(CLSCTX_ALL, None).ok()?;
                        render_client
                            .Initialize(
                                AUDCLNT_SHAREMODE_SHARED,
                                0,
                                10_000_000,
                                0,
                                mix_ptr,
                                None,
                            )
                            .ok()?;
                        let frames = render_client.GetBufferSize().ok()?;
                        let rc: IAudioRenderClient = render_client.GetService().ok()?;
                        let _ptr = rc.GetBuffer(frames).ok()?;
                        rc.ReleaseBuffer(frames, AUDCLNT_BUFFERFLAGS_SILENT.0 as u32)
                            .ok()?;
                        render_client.Start().ok()?;
                        Some(render_client)
                    })();

                    // 1 second shared-mode buffer, pure loopback polling (no EVENTCALLBACK).
                    let init_res = audio_client.Initialize(
                        AUDCLNT_SHAREMODE_SHARED,
                        AUDCLNT_STREAMFLAGS_LOOPBACK,
                        10_000_000,
                        0,
                        mix_ptr,
                        None,
                    );
                    CoTaskMemFree(Some(mix_ptr as _));
                    init_res.map_err(|e| format!("IAudioClient::Initialize failed: {e}"))?;

                    let capture_client: IAudioCaptureClient = audio_client
                        .GetService()
                        .map_err(|e| format!("GetService IAudioCaptureClient failed: {e}"))?;

                    audio_client
                        .Start()
                        .map_err(|e| format!("IAudioClient::Start failed: {e}"))?;

                    eprintln!(
                        "[scripture_listener_native] WASAPI loopback active: {opened_name} ({sample_rate}Hz, {channels}ch, {bits_per_sample}-bit, float={is_float}, keepalive={})",
                        render_keepalive.is_some()
                    );

                    Ok((
                        audio_client,
                        render_keepalive,
                        capture_client,
                        sample_rate,
                        channels,
                        is_float,
                        bits_per_sample,
                    ))
                })();

                let (
                    audio_client,
                    render_keepalive,
                    capture_client,
                    sample_rate,
                    channels,
                    is_float,
                    bits_per_sample,
                ) = match setup {
                    Ok(v) => {
                        let _ = init_tx.send(Ok(()));
                        v
                    }
                    Err(err) => {
                        let _ = init_tx.send(Err(err));
                        return;
                    }
                };

                let mut resampler = StreamingMonoResampler::new(sample_rate, 16_000, channels);
                let mut tmp_i16 = Vec::<i16>::with_capacity(4096);
                let mut out_f32 = Vec::<f32>::with_capacity(4096);
                let mut logged_poll_error = false;

                while !stop_worker.load(Ordering::Relaxed) {
                    let mut drained_any = false;
                    loop {
                        let packet_frames = match capture_client.GetNextPacketSize() {
                            Ok(n) => n,
                            Err(e) => {
                                if !logged_poll_error {
                                    eprintln!("[scripture_listener_native] GetNextPacketSize error: {e}");
                                    logged_poll_error = true;
                                }
                                break;
                            }
                        };
                        if packet_frames == 0 {
                            break;
                        }

                        let mut data_ptr: *mut u8 = std::ptr::null_mut();
                        let mut num_frames: u32 = 0;
                        let mut flags: u32 = 0;

                        if let Err(e) = capture_client.GetBuffer(
                            &mut data_ptr,
                            &mut num_frames,
                            &mut flags,
                            None,
                            None,
                        ) {
                            if !logged_poll_error {
                                eprintln!("[scripture_listener_native] GetBuffer error: {e}");
                                logged_poll_error = true;
                            }
                            break;
                        }

                        drained_any = true;
                        let total_samples = (num_frames as usize) * (channels as usize);
                        tmp_i16.clear();

                        let is_silent = (flags & (AUDCLNT_BUFFERFLAGS_SILENT.0 as u32)) != 0
                            || data_ptr.is_null();

                        if is_silent {
                            tmp_i16.resize(total_samples, 0);
                        } else if is_float && bits_per_sample == 32 {
                            let floats =
                                std::slice::from_raw_parts(data_ptr as *const f32, total_samples);
                            tmp_i16.extend(
                                floats
                                    .iter()
                                    .map(|&s| (s.clamp(-1.0, 1.0) * 32767.0) as i16),
                            );
                        } else if !is_float && bits_per_sample == 16 {
                            let ints =
                                std::slice::from_raw_parts(data_ptr as *const i16, total_samples);
                            tmp_i16.extend_from_slice(ints);
                        } else if !is_float && bits_per_sample == 32 {
                            let ints =
                                std::slice::from_raw_parts(data_ptr as *const i32, total_samples);
                            tmp_i16.extend(ints.iter().map(|&s| (s >> 16) as i16));
                        } else {
                            tmp_i16.resize(total_samples, 0);
                        }

                        let _ = capture_client.ReleaseBuffer(num_frames);

                        if !tmp_i16.is_empty() {
                            out_f32.clear();
                            resampler.push_interleaved_pcm16(&tmp_i16, &mut out_f32);
                            if !out_f32.is_empty() {
                                ring.push_slice(&out_f32);
                            }
                        }
                    }

                    if !drained_any {
                        thread::sleep(Duration::from_millis(10));
                    }
                }

                let _ = audio_client.Stop();
                if let Some(rc) = render_keepalive {
                    let _ = rc.Stop();
                }
            }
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
