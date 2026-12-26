use std::sync::atomic::{AtomicU32, AtomicUsize, Ordering};

/// Lock-free, 100% safe-Rust single-producer single-consumer stereo audio ring buffer.
///
/// Backed by a pre-allocated fixed array of `AtomicU32` bit-packed `f32` samples so
/// `push_frame` and `pop_frame` perform zero heap allocations and zero locks.
#[derive(Debug)]
pub struct AudioRingBuffer {
    slots: Box<[AtomicU32]>,
    cap_frames: usize,
    cap_mask: usize,
    head: AtomicUsize,
    tail: AtomicUsize,
}

impl AudioRingBuffer {
    /// Create a stereo ring buffer with power-of-two frame capacity (min 2).
    pub fn new(capacity_frames: usize) -> Self {
        let cap_frames = capacity_frames.max(2).next_power_of_two();
        let slots = (0..cap_frames * 2)
            .map(|_| AtomicU32::new(0))
            .collect::<Vec<_>>()
            .into_boxed_slice();
        Self {
            slots,
            cap_frames,
            cap_mask: cap_frames - 1,
            head: AtomicUsize::new(0),
            tail: AtomicUsize::new(0),
        }
    }

    pub fn capacity(&self) -> usize {
        self.cap_frames
    }

    pub fn len(&self) -> usize {
        let head = self.head.load(Ordering::Acquire);
        let tail = self.tail.load(Ordering::Acquire);
        head.wrapping_sub(tail) & self.cap_mask
    }

    pub fn is_empty(&self) -> bool {
        self.len() == 0
    }

    pub fn free(&self) -> usize {
        self.cap_frames - 1 - self.len()
    }

    /// Push one stereo frame `(left, right)` without blocking or allocating.
    pub fn push_frame(&self, left: f32, right: f32) -> bool {
        let head = self.head.load(Ordering::Relaxed);
        let next_head = head.wrapping_add(1) & self.cap_mask;
        let tail = self.tail.load(Ordering::Acquire);
        if next_head == tail {
            return false;
        }
        let base = head * 2;
        self.slots[base].store(left.to_bits(), Ordering::Relaxed);
        self.slots[base + 1].store(right.to_bits(), Ordering::Relaxed);
        self.head.store(next_head, Ordering::Release);
        true
    }

    /// Pop one stereo frame `(left, right)` without blocking or allocating.
    pub fn pop_frame(&self) -> Option<(f32, f32)> {
        let tail = self.tail.load(Ordering::Relaxed);
        let head = self.head.load(Ordering::Acquire);
        if tail == head {
            return None;
        }
        let base = tail * 2;
        let left = f32::from_bits(self.slots[base].load(Ordering::Relaxed));
        let right = f32::from_bits(self.slots[base + 1].load(Ordering::Relaxed));
        let next_tail = tail.wrapping_add(1) & self.cap_mask;
        self.tail.store(next_tail, Ordering::Release);
        Some((left, right))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lock_free_ring_buffer_preserves_stereo_order_and_bounds() {
        let rb = AudioRingBuffer::new(4);
        assert_eq!(rb.capacity(), 4);
        assert!(rb.is_empty());

        assert!(rb.push_frame(0.25, -0.25));
        assert!(rb.push_frame(0.5, -0.5));
        assert!(rb.push_frame(0.75, -0.75));
        assert!(!rb.push_frame(1.0, -1.0)); // full (cap - 1 usable slots)

        assert_eq!(rb.pop_frame(), Some((0.25, -0.25)));
        assert_eq!(rb.pop_frame(), Some((0.5, -0.5)));
        assert_eq!(rb.pop_frame(), Some((0.75, -0.75)));
        assert_eq!(rb.pop_frame(), None);
        assert!(rb.is_empty());
    }
}
