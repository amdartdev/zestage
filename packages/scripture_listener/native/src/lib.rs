pub mod capture;
pub mod resampler;
pub mod ring_buffer;
pub mod segmenter;

use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;

use capture::{list_audio_devices_json, ActiveAudioCapture};
use resampler::StreamingMonoResampler;
use ring_buffer::SpscAudioRingBuffer;
use segmenter::{SegmenterConfig, VadUtteranceSegmenter};

#[repr(C)]
#[derive(Clone, Copy, Debug, Default)]
pub struct SlEngineStats {
    pub total_samples_pushed: u64,
    pub dropped_samples: u64,
    pub segments_emitted: u64,
    pub buffered_samples: u64,
    pub last_rms: f32,
}

pub struct ScriptureAudioEngine {
    ring: Arc<SpscAudioRingBuffer>,
    resampler: StreamingMonoResampler,
    segmenter: VadUtteranceSegmenter,
    resample_scratch: Vec<f32>,
    drain_scratch: Vec<f32>,
    segments_emitted: AtomicU64,
    last_rms: f32,
    active_capture: Option<ActiveAudioCapture>,
}

impl ScriptureAudioEngine {
    pub fn new(input_sample_rate: u32, input_channels: u16) -> Self {
        // 30-second lock-free ring buffer at 16 kHz (480,000 samples -> 524,288 power-of-two)
        Self {
            ring: Arc::new(SpscAudioRingBuffer::with_min_capacity(16_000 * 30)),
            resampler: StreamingMonoResampler::new(input_sample_rate, 16_000, input_channels),
            segmenter: VadUtteranceSegmenter::new(SegmenterConfig::default()),
            resample_scratch: Vec::with_capacity(4096),
            drain_scratch: vec![0.0; 4096],
            segments_emitted: AtomicU64::new(0),
            last_rms: 0.0,
            active_capture: None,
        }
    }

    pub fn push_pcm16(&mut self, pcm16: &[i16]) -> usize {
        self.resample_scratch.clear();
        self.resampler
            .push_interleaved_pcm16(pcm16, &mut self.resample_scratch);
        self.ring.push_slice(&self.resample_scratch)
    }

    pub fn start_capture(&mut self, device_name: Option<&str>, loopback: bool) -> Result<(), String> {
        self.stop_capture();
        let cap = ActiveAudioCapture::start(Arc::clone(&self.ring), device_name, loopback)?;
        self.active_capture = Some(cap);
        Ok(())
    }

    pub fn stop_capture(&mut self) {
        self.active_capture = None;
    }

    pub fn poll_segment(&mut self) -> Option<Vec<f32>> {
        loop {
            let n = self.ring.pop_slice(&mut self.drain_scratch);
            if n == 0 {
                break;
            }
            let slice = &self.drain_scratch[..n];
            let sum_sq: f32 = slice.iter().map(|&x| x * x).sum();
            self.last_rms = (sum_sq / n as f32).sqrt();
            self.segmenter.push_samples(slice);
        }
        let seg = self.segmenter.pop_segment();
        if seg.is_some() {
            self.segments_emitted.fetch_add(1, Ordering::Relaxed);
        }
        seg
    }

    /// Drains up to `out.len()` continuous 16 kHz mono `f32` samples directly
    /// from the wait-free SPSC ring buffer for true incremental streaming ASR
    /// (such as `sherpa-onnx` OnlineRecognizer) without VAD chunk boundaries.
    pub fn read_audio_chunk(&mut self, out: &mut [f32]) -> usize {
        let n = self.ring.pop_slice(out);
        if n > 0 {
            let sum_sq: f32 = out[..n].iter().map(|&x| x * x).sum();
            self.last_rms = (sum_sq / n as f32).sqrt();
        }
        n
    }

    pub fn stats(&self) -> SlEngineStats {
        SlEngineStats {
            total_samples_pushed: self.ring.total_pushed(),
            dropped_samples: self.ring.dropped_samples(),
            segments_emitted: self.segments_emitted.load(Ordering::Relaxed),
            buffered_samples: self.ring.available_read() as u64,
            last_rms: self.last_rms,
        }
    }
}

#[no_mangle]
pub extern "C" fn sl_engine_create(
    input_sample_rate: u32,
    input_channels: u16,
) -> *mut ScriptureAudioEngine {
    Box::into_raw(Box::new(ScriptureAudioEngine::new(
        input_sample_rate,
        input_channels,
    )))
}

#[no_mangle]
pub unsafe extern "C" fn sl_engine_destroy(engine: *mut ScriptureAudioEngine) {
    if !engine.is_null() {
        drop(Box::from_raw(engine));
    }
}

#[no_mangle]
pub unsafe extern "C" fn sl_push_pcm16(
    engine: *mut ScriptureAudioEngine,
    samples: *const i16,
    sample_count: usize,
) -> usize {
    if engine.is_null() || samples.is_null() || sample_count == 0 {
        return 0;
    }
    let slice = std::slice::from_raw_parts(samples, sample_count);
    (*engine).push_pcm16(slice)
}

#[no_mangle]
pub unsafe extern "C" fn sl_poll_segment(
    engine: *mut ScriptureAudioEngine,
    out_samples: *mut f32,
    max_samples: usize,
) -> usize {
    if engine.is_null() || out_samples.is_null() || max_samples == 0 {
        return 0;
    }
    match (*engine).poll_segment() {
        Some(seg) => {
            let count = seg.len().min(max_samples);
            std::ptr::copy_nonoverlapping(seg.as_ptr(), out_samples, count);
            count
        }
        None => 0,
    }
}

#[no_mangle]
pub unsafe extern "C" fn sl_read_audio_chunk(
    engine: *mut ScriptureAudioEngine,
    out_samples: *mut f32,
    max_samples: usize,
) -> usize {
    if engine.is_null() || out_samples.is_null() || max_samples == 0 {
        return 0;
    }
    let slice = std::slice::from_raw_parts_mut(out_samples, max_samples);
    (*engine).read_audio_chunk(slice)
}

#[no_mangle]
pub unsafe extern "C" fn sl_get_stats(
    engine: *const ScriptureAudioEngine,
    out_stats: *mut SlEngineStats,
) -> bool {
    if engine.is_null() || out_stats.is_null() {
        return false;
    }
    *out_stats = (*engine).stats();
    true
}

#[no_mangle]
pub extern "C" fn sl_list_audio_devices(include_loopback: bool) -> *mut c_char {
    let json = list_audio_devices_json(include_loopback);
    CString::new(json)
        .map(CString::into_raw)
        .unwrap_or(std::ptr::null_mut())
}

#[no_mangle]
pub unsafe extern "C" fn sl_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        drop(CString::from_raw(ptr));
    }
}

#[no_mangle]
pub unsafe extern "C" fn sl_start_capture(
    engine: *mut ScriptureAudioEngine,
    device_name: *const c_char,
    loopback: bool,
) -> bool {
    if engine.is_null() {
        return false;
    }
    let name_opt = if device_name.is_null() {
        None
    } else {
        CStr::from_ptr(device_name).to_str().ok().filter(|s| !s.is_empty())
    };
    match (*engine).start_capture(name_opt, loopback) {
        Ok(()) => true,
        Err(err) => {
            eprintln!("[scripture_listener_native] start_capture failed: {err}");
            false
        }
    }
}

#[no_mangle]
pub unsafe extern "C" fn sl_stop_capture(engine: *mut ScriptureAudioEngine) {
    if !engine.is_null() {
        (*engine).stop_capture();
    }
}
