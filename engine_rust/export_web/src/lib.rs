use kestrel_render_gfx::{MeshNode, Scene, SpringConfig};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct FramerMotionExportSpec {
    pub component_name: String,
    pub initial_x: f64,
    pub target_x: f64,
    pub initial_opacity: f64,
    pub target_opacity: f64,
    pub spring: SpringConfig,
}

/// Emit a production-ready React + Framer Motion TSX component matching the Rust SpringSolver.
pub fn emit_framer_motion_tsx(spec: &FramerMotionExportSpec) -> String {
    format!(
        r#"import React from "react";
import {{ motion }} from "framer-motion";

export const {name}: React.FC<{{ children?: React.ReactNode }}> = ({{ children }}) => {{
  return (
    <motion.div
      initial={{{{ x: {ix:.2}, opacity: {io:.2} }}}}
      animate={{{{ x: {tx:.2}, opacity: {to:.2} }}}}
      transition={{{{
        type: "spring",
        stiffness: {stiffness:.2},
        damping: {damping:.2},
        mass: {mass:.2},
      }}}}
    >
      {{children}}
    </motion.div>
  );
}};
"#,
        name = spec.component_name,
        ix = spec.initial_x,
        io = spec.initial_opacity,
        tx = spec.target_x,
        to = spec.target_opacity,
        stiffness = spec.spring.stiffness,
        damping = spec.spring.damping,
        mass = spec.spring.mass,
    )
}

fn color_to_hex(rgb: [f32; 3]) -> String {
    let r = (rgb[0].clamp(0.0, 1.0) * 255.0).round() as u8;
    let g = (rgb[1].clamp(0.0, 1.0) * 255.0).round() as u8;
    let b = (rgb[2].clamp(0.0, 1.0) * 255.0).round() as u8;
    format!("#{r:02X}{g:02X}{b:02X}")
}

fn emit_r3f_node(node: &MeshNode, indent: usize, out: &mut String) {
    let pad = " ".repeat(indent);
    let hex = color_to_hex(node.material.base_color);
    let emissive = color_to_hex(node.material.emissive);
    out.push_str(&format!(
        "{pad}<mesh name=\"{name}\" position={{[{px:.3}, {py:.3}, {pz:.3}]}} rotation={{[{rx:.3}, {ry:.3}, {rz:.3}]}} scale={{[{sx:.3}, {sy:.3}, {sz:.3}]}}>\n",
        name = node.name,
        px = node.position.x,
        py = node.position.y,
        pz = node.position.z,
        rx = node.rotation.x,
        ry = node.rotation.y,
        rz = node.rotation.z,
        sx = node.scale.x,
        sy = node.scale.y,
        sz = node.scale.z,
    ));
    out.push_str(&format!("{pad}  <boxGeometry args={{[1, 1, 1]}} />\n"));
    out.push_str(&format!(
        "{pad}  <meshStandardMaterial color=\"{hex}\" metalness={{{m:.2}}} roughness={{{r:.2}}} emissive=\"{emissive}\" />\n",
        m = node.material.metallic,
        r = node.material.roughness,
    ));
    for child in &node.children {
        emit_r3f_node(child, indent + 2, out);
    }
    out.push_str(&format!("{pad}</mesh>\n"));
}

/// Emit a React Three Fiber (Three.js / R3F) TSX scene component directly from the Rust Scene Graph.
pub fn emit_r3f_scene_tsx(scene: &Scene) -> String {
    let mut nodes_jsx = String::new();
    emit_r3f_node(&scene.root, 6, &mut nodes_jsx);

    let fov_deg = scene.camera.fov_y_rad.to_degrees();
    format!(
        r##"import React from "react";
import {{ Canvas }} from "@react-three/fiber";

export const KestrelScene: React.FC = () => {{
  return (
    <Canvas
      camera={{{{
        position: [{cx:.3}, {cy:.3}, {cz:.3}],
        fov: {fov:.1},
        near: {near:.3},
        far: {far:.1},
      }}}}
      style={{{{ background: "#0B0F17" }}}}
    >
      <ambientLight intensity={{0.45}} />
      <directionalLight position={{[4, 6, 5]}} intensity={{1.2}} />
{nodes}    </Canvas>
  );
}};
"##,
        cx = scene.camera.position.x,
        cy = scene.camera.position.y,
        cz = scene.camera.position.z,
        fov = fov_deg,
        near = scene.camera.near,
        far = scene.camera.far,
        nodes = nodes_jsx,
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use kestrel_render_gfx::{Camera, PbrMaterial, Vec3};

    #[test]
    fn emits_framer_motion_component_matching_spring() {
        let code = emit_framer_motion_tsx(&FramerMotionExportSpec {
            component_name: "HeroCard".into(),
            initial_x: -40.0,
            target_x: 0.0,
            initial_opacity: 0.0,
            target_opacity: 1.0,
            spring: SpringConfig {
                stiffness: 220.0,
                damping: 22.0,
                mass: 1.0,
            },
        });
        assert!(code.contains("import { motion } from \"framer-motion\";"));
        assert!(code.contains("stiffness: 220.00"));
        assert!(code.contains("damping: 22.00"));
    }

    #[test]
    fn emits_r3f_scene_with_pbr_material() {
        let scene = Scene {
            name: "KestrelHero".into(),
            camera: Camera::default(),
            root: MeshNode {
                id: "hero".into(),
                name: "HeroCube".into(),
                position: Vec3::new(0.0, 0.5, 0.0),
                rotation: Vec3::ZERO,
                scale: Vec3::new(1.0, 1.0, 1.0),
                material: PbrMaterial {
                    name: "CyanMetal".into(),
                    base_color: [0.008, 0.518, 0.780],
                    metallic: 0.85,
                    roughness: 0.25,
                    emissive: [0.0, 0.0, 0.0],
                },
                vertices: vec![],
                indices: vec![],
                children: vec![],
                gltf: None,
            },
        };
        let tsx = emit_r3f_scene_tsx(&scene);
        assert!(tsx.contains("@react-three/fiber"));
        assert!(tsx.contains("HeroCube"));
        assert!(tsx.contains("metalness={0.85}"));
        assert!(tsx.contains("#0284C7"));
    }
}
