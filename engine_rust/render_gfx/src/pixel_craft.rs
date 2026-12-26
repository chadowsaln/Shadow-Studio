use serde::{Deserialize, Serialize};
use thiserror::Error;

#[derive(Debug, Error)]
pub enum PixelError {
    #[error("pixel size must be >= 1, got {0}")]
    InvalidPixelSize(u32),
}

/// RGBA8 buffer.
#[derive(Debug, Clone)]
pub struct RgbaBuffer {
    pub width: u32,
    pub height: u32,
    pub pixels: Vec<u8>, // r,g,b,a per pixel
}

impl RgbaBuffer {
    pub fn new(width: u32, height: u32) -> Self {
        Self { width, height, pixels: vec![0; (width as usize) * (height as usize) * 4] }
    }

    pub fn pixel_index(&self, x: u32, y: u32) -> usize {
        ((y * self.width + x) as usize) * 4
    }

    pub fn set(&mut self, x: u32, y: u32, r: u8, g: u8, b: u8, a: u8) {
        let i = self.pixel_index(x, y);
        self.pixels[i] = r;
        self.pixels[i + 1] = g;
        self.pixels[i + 2] = b;
        self.pixels[i + 3] = a;
    }

    pub fn get(&self, x: u32, y: u32) -> (u8, u8, u8, u8) {
        let i = self.pixel_index(x, y);
        (self.pixels[i], self.pixels[i + 1], self.pixels[i + 2], self.pixels[i + 3])
    }
}

/// Predefined color palettes.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Palette {
    KestrelDark,
    Retro,
    Greyscale,
}

impl Palette {
    pub fn colors(&self) -> Vec<[u8; 3]> {
        match self {
            Palette::KestrelDark => vec![
                [0x0b, 0x0c, 0x10],
                [0x1a, 0x1d, 0x23],
                [0x2d, 0x31, 0x3a],
                [0x4a, 0x4f, 0x5b],
                [0x8b, 0x93, 0xa0],
            ],
            Palette::Retro => vec![
                [0x1a, 0x1a, 0x2a],
                [0x5a, 0x1a, 0x5a],
                [0x5a, 0x5a, 0x1a],
                [0x1a, 0x5a, 0x5a],
                [0xaa, 0xaa, 0xaa],
            ],
            Palette::Greyscale => (0..=255).step_by(32).map(|v| [v as u8, v as u8, v as u8]).collect(),
        }
    }
}

/// Quantize an RGB color to the nearest palette color (Euclidean distance).
pub fn quantize_rgb(color: [u8; 3], palette: &[[u8; 3]]) -> [u8; 3] {
    palette
        .iter()
        .min_by_key(|c| {
            let dr = color[0] as i32 - c[0] as i32;
            let dg = color[1] as i32 - c[1] as i32;
            let db = color[2] as i32 - c[2] as i32;
            (dr * dr + dg * dg + db * db) as u32
        })
        .copied()
        .unwrap_or(color)
}

/// Nearest-neighbor integer pixelizer: downscale into `pixel_size` blocks using the
/// top-left sample, then quantize each block to a palette color.
pub fn pixelize(buffer: &RgbaBuffer, pixel_size: u32, palette: Palette) -> Result<RgbaBuffer, PixelError> {
    if pixel_size == 0 {
        return Err(PixelError::InvalidPixelSize(pixel_size));
    }
    let colors = palette.colors();
    let mut out = RgbaBuffer::new(buffer.width, buffer.height);
    for by in (0..buffer.height).step_by(pixel_size as usize) {
        for bx in (0..buffer.width).step_by(pixel_size as usize) {
            let (r, g, b, a) = buffer.get(bx, by);
            let q = quantize_rgb([r, g, b], &colors);
            let bx_end = (bx + pixel_size).min(buffer.width);
            let by_end = (by + pixel_size).min(buffer.height);
            for y in by..by_end {
                for x in bx..bx_end {
                    out.set(x, y, q[0], q[1], q[2], a);
                }
            }
        }
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pixelize_quantizes_to_palette() {
        let mut buf = RgbaBuffer::new(4, 4);
        for y in 0..4 {
            for x in 0..4 {
                buf.set(x, y, 200, 50, 30, 255);
            }
        }
        let out = pixelize(&buf, 2, Palette::KestrelDark).unwrap();
        // All pixels should be a palette color (not the original 200,50,30).
        let (r, g, b, _) = out.get(0, 0);
        assert!(Palette::KestrelDark.colors().contains(&[r, g, b]));
        assert_eq!(out.get(3, 3).3, 255);
    }

    #[test]
    fn pixelize_rejects_zero_size() {
        let buf = RgbaBuffer::new(4, 4);
        assert!(pixelize(&buf, 0, Palette::Retro).is_err());
    }

    #[test]
    fn quantize_rgb_picks_nearest() {
        let pal = vec![[0, 0, 0], [255, 255, 255]];
        assert_eq!(quantize_rgb([10, 10, 10], &pal), [0, 0, 0]);
        assert_eq!(quantize_rgb([240, 240, 240], &pal), [255, 255, 255]);
    }
}
