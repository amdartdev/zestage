/// Stateful streaming linear resampler converting interleaved PCM16 input at
/// any sample rate & channel count into 16 kHz mono `f32` (`[-1.0, 1.0]`).
///
/// Maintains fractional phase across calls so chunk boundaries never introduce
/// discontinuities or dropped samples.
pub struct StreamingMonoResampler {
    input_rate: u32,
    output_rate: u32,
    channels: usize,
    step: f64,
    phase: f64,
    last_sample: f32,
    has_last: bool,
}

impl StreamingMonoResampler {
    pub fn new(input_rate: u32, output_rate: u32, channels: u16) -> Self {
        let in_r = input_rate.max(8_000);
        let out_r = output_rate.max(8_000);
        let ch = (channels as usize).max(1);
        Self {
            input_rate: in_r,
            output_rate: out_r,
            channels: ch,
            step: (in_r as f64) / (out_r as f64),
            phase: 0.0,
            last_sample: 0.0,
            has_last: false,
        }
    }

    pub fn push_interleaved_pcm16(&mut self, pcm16: &[i16], out: &mut Vec<f32>) {
        if pcm16.is_empty() {
            return;
        }
        let frame_count = pcm16.len() / self.channels;
        if frame_count == 0 {
            return;
        }

        // Downmix to mono f32 first
        let mut mono = Vec::with_capacity(frame_count);
        let inv_scale = 1.0 / (32768.0 * self.channels as f32);
        for frame in pcm16.chunks_exact(self.channels) {
            let sum: f32 = frame.iter().map(|&s| s as f32).sum();
            mono.push(sum * inv_scale);
        }

        if self.input_rate == self.output_rate {
            out.extend_from_slice(&mono);
            return;
        }

        if !self.has_last {
            self.last_sample = mono[0];
            self.has_last = true;
        }

        let len = mono.len() as f64;
        while self.phase < len {
            let idx = self.phase.floor() as isize;
            let frac = (self.phase - idx as f64) as f32;
            let s0 = if idx <= 0 {
                self.last_sample
            } else {
                mono[(idx - 1) as usize]
            };
            let s1 = mono[(idx.max(0) as usize).min(mono.len() - 1)];
            out.push(s0 + (s1 - s0) * frac);
            self.phase += self.step;
        }

        self.phase -= len;
        self.last_sample = *mono.last().unwrap_or(&self.last_sample);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn downsamples_48khz_stereo_to_16khz_mono_accurately() {
        let mut resampler = StreamingMonoResampler::new(48_000, 16_000, 2);
        // 480 stereo frames = 10ms at 48 kHz -> should yield ~160 mono samples at 16 kHz
        let input = vec![16384i16; 480 * 2];
        let mut out = Vec::new();
        resampler.push_interleaved_pcm16(&input, &mut out);
        assert_eq!(out.len(), 160);
        assert!((out[80] - 0.5).abs() < 0.01);
    }
}
