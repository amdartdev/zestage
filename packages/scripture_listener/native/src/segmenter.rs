use std::collections::VecDeque;

/// Safe loud speech RMS ceiling & clipping danger threshold (prevents
/// square-wave clipping that traps Whisper in temperature-fallback retries).
pub const SAFE_LOUD_RMS_CEILING: f32 = 0.60;
pub const CLIP_DANGER_RMS: f32 = 0.90;

/// One-pole RC high-pass filter to attenuate low-frequency HVAC rumble / 60Hz hum.
#[derive(Clone, Debug)]
pub struct OnePoleHighPass {
    prev_in: f32,
    prev_out: f32,
}

impl OnePoleHighPass {
    pub fn new() -> Self {
        Self {
            prev_in: 0.0,
            prev_out: 0.0,
        }
    }

    #[inline]
    pub fn process_sample(&mut self, x: f32, cutoff_hz: f32, sample_rate: f32) -> f32 {
        if cutoff_hz <= 0.5 {
            self.prev_in = x;
            self.prev_out = x;
            return x;
        }
        let rc = 1.0 / (2.0 * std::f32::consts::PI * cutoff_hz);
        let dt = 1.0 / sample_rate;
        let alpha = rc / (rc + dt);
        let y = alpha * (self.prev_out + x - self.prev_in);
        self.prev_in = x;
        self.prev_out = y;
        y
    }
}

/// Configuration for VAD-guided utterance segmentation.
///
/// Prevents mid-word clipping and latency drift by:
/// 1. Keeping a pre-roll buffer (`pre_roll_ms`) before speech onset.
/// 2. Splitting on natural speech pauses (`silence_flush_ms = 400ms`).
/// 3. Forcing segment commits at `max_utterance_ms = 2500ms` during rapid
///    continuous preaching while preserving a `500ms` overlap tail.
/// 4. Applying an optional high-pass filter + soft clip-guard (`RMS < 0.60`)
///    and capping queued segments so real-time lag never accumulates.
#[derive(Clone, Debug)]
pub struct SegmenterConfig {
    pub sample_rate: u32,
    pub frame_ms: u32,
    pub pre_roll_ms: u32,
    pub silence_flush_ms: u32,
    pub max_utterance_ms: u32,
    pub overlap_ms: u32,
    pub energy_threshold: f32,
    pub highpass_hz: f32,
    pub max_queued_segments: usize,
}

impl Default for SegmenterConfig {
    fn default() -> Self {
        Self {
            sample_rate: 16_000,
            frame_ms: 20,            // 320 samples per VAD frame at 16 kHz
            pre_roll_ms: 300,        // keep 300ms before speech starts
            silence_flush_ms: 400,   // finalize utterance after 400ms silence
            max_utterance_ms: 2_500, // forced commit at 2.5s for low-latency preaching
            overlap_ms: 500,         // 500ms overlap on forced long-speech splits
            energy_threshold: 0.015,
            highpass_hz: 80.0,       // attenuate sanctuary HVAC rumble / hum
            max_queued_segments: 3,  // drain stale backlog if STT lags
        }
    }
}

pub struct VadUtteranceSegmenter {
    config: SegmenterConfig,
    frame_samples: usize,
    pre_roll_samples: usize,
    silence_flush_frames: usize,
    max_utterance_samples: usize,
    overlap_samples: usize,

    highpass: OnePoleHighPass,
    pending_frame: Vec<f32>,
    pre_roll: VecDeque<f32>,
    active_utterance: Vec<f32>,
    in_speech: bool,
    silent_frames: usize,
    ready_segments: VecDeque<Vec<f32>>,
    drained_stale_segments: u64,
}

impl VadUtteranceSegmenter {
    pub fn new(config: SegmenterConfig) -> Self {
        let sr = config.sample_rate as usize;
        let frame_samples = (sr * config.frame_ms as usize) / 1000;
        let pre_roll_samples = (sr * config.pre_roll_ms as usize) / 1000;
        let silence_flush_frames = (config.silence_flush_ms / config.frame_ms).max(1) as usize;
        let max_utterance_samples = (sr * config.max_utterance_ms as usize) / 1000;
        let overlap_samples = (sr * config.overlap_ms as usize) / 1000;

        Self {
            config,
            frame_samples: frame_samples.max(1),
            pre_roll_samples,
            silence_flush_frames,
            max_utterance_samples,
            overlap_samples,
            highpass: OnePoleHighPass::new(),
            pending_frame: Vec::with_capacity(frame_samples.max(1)),
            pre_roll: VecDeque::with_capacity(pre_roll_samples + frame_samples),
            active_utterance: Vec::with_capacity(max_utterance_samples),
            in_speech: false,
            silent_frames: 0,
            ready_segments: VecDeque::new(),
            drained_stale_segments: 0,
        }
    }

    pub fn push_samples(&mut self, samples: &[f32]) {
        let sr = self.config.sample_rate as f32;
        let hp_hz = self.config.highpass_hz;
        for &raw in samples {
            let conditioned = self.highpass.process_sample(raw, hp_hz, sr);
            self.pending_frame.push(conditioned);
            if self.pending_frame.len() == self.frame_samples {
                let mut frame = std::mem::replace(
                    &mut self.pending_frame,
                    Vec::with_capacity(self.frame_samples),
                );
                Self::apply_soft_clip_guard(&mut frame);
                self.process_frame(&frame);
            }
        }
    }

    pub fn pop_segment(&mut self) -> Option<Vec<f32>> {
        self.ready_segments.pop_front()
    }

    #[allow(dead_code)]
    pub fn drained_stale_segments(&self) -> u64 {
        self.drained_stale_segments
    }

    fn frame_rms(frame: &[f32]) -> f32 {
        if frame.is_empty() {
            return 0.0;
        }
        let sum_sq: f32 = frame.iter().map(|&x| x * x).sum();
        (sum_sq / frame.len() as f32).sqrt()
    }

    /// Prevents hot pulpit mics / square-wave clipping from pushing RMS past
    /// `SAFE_LOUD_RMS_CEILING`, which otherwise causes Whisper temperature-fallback hangs.
    fn apply_soft_clip_guard(frame: &mut [f32]) {
        let rms = Self::frame_rms(frame);
        if rms > SAFE_LOUD_RMS_CEILING {
            let scale = SAFE_LOUD_RMS_CEILING / rms;
            for s in frame.iter_mut() {
                *s = (*s * scale).clamp(-0.95, 0.95);
            }
        }
    }

    fn enqueue_segment(&mut self, segment: Vec<f32>) {
        if segment.is_empty() {
            return;
        }
        if self.config.max_queued_segments > 0 {
            while self.ready_segments.len() >= self.config.max_queued_segments {
                self.ready_segments.pop_front();
                self.drained_stale_segments += 1;
            }
        }
        self.ready_segments.push_back(segment);
    }

    fn process_frame(&mut self, frame: &[f32]) {
        let is_voiced = Self::frame_rms(frame) >= self.config.energy_threshold;

        if !self.in_speech {
            if is_voiced {
                self.in_speech = true;
                self.silent_frames = 0;
                self.active_utterance.clear();
                self.active_utterance.extend(self.pre_roll.iter().copied());
                self.pre_roll.clear();
                self.active_utterance.extend_from_slice(frame);
            } else {
                self.pre_roll.extend(frame.iter().copied());
                while self.pre_roll.len() > self.pre_roll_samples {
                    self.pre_roll.pop_front();
                }
            }
            return;
        }

        // Currently inside an utterance
        self.active_utterance.extend_from_slice(frame);
        if is_voiced {
            self.silent_frames = 0;
        } else {
            self.silent_frames += 1;
        }

        if self.silent_frames >= self.silence_flush_frames {
            let segment = std::mem::take(&mut self.active_utterance);
            self.enqueue_segment(segment);
            self.in_speech = false;
            self.silent_frames = 0;
            return;
        }

        // Long uninterrupted speech: emit segment at 2.5s and preserve 500ms overlap tail
        if self.active_utterance.len() >= self.max_utterance_samples {
            let overlap_start = self
                .active_utterance
                .len()
                .saturating_sub(self.overlap_samples);
            let tail = self.active_utterance[overlap_start..].to_vec();
            let segment = std::mem::take(&mut self.active_utterance);
            self.enqueue_segment(segment);
            self.active_utterance = tail;
            self.silent_frames = 0;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sine_wave(freq_hz: f32, sample_rate: u32, count: usize, amp: f32) -> Vec<f32> {
        (0..count)
            .map(|i| {
                let t = i as f32 / sample_rate as f32;
                (2.0 * std::f32::consts::PI * freq_hz * t).sin() * amp
            })
            .collect()
    }

    #[test]
    fn preserves_preroll_and_splits_on_silence() {
        let mut seg = VadUtteranceSegmenter::new(SegmenterConfig::default());
        // 500ms silence -> 600ms speech (300Hz tone, passes 80Hz HPF) -> 500ms silence
        seg.push_samples(&vec![0.0; 8_000]);
        seg.push_samples(&sine_wave(300.0, 16_000, 9_600, 0.25));
        seg.push_samples(&vec![0.0; 8_000]);

        let utterance = seg.pop_segment().expect("expected finalized utterance");
        // 300ms pre-roll (4800) + 600ms speech (9600) + 400ms trailing silence (6400) = 20800
        assert_eq!(utterance.len(), 20_800);
        assert!(seg.pop_segment().is_none());
    }

    #[test]
    fn retains_overlap_on_long_continuous_speech() {
        let mut seg = VadUtteranceSegmenter::new(SegmenterConfig {
            max_utterance_ms: 2_500,
            overlap_ms: 500,
            ..Default::default()
        });
        // 3.0 seconds of uninterrupted 300Hz speech (48,000 samples)
        seg.push_samples(&sine_wave(300.0, 16_000, 48_000, 0.25));
        let first = seg.pop_segment().expect("expected forced split segment");
        assert_eq!(first.len(), 40_000); // 2.5s
        // Active buffer should hold 500ms overlap + remaining 500ms = 16,000 samples
        assert_eq!(seg.active_utterance.len(), 16_000);
    }

    #[test]
    fn soft_clip_guard_caps_hot_signal_below_ceiling() {
        let mut hot = vec![0.99_f32; 320];
        VadUtteranceSegmenter::apply_soft_clip_guard(&mut hot);
        let rms = VadUtteranceSegmenter::frame_rms(&hot);
        assert!(rms <= SAFE_LOUD_RMS_CEILING + 0.01);
    }

    #[test]
    fn stale_queue_cap_drains_oldest_segments() {
        let mut seg = VadUtteranceSegmenter::new(SegmenterConfig {
            max_utterance_ms: 1_000,
            overlap_ms: 0,
            max_queued_segments: 2,
            ..Default::default()
        });
        // Push 5 seconds of continuous speech -> 5 segments, queue capped at 2
        seg.push_samples(&sine_wave(300.0, 16_000, 80_000, 0.25));
        assert_eq!(seg.drained_stale_segments(), 3);
        assert!(seg.pop_segment().is_some());
        assert!(seg.pop_segment().is_some());
        assert!(seg.pop_segment().is_none());
    }
}
