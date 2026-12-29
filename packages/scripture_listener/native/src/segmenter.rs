use std::collections::VecDeque;

/// Configuration for VAD-guided utterance segmentation.
///
/// Prevents mid-word clipping by:
/// 1. Keeping a pre-roll buffer (`pre_roll_ms`) before speech onset.
/// 2. Splitting on natural speech pauses (`silence_flush_ms`).
/// 3. Keeping an overlap tail (`overlap_ms`) when forced to split long
///    uninterrupted speech (`max_utterance_ms`).
#[derive(Clone, Debug)]
pub struct SegmenterConfig {
    pub sample_rate: u32,
    pub frame_ms: u32,
    pub pre_roll_ms: u32,
    pub silence_flush_ms: u32,
    pub max_utterance_ms: u32,
    pub overlap_ms: u32,
    pub energy_threshold: f32,
}

impl Default for SegmenterConfig {
    fn default() -> Self {
        Self {
            sample_rate: 16_000,
            frame_ms: 20,          // 320 samples per VAD frame at 16 kHz
            pre_roll_ms: 300,      // keep 300ms before speech starts
            silence_flush_ms: 400, // finalize utterance after 400ms silence
            max_utterance_ms: 8_000,
            overlap_ms: 1_000,     // 1s overlap on forced long-speech splits
            energy_threshold: 0.015,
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

    pending_frame: Vec<f32>,
    pre_roll: VecDeque<f32>,
    active_utterance: Vec<f32>,
    in_speech: bool,
    silent_frames: usize,
    ready_segments: VecDeque<Vec<f32>>,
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
            pending_frame: Vec::with_capacity(frame_samples.max(1)),
            pre_roll: VecDeque::with_capacity(pre_roll_samples + frame_samples),
            active_utterance: Vec::with_capacity(max_utterance_samples),
            in_speech: false,
            silent_frames: 0,
            ready_segments: VecDeque::new(),
        }
    }

    pub fn push_samples(&mut self, samples: &[f32]) {
        for &s in samples {
            self.pending_frame.push(s);
            if self.pending_frame.len() == self.frame_samples {
                let frame = std::mem::replace(
                    &mut self.pending_frame,
                    Vec::with_capacity(self.frame_samples),
                );
                self.process_frame(&frame);
            }
        }
    }

    pub fn pop_segment(&mut self) -> Option<Vec<f32>> {
        self.ready_segments.pop_front()
    }

    fn frame_rms(frame: &[f32]) -> f32 {
        if frame.is_empty() {
            return 0.0;
        }
        let sum_sq: f32 = frame.iter().map(|&x| x * x).sum();
        (sum_sq / frame.len() as f32).sqrt()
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
            if !segment.is_empty() {
                self.ready_segments.push_back(segment);
            }
            self.in_speech = false;
            self.silent_frames = 0;
            return;
        }

        // Long uninterrupted speech: emit segment and preserve overlap tail
        if self.active_utterance.len() >= self.max_utterance_samples {
            let overlap_start = self
                .active_utterance
                .len()
                .saturating_sub(self.overlap_samples);
            let tail = self.active_utterance[overlap_start..].to_vec();
            let segment = std::mem::take(&mut self.active_utterance);
            self.ready_segments.push_back(segment);
            self.active_utterance = tail;
            self.silent_frames = 0;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn preserves_preroll_and_splits_on_silence() {
        let mut seg = VadUtteranceSegmenter::new(SegmenterConfig::default());
        // 500ms silence -> 600ms speech -> 500ms silence
        seg.push_samples(&vec![0.0; 8_000]);
        seg.push_samples(&vec![0.1; 9_600]);
        seg.push_samples(&vec![0.0; 8_000]);

        let utterance = seg.pop_segment().expect("expected finalized utterance");
        // 300ms pre-roll (4800) + 600ms speech (9600) + 400ms trailing silence (6400) = 20800
        assert_eq!(utterance.len(), 20_800);
        assert!(seg.pop_segment().is_none());
    }

    #[test]
    fn retains_overlap_on_long_continuous_speech() {
        let mut seg = VadUtteranceSegmenter::new(SegmenterConfig {
            max_utterance_ms: 2_000,
            overlap_ms: 500,
            ..Default::default()
        });
        // 2.5 seconds of uninterrupted speech (40,000 samples)
        seg.push_samples(&vec![0.1; 40_000]);
        let first = seg.pop_segment().expect("expected forced split segment");
        assert_eq!(first.len(), 32_000);
        // Active buffer should still hold the 500ms overlap + remaining 500ms = 16,000 samples
        assert_eq!(seg.active_utterance.len(), 16_000);
    }
}
