//! Hexagonal Architecture Ports (Traits) for KADR.
//!
//! All external systems (FFmpeg decode, OS keyring secret storage, local/cloud
//! project persistence, MCP tool bridges) plug into these stable interfaces so
//! the core domain remains pure, deterministic, and easy to swap or test.

use std::collections::HashMap;

use serde::{Deserialize, Serialize};
use thiserror::Error;

#[derive(Debug, Error)]
pub enum PortError {
    #[error("not found: {0}")]
    NotFound(String),
    #[error("unavailable: {0}")]
    Unavailable(String),
    #[error("io error: {0}")]
    Io(String),
}

/// Secure credential custody boundary (OS Keyring on desktop, KMS on SaaS).
pub trait SecretVaultPort: Send + Sync {
    fn put_secret(&mut self, key: &str, value: &str) -> Result<(), PortError>;
    fn get_secret(&self, key: &str) -> Result<Option<String>, PortError>;
    fn delete_secret(&mut self, key: &str) -> Result<(), PortError>;
}

/// Local-first or cloud project persistence boundary (`.kadr` / SQLite / S3).
pub trait ProjectStorePort: Send + Sync {
    fn save_manifest(&mut self, project_id: &str, json: &str) -> Result<(), PortError>;
    fn load_manifest(&self, project_id: &str) -> Result<String, PortError>;
}

/// Summary descriptor for an external tool exposed through a bridge (e.g. Composio MCP).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExternalToolSummary {
    pub name: String,
    pub description: String,
}

/// External tool bridge boundary implemented by `kestrel-ai-gateway::mcp`.
pub trait ToolBridgePort: Send {
    fn list_tools(&mut self) -> Result<Vec<ExternalToolSummary>, PortError>;
    fn invoke_tool(
        &mut self,
        name: &str,
        args: serde_json::Value,
    ) -> Result<serde_json::Value, PortError>;
}

/// Lightweight in-memory `SecretVaultPort` implementation for tests and ephemeral sessions.
#[derive(Default)]
pub struct InMemorySecretVault {
    entries: HashMap<String, String>,
}

impl SecretVaultPort for InMemorySecretVault {
    fn put_secret(&mut self, key: &str, value: &str) -> Result<(), PortError> {
        self.entries.insert(key.to_string(), value.to_string());
        Ok(())
    }

    fn get_secret(&self, key: &str) -> Result<Option<String>, PortError> {
        Ok(self.entries.get(key).cloned())
    }

    fn delete_secret(&mut self, key: &str) -> Result<(), PortError> {
        self.entries.remove(key);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn in_memory_vault_round_trips_and_deletes() {
        let mut vault = InMemorySecretVault::default();
        assert_eq!(vault.get_secret("gemini").expect("get"), None);
        vault.put_secret("gemini", "redacted-test").expect("put");
        assert_eq!(
            vault.get_secret("gemini").expect("get"),
            Some("redacted-test".to_string())
        );
        vault.delete_secret("gemini").expect("del");
        assert_eq!(vault.get_secret("gemini").expect("get"), None);
    }
}
