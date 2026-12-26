//! Minimal Streamable-HTTP MCP (Model Context Protocol) client with first-class
//! support for Composio (`https://connect.composio.dev/mcp`).
//!
//! Zero extra crate dependencies: reuses `reqwest::blocking`, `serde`, and
//! `serde_json` from `kestrel-ai-gateway`, and redacts secrets from all errors.

use std::time::Duration;

use kestrel_core::{ExternalToolSummary, PortError, ToolBridgePort};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use thiserror::Error;

use crate::redact_secret;

/// Default remote MCP endpoint for Composio.
pub const DEFAULT_COMPOSIO_MCP_URL: &str = "https://connect.composio.dev/mcp";

/// Supported HTTP authentication headers for remote MCP servers.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum McpAuthHeader {
    /// `x-consumer-api-key: <key>` (default for `connect.composio.dev/mcp`).
    ConsumerApiKey,
    /// `Authorization: Bearer <token>`.
    Bearer,
}

/// Configuration for connecting to a remote Streamable-HTTP MCP server.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct McpClientConfig {
    pub url: String,
    pub api_key: String,
    pub auth_header: McpAuthHeader,
    pub timeout_secs: u64,
}

impl McpClientConfig {
    /// Create a default configuration targeting Composio's remote MCP server.
    pub fn composio(api_key: impl Into<String>) -> Self {
        Self {
            url: DEFAULT_COMPOSIO_MCP_URL.to_string(),
            api_key: api_key.into(),
            auth_header: McpAuthHeader::ConsumerApiKey,
            timeout_secs: 30,
        }
    }

    pub fn with_url(mut self, url: impl Into<String>) -> Self {
        self.url = url.into();
        self
    }

    pub fn with_auth_header(mut self, header: McpAuthHeader) -> Self {
        self.auth_header = header;
        self
    }
}

/// Metadata for a tool exposed by an MCP server via `tools/list`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct McpTool {
    pub name: String,
    #[serde(default)]
    pub description: String,
    #[serde(default, rename = "inputSchema")]
    pub input_schema: Value,
}

/// Errors produced by `McpClient`. All messages are secret-redacted.
#[derive(Debug, Error)]
pub enum McpError {
    #[error("missing MCP API key")]
    MissingApiKey,
    #[error("MCP transport error: {0}")]
    Transport(String),
    #[error("MCP server returned HTTP {status}: {body}")]
    Http { status: u16, body: String },
    #[error("MCP JSON-RPC error ({code}): {message}")]
    Rpc { code: i64, message: String },
    #[error("invalid MCP payload: {0}")]
    InvalidPayload(String),
}

/// Blocking JSON-RPC 2.0 client for Streamable-HTTP MCP endpoints.
pub struct McpClient {
    config: McpClientConfig,
    http: reqwest::blocking::Client,
    session_id: Option<String>,
    next_id: u64,
}

impl McpClient {
    pub fn new(config: McpClientConfig) -> Result<Self, McpError> {
        if config.api_key.trim().is_empty() {
            return Err(McpError::MissingApiKey);
        }
        let http = reqwest::blocking::Client::builder()
            .timeout(Duration::from_secs(config.timeout_secs.max(1)))
            .user_agent("kestrel-rust-studio-mcp/0.1")
            .build()
            .map_err(|e| McpError::Transport(redact_secret(&e.to_string(), &config.api_key)))?;
        Ok(Self {
            config,
            http,
            session_id: None,
            next_id: 1,
        })
    }

    /// Current MCP session id (populated after `initialize` when the server returns one).
    pub fn session_id(&self) -> Option<&str> {
        self.session_id.as_deref()
    }

    /// Perform the MCP `initialize` handshake and capture `Mcp-Session-Id` if provided.
    pub fn initialize(&mut self) -> Result<Value, McpError> {
        let params = json!({
            "protocolVersion": "2024-11-05",
            "capabilities": {},
            "clientInfo": {
                "name": "kestrel-rust-studio",
                "version": env!("CARGO_PKG_VERSION"),
            }
        });
        let result = self.rpc_call("initialize", params)?;
        // Best-effort initialized notification per MCP lifecycle spec.
        let _ = self.rpc_notify("notifications/initialized", json!({}));
        Ok(result)
    }

    /// List available tools exposed by the remote MCP server.
    pub fn list_tools(&mut self) -> Result<Vec<McpTool>, McpError> {
        let result = self.rpc_call("tools/list", json!({}))?;
        let tools_val = result
            .get("tools")
            .cloned()
            .ok_or_else(|| McpError::InvalidPayload("missing 'tools' array".into()))?;
        serde_json::from_value(tools_val)
            .map_err(|e| McpError::InvalidPayload(e.to_string()))
    }

    /// Invoke a remote MCP tool by name with JSON arguments.
    pub fn call_tool(&mut self, name: &str, arguments: Value) -> Result<Value, McpError> {
        let params = json!({
            "name": name,
            "arguments": arguments,
        });
        self.rpc_call("tools/call", params)
    }

    fn build_request(&self, payload: &Value) -> reqwest::blocking::RequestBuilder {
        let mut req = self
            .http
            .post(&self.config.url)
            .header("Content-Type", "application/json")
            .header("Accept", "application/json, text/event-stream");

        req = match self.config.auth_header {
            McpAuthHeader::ConsumerApiKey => {
                req.header("x-consumer-api-key", &self.config.api_key)
            }
            McpAuthHeader::Bearer => req.bearer_auth(&self.config.api_key),
        };

        if let Some(ref sid) = self.session_id {
            req = req.header("Mcp-Session-Id", sid);
        }

        req.json(payload)
    }

    fn rpc_notify(&self, method: &str, params: Value) -> Result<(), McpError> {
        let payload = json!({
            "jsonrpc": "2.0",
            "method": method,
            "params": params,
        });
        let _ = self
            .build_request(&payload)
            .send()
            .map_err(|e| McpError::Transport(redact_secret(&e.to_string(), &self.config.api_key)))?;
        Ok(())
    }

    fn rpc_call(&mut self, method: &str, params: Value) -> Result<Value, McpError> {
        let id = self.next_id;
        self.next_id += 1;
        let payload = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": method,
            "params": params,
        });

        let resp = self
            .build_request(&payload)
            .send()
            .map_err(|e| McpError::Transport(redact_secret(&e.to_string(), &self.config.api_key)))?;

        if let Some(sid) = resp
            .headers()
            .get("mcp-session-id")
            .and_then(|v| v.to_str().ok())
        {
            if !sid.is_empty() {
                self.session_id = Some(sid.to_string());
            }
        }

        let status = resp.status().as_u16();
        let body = resp
            .text()
            .map_err(|e| McpError::Transport(redact_secret(&e.to_string(), &self.config.api_key)))?;

        if !(200..300).contains(&status) {
            return Err(McpError::Http {
                status,
                body: redact_secret(&body, &self.config.api_key),
            });
        }

        let json_body = extract_json_payload(&body)
            .ok_or_else(|| McpError::InvalidPayload("empty or unrecognized MCP response".into()))?;

        let root: Value = serde_json::from_str(json_body)
            .map_err(|e| McpError::InvalidPayload(e.to_string()))?;

        if let Some(err) = root.get("error") {
            let code = err.get("code").and_then(|v| v.as_i64()).unwrap_or(-1);
            let message = err
                .get("message")
                .and_then(|v| v.as_str())
                .unwrap_or("unknown RPC error");
            return Err(McpError::Rpc {
                code,
                message: redact_secret(message, &self.config.api_key),
            });
        }

        root.get("result")
            .cloned()
            .ok_or_else(|| McpError::InvalidPayload("missing 'result' field".into()))
    }
}

impl ToolBridgePort for McpClient {
    fn list_tools(&mut self) -> Result<Vec<ExternalToolSummary>, PortError> {
        let tools = McpClient::list_tools(self)
            .map_err(|e| PortError::Unavailable(e.to_string()))?;
        Ok(tools
            .into_iter()
            .map(|t| ExternalToolSummary {
                name: t.name,
                description: t.description,
            })
            .collect())
    }

    fn invoke_tool(&mut self, name: &str, args: Value) -> Result<Value, PortError> {
        McpClient::call_tool(self, name, args)
            .map_err(|e| PortError::Unavailable(e.to_string()))
    }
}

/// Extract the JSON-RPC object from either a plain JSON body or an SSE
/// (`event: message` / `data: {...}`) Streamable-HTTP response.
pub fn extract_json_payload(body: &str) -> Option<&str> {
    let trimmed = body.trim();
    if trimmed.is_empty() {
        return None;
    }
    if trimmed.starts_with('{') {
        return Some(trimmed);
    }
    for line in trimmed.lines().rev() {
        let l = line.trim();
        if let Some(data) = l.strip_prefix("data:") {
            let candidate = data.trim();
            if candidate.starts_with('{') {
                return Some(candidate);
            }
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::{Read, Write};
    use std::net::TcpListener;
    use std::sync::{Arc, Mutex};
    use std::thread;

    fn spawn_mcp_mock(
        responses: Vec<(&'static str, &'static str, &'static str, Option<&'static str>)>,
    ) -> (String, Arc<Mutex<Vec<String>>>) {
        let listener = TcpListener::bind("127.0.0.1:0").expect("bind mock");
        let addr = listener.local_addr().expect("addr");
        let seen = Arc::new(Mutex::new(Vec::new()));
        let seen_clone = Arc::clone(&seen);

        thread::spawn(move || {
            for (status, content_type, body, session_id) in responses {
                if let Ok((mut stream, _)) = listener.accept() {
                    let mut buf = [0u8; 4096];
                    let n = stream.read(&mut buf).unwrap_or(0);
                    let raw = String::from_utf8_lossy(&buf[..n]).to_string();
                    seen_clone.lock().expect("lock").push(raw);

                    let sid_hdr = session_id
                        .map(|s| format!("Mcp-Session-Id: {s}\r\n"))
                        .unwrap_or_default();
                    let resp = format!(
                        "HTTP/1.1 {status}\r\nContent-Type: {content_type}\r\n{sid_hdr}Content-Length: {}\r\nConnection: close\r\n\r\n{body}",
                        body.len()
                    );
                    let _ = stream.write_all(resp.as_bytes());
                }
            }
        });

        (format!("http://{addr}/mcp"), seen)
    }

    #[test]
    fn composio_config_uses_expected_defaults() {
        let cfg = McpClientConfig::composio("ck_test_123");
        assert_eq!(cfg.url, DEFAULT_COMPOSIO_MCP_URL);
        assert_eq!(cfg.auth_header, McpAuthHeader::ConsumerApiKey);
    }

    #[test]
    fn missing_api_key_is_rejected() {
        let res = McpClient::new(McpClientConfig::composio("   "));
        assert!(matches!(res, Err(McpError::MissingApiKey)));
    }

    #[test]
    fn initialize_list_tools_sse_and_call_tool_work() {
        let init_body = r#"{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2024-11-05","capabilities":{}}}"#;
        let notif_body = "";
        let list_sse = "event: message\ndata: {\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"tools\":[{\"name\":\"GITHUB_LIST_REPOS\",\"description\":\"List repos\",\"inputSchema\":{\"type\":\"object\"}}]}}\n\n";
        let call_body = r#"{"jsonrpc":"2.0","id":3,"result":{"content":[{"type":"text","text":"ok"}]}}"#;

        let (url, seen) = spawn_mcp_mock(vec![
            ("200 OK", "application/json", init_body, Some("sess-42")),
            ("202 Accepted", "text/plain", notif_body, Some("sess-42")),
            ("200 OK", "text/event-stream", list_sse, Some("sess-42")),
            ("200 OK", "application/json", call_body, Some("sess-42")),
        ]);

        let mut client =
            McpClient::new(McpClientConfig::composio("ck_secret").with_url(url)).expect("client");
        client.initialize().expect("init");
        assert_eq!(client.session_id(), Some("sess-42"));

        let tools = client.list_tools().expect("list tools");
        assert_eq!(tools.len(), 1);
        assert_eq!(tools[0].name, "GITHUB_LIST_REPOS");

        let call_res = client
            .call_tool("GITHUB_LIST_REPOS", json!({"limit": 5}))
            .expect("call tool");
        assert_eq!(call_res["content"][0]["text"], "ok");

        let captured = seen.lock().expect("lock");
        let lower_init = captured[0].to_ascii_lowercase();
        assert!(lower_init.contains("x-consumer-api-key: ck_secret"));
        let lower_list = captured[2].to_ascii_lowercase();
        assert!(lower_list.contains("mcp-session-id: sess-42"));
    }

    #[test]
    fn http_error_redacts_api_key() {
        let err_body = r#"{"error":"bad key ck_super_secret"}"#;
        let (url, _) = spawn_mcp_mock(vec![("401 Unauthorized", "application/json", err_body, None)]);
        let mut client = McpClient::new(
            McpClientConfig::composio("ck_super_secret")
                .with_url(url)
                .with_auth_header(McpAuthHeader::Bearer),
        )
        .expect("client");
        let err = client.list_tools().expect_err("should fail");
        let text = err.to_string();
        assert!(!text.contains("ck_super_secret"));
        assert!(text.contains("[REDACTED]"));
    }
}
