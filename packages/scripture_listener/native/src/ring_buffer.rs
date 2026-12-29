use std::cell::UnsafeCell;
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};

/// Wait-free Single-Producer Single-Consumer (SPSC) audio ring buffer.
///
/// Designed so the OS audio capture callback thread never allocates or blocks
/// on a mutex—even while downstream VAD or STT inference is busy.
pub struct SpscAudioRingBuffer {
    storage: Box<[UnsafeCell<f32>]>,
    mask: usize,
    write_pos: AtomicUsize,
    read_pos: AtomicUsize,
    total_pushed: AtomicU64,
    dropped_samples: AtomicU64,
}

// SAFETY: Only one producer thread calls `push_slice` (writing to `write_pos`)
// and only one consumer thread calls `pop_slice` (reading from `read_pos`),
// synchronized with Acquire/Release atomics.
unsafe impl Send for SpscAudioRingBuffer {}
unsafe impl Sync for SpscAudioRingBuffer {}

impl SpscAudioRingBuffer {
    /// Creates a ring buffer whose capacity is rounded up to the next power of two.
    pub fn with_min_capacity(min_capacity: usize) -> Self {
        let capacity = min_capacity.max(2).next_power_of_two();
        let mut vec = Vec::with_capacity(capacity);
        for _ in 0..capacity {
            vec.push(UnsafeCell::new(0.0));
        }
        Self {
            storage: vec.into_boxed_slice(),
            mask: capacity - 1,
            write_pos: AtomicUsize::new(0),
            read_pos: AtomicUsize::new(0),
            total_pushed: AtomicU64::new(0),
            dropped_samples: AtomicU64::new(0),
        }
    }

    pub fn capacity(&self) -> usize {
        self.storage.len()
    }

    /// Pushes as many samples as fit without blocking. Any overflow is counted
    /// in `dropped_samples` rather than stalling the audio callback.
    pub fn push_slice(&self, samples: &[f32]) -> usize {
        let cap = self.capacity();
        let write = self.write_pos.load(Ordering::Relaxed);
        let read = self.read_pos.load(Ordering::Acquire);
        let used = write.wrapping_sub(read);
        let free = cap.saturating_sub(used);
        let to_write = samples.len().min(free);

        for (i, &sample) in samples.iter().take(to_write).enumerate() {
            let idx = write.wrapping_add(i) & self.mask;
            // SAFETY: `idx` is strictly within the free region owned by producer.
            unsafe {
                *self.storage[idx].get() = sample;
            }
        }

        self.write_pos
            .store(write.wrapping_add(to_write), Ordering::Release);
        self.total_pushed
            .fetch_add(to_write as u64, Ordering::Relaxed);

        let dropped = samples.len() - to_write;
        if dropped > 0 {
            self.dropped_samples
                .fetch_add(dropped as u64, Ordering::Relaxed);
        }
        to_write
    }

    /// Pops up to `out.len()` samples into `out` without blocking.
    pub fn pop_slice(&self, out: &mut [f32]) -> usize {
        let read = self.read_pos.load(Ordering::Relaxed);
        let write = self.write_pos.load(Ordering::Acquire);
        let available = write.wrapping_sub(read);
        let to_read = out.len().min(available);

        for (i, slot) in out.iter_mut().take(to_read).enumerate() {
            let idx = read.wrapping_add(i) & self.mask;
            // SAFETY: `idx` is strictly within the populated region owned by consumer.
            *slot = unsafe { *self.storage[idx].get() };
        }

        self.read_pos
            .store(read.wrapping_add(to_read), Ordering::Release);
        to_read
    }

    pub fn available_read(&self) -> usize {
        let write = self.write_pos.load(Ordering::Acquire);
        let read = self.read_pos.load(Ordering::Relaxed);
        write.wrapping_sub(read)
    }

    pub fn total_pushed(&self) -> u64 {
        self.total_pushed.load(Ordering::Relaxed)
    }

    pub fn dropped_samples(&self) -> u64 {
        self.dropped_samples.load(Ordering::Relaxed)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pushes_and_pops_without_dropping_across_wraparound() {
        let rb = SpscAudioRingBuffer::with_min_capacity(16);
        assert_eq!(rb.capacity(), 16);

        let chunk1: Vec<f32> = (0..10).map(|i| i as f32).collect();
        assert_eq!(rb.push_slice(&chunk1), 10);

        let mut out = vec![0.0; 6];
        assert_eq!(rb.pop_slice(&mut out), 6);
        assert_eq!(out, vec![0.0, 1.0, 2.0, 3.0, 4.0, 5.0]);

        // Wrap around the ring boundary cleanly
        let chunk2: Vec<f32> = (10..22).map(|i| i as f32).collect();
        assert_eq!(rb.push_slice(&chunk2), 12);
        assert_eq!(rb.dropped_samples(), 0);

        let mut rest = vec![0.0; 16];
        assert_eq!(rb.pop_slice(&mut rest), 16);
        let expected: Vec<f32> = (6..22).map(|i| i as f32).collect();
        assert_eq!(rest, expected);
    }

    #[test]
    fn tracks_overflow_instead_of_blocking() {
        let rb = SpscAudioRingBuffer::with_min_capacity(8);
        let data = vec![1.0; 12];
        assert_eq!(rb.push_slice(&data), 8);
        assert_eq!(rb.dropped_samples(), 4);
    }
}
