use std::collections::HashMap;

use serde::{Deserialize, Serialize};
use thiserror::Error;

pub const HOST_PLUGIN_ABI_VERSION: u32 = 1;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PluginAbi {
    Wasm,
    CAbi,
    BuiltinRust,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PluginManifest {
    pub id: String,
    pub name: String,
    pub version: String,
    pub abi: PluginAbi,
    pub abi_version: u32,
    pub estimated_ram_kb: usize,
    pub capabilities: Vec<String>,
}

#[derive(Debug, Error, PartialEq, Eq)]
pub enum PluginError {
    #[error("ABI mismatch for plugin {id}: host={host}, plugin={plugin}")]
    AbiMismatch { id: String, host: u32, plugin: u32 },
    #[error("plugin memory cap exceeded: requested {requested_kb} KB, remaining {remaining_kb} KB")]
    MemoryBudgetExceeded {
        requested_kb: usize,
        remaining_kb: usize,
    },
    #[error("plugin not found: {0}")]
    NotFound(String),
    #[error("plugin already registered: {0}")]
    Duplicate(String),
}

/// Execution contract for isolated Kestrel plugins (filters, marketing tools, exporters).
pub trait KestrelPlugin: Send + Sync {
    fn manifest(&self) -> &PluginManifest;
    fn invoke(&self, input: &serde_json::Value) -> Result<serde_json::Value, String>;
}

/// Built-in sample video color/telemetry filter plugin validating the modular host contract.
pub struct VignetteFilterPlugin {
    manifest: PluginManifest,
}

impl Default for VignetteFilterPlugin {
    fn default() -> Self {
        Self {
            manifest: PluginManifest {
                id: "kestrel.filter.vignette".into(),
                name: "Studio Vignette Filter".into(),
                version: "0.1.0".into(),
                abi: PluginAbi::Wasm,
                abi_version: HOST_PLUGIN_ABI_VERSION,
                estimated_ram_kb: 512,
                capabilities: vec!["video_filter".into()],
            },
        }
    }
}

impl KestrelPlugin for VignetteFilterPlugin {
    fn manifest(&self) -> &PluginManifest {
        &self.manifest
    }

    fn invoke(&self, input: &serde_json::Value) -> Result<serde_json::Value, String> {
        let strength = input
            .get("strength")
            .and_then(|v| v.as_f64())
            .unwrap_or(0.35)
            .clamp(0.0, 1.0);
        Ok(serde_json::json!({
            "plugin": self.manifest.id,
            "applied": true,
            "strength": strength,
            "abi": "wasm",
        }))
    }
}

/// Lazy-loading modular plugin host enforcing ABI compatibility and a hard RAM budget.
pub struct PluginRegistry {
    max_ram_kb: usize,
    active_ram_kb: usize,
    plugins: HashMap<String, Box<dyn KestrelPlugin>>,
}

impl PluginRegistry {
    pub fn new(max_ram_kb: usize) -> Self {
        Self {
            max_ram_kb,
            active_ram_kb: 0,
            plugins: HashMap::new(),
        }
    }

    pub fn load(&mut self, plugin: Box<dyn KestrelPlugin>) -> Result<(), PluginError> {
        let manifest = plugin.manifest().clone();
        if manifest.abi_version != HOST_PLUGIN_ABI_VERSION {
            return Err(PluginError::AbiMismatch {
                id: manifest.id,
                host: HOST_PLUGIN_ABI_VERSION,
                plugin: manifest.abi_version,
            });
        }
        if self.plugins.contains_key(&manifest.id) {
            return Err(PluginError::Duplicate(manifest.id));
        }
        let remaining = self.max_ram_kb.saturating_sub(self.active_ram_kb);
        if manifest.estimated_ram_kb > remaining {
            return Err(PluginError::MemoryBudgetExceeded {
                requested_kb: manifest.estimated_ram_kb,
                remaining_kb: remaining,
            });
        }
        self.active_ram_kb += manifest.estimated_ram_kb;
        self.plugins.insert(manifest.id, plugin);
        Ok(())
    }

    pub fn unload(&mut self, id: &str) -> Result<(), PluginError> {
        let removed = self
            .plugins
            .remove(id)
            .ok_or_else(|| PluginError::NotFound(id.to_string()))?;
        self.active_ram_kb = self
            .active_ram_kb
            .saturating_sub(removed.manifest().estimated_ram_kb);
        Ok(())
    }

    pub fn invoke(&self, id: &str, input: &serde_json::Value) -> Result<serde_json::Value, String> {
        let plugin = self
            .plugins
            .get(id)
            .ok_or_else(|| format!("plugin not loaded: {id}"))?;
        plugin.invoke(input)
    }

    pub fn list_manifests(&self) -> Vec<PluginManifest> {
        let mut list: Vec<_> = self.plugins.values().map(|p| p.manifest().clone()).collect();
        list.sort_by(|a, b| a.id.cmp(&b.id));
        list
    }

    pub fn active_ram_kb(&self) -> usize {
        self.active_ram_kb
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lazy_plugin_load_invoke_and_unload_reclaims_budget() {
        let mut host = PluginRegistry::new(1024);
        host.load(Box::new(VignetteFilterPlugin::default()))
            .expect("load plugin");
        assert_eq!(host.active_ram_kb(), 512);

        let res = host
            .invoke("kestrel.filter.vignette", &serde_json::json!({"strength": 0.6}))
            .expect("invoke succeeds");
        assert_eq!(res["applied"], true);

        host.unload("kestrel.filter.vignette").expect("unload");
        assert_eq!(host.active_ram_kb(), 0);
    }

    #[test]
    fn rejects_plugin_exceeding_memory_budget() {
        let mut host = PluginRegistry::new(256);
        let err = host
            .load(Box::new(VignetteFilterPlugin::default()))
            .unwrap_err();
        assert!(matches!(err, PluginError::MemoryBudgetExceeded { .. }));
    }
}
