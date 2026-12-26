use thiserror::Error;

/// Error returned when an arena allocation would exceed the configured RAM cap.
#[derive(Debug, Error, PartialEq, Eq)]
pub enum ArenaError {
    #[error("arena budget exceeded: requested {requested} bytes, available {available} bytes (cap {cap} bytes)")]
    BudgetExceeded {
        requested: usize,
        available: usize,
        cap: usize,
    },
}

/// Deterministic bump-style byte arena designed for out-of-core chunk rendering.
///
/// Memory is allocated inside a bounded backing buffer and reclaimed instantaneously
/// via [`FrameArena::reset`] between 2-4 second timeline chunks, preventing heap churn
/// and enforcing a hard memory ceiling (< 1 GB total system budget).
#[derive(Debug)]
pub struct FrameArena {
    storage: Vec<u8>,
    offset: usize,
    cap_bytes: usize,
    peak_bytes: usize,
    reset_count: u64,
}

impl FrameArena {
    /// Create a new arena with a strict maximum byte capacity.
    /// Does not pre-allocate the full cap so idle footprint remains minimal (~1 MB core target).
    pub fn new(cap_bytes: usize) -> Self {
        Self {
            storage: Vec::new(),
            offset: 0,
            cap_bytes,
            peak_bytes: 0,
            reset_count: 0,
        }
    }

    /// Reserve a zeroed, 8-byte aligned byte slice from the arena.
    pub fn alloc_zeroed(&mut self, len: usize) -> Result<&mut [u8], ArenaError> {
        let aligned_offset = (self.offset + 7) & !7;
        let end = aligned_offset.checked_add(len).ok_or(ArenaError::BudgetExceeded {
            requested: len,
            available: self.cap_bytes.saturating_sub(self.offset),
            cap: self.cap_bytes,
        })?;

        if end > self.cap_bytes {
            return Err(ArenaError::BudgetExceeded {
                requested: len,
                available: self.cap_bytes.saturating_sub(aligned_offset),
                cap: self.cap_bytes,
            });
        }

        if end > self.storage.len() {
            self.storage.resize(end, 0);
        } else {
            self.storage[aligned_offset..end].fill(0);
        }

        self.offset = end;
        if end > self.peak_bytes {
            self.peak_bytes = end;
        }
        Ok(&mut self.storage[aligned_offset..end])
    }

    /// Reset the cursor to zero so the next chunk reuses the same memory without growing.
    pub fn reset(&mut self) {
        self.offset = 0;
        self.reset_count += 1;
    }

    /// Reset and release backing capacity back to the OS (used when returning to calm idle).
    pub fn shrink_to_idle(&mut self) {
        self.offset = 0;
        self.storage.clear();
        self.storage.shrink_to_fit();
        self.reset_count += 1;
    }

    pub fn used_bytes(&self) -> usize {
        self.offset
    }

    pub fn allocated_capacity(&self) -> usize {
        self.storage.capacity()
    }

    pub fn cap_bytes(&self) -> usize {
        self.cap_bytes
    }

    pub fn peak_bytes(&self) -> usize {
        self.peak_bytes
    }

    pub fn reset_count(&self) -> u64 {
        self.reset_count
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn arena_enforces_cap_and_reuses_memory_across_resets() {
        let mut arena = FrameArena::new(4096);
        assert_eq!(arena.allocated_capacity(), 0);

        {
            let buf = arena.alloc_zeroed(1024).expect("alloc 1");
            buf[0] = 42;
            assert_eq!(buf.len(), 1024);
        }
        assert_eq!(arena.used_bytes(), 1024);

        // Exceeding cap fails cleanly without panicking.
        let err = arena.alloc_zeroed(4000).unwrap_err();
        assert!(matches!(err, ArenaError::BudgetExceeded { .. }));

        // Reset allows reusing the same buffer across chunks.
        arena.reset();
        assert_eq!(arena.used_bytes(), 0);
        assert_eq!(arena.reset_count(), 1);

        let buf2 = arena.alloc_zeroed(1024).expect("alloc 2");
        assert_eq!(buf2[0], 0); // zeroed on reuse
        assert_eq!(arena.peak_bytes(), 1024);

        arena.shrink_to_idle();
        assert_eq!(arena.allocated_capacity(), 0);
    }
}
