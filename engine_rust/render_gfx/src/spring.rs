use serde::{Deserialize, Serialize};

/// Spring configuration matching Framer Motion semantics.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct SpringConfig {
    pub stiffness: f64,
    pub damping: f64,
    pub mass: f64,
}

impl Default for SpringConfig {
    fn default() -> Self {
        Self { stiffness: 100.0, damping: 10.0, mass: 1.0 }
    }
}

/// State of the spring oscillator relative to its target.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct SpringState {
    pub position: f64,
    pub velocity: f64,
}

/// Result of one analytic integration step.
#[derive(Debug, Clone, Copy)]
pub struct SpringStep {
    pub state: SpringState,
    pub settled: bool,
}

/// Damped spring physics solver (Framer Motion style).
///
/// Uses the exact analytic solution of the damped harmonic oscillator so the
/// integration is stable for any dt and never accumulates energy.
pub struct SpringSolver {
    config: SpringConfig,
}

impl SpringSolver {
    pub fn new(config: SpringConfig) -> Self {
        Self { config }
    }

    /// Advance `state` toward `target` over `dt` seconds.
    pub fn step(&self, state: SpringState, target: f64, dt: f64) -> SpringStep {
        let k = self.config.stiffness;
        let c = self.config.damping;
        let m = self.config.mass.max(1e-6);
        let dt = dt.max(0.0);

        let x0 = state.position - target;
        let v0 = state.velocity;
        let zeta = c / (2.0 * (k * m).sqrt());
        let omega_n = (k / m).sqrt();

        let (dx, dv) = if zeta < 1.0 {
            // Underdamped.
            let omega_d = omega_n * (1.0 - zeta * zeta).sqrt();
            let e = (-zeta * omega_n * dt).exp();
            let c_ = (omega_d * dt).cos();
            let s = (omega_d * dt).sin();
            let a = x0;
            let b = (v0 + zeta * omega_n * x0) / omega_d;
            let dx = e * (a * c_ + b * s);
            let dv = e * ((-zeta * omega_n) * (a * c_ + b * s) + (-a * omega_d * s + b * omega_d * c_));
            (dx, dv)
        } else if zeta > 1.0 {
            // Overdamped.
            let l1 = -zeta * omega_n + omega_n * (zeta * zeta - 1.0).sqrt();
            let l2 = -zeta * omega_n - omega_n * (zeta * zeta - 1.0).sqrt();
            let c1 = (v0 - l2 * x0) / (l1 - l2);
            let c2 = x0 - c1;
            let e1 = (l1 * dt).exp();
            let e2 = (l2 * dt).exp();
            let dx = c1 * e1 + c2 * e2;
            let dv = c1 * l1 * e1 + c2 * l2 * e2;
            (dx, dv)
        } else {
            // Critically damped.
            let e = (-omega_n * dt).exp();
            let dx = e * (x0 + (v0 + omega_n * x0) * dt);
            let dv = e * (v0 - omega_n * (v0 + omega_n * x0) * dt);
            (dx, dv)
        };

        let settled = dx.abs() < 1e-3 && dv.abs() < 1e-2;
        SpringStep {
            state: SpringState { position: target + dx, velocity: dv },
            settled,
        }
    }

    /// Whether `state` is settled relative to `target`.
    pub fn is_settled(&self, state: SpringState, target: f64) -> bool {
        (state.position - target).abs() < 1e-3 && state.velocity.abs() < 1e-2
    }
}

impl Default for SpringSolver {
    fn default() -> Self {
        Self::new(SpringConfig::default())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn spring_settles_to_target() {
        let solver = SpringSolver::default();
        let mut state = SpringState { position: 0.0, velocity: 0.0 };
        let target = 10.0;
        let mut settled = false;
        for _ in 0..10_000 {
            let step = solver.step(state, target, 1.0 / 60.0);
            state = step.state;
            if step.settled {
                settled = true;
                break;
            }
        }
        assert!(settled, "spring should settle");
        assert!((state.position - target).abs() < 1e-2);
    }

    #[test]
    fn spring_is_settled_at_target() {
        let solver = SpringSolver::default();
        let state = SpringState { position: 5.0, velocity: 0.0 };
        assert!(solver.is_settled(state, 5.0));
        assert!(!solver.is_settled(SpringState { position: 5.1, velocity: 0.0 }, 5.0));
    }
}
