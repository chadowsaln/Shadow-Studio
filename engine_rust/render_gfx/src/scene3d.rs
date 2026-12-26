use serde::{Deserialize, Serialize};

/// 3D vector.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Vec3 {
    pub x: f32,
    pub y: f32,
    pub z: f32,
}

impl Vec3 {
    pub const ZERO: Vec3 = Vec3 { x: 0.0, y: 0.0, z: 0.0 };
    pub const UNIT_X: Vec3 = Vec3 { x: 1.0, y: 0.0, z: 0.0 };
    pub const UNIT_Y: Vec3 = Vec3 { x: 0.0, y: 1.0, z: 0.0 };
    pub const UNIT_Z: Vec3 = Vec3 { x: 0.0, y: 0.0, z: 1.0 };

    pub fn new(x: f32, y: f32, z: f32) -> Self {
        Self { x, y, z }
    }

    #[allow(clippy::should_implement_trait)]
    pub fn add(self, other: Vec3) -> Vec3 {
        Vec3 { x: self.x + other.x, y: self.y + other.y, z: self.z + other.z }
    }
    #[allow(clippy::should_implement_trait)]
    pub fn sub(self, other: Vec3) -> Vec3 {
        Vec3 { x: self.x - other.x, y: self.y - other.y, z: self.z - other.z }
    }
    #[allow(clippy::should_implement_trait)]
    pub fn mul(self, s: f32) -> Vec3 {
        Vec3 { x: self.x * s, y: self.y * s, z: self.z * s }
    }
    pub fn dot(self, other: Vec3) -> f32 {
        self.x * other.x + self.y * other.y + self.z * other.z
    }
    pub fn cross(self, other: Vec3) -> Vec3 {
        Vec3 {
            x: self.y * other.z - self.z * other.y,
            y: self.z * other.x - self.x * other.z,
            z: self.x * other.y - self.y * other.x,
        }
    }
    pub fn len(self) -> f32 {
        self.dot(self).sqrt()
    }
    pub fn normalized(self) -> Vec3 {
        let l = self.len();
        if l > 0.0 { self.mul(1.0 / l) } else { Vec3::ZERO }
    }
}

/// 4x4 column-major matrix.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Mat4(pub [f32; 16]);

impl Mat4 {
    pub const IDENTITY: Mat4 = Mat4([
        1.0, 0.0, 0.0, 0.0,
        0.0, 1.0, 0.0, 0.0,
        0.0, 0.0, 1.0, 0.0,
        0.0, 0.0, 0.0, 1.0,
    ]);

    pub fn translation(t: Vec3) -> Self {
        Mat4([
            1.0, 0.0, 0.0, 0.0,
            0.0, 1.0, 0.0, 0.0,
            0.0, 0.0, 1.0, 0.0,
            t.x, t.y, t.z, 1.0,
        ])
    }

    pub fn scale(s: Vec3) -> Self {
        Mat4([
            s.x, 0.0, 0.0, 0.0,
            0.0, s.y, 0.0, 0.0,
            0.0, 0.0, s.z, 0.0,
            0.0, 0.0, 0.0, 1.0,
        ])
    }

    pub fn perspective(fov_y_rad: f32, aspect: f32, near: f32, far: f32) -> Self {
        let f = 1.0 / (fov_y_rad / 2.0).tan();
        let nf = 1.0 / (near - far);
        Mat4([
            f / aspect, 0.0, 0.0, 0.0,
            0.0, f, 0.0, 0.0,
            0.0, 0.0, (far + near) * nf, -1.0,
            0.0, 0.0, (2.0 * far * near) * nf, 0.0,
        ])
    }

    pub fn look_at(eye: Vec3, target: Vec3, up: Vec3) -> Self {
        let z = eye.sub(target).normalized();
        let x = up.cross(z).normalized();
        let y = z.cross(x);
        Mat4([
            x.x, y.x, z.x, 0.0,
            x.y, y.y, z.y, 0.0,
            x.z, y.z, z.z, 0.0,
            -x.dot(eye), -y.dot(eye), -z.dot(eye), 1.0,
        ])
    }

    #[allow(clippy::should_implement_trait)]
    pub fn mul(self, other: Mat4) -> Mat4 {
        let a = self.0;
        let b = other.0;
        let mut out = [0.0; 16];
        for col in 0..4usize {
            for row in 0..4usize {
                out[col * 4 + row] =
                    a[row] * b[col * 4]
                        + a[4 + row] * b[col * 4 + 1]
                        + a[8 + row] * b[col * 4 + 2]
                        + a[12 + row] * b[col * 4 + 3];
            }
        }
        Mat4(out)
    }

    /// Transform a point (w=1) and apply perspective divide. Returns None if behind camera.
    pub fn transform_point(self, p: Vec3) -> Option<Vec3> {
        let w = p.x * self.0[3] + p.y * self.0[7] + p.z * self.0[11] + self.0[15];
        if w.abs() < 1e-6 {
            return None;
        }
        let x = (p.x * self.0[0] + p.y * self.0[4] + p.z * self.0[8] + self.0[12]) / w;
        let y = (p.x * self.0[1] + p.y * self.0[5] + p.z * self.0[9] + self.0[13]) / w;
        let z = (p.x * self.0[2] + p.y * self.0[6] + p.z * self.0[10] + self.0[14]) / w;
        Some(Vec3 { x, y, z })
    }
}

/// PBR material (glTF-compatible subset).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PbrMaterial {
    pub name: String,
    pub base_color: [f32; 3],
    pub metallic: f32,
    pub roughness: f32,
    pub emissive: [f32; 3],
}

impl Default for PbrMaterial {
    fn default() -> Self {
        Self {
            name: "default".into(),
            base_color: [0.8, 0.8, 0.8],
            metallic: 0.0,
            roughness: 0.5,
            emissive: [0.0, 0.0, 0.0],
        }
    }
}

/// Camera.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Camera {
    pub position: Vec3,
    pub target: Vec3,
    pub up: Vec3,
    pub fov_y_rad: f32,
    pub near: f32,
    pub far: f32,
}

impl Default for Camera {
    fn default() -> Self {
        Self {
            position: Vec3::new(0.0, 0.0, 5.0),
            target: Vec3::ZERO,
            up: Vec3::UNIT_Y,
            fov_y_rad: 1.047, // 60 deg
            near: 0.1,
            far: 100.0,
        }
    }
}

impl Camera {
    pub fn view_matrix(&self) -> Mat4 {
        Mat4::look_at(self.position, self.target, self.up)
    }
    pub fn projection_matrix(&self, aspect: f32) -> Mat4 {
        Mat4::perspective(self.fov_y_rad, aspect, self.near, self.far)
    }
    pub fn vp_matrix(&self, aspect: f32) -> Mat4 {
        self.projection_matrix(aspect).mul(self.view_matrix())
    }
}

/// Viewport.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Viewport {
    pub width: u32,
    pub height: u32,
}

impl Viewport {
    pub fn aspect(&self) -> f32 {
        self.width as f32 / self.height.max(1) as f32
    }
}

/// Project a world-space point to viewport pixels. Returns None if behind camera.
pub fn project_point(vp: Mat4, viewport: &Viewport, p: Vec3) -> Option<(f32, f32, f32)> {
    let ndc = vp.transform_point(p)?;
    let sx = (ndc.x + 1.0) * 0.5 * viewport.width as f32;
    let sy = (1.0 - ndc.y) * 0.5 * viewport.height as f32;
    Some((sx, sy, ndc.z))
}

/// Mesh node with optional glTF-compatible metadata.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct MeshNode {
    pub id: String,
    pub name: String,
    pub position: Vec3,
    pub rotation: Vec3, // euler angles (radians)
    pub scale: Vec3,
    pub material: PbrMaterial,
    pub vertices: Vec<Vec3>,
    pub indices: Vec<u32>,
    pub children: Vec<MeshNode>,
    pub gltf: Option<serde_json::Value>,
}

impl MeshNode {
    pub fn local_matrix(&self) -> Mat4 {
        Mat4::translation(self.position).mul(Mat4::scale(self.scale))
    }
    pub fn world_matrix(&self) -> Mat4 {
        self.local_matrix()
    }
}

/// Lightweight 3D scene graph.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Scene {
    pub name: String,
    pub root: MeshNode,
    pub camera: Camera,
}

impl Scene {
    pub fn project_node(&self, viewport: &Viewport, node: &MeshNode) -> Vec<(String, f32, f32, f32)> {
        let vp = self.camera.vp_matrix(viewport.aspect());
        let mut out = Vec::new();
        for v in &node.vertices {
            if let Some((sx, sy, z)) = project_point(vp, viewport, *v) {
                out.push((node.id.clone(), sx, sy, z));
            }
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn mat4_translation_moves_point() {
        let m = Mat4::translation(Vec3::new(1.0, 2.0, 3.0));
        let p = m.transform_point(Vec3::ZERO).unwrap();
        assert!((p.x - 1.0).abs() < 1e-4);
        assert!((p.y - 2.0).abs() < 1e-4);
        assert!((p.z - 3.0).abs() < 1e-4);
    }

    #[test]
    fn project_point_mid_screen() {
        let cam = Camera::default();
        let vp = Viewport { width: 800, height: 600 };
        let vp_mat = cam.vp_matrix(vp.aspect());
        // A point at the camera target projects to center.
        let (sx, sy, _z) = project_point(vp_mat, &vp, Vec3::ZERO).unwrap();
        assert!((sx - 400.0).abs() < 1.0);
        assert!((sy - 300.0).abs() < 1.0);
    }

    #[test]
    fn scene_project_node() {
        let scene = Scene {
            name: "test".into(),
            root: MeshNode {
                id: "n1".into(),
                name: "Node 1".into(),
                position: Vec3::ZERO,
                rotation: Vec3::ZERO,
                scale: Vec3::new(1.0, 1.0, 1.0),
                material: PbrMaterial::default(),
                vertices: vec![Vec3::ZERO, Vec3::new(1.0, 0.0, 0.0)],
                indices: vec![],
                children: vec![],
                gltf: Some(serde_json::json!({ "mesh": "primitive-0" })),
            },
            camera: Camera::default(),
        };
        let vp = Viewport { width: 800, height: 600 };
        let proj = scene.project_node(&vp, &scene.root);
        assert_eq!(proj.len(), 2);
        assert_eq!(proj[0].0, "n1");
    }
}
