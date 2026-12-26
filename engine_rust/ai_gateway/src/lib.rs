use std::collections::HashMap;
use std::time::{Duration, Instant};

use kestrel_core::AgentRole;
use serde::{Deserialize, Serialize};
use thiserror::Error;

pub mod mcp;
pub use mcp::{
    McpAuthHeader, McpClient, McpClientConfig, McpError, McpTool, DEFAULT_COMPOSIO_MCP_URL,
};

/// Supported native AI providers for Zero-Hardcoding live model discovery and chat completions.
/// Every agent can freely switch between ANY provider (cloud or local/custom).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ProviderKind {
    OpenRouter,
    OpenAi,
    Gemini,
    Anthropic,
    Groq,
    Replicate,
    OllamaLocal,
    CustomOpenAiCompatible,
}

impl ProviderKind {
    /// Ordered list of every selectable provider for UI dropdowns.
    pub fn all() -> &'static [ProviderKind] {
        &[
            ProviderKind::OpenRouter,
            ProviderKind::OpenAi,
            ProviderKind::Gemini,
            ProviderKind::Anthropic,
            ProviderKind::Groq,
            ProviderKind::Replicate,
            ProviderKind::OllamaLocal,
            ProviderKind::CustomOpenAiCompatible,
        ]
    }

    pub fn default_base_url(&self) -> &'static str {
        match self {
            ProviderKind::OpenRouter => "https://openrouter.ai/api/v1",
            ProviderKind::OpenAi => "https://api.openai.com/v1",
            ProviderKind::Gemini => "https://generativelanguage.googleapis.com/v1beta",
            ProviderKind::Anthropic => "https://api.anthropic.com/v1",
            ProviderKind::Groq => "https://api.groq.com/openai/v1",
            ProviderKind::Replicate => "https://api.replicate.com/v1",
            ProviderKind::OllamaLocal => "http://127.0.0.1:11434/v1",
            ProviderKind::CustomOpenAiCompatible => "http://127.0.0.1:8080/v1",
        }
    }

    pub fn display_name(&self) -> &'static str {
        match self {
            ProviderKind::OpenRouter => "OpenRouter",
            ProviderKind::OpenAi => "OpenAI",
            ProviderKind::Gemini => "Google Gemini",
            ProviderKind::Anthropic => "Anthropic",
            ProviderKind::Groq => "Groq",
            ProviderKind::Replicate => "Replicate",
            ProviderKind::OllamaLocal => "Ollama (Local)",
            ProviderKind::CustomOpenAiCompatible => "Custom OpenAI-Compatible",
        }
    }

    /// Local Ollama and custom OpenAI-compatible endpoints may run without an API key.
    pub fn requires_api_key(&self) -> bool {
        !matches!(
            self,
            ProviderKind::OllamaLocal | ProviderKind::CustomOpenAiCompatible
        )
    }

    pub fn default_model_hint(&self) -> &'static str {
        match self {
            ProviderKind::OpenRouter => "openai/gpt-4o-mini",
            ProviderKind::OpenAi => "gpt-4o-mini",
            ProviderKind::Gemini => "gemini-2.5-flash",
            ProviderKind::Anthropic => "claude-3-5-sonnet-latest",
            ProviderKind::Groq => "llama-3.3-70b-versatile",
            ProviderKind::Replicate => "meta/meta-llama-3-8b-instruct",
            ProviderKind::OllamaLocal => "llama3.2",
            ProviderKind::CustomOpenAiCompatible => "local-model",
        }
    }
}

/// Per-agent credential, provider, and endpoint binding (freely switchable per AgentRole).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AgentProviderConfig {
    pub role: AgentRole,
    pub provider: ProviderKind,
    pub base_url: String,
    pub api_key: String,
    pub selected_model: Option<String>,
    pub fallback_provider: Option<ProviderKind>,
    pub fallback_base_url: Option<String>,
    pub fallback_api_key: Option<String>,
    pub fallback_model: Option<String>,
}

impl AgentProviderConfig {
    pub fn new(role: AgentRole, provider: ProviderKind, api_key: impl Into<String>) -> Self {
        let base_url = provider.default_base_url().to_string();
        Self {
            role,
            provider,
            base_url,
            api_key: api_key.into(),
            selected_model: None,
            fallback_provider: None,
            fallback_base_url: None,
            fallback_api_key: None,
            fallback_model: None,
        }
    }

    pub fn with_base_url(mut self, url: impl Into<String>) -> Self {
        self.base_url = url.into();
        self
    }

    pub fn with_model(mut self, model: impl Into<String>) -> Self {
        self.selected_model = Some(model.into());
        self
    }

    pub fn with_fallback(
        mut self,
        provider: ProviderKind,
        base_url: impl Into<String>,
        api_key: impl Into<String>,
    ) -> Self {
        self.fallback_provider = Some(provider);
        self.fallback_base_url = Some(base_url.into());
        self.fallback_api_key = Some(api_key.into());
        self
    }

    pub fn with_fallback_model(mut self, model: impl Into<String>) -> Self {
        self.fallback_model = Some(model.into());
        self
    }
}

/// Live-discovered model descriptor returned directly from the provider's indexing API.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DiscoveredModel {
    pub id: String,
    pub display_name: String,
    pub provider: ProviderKind,
    pub supports_vision: bool,
    pub supports_tools: bool,
    pub context_length: Option<u32>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum ChatRole {
    System,
    User,
    Assistant,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ChatMessage {
    pub role: ChatRole,
    pub content: String,
}

impl ChatMessage {
    pub fn system(content: impl Into<String>) -> Self {
        Self {
            role: ChatRole::System,
            content: content.into(),
        }
    }

    pub fn user(content: impl Into<String>) -> Self {
        Self {
            role: ChatRole::User,
            content: content.into(),
        }
    }

    pub fn assistant(content: impl Into<String>) -> Self {
        Self {
            role: ChatRole::Assistant,
            content: content.into(),
        }
    }
}

/// Configurable reasoning level for Gemini 3+/4+ thinking models (`thinkingConfig.thinkingLevel`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum GeminiThinkingLevel {
    Minimal,
    #[default]
    Low,
    Medium,
    High,
    XHigh,
    /// Omit `thinkingConfig` and defer to the provider's model default.
    Default,
}

impl GeminiThinkingLevel {
    pub fn all() -> &'static [GeminiThinkingLevel] {
        &[
            GeminiThinkingLevel::Low,
            GeminiThinkingLevel::Minimal,
            GeminiThinkingLevel::Medium,
            GeminiThinkingLevel::High,
            GeminiThinkingLevel::XHigh,
            GeminiThinkingLevel::Default,
        ]
    }

    pub fn api_value(&self) -> Option<&'static str> {
        match self {
            GeminiThinkingLevel::Minimal => Some("minimal"),
            GeminiThinkingLevel::Low => Some("low"),
            GeminiThinkingLevel::Medium => Some("medium"),
            GeminiThinkingLevel::High => Some("high"),
            GeminiThinkingLevel::XHigh => Some("xhigh"),
            GeminiThinkingLevel::Default => None,
        }
    }

    pub fn as_key(&self) -> &'static str {
        match self {
            GeminiThinkingLevel::Minimal => "minimal",
            GeminiThinkingLevel::Low => "low",
            GeminiThinkingLevel::Medium => "medium",
            GeminiThinkingLevel::High => "high",
            GeminiThinkingLevel::XHigh => "xhigh",
            GeminiThinkingLevel::Default => "default",
        }
    }

    pub fn from_key(raw: &str) -> Self {
        match raw.trim().to_ascii_lowercase().as_str() {
            "minimal" => GeminiThinkingLevel::Minimal,
            "low" => GeminiThinkingLevel::Low,
            "medium" => GeminiThinkingLevel::Medium,
            "high" => GeminiThinkingLevel::High,
            "xhigh" => GeminiThinkingLevel::XHigh,
            "default" => GeminiThinkingLevel::Default,
            _ => GeminiThinkingLevel::Low,
        }
    }

    pub fn display_name(&self) -> &'static str {
        match self {
            GeminiThinkingLevel::Low => "Low (fast, default)",
            GeminiThinkingLevel::Minimal => "Minimal (lowest latency)",
            GeminiThinkingLevel::Medium => "Medium (balanced)",
            GeminiThinkingLevel::High => "High (deep)",
            GeminiThinkingLevel::XHigh => "XHigh (max)",
            GeminiThinkingLevel::Default => "Model default",
        }
    }
}

fn supports_gemini_thinking_level(model: &str) -> bool {
    let id = model.trim().to_ascii_lowercase();
    let id = id.strip_prefix("models/").unwrap_or(&id);
    id.starts_with("gemini-3")
        || id.starts_with("gemini-4")
        || id.starts_with("gemini-helium")
        || id.starts_with("gemini-hydrogen")
        || id.starts_with("gemini-neon")
        || id.starts_with("gemini-carbon")
        || id.starts_with("gemini-argon")
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ChatRequest {
    pub model: String,
    pub messages: Vec<ChatMessage>,
    pub max_tokens: Option<u32>,
    pub temperature: Option<f32>,
    /// Optional Gemini reasoning effort override; `None` uses `Low` for Gemini 3+/4+ models.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub thinking_level: Option<GeminiThinkingLevel>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ChatResponse {
    pub content: String,
    pub model: String,
    pub provider: ProviderKind,
    pub prompt_tokens: usize,
    pub completion_tokens: usize,
    pub latency_ms: u64,
    pub used_fallback: bool,
}

#[derive(Debug, Error)]
pub enum GatewayError {
    #[error("missing API key for provider {0:?}")]
    MissingApiKey(ProviderKind),
    #[error("circuit breaker is open for provider {0:?}")]
    CircuitOpen(ProviderKind),
    #[error("request timed out: {0}")]
    Timeout(String),
    #[error("http transport error: {0}")]
    Transport(String),
    #[error("provider returned transient status {status}: {body}")]
    TransientHttp { status: u16, body: String },
    #[error("provider returned client error {status}: {body}")]
    ClientHttp { status: u16, body: String },
    #[error("invalid response payload: {0}")]
    InvalidPayload(String),
}

/// Circuit breaker preventing cascading failures when a provider returns repeated 429/5xx errors.
#[derive(Debug, Clone)]
pub struct CircuitBreaker {
    failure_threshold: u32,
    cooldown: Duration,
    consecutive_failures: u32,
    opened_at: Option<Instant>,
}

impl CircuitBreaker {
    pub fn new(failure_threshold: u32, cooldown: Duration) -> Self {
        Self {
            failure_threshold: failure_threshold.max(1),
            cooldown,
            consecutive_failures: 0,
            opened_at: None,
        }
    }

    pub fn allow_request(&mut self) -> bool {
        if let Some(opened_at) = self.opened_at {
            if opened_at.elapsed() >= self.cooldown {
                self.opened_at = None;
                self.consecutive_failures = 0;
                true
            } else {
                false
            }
        } else {
            true
        }
    }

    pub fn record_success(&mut self) {
        self.consecutive_failures = 0;
        self.opened_at = None;
    }

    pub fn record_failure(&mut self) {
        self.consecutive_failures += 1;
        if self.consecutive_failures >= self.failure_threshold {
            self.opened_at = Some(Instant::now());
        }
    }

    pub fn is_open(&self) -> bool {
        self.opened_at
            .map(|t| t.elapsed() < self.cooldown)
            .unwrap_or(false)
    }
}

/// Unified per-agent adapter trait supporting both live discovery and chat completions.
pub trait AiProviderAdapter {
    fn discover_models(
        &mut self,
        cfg: &AgentProviderConfig,
    ) -> Result<Vec<DiscoveredModel>, GatewayError>;

    fn chat_completion(
        &mut self,
        cfg: &AgentProviderConfig,
        req: &ChatRequest,
    ) -> Result<ChatResponse, GatewayError>;
}

/// Native Rust HTTP/TLS gateway built on `reqwest` (`hyper` + `rustls`).
pub struct NativeAiGateway {
    client: reqwest::blocking::Client,
    breakers: HashMap<ProviderKind, CircuitBreaker>,
    max_retries: u32,
    base_backoff_ms: u64,
}

fn redact_secret(text: &str, secret: &str) -> String {
    let trimmed = secret.trim();
    if trimmed.is_empty() {
        return text.to_string();
    }
    text.replace(trimmed, "[REDACTED]")
}

fn map_transport_error(err: &reqwest::Error, secret: &str, started: Instant) -> GatewayError {
    use std::error::Error;

    let elapsed_ms = started.elapsed().as_millis();
    let is_request_timeout = err.is_timeout() && !err.is_connect();
    let kind = if err.is_connect() && err.is_timeout() {
        format!("connect timeout after {elapsed_ms} ms (check network/proxy)")
    } else if err.is_timeout() {
        format!(
            "timeout after {elapsed_ms} ms (try lower Gemini thinking level, a faster model, or higher timeout)"
        )
    } else if err.is_connect() {
        format!("connect failed after {elapsed_ms} ms")
    } else if err.is_body() {
        format!("body read failed after {elapsed_ms} ms")
    } else if err.is_decode() {
        format!("decode failed after {elapsed_ms} ms")
    } else {
        format!("transport failed after {elapsed_ms} ms")
    };

    let mut detail = format!("{kind}: {err}");
    let mut source = err.source();
    while let Some(cause) = source {
        detail.push_str(&format!(" | cause: {cause}"));
        source = cause.source();
    }
    let redacted = redact_secret(&detail, secret);
    if is_request_timeout {
        GatewayError::Timeout(redacted)
    } else {
        GatewayError::Transport(redacted)
    }
}

impl Default for NativeAiGateway {
    fn default() -> Self {
        Self::new(1, 250, 3, Duration::from_secs(30))
    }
}

impl NativeAiGateway {
    pub fn new(
        max_retries: u32,
        base_backoff_ms: u64,
        breaker_threshold: u32,
        breaker_cooldown: Duration,
    ) -> Self {
        Self::with_timeout(
            max_retries,
            base_backoff_ms,
            breaker_threshold,
            breaker_cooldown,
            Duration::from_secs(60),
        )
    }

    pub fn with_timeout(
        max_retries: u32,
        base_backoff_ms: u64,
        breaker_threshold: u32,
        breaker_cooldown: Duration,
        request_timeout: Duration,
    ) -> Self {
        let client = reqwest::blocking::Client::builder()
            .connect_timeout(Duration::from_secs(10))
            .timeout(request_timeout.max(Duration::from_secs(5)))
            .user_agent("kadr-video-engine/0.1")
            .build()
            .expect("rustls HTTP client should initialize");

        let mut breakers = HashMap::new();
        for &kind in ProviderKind::all() {
            breakers.insert(kind, CircuitBreaker::new(breaker_threshold, breaker_cooldown));
        }

        Self {
            client,
            breakers,
            max_retries,
            base_backoff_ms,
        }
    }

    pub fn breaker_state(&self, kind: &ProviderKind) -> bool {
        self.breakers.get(kind).map(|b| b.is_open()).unwrap_or(false)
    }

    fn fetch_models_once(
        client: &reqwest::blocking::Client,
        provider: ProviderKind,
        base_url: &str,
        api_key: &str,
    ) -> Result<Vec<DiscoveredModel>, GatewayError> {
        if provider.requires_api_key() && api_key.trim().is_empty() {
            return Err(GatewayError::MissingApiKey(provider));
        }

        let trimmed = base_url.trim_end_matches('/');
        let req = match provider {
            ProviderKind::Gemini => {
                let url = format!("{trimmed}/models");
                client.get(url).header("x-goog-api-key", api_key)
            }
            ProviderKind::Anthropic => {
                let url = format!("{trimmed}/models");
                client
                    .get(url)
                    .header("x-api-key", api_key)
                    .header("anthropic-version", "2023-06-01")
            }
            ProviderKind::Replicate => {
                let url = format!("{trimmed}/models");
                client
                    .get(url)
                    .header("Authorization", format!("Token {api_key}"))
            }
            ProviderKind::OpenRouter
            | ProviderKind::OpenAi
            | ProviderKind::Groq
            | ProviderKind::OllamaLocal
            | ProviderKind::CustomOpenAiCompatible => {
                let url = format!("{trimmed}/models");
                let builder = client.get(url);
                if api_key.trim().is_empty() {
                    builder
                } else {
                    builder.bearer_auth(api_key)
                }
            }
        };

        let started = Instant::now();
        let resp = req
            .send()
            .map_err(|e| map_transport_error(&e, api_key, started))?;
        let status = resp.status().as_u16();
        let body = resp
            .text()
            .map_err(|e| map_transport_error(&e, api_key, started))?;

        if status == 429 || status >= 500 {
            return Err(GatewayError::TransientHttp {
                status,
                body: redact_secret(&body, api_key),
            });
        }
        if !(200..300).contains(&status) {
            return Err(GatewayError::ClientHttp {
                status,
                body: redact_secret(&body, api_key),
            });
        }

        parse_discovery_payload(provider, &body)
    }

    fn execute_with_retry_and_breaker<T, F>(
        &mut self,
        provider: ProviderKind,
        mut operation: F,
    ) -> Result<T, GatewayError>
    where
        F: FnMut(&reqwest::blocking::Client) -> Result<T, GatewayError>,
    {
        if let Some(breaker) = self.breakers.get_mut(&provider) {
            if !breaker.allow_request() {
                return Err(GatewayError::CircuitOpen(provider));
            }
        }

        let mut last_err = None;
        for attempt in 0..=self.max_retries {
            match operation(&self.client) {
                Ok(val) => {
                    if let Some(breaker) = self.breakers.get_mut(&provider) {
                        breaker.record_success();
                    }
                    return Ok(val);
                }
                Err(err @ GatewayError::Timeout(_)) => {
                    if let Some(breaker) = self.breakers.get_mut(&provider) {
                        breaker.record_failure();
                    }
                    // Do not retry full request timeouts; repeat stalls multiply user wait time.
                    return Err(err);
                }
                Err(err @ GatewayError::TransientHttp { .. })
                | Err(err @ GatewayError::Transport(_)) => {
                    if let Some(breaker) = self.breakers.get_mut(&provider) {
                        breaker.record_failure();
                    }
                    last_err = Some(err);
                    if attempt < self.max_retries {
                        let delay_ms = self.base_backoff_ms.saturating_mul(1u64 << attempt);
                        std::thread::sleep(Duration::from_millis(delay_ms));
                    }
                }
                Err(non_retryable) => return Err(non_retryable),
            }
        }

        Err(last_err.unwrap_or_else(|| GatewayError::Transport("retry exhausted".into())))
    }

    pub fn discover_with_fallback(
        &mut self,
        cfg: &AgentProviderConfig,
    ) -> Result<Vec<DiscoveredModel>, GatewayError> {
        let base_url = cfg.base_url.clone();
        let api_key = cfg.api_key.clone();
        let primary = self.execute_with_retry_and_breaker(cfg.provider, |client| {
            Self::fetch_models_once(client, cfg.provider, &base_url, &api_key)
        });
        match primary {
            Ok(models) => Ok(models),
            Err(primary_err) => {
                if let (Some(fb_provider), Some(fb_url), Some(fb_key)) = (
                    cfg.fallback_provider,
                    cfg.fallback_base_url.clone(),
                    cfg.fallback_api_key.clone(),
                ) {
                    self.execute_with_retry_and_breaker(fb_provider, |client| {
                        Self::fetch_models_once(client, fb_provider, &fb_url, &fb_key)
                    })
                } else {
                    Err(primary_err)
                }
            }
        }
    }

    fn chat_once(
        client: &reqwest::blocking::Client,
        provider: ProviderKind,
        base_url: &str,
        api_key: &str,
        req: &ChatRequest,
    ) -> Result<ChatResponse, GatewayError> {
        if provider.requires_api_key() && api_key.trim().is_empty() {
            return Err(GatewayError::MissingApiKey(provider));
        }

        let started = Instant::now();
        let trimmed = base_url.trim_end_matches('/');
        let model = if req.model.trim().is_empty() {
            provider.default_model_hint().to_string()
        } else {
            req.model.clone()
        };

        let http_req = match provider {
            ProviderKind::Gemini => {
                let url = format!("{trimmed}/models/{model}:generateContent");
                let system_text: String = req
                    .messages
                    .iter()
                    .filter(|m| m.role == ChatRole::System)
                    .map(|m| m.content.as_str())
                    .collect::<Vec<_>>()
                    .join("\n");
                let contents: Vec<serde_json::Value> = req
                    .messages
                    .iter()
                    .filter(|m| m.role != ChatRole::System)
                    .map(|m| {
                        let role = match m.role {
                            ChatRole::Assistant => "model",
                            ChatRole::System | ChatRole::User => "user",
                        };
                        serde_json::json!({
                            "role": role,
                            "parts": [{ "text": m.content }]
                        })
                    })
                    .collect();
                let thinking_level = if supports_gemini_thinking_level(&model) {
                    req.thinking_level.unwrap_or_default().api_value()
                } else {
                    None
                };
                // Gemini thinking tokens share maxOutputTokens, so reserve headroom when active.
                let base_max_tokens = req.max_tokens.unwrap_or(512);
                let max_output_tokens = match thinking_level {
                    Some("minimal") | Some("low") => base_max_tokens.max(2048),
                    Some("medium") => base_max_tokens.max(4096),
                    Some("high") | Some("xhigh") => base_max_tokens.max(8192),
                    _ => base_max_tokens,
                };
                let mut generation_config = serde_json::json!({
                    "maxOutputTokens": max_output_tokens,
                    "temperature": req.temperature.unwrap_or(0.4),
                });
                if let Some(level) = thinking_level {
                    generation_config["thinkingConfig"] = serde_json::json!({
                        "thinkingLevel": level,
                    });
                }
                let mut payload = serde_json::json!({
                    "contents": contents,
                    "generationConfig": generation_config,
                });
                if !system_text.is_empty() {
                    payload["systemInstruction"] = serde_json::json!({
                        "parts": [{ "text": system_text }]
                    });
                }
                client
                    .post(url)
                    .header("x-goog-api-key", api_key)
                    .json(&payload)
            }
            ProviderKind::Anthropic => {
                let url = format!("{trimmed}/messages");
                let system_text: String = req
                    .messages
                    .iter()
                    .filter(|m| m.role == ChatRole::System)
                    .map(|m| m.content.as_str())
                    .collect::<Vec<_>>()
                    .join("\n");
                let messages: Vec<serde_json::Value> = req
                    .messages
                    .iter()
                    .filter(|m| m.role != ChatRole::System)
                    .map(|m| {
                        serde_json::json!({
                            "role": match m.role {
                                ChatRole::Assistant => "assistant",
                                _ => "user",
                            },
                            "content": m.content
                        })
                    })
                    .collect();
                let mut payload = serde_json::json!({
                    "model": model,
                    "max_tokens": req.max_tokens.unwrap_or(512),
                    "messages": messages,
                });
                if !system_text.is_empty() {
                    payload["system"] = serde_json::Value::String(system_text);
                }
                client
                    .post(url)
                    .header("x-api-key", api_key)
                    .header("anthropic-version", "2023-06-01")
                    .json(&payload)
            }
            ProviderKind::Replicate => {
                let url = format!("{trimmed}/models/{model}/predictions");
                let prompt = req
                    .messages
                    .iter()
                    .map(|m| m.content.as_str())
                    .collect::<Vec<_>>()
                    .join("\n");
                let payload = serde_json::json!({
                    "input": {
                        "prompt": prompt,
                        "max_tokens": req.max_tokens.unwrap_or(512),
                    }
                });
                client
                    .post(url)
                    .header("Authorization", format!("Token {api_key}"))
                    .header("Prefer", "wait")
                    .json(&payload)
            }
            ProviderKind::OpenRouter
            | ProviderKind::OpenAi
            | ProviderKind::Groq
            | ProviderKind::OllamaLocal
            | ProviderKind::CustomOpenAiCompatible => {
                let url = format!("{trimmed}/chat/completions");
                let payload = serde_json::json!({
                    "model": model,
                    "messages": req.messages,
                    "max_tokens": req.max_tokens.unwrap_or(512),
                    "temperature": req.temperature.unwrap_or(0.4),
                });
                let builder = client.post(url).json(&payload);
                if api_key.trim().is_empty() {
                    builder
                } else {
                    builder.bearer_auth(api_key)
                }
            }
        };

        let resp = http_req
            .send()
            .map_err(|e| map_transport_error(&e, api_key, started))?;
        let status = resp.status().as_u16();
        let body = resp
            .text()
            .map_err(|e| map_transport_error(&e, api_key, started))?;

        if status == 429 || status >= 500 {
            return Err(GatewayError::TransientHttp {
                status,
                body: redact_secret(&body, api_key),
            });
        }
        if !(200..300).contains(&status) {
            return Err(GatewayError::ClientHttp {
                status,
                body: redact_secret(&body, api_key),
            });
        }

        let (content, prompt_tokens, completion_tokens) = parse_chat_payload(provider, &body)?;
        Ok(ChatResponse {
            content,
            model,
            provider,
            prompt_tokens,
            completion_tokens,
            latency_ms: started.elapsed().as_millis() as u64,
            used_fallback: false,
        })
    }

    pub fn chat_with_fallback(
        &mut self,
        cfg: &AgentProviderConfig,
        req: &ChatRequest,
    ) -> Result<ChatResponse, GatewayError> {
        let base_url = cfg.base_url.clone();
        let api_key = cfg.api_key.clone();
        let primary = self.execute_with_retry_and_breaker(cfg.provider, |client| {
            Self::chat_once(client, cfg.provider, &base_url, &api_key, req)
        });
        match primary {
            Ok(resp) => Ok(resp),
            Err(primary_err) => {
                if let (Some(fb_provider), Some(fb_url), Some(fb_key)) = (
                    cfg.fallback_provider,
                    cfg.fallback_base_url.clone(),
                    cfg.fallback_api_key.clone(),
                ) {
                    let mut fb_req = req.clone();
                    if let Some(fb_model) = &cfg.fallback_model {
                        fb_req.model = fb_model.clone();
                    }
                    let mut resp = self.execute_with_retry_and_breaker(fb_provider, |client| {
                        Self::chat_once(client, fb_provider, &fb_url, &fb_key, &fb_req)
                    })?;
                    resp.used_fallback = true;
                    Ok(resp)
                } else {
                    Err(primary_err)
                }
            }
        }
    }
}

impl AiProviderAdapter for NativeAiGateway {
    fn discover_models(
        &mut self,
        cfg: &AgentProviderConfig,
    ) -> Result<Vec<DiscoveredModel>, GatewayError> {
        self.discover_with_fallback(cfg)
    }

    fn chat_completion(
        &mut self,
        cfg: &AgentProviderConfig,
        req: &ChatRequest,
    ) -> Result<ChatResponse, GatewayError> {
        self.chat_with_fallback(cfg, req)
    }
}

/// Zero-hardcoding live JSON parser supporting OpenAI/OpenRouter/Groq/Ollama/Anthropic (`data`),
/// Gemini (`models`), and Replicate (`results`) discovery schemas.
pub fn parse_discovery_payload(
    provider: ProviderKind,
    json_body: &str,
) -> Result<Vec<DiscoveredModel>, GatewayError> {
    let root: serde_json::Value =
        serde_json::from_str(json_body).map_err(|e| GatewayError::InvalidPayload(e.to_string()))?;

    let mut out = Vec::new();
    match provider {
        ProviderKind::Gemini => {
            let items = root
                .get("models")
                .and_then(|v| v.as_array())
                .ok_or_else(|| GatewayError::InvalidPayload("missing 'models' array".into()))?;
            for item in items {
                if let Some(methods) = item
                    .get("supportedGenerationMethods")
                    .and_then(|v| v.as_array())
                {
                    let can_generate = methods
                        .iter()
                        .any(|m| m.as_str() == Some("generateContent"));
                    if !can_generate {
                        continue;
                    }
                }
                if let Some(name) = item.get("name").and_then(|v| v.as_str()) {
                    let id = name.strip_prefix("models/").unwrap_or(name).to_string();
                    let id_lower = id.to_ascii_lowercase();
                    if id_lower.contains("-tts")
                        || id_lower.contains("embedding")
                        || id_lower.contains("imagen")
                        || id_lower.contains("veo")
                        || id_lower.contains("lyria")
                        || id_lower.contains("aqa")
                    {
                        continue;
                    }
                    let display = item
                        .get("displayName")
                        .and_then(|v| v.as_str())
                        .unwrap_or(&id)
                        .to_string();
                    let ctx = item
                        .get("inputTokenLimit")
                        .and_then(|v| v.as_u64())
                        .map(|n| n as u32);
                    out.push(DiscoveredModel {
                        id,
                        display_name: display,
                        provider,
                        supports_vision: true,
                        supports_tools: true,
                        context_length: ctx,
                    });
                }
            }
        }
        ProviderKind::Replicate => {
            let items = root
                .get("results")
                .and_then(|v| v.as_array())
                .ok_or_else(|| GatewayError::InvalidPayload("missing 'results' array".into()))?;
            for item in items {
                let owner = item.get("owner").and_then(|v| v.as_str()).unwrap_or("");
                let name = item.get("name").and_then(|v| v.as_str()).unwrap_or("");
                if !name.is_empty() {
                    let id = if owner.is_empty() {
                        name.to_string()
                    } else {
                        format!("{owner}/{name}")
                    };
                    out.push(DiscoveredModel {
                        id: id.clone(),
                        display_name: id,
                        provider,
                        supports_vision: true,
                        supports_tools: false,
                        context_length: None,
                    });
                }
            }
        }
        ProviderKind::OpenRouter
        | ProviderKind::OpenAi
        | ProviderKind::Anthropic
        | ProviderKind::Groq
        | ProviderKind::OllamaLocal
        | ProviderKind::CustomOpenAiCompatible => {
            let items = root
                .get("data")
                .and_then(|v| v.as_array())
                .ok_or_else(|| GatewayError::InvalidPayload("missing 'data' array".into()))?;
            for item in items {
                if let Some(id) = item.get("id").and_then(|v| v.as_str()) {
                    let display = item
                        .get("display_name")
                        .or_else(|| item.get("name"))
                        .and_then(|v| v.as_str())
                        .unwrap_or(id)
                        .to_string();
                    let ctx = item
                        .get("context_length")
                        .and_then(|v| v.as_u64())
                        .map(|n| n as u32);
                    let id_lower = id.to_ascii_lowercase();
                    out.push(DiscoveredModel {
                        id: id.to_string(),
                        display_name: display,
                        provider,
                        supports_vision: id_lower.contains("vl")
                            || id_lower.contains("vision")
                            || id_lower.contains("4o")
                            || id_lower.contains("gemini")
                            || id_lower.contains("claude"),
                        supports_tools: true,
                        context_length: ctx,
                    });
                }
            }
        }
    }

    Ok(out)
}

pub fn parse_chat_payload(
    provider: ProviderKind,
    json_body: &str,
) -> Result<(String, usize, usize), GatewayError> {
    let root: serde_json::Value =
        serde_json::from_str(json_body).map_err(|e| GatewayError::InvalidPayload(e.to_string()))?;

    match provider {
        ProviderKind::Gemini => {
            let text = root
                .pointer("/candidates/0/content/parts")
                .and_then(|v| v.as_array())
                .map(|parts| {
                    parts
                        .iter()
                        .filter(|p| p.get("thought").and_then(|v| v.as_bool()) != Some(true))
                        .filter_map(|p| p.get("text").and_then(|v| v.as_str()))
                        .collect::<String>()
                })
                .filter(|s| !s.is_empty())
                .ok_or_else(|| {
                    let finish_reason = root
                        .pointer("/candidates/0/finishReason")
                        .and_then(|v| v.as_str());
                    if finish_reason == Some("MAX_TOKENS") {
                        GatewayError::InvalidPayload(
                            "Gemini response hit MAX_TOKENS before emitting final text (lower thinking level or increase max_tokens)".into(),
                        )
                    } else {
                        GatewayError::InvalidPayload("missing Gemini candidate text".into())
                    }
                })?;
            let prompt_tok = root
                .pointer("/usageMetadata/promptTokenCount")
                .and_then(|v| v.as_u64())
                .unwrap_or(0) as usize;
            let comp_tok = root
                .pointer("/usageMetadata/candidatesTokenCount")
                .and_then(|v| v.as_u64())
                .unwrap_or(text.len().div_ceil(4) as u64) as usize;
            Ok((text, prompt_tok, comp_tok))
        }
        ProviderKind::Anthropic => {
            let text = root
                .pointer("/content/0/text")
                .and_then(|v| v.as_str())
                .ok_or_else(|| {
                    GatewayError::InvalidPayload("missing Anthropic content[0].text".into())
                })?
                .to_string();
            let prompt_tok = root
                .pointer("/usage/input_tokens")
                .and_then(|v| v.as_u64())
                .unwrap_or(0) as usize;
            let comp_tok = root
                .pointer("/usage/output_tokens")
                .and_then(|v| v.as_u64())
                .unwrap_or(text.len().div_ceil(4) as u64) as usize;
            Ok((text, prompt_tok, comp_tok))
        }
        ProviderKind::Replicate => {
            let output = root.get("output").ok_or_else(|| {
                GatewayError::InvalidPayload("missing Replicate 'output' field".into())
            })?;
            let text = if let Some(s) = output.as_str() {
                s.to_string()
            } else if let Some(arr) = output.as_array() {
                arr.iter()
                    .filter_map(|v| v.as_str())
                    .collect::<Vec<_>>()
                    .join("")
            } else {
                output.to_string()
            };
            let est = text.len().div_ceil(4);
            Ok((text, 0, est))
        }
        ProviderKind::OpenRouter
        | ProviderKind::OpenAi
        | ProviderKind::Groq
        | ProviderKind::OllamaLocal
        | ProviderKind::CustomOpenAiCompatible => {
            let text = root
                .pointer("/choices/0/message/content")
                .and_then(|v| v.as_str())
                .ok_or_else(|| {
                    GatewayError::InvalidPayload("missing choices[0].message.content".into())
                })?
                .to_string();
            let prompt_tok = root
                .pointer("/usage/prompt_tokens")
                .and_then(|v| v.as_u64())
                .unwrap_or(0) as usize;
            let comp_tok = root
                .pointer("/usage/completion_tokens")
                .and_then(|v| v.as_u64())
                .unwrap_or(text.len().div_ceil(4) as u64) as usize;
            Ok((text, prompt_tok, comp_tok))
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::{Read, Write};
    use std::net::TcpListener;
    use std::thread;

    fn spawn_mock_http_server(
        status_line: &'static str,
        body: &'static str,
        max_conns: usize,
    ) -> String {
        let listener = TcpListener::bind("127.0.0.1:0").expect("bind local mock");
        let addr = listener.local_addr().expect("addr");
        thread::spawn(move || {
            for _ in 0..max_conns {
                if let Ok((mut stream, _)) = listener.accept() {
                    let mut buf = [0u8; 4096];
                    let _ = stream.read(&mut buf);
                    let resp = format!(
                        "HTTP/1.1 {status_line}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}",
                        body.len()
                    );
                    let _ = stream.write_all(resp.as_bytes());
                    let _ = stream.flush();
                }
            }
        });
        format!("http://{addr}")
    }

    #[test]
    fn live_discovery_parses_models_under_300ms() {
        let body = r#"{"data":[{"id":"openai/gpt-4o","name":"GPT-4o","context_length":128000}]}"#;
        let url = spawn_mock_http_server("200 OK", body, 1);

        let mut gw = NativeAiGateway::new(1, 5, 2, Duration::from_secs(10));
        let cfg = AgentProviderConfig::new(AgentRole::Designer, ProviderKind::OpenRouter, "sk-test")
            .with_base_url(url);

        let started = Instant::now();
        let models = gw.discover_models(&cfg).expect("discovery succeeds");
        assert!(started.elapsed().as_millis() < 300);
        assert_eq!(models.len(), 1);
        assert_eq!(models[0].id, "openai/gpt-4o");
        assert!(models[0].supports_vision);
    }

    #[test]
    fn keyless_ollama_local_discovery_and_chat_work_without_api_key() {
        let chat_body = r#"{"choices":[{"message":{"content":"Local Ollama ready"}}],"usage":{"prompt_tokens":12,"completion_tokens":4}}"#;
        let url = spawn_mock_http_server("200 OK", chat_body, 1);

        let mut gw = NativeAiGateway::new(0, 5, 2, Duration::from_secs(10));
        let cfg = AgentProviderConfig::new(AgentRole::Sound, ProviderKind::OllamaLocal, "")
            .with_base_url(url);
        assert!(!ProviderKind::OllamaLocal.requires_api_key());

        let resp = gw
            .chat_completion(
                &cfg,
                &ChatRequest {
                    model: "llama3.2".into(),
                    messages: vec![ChatMessage::user("Add subtle reverb")],
                    max_tokens: Some(128),
                    temperature: Some(0.2),
                    thinking_level: None,
                },
            )
            .expect("keyless local chat should succeed");
        assert_eq!(resp.content, "Local Ollama ready");
        assert_eq!(resp.provider, ProviderKind::OllamaLocal);
        assert!(!resp.used_fallback);
    }

    #[test]
    fn anthropic_and_gemini_chat_completions_parse_cleanly() {
        let anthropic_body = r#"{"content":[{"type":"text","text":"Anthropic cut plan"}],"usage":{"input_tokens":10,"output_tokens":6}}"#;
        let anthropic_url = spawn_mock_http_server("200 OK", anthropic_body, 1);

        let gemini_body = r#"{"candidates":[{"content":{"parts":[{"text":"Gemini visual patch"}]}}],"usageMetadata":{"promptTokenCount":9,"candidatesTokenCount":5}}"#;
        let gemini_url = spawn_mock_http_server("200 OK", gemini_body, 1);

        let mut gw = NativeAiGateway::new(0, 5, 2, Duration::from_secs(10));

        let a_cfg = AgentProviderConfig::new(AgentRole::Manager, ProviderKind::Anthropic, "sk-ant")
            .with_base_url(anthropic_url);
        let a_resp = gw
            .chat_completion(
                &a_cfg,
                &ChatRequest {
                    model: "claude-3-5-sonnet-latest".into(),
                    messages: vec![ChatMessage::user("Plan edit")],
                    max_tokens: Some(256),
                    temperature: Some(0.3),
                    thinking_level: None,
                },
            )
            .expect("anthropic chat succeeds");
        assert_eq!(a_resp.content, "Anthropic cut plan");

        let g_cfg = AgentProviderConfig::new(AgentRole::Designer, ProviderKind::Gemini, "gm-key")
            .with_base_url(gemini_url);
        let g_resp = gw
            .chat_completion(
                &g_cfg,
                &ChatRequest {
                    model: "gemini-2.5-flash".into(),
                    messages: vec![ChatMessage::user("Style 3D scene")],
                    max_tokens: Some(256),
                    temperature: Some(0.3),
                    thinking_level: None,
                },
            )
            .expect("gemini chat succeeds");
        assert_eq!(g_resp.content, "Gemini visual patch");
    }

    #[test]
    fn circuit_breaker_trips_and_routes_to_fallback_provider() {
        let failing_url =
            spawn_mock_http_server("503 Service Unavailable", r#"{"error":"overloaded"}"#, 4);
        let fallback_body = r#"{"models":[{"name":"models/gemini-2.5-flash","displayName":"Gemini 2.5 Flash","inputTokenLimit":1048576}]}"#;
        let fallback_url = spawn_mock_http_server("200 OK", fallback_body, 1);

        let mut gw = NativeAiGateway::new(1, 5, 2, Duration::from_secs(30));
        let cfg = AgentProviderConfig::new(AgentRole::Manager, ProviderKind::OpenAi, "sk-primary")
            .with_base_url(failing_url)
            .with_fallback(ProviderKind::Gemini, fallback_url, "gm-fallback");

        let models = gw.discover_models(&cfg).expect("fallback should succeed");
        assert!(gw.breaker_state(&ProviderKind::OpenAi));
        assert_eq!(models.len(), 1);
        assert_eq!(models[0].id, "gemini-2.5-flash");
        assert_eq!(models[0].provider, ProviderKind::Gemini);
    }

    #[test]
    fn chat_completion_fails_over_to_fallback_provider_on_503() {
        let failing_url =
            spawn_mock_http_server("503 Service Unavailable", r#"{"error":"down"}"#, 4);
        let fallback_body =
            r#"{"choices":[{"message":{"content":"Groq fallback reply"}}],"usage":{"prompt_tokens":8,"completion_tokens":4}}"#;
        let fallback_url = spawn_mock_http_server("200 OK", fallback_body, 1);

        let mut gw = NativeAiGateway::new(1, 5, 2, Duration::from_secs(30));
        let cfg = AgentProviderConfig::new(AgentRole::Marketing, ProviderKind::OpenAi, "sk-primary")
            .with_base_url(failing_url)
            .with_fallback(ProviderKind::Groq, fallback_url, "gsk-fallback")
            .with_fallback_model("llama-3.3-70b-versatile");

        let resp = gw
            .chat_completion(
                &cfg,
                &ChatRequest {
                    model: "gpt-4o-mini".into(),
                    messages: vec![ChatMessage::user("Give 3s hook")],
                    max_tokens: Some(128),
                    temperature: Some(0.5),
                    thinking_level: None,
                },
            )
            .expect("chat fallback should succeed");
        assert!(resp.used_fallback);
        assert_eq!(resp.provider, ProviderKind::Groq);
        assert_eq!(resp.content, "Groq fallback reply");
    }

    #[test]
    fn gemini_discovery_filters_non_chat_models() {
        let body = r#"{"models":[
            {"name":"models/gemini-2.5-flash","displayName":"Gemini 2.5 Flash","supportedGenerationMethods":["generateContent"]},
            {"name":"models/gemini-2.5-flash-preview-tts","displayName":"Gemini TTS","supportedGenerationMethods":["generateContent"]},
            {"name":"models/text-embedding-004","displayName":"Embedding","supportedGenerationMethods":["embedContent"]},
            {"name":"models/imagen-3.0-generate-002","displayName":"Imagen","supportedGenerationMethods":["predict"]}
        ]}"#;
        let models = parse_discovery_payload(ProviderKind::Gemini, body).expect("parse ok");
        assert_eq!(models.len(), 1);
        assert_eq!(models[0].id, "gemini-2.5-flash");
    }

    #[test]
    fn redact_secret_strips_api_key_from_errors() {
        let msg = "error sending request for url (https://example.com?key=secret-token-123)";
        let redacted = redact_secret(msg, "secret-token-123");
        assert!(!redacted.contains("secret-token-123"));
        assert!(redacted.contains("[REDACTED]"));
        assert_eq!(redact_secret(msg, "   "), msg);
    }

    fn spawn_capturing_mock_http_server(
        body: &'static str,
        max_conns: usize,
    ) -> (String, std::sync::mpsc::Receiver<String>) {
        let listener = TcpListener::bind("127.0.0.1:0").expect("bind capturing mock");
        let addr = listener.local_addr().expect("addr");
        let (tx, rx) = std::sync::mpsc::channel();
        thread::spawn(move || {
            for _ in 0..max_conns {
                if let Ok((mut stream, _)) = listener.accept() {
                    let mut raw = Vec::new();
                    let mut buf = [0u8; 4096];
                    let header_end = loop {
                        let n = stream.read(&mut buf).unwrap_or(0);
                        if n == 0 {
                            break None;
                        }
                        raw.extend_from_slice(&buf[..n]);
                        if let Some(pos) = raw.windows(4).position(|w| w == b"\r\n\r\n") {
                            break Some(pos + 4);
                        }
                    };
                    if let Some(end) = header_end {
                        let headers = String::from_utf8_lossy(&raw[..end]);
                        let content_len = headers
                            .lines()
                            .find_map(|l| {
                                let (k, v) = l.split_once(':')?;
                                k.eq_ignore_ascii_case("content-length")
                                    .then(|| v.trim().parse::<usize>().ok())
                                    .flatten()
                            })
                            .unwrap_or(0);
                        while raw.len() < end + content_len {
                            let n = stream.read(&mut buf).unwrap_or(0);
                            if n == 0 {
                                break;
                            }
                            raw.extend_from_slice(&buf[..n]);
                        }
                        let req_body = String::from_utf8_lossy(&raw[end..]).into_owned();
                        let _ = tx.send(req_body);
                    }
                    let resp = format!(
                        "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}",
                        body.len()
                    );
                    let _ = stream.write_all(resp.as_bytes());
                    let _ = stream.flush();
                }
            }
        });
        (format!("http://{addr}"), rx)
    }

    #[test]
    fn gemini_thinking_config_is_gated_by_model_and_skips_thought_parts() {
        let gemini_body = r#"{"candidates":[{"content":{"parts":[{"thought":true,"text":"internal scratchpad"},{"text":"Final answer"}]}}],"usageMetadata":{"promptTokenCount":12,"candidatesTokenCount":4}}"#;
        let (url, rx) = spawn_capturing_mock_http_server(gemini_body, 3);
        let mut gw = NativeAiGateway::new(0, 5, 2, Duration::from_secs(10));
        let cfg = AgentProviderConfig::new(AgentRole::Designer, ProviderKind::Gemini, "gm-key")
            .with_base_url(url);

        // 1. Gemini 4 Helium defaults to thinkingLevel=low with headroom and skips thought part.
        let r1 = gw
            .chat_completion(
                &cfg,
                &ChatRequest {
                    model: "gemini-4-helium".into(),
                    messages: vec![ChatMessage::user("Cut intro")],
                    max_tokens: Some(512),
                    temperature: Some(0.4),
                    thinking_level: None,
                },
            )
            .expect("gemini-4-helium ok");
        assert_eq!(r1.content, "Final answer");
        let p1: serde_json::Value = serde_json::from_str(&rx.recv().expect("body1")).unwrap();
        assert_eq!(
            p1.pointer("/generationConfig/thinkingConfig/thinkingLevel")
                .and_then(|v| v.as_str()),
            Some("low")
        );
        assert_eq!(
            p1.pointer("/generationConfig/maxOutputTokens")
                .and_then(|v| v.as_u64()),
            Some(2048)
        );

        // 2. Legacy Gemini 2.5 never receives thinkingLevel and keeps caller maxOutputTokens.
        gw.chat_completion(
            &cfg,
            &ChatRequest {
                model: "gemini-2.5-flash".into(),
                messages: vec![ChatMessage::user("Cut intro")],
                max_tokens: Some(256),
                temperature: Some(0.4),
                thinking_level: Some(GeminiThinkingLevel::Low),
            },
        )
        .expect("gemini-2.5-flash ok");
        let p2: serde_json::Value = serde_json::from_str(&rx.recv().expect("body2")).unwrap();
        assert!(p2.pointer("/generationConfig/thinkingConfig").is_none());
        assert_eq!(
            p2.pointer("/generationConfig/maxOutputTokens")
                .and_then(|v| v.as_u64()),
            Some(256)
        );

        // 3. Explicit Default omits thinkingConfig even on Gemini 4 Helium.
        gw.chat_completion(
            &cfg,
            &ChatRequest {
                model: "gemini-4-helium".into(),
                messages: vec![ChatMessage::user("Cut intro")],
                max_tokens: Some(512),
                temperature: Some(0.4),
                thinking_level: Some(GeminiThinkingLevel::Default),
            },
        )
        .expect("gemini-4-helium default ok");
        let p3: serde_json::Value = serde_json::from_str(&rx.recv().expect("body3")).unwrap();
        assert!(p3.pointer("/generationConfig/thinkingConfig").is_none());
        assert_eq!(
            p3.pointer("/generationConfig/maxOutputTokens")
                .and_then(|v| v.as_u64()),
            Some(512)
        );
    }

    #[test]
    fn gemini_max_tokens_with_only_thought_parts_reports_clear_error() {
        let body = r#"{"candidates":[{"content":{"parts":[{"thought":true,"text":"still thinking"}]},"finishReason":"MAX_TOKENS"}]}"#;
        let err = parse_chat_payload(ProviderKind::Gemini, body).expect_err("should fail");
        assert!(err.to_string().contains("MAX_TOKENS"));
    }

    #[test]
    fn request_timeout_does_not_retry() {
        let mut gw = NativeAiGateway::new(3, 1, 2, Duration::from_secs(30));
        let mut attempts = 0usize;
        let err = gw
            .execute_with_retry_and_breaker(ProviderKind::Gemini, |_| -> Result<(), GatewayError> {
                attempts += 1;
                Err(GatewayError::Timeout("timeout after 60000 ms".into()))
            })
            .expect_err("timeout error returned");
        assert_eq!(attempts, 1);
        assert!(matches!(err, GatewayError::Timeout(_)));
    }
}
