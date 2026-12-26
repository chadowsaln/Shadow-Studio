use serde::{Deserialize, Serialize};

/// A cubic Bézier segment: P0 -> P1 -> P2 -> P3.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct CubicBezier {
    pub p0: [f64; 2],
    pub p1: [f64; 2],
    pub p2: [f64; 2],
    pub p3: [f64; 2],
}

impl CubicBezier {
    /// Evaluate the point on the curve at t in [0, 1] (clamped).
    pub fn eval(&self, t: f64) -> [f64; 2] {
        let t = t.clamp(0.0, 1.0);
        let omt = 1.0 - t;
        let omt2 = omt * omt;
        let omt3 = omt2 * omt;
        let t2 = t * t;
        let t3 = t2 * t;
        let x = omt3 * self.p0[0] + 3.0 * omt2 * t * self.p1[0] + 3.0 * omt * t2 * self.p2[0] + t3 * self.p3[0];
        let y = omt3 * self.p0[1] + 3.0 * omt2 * t * self.p1[1] + 3.0 * omt * t2 * self.p2[1] + t3 * self.p3[1];
        [x, y]
    }

    /// Evaluate the tangent (derivative) at t in [0, 1] (clamped).
    pub fn derivative(&self, t: f64) -> [f64; 2] {
        let t = t.clamp(0.0, 1.0);
        let omt = 1.0 - t;
        let omt2 = omt * omt;
        let t2 = t * t;
        let x = 3.0 * omt2 * (self.p1[0] - self.p0[0])
            + 6.0 * omt * t * (self.p2[0] - self.p1[0])
            + 3.0 * t2 * (self.p3[0] - self.p2[0]);
        let y = 3.0 * omt2 * (self.p1[1] - self.p0[1])
            + 6.0 * omt * t * (self.p2[1] - self.p1[1])
            + 3.0 * t2 * (self.p3[1] - self.p2[1]);
        [x, y]
    }
}

/// CSS-style cubic-bezier easing: solves x(t) then reads y(t).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct EaseBezier {
    pub x1: f64,
    pub y1: f64,
    pub x2: f64,
    pub y2: f64,
}

impl EaseBezier {
    pub fn solve(&self, x: f64) -> f64 {
        let x = x.clamp(0.0, 1.0);
        let mut t = x;
        for _ in 0..10 {
            let xt = self.eval_x(t);
            let slope = self.slope_x(t);
            if slope.abs() < 1e-9 {
                break;
            }
            let step = (xt - x) / slope;
            t = (t - step).clamp(0.0, 1.0);
        }
        self.eval_y(t)
    }

    fn eval_x(&self, t: f64) -> f64 {
        let omt = 1.0 - t;
        3.0 * omt * omt * t * self.x1 + 3.0 * omt * t * t * self.x2 + t * t * t
    }

    fn slope_x(&self, t: f64) -> f64 {
        let omt = 1.0 - t;
        3.0 * omt * omt * self.x1
            + 6.0 * omt * t * (self.x2 - self.x1)
            + 3.0 * t * t * (1.0 - self.x2)
    }

    fn eval_y(&self, t: f64) -> f64 {
        let omt = 1.0 - t;
        3.0 * omt * omt * t * self.y1 + 3.0 * omt * t * t * self.y2 + t * t * t
    }
}

/// A single keyframe with an optional easing override.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Keyframe<T> {
    pub time: f64, // seconds
    pub value: T,
    pub ease: Option<EaseBezier>,
}

impl<T: Clone> Keyframe<T> {
    pub fn linear(time: f64, value: T) -> Self {
        Self { time, value, ease: None }
    }
}

/// Linearly interpolate between two keyframes at time `t`, applying easing.
pub fn interpolate<T, F>(k0: &Keyframe<T>, k1: &Keyframe<T>, t: f64, lerp: F) -> T
where
    F: Fn(&T, &T, f64) -> T,
{
    let span = k1.time - k0.time;
    let u = if span > 0.0 { ((t - k0.time) / span).clamp(0.0, 1.0) } else { 0.0 };
    let eased = match k0.ease {
        Some(e) => e.solve(u),
        None => u,
    };
    lerp(&k0.value, &k1.value, eased)
}

/// Return the interpolated value for the bracketing segment, or clamp to ends.
fn segment<T: Clone, F: Fn(&T, &T, f64) -> T>(kfs: &[Keyframe<T>], t: f64, lerp: F) -> Option<T> {
    if kfs.is_empty() {
        return None;
    }
    if kfs.len() == 1 {
        return Some(kfs[0].value.clone());
    }
    if t <= kfs[0].time {
        return Some(kfs[0].value.clone());
    }
    let last = kfs.len() - 1;
    if t >= kfs[last].time {
        return Some(kfs[last].value.clone());
    }
    for i in 0..last {
        if t >= kfs[i].time && t <= kfs[i + 1].time {
            return Some(interpolate(&kfs[i], &kfs[i + 1], t, lerp));
        }
    }
    None
}

/// A single vector layer with keyframed position and scale.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct VectorLayer {
    pub id: String,
    pub position: Vec<Keyframe<[f64; 2]>>,
    pub scale: Vec<Keyframe<[f64; 2]>>,
}

impl VectorLayer {
    pub fn position_at(&self, t: f64) -> Option<[f64; 2]> {
        segment(&self.position, t, |a, b, u| [a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u])
    }
    pub fn scale_at(&self, t: f64) -> Option<[f64; 2]> {
        segment(&self.scale, t, |a, b, u| [a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u])
    }
}

/// A Lottie-style composition evaluated at a given time.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Composition {
    pub layers: Vec<VectorLayer>,
    pub duration: f64,
}

impl Composition {
    pub fn eval(&self, t: f64) -> Vec<(String, [f64; 2], [f64; 2])> {
        let t = t.clamp(0.0, self.duration);
        self.layers
            .iter()
            .filter_map(|layer| {
                let pos = layer.position_at(t)?;
                let scl = layer.scale_at(t)?;
                Some((layer.id.clone(), pos, scl))
            })
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cubic_bezier_endpoints() {
        let b = CubicBezier { p0: [0.0, 0.0], p1: [0.0, 0.0], p2: [1.0, 1.0], p3: [1.0, 1.0] };
        assert_eq!(b.eval(0.0), [0.0, 0.0]);
        assert_eq!(b.eval(1.0), [1.0, 1.0]);
        let mid = b.eval(0.5);
        assert!((mid[0] - 0.5).abs() < 1e-9);
    }

    #[test]
    fn ease_solve_monotonic() {
        let ease = EaseBezier { x1: 0.42, y1: 0.0, x2: 0.58, y2: 1.0 };
        assert!((ease.solve(0.0) - 0.0).abs() < 1e-6);
        assert!((ease.solve(1.0) - 1.0).abs() < 1e-6);
        let a = ease.solve(0.25);
        let b = ease.solve(0.75);
        assert!(a < b);
    }

    #[test]
    fn composition_eval_clamps_and_layers() {
        let comp = Composition {
            duration: 2.0,
            layers: vec![VectorLayer {
                id: "layer-1".into(),
                position: vec![Keyframe::linear(0.0, [0.0, 0.0]), Keyframe::linear(2.0, [10.0, 10.0])],
                scale: vec![Keyframe::linear(0.0, [1.0, 1.0]), Keyframe::linear(2.0, [2.0, 2.0])],
            }],
        };
        let r = comp.eval(-1.0);
        assert_eq!(r[0].1, [0.0, 0.0]);
        let r = comp.eval(2.0);
        assert_eq!(r[0].1, [10.0, 10.0]);
        let r = comp.eval(1.0);
        assert_eq!(r[0].1, [5.0, 5.0]);
        assert_eq!(r[0].2, [1.5, 1.5]);
    }
}
