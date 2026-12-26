use kestrel_ai_gateway::{AgentProviderConfig, DiscoveredModel, ProviderKind};
use kestrel_core::AgentRole;

/// Orchestration mode: simple single-model workflow by default, or optional multi-agent team.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OrchestrationMode {
    SingleModel,
    MultiAgentTeam,
}

impl OrchestrationMode {
    pub fn display_name(&self) -> &'static str {
        match self {
            OrchestrationMode::SingleModel => "Single Model",
            OrchestrationMode::MultiAgentTeam => "Multi-Agent Team",
        }
    }
}

/// Per-agent provider card rendered in the multi-agent hub.
///
/// Each agent independently selects its AI provider, credentials, and model.
/// Providers are freely switchable per agent (per-agent provider freedom).
#[derive(Debug, Clone)]
pub struct AgentUiCard {
    pub role: AgentRole,
    pub enabled: bool,
    pub provider: ProviderKind,
    pub api_key: String,
    pub base_url: String,
    pub selected_model: String,
    pub discovered_models: Vec<DiscoveredModel>,
    pub fallback_provider: Option<ProviderKind>,
    pub fallback_base_url: String,
    pub fallback_api_key: String,
    pub status_note: String,
    pub is_busy: bool,
}

impl AgentUiCard {
    /// Build a standalone single-model configuration (used when Team Mode is off).
    pub fn default_single_model() -> Self {
        Self {
            role: AgentRole::Designer,
            enabled: true,
            provider: ProviderKind::OpenRouter,
            api_key: String::new(),
            base_url: ProviderKind::OpenRouter.default_base_url().to_string(),
            selected_model: String::new(),
            discovered_models: Vec::new(),
            fallback_provider: None,
            fallback_base_url: String::new(),
            fallback_api_key: String::new(),
            status_note: "Single Model Mode — pick any provider freely".to_string(),
            is_busy: false,
        }
    }

    /// Build the four default agents (Manager, Designer, Sound, Marketing),
    /// each bound to its native provider with the provider's default base URL.
    pub fn default_agents() -> Vec<Self> {
        vec![
            Self {
                role: AgentRole::Manager,
                enabled: true,
                provider: ProviderKind::OpenRouter,
                api_key: String::new(),
                base_url: ProviderKind::OpenRouter.default_base_url().to_string(),
                selected_model: String::new(),
                discovered_models: Vec::new(),
                fallback_provider: None,
                fallback_base_url: String::new(),
                fallback_api_key: String::new(),
                status_note: "Resume Ready".to_string(),
                is_busy: false,
            },
            Self {
                role: AgentRole::Designer,
                enabled: true,
                provider: ProviderKind::Gemini,
                api_key: String::new(),
                base_url: ProviderKind::Gemini.default_base_url().to_string(),
                selected_model: String::new(),
                discovered_models: Vec::new(),
                fallback_provider: None,
                fallback_base_url: String::new(),
                fallback_api_key: String::new(),
                status_note: "Visual Timeline Owner".to_string(),
                is_busy: false,
            },
            Self {
                role: AgentRole::Sound,
                enabled: true,
                provider: ProviderKind::OpenAi,
                api_key: String::new(),
                base_url: ProviderKind::OpenAi.default_base_url().to_string(),
                selected_model: String::new(),
                discovered_models: Vec::new(),
                fallback_provider: None,
                fallback_base_url: String::new(),
                fallback_api_key: String::new(),
                status_note: "EQ/Comp/Reverb Active".to_string(),
                is_busy: false,
            },
            Self {
                role: AgentRole::Marketing,
                enabled: false,
                provider: ProviderKind::Replicate,
                api_key: String::new(),
                base_url: ProviderKind::Replicate.default_base_url().to_string(),
                selected_model: String::new(),
                discovered_models: Vec::new(),
                fallback_provider: None,
                fallback_base_url: String::new(),
                fallback_api_key: String::new(),
                status_note: "Optional — enable in Team Mode".to_string(),
                is_busy: false,
            },
        ]
    }

    /// Switch provider for this agent. Resets `base_url` to the new
    /// provider's default, clears stale `discovered_models`, and refreshes
    /// `status_note`. Other fields (api_key, selected_model) are preserved.
    pub fn set_provider(&mut self, new_provider: ProviderKind) {
        let base_url = new_provider.default_base_url().to_string();
        let display = new_provider.display_name().to_string();
        self.provider = new_provider;
        self.base_url = base_url;
        self.discovered_models.clear();
        self.selected_model.clear();
        self.status_note = format!(
            "Provider switched to {display} — discover models"
        );
    }

    /// Switch fallback provider for this agent (`None` disables fallback).
    pub fn set_fallback_provider(&mut self, fb: Option<ProviderKind>) {
        self.fallback_provider = fb;
        self.fallback_base_url = fb
            .map(|p| p.default_base_url().to_string())
            .unwrap_or_default();
    }

    /// Convert this card into an `AgentProviderConfig` for the AI gateway,
    /// including the optional fallback when fully configured.
    pub fn to_gateway_config(&self) -> AgentProviderConfig {
        let mut cfg = AgentProviderConfig::new(self.role, self.provider, &self.api_key);
        cfg.base_url = self.base_url.clone();
        cfg.selected_model = if self.selected_model.trim().is_empty() {
            None
        } else {
            Some(self.selected_model.trim().to_string())
        };
        if let Some(fb_provider) = self.fallback_provider {
            let fb_ok = !self.fallback_base_url.trim().is_empty()
                && (!fb_provider.requires_api_key() || !self.fallback_api_key.trim().is_empty());
            if fb_ok {
                cfg = cfg.with_fallback(
                    fb_provider,
                    self.fallback_base_url.trim(),
                    self.fallback_api_key.trim(),
                );
            }
        }
        cfg
    }

    /// Return the active model if one is selected, otherwise a provider-based
    /// default placeholder.
    pub fn active_model_or_default(&self) -> String {
        if !self.selected_model.trim().is_empty() {
            return self.selected_model.trim().to_string();
        }
        match self.provider {
            ProviderKind::OpenRouter => "openrouter/default".to_string(),
            ProviderKind::Replicate => "replicate/default".to_string(),
            ProviderKind::OpenAi => "gpt-4o".to_string(),
            ProviderKind::Gemini => "gemini-2.5-flash".to_string(),
            ProviderKind::Anthropic => "claude-3-5-sonnet-latest".to_string(),
            ProviderKind::Groq => "llama-3.3-70b-versatile".to_string(),
            ProviderKind::OllamaLocal => "llama3.2".to_string(),
            ProviderKind::CustomOpenAiCompatible => "local-model".to_string(),
        }
    }

    /// Whether this agent has enough configuration to attempt a live HTTP LLM call.
    pub fn can_call_live(&self) -> bool {
        !self.base_url.trim().is_empty()
            && (!self.provider.requires_api_key() || !self.api_key.trim().is_empty())
    }
}

/// Asynchronous worker messaging results delivered back to the UI thread.
#[derive(Debug, Clone)]
pub enum BgTaskResult {
    /// Model discovery finished for a role (or for the standalone single-model slot).
    ModelsDiscovered {
        role: AgentRole,
        is_single_model: bool,
        result: Result<Vec<DiscoveredModel>, String>,
    },
    /// A chat completion finished for a target role.
    ///
    /// The inner tuple is `(content, total_tokens, latency_ms, used_fallback)`.
    ChatCompleted {
        target_role: AgentRole,
        is_single_model: bool,
        provider_label: String,
        model_label: String,
        result: Result<(String, usize, u64, bool), String>,
    },
    /// Remote MCP tool discovery finished (`tools/list`).
    McpToolsListed {
        result: Result<Vec<String>, String>,
    },
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn default_agents_has_four_roles() {
        let agents = AgentUiCard::default_agents();
        assert_eq!(agents.len(), 4);
        let roles: Vec<AgentRole> = agents.iter().map(|a| a.role).collect();
        assert!(roles.contains(&AgentRole::Manager));
        assert!(roles.contains(&AgentRole::Designer));
        assert!(roles.contains(&AgentRole::Sound));
        assert!(roles.contains(&AgentRole::Marketing));
    }

    #[test]
    fn each_agent_starts_at_its_provider_default_base_url() {
        let agents = AgentUiCard::default_agents();
        for card in &agents {
            assert_eq!(
                card.base_url,
                card.provider.default_base_url(),
                "role {:?} base_url should match provider default",
                card.role
            );
            assert!(card.discovered_models.is_empty());
            assert!(!card.is_busy);
        }
    }

    #[test]
    fn any_agent_can_freely_switch_providers_and_base_url_updates() {
        let mut agents = AgentUiCard::default_agents();

        for card in &mut agents {
            // Try switching to every provider kind.
            for new_provider in [
                ProviderKind::OpenRouter,
                ProviderKind::Replicate,
                ProviderKind::OpenAi,
                ProviderKind::Gemini,
                ProviderKind::CustomOpenAiCompatible,
            ] {
                let old_provider = card.provider;
                card.set_provider(new_provider);

                // Provider updated.
                assert_eq!(card.provider, new_provider);
                // Base URL reset to the new provider's default.
                assert_eq!(
                    card.base_url,
                    new_provider.default_base_url(),
                    "role {:?}: switching {:?} -> {:?} should reset base_url",
                    card.role, old_provider, new_provider
                );
                // Stale discovered models cleared.
                assert!(card.discovered_models.is_empty());
                // Selected model cleared.
                assert!(card.selected_model.is_empty());
                // Status note refreshed.
                assert!(card.status_note.contains("discover models"));
            }
        }
    }

    #[test]
    fn switch_provider_twice_returns_to_expected_base_url() {
        let mut card = AgentUiCard::default_agents().remove(0); // Manager -> OpenRouter
        card.set_provider(ProviderKind::Gemini);
        assert_eq!(card.provider, ProviderKind::Gemini);
        assert_eq!(card.base_url, ProviderKind::Gemini.default_base_url());

        card.set_provider(ProviderKind::OpenRouter);
        assert_eq!(card.provider, ProviderKind::OpenRouter);
        assert_eq!(card.base_url, ProviderKind::OpenRouter.default_base_url());
    }

    #[test]
    fn to_gateway_config_includes_role_provider_and_base_url() {
        let mut card = AgentUiCard::default_agents().remove(1); // Designer -> Gemini
        card.api_key = "sk-test-key".to_string();
        card.selected_model = "gemini-2.5-flash".to_string();

        let cfg = card.to_gateway_config();
        assert_eq!(cfg.role, AgentRole::Designer);
        assert_eq!(cfg.provider, ProviderKind::Gemini);
        assert_eq!(cfg.base_url, ProviderKind::Gemini.default_base_url());
        assert_eq!(cfg.api_key, "sk-test-key");
        assert_eq!(cfg.selected_model, Some("gemini-2.5-flash".to_string()));
        assert!(cfg.fallback_provider.is_none());
    }

    #[test]
    fn to_gateway_config_includes_fallback_when_fully_configured() {
        let mut card = AgentUiCard::default_agents().remove(0); // Manager
        card.api_key = "primary-key".to_string();
        card.fallback_provider = Some(ProviderKind::OpenAi);
        card.fallback_base_url = "http://127.0.0.1:8080/v1".to_string();
        card.fallback_api_key = "fb-key".to_string();

        let cfg = card.to_gateway_config();
        assert_eq!(cfg.fallback_provider, Some(ProviderKind::OpenAi));
        assert_eq!(cfg.fallback_base_url, Some("http://127.0.0.1:8080/v1".to_string()));
        assert_eq!(cfg.fallback_api_key, Some("fb-key".to_string()));
    }

    #[test]
    fn to_gateway_config_omits_fallback_when_incomplete() {
        let mut card = AgentUiCard::default_agents().remove(0); // Manager
        card.api_key = "primary-key".to_string();
        card.fallback_provider = Some(ProviderKind::OpenAi);
        // fallback_base_url / fallback_api_key left empty -> no fallback.

        let cfg = card.to_gateway_config();
        assert!(cfg.fallback_provider.is_none());
        assert!(cfg.fallback_base_url.is_none());
        assert!(cfg.fallback_api_key.is_none());
    }

    #[test]
    fn active_model_or_default_returns_selected_when_set() {
        let mut card = AgentUiCard::default_agents().remove(0);
        card.selected_model = "claude-3-5-sonnet".to_string();
        assert_eq!(card.active_model_or_default(), "claude-3-5-sonnet");
    }

    #[test]
    fn active_model_or_default_returns_provider_default_when_empty() {
        let mut card = AgentUiCard::default_agents().remove(2); // Sound -> OpenAi
        card.selected_model.clear();
        assert_eq!(card.active_model_or_default(), "gpt-4o");

        let mut card = AgentUiCard::default_agents().remove(1); // Designer -> Gemini
        card.selected_model.clear();
        assert_eq!(card.active_model_or_default(), "gemini-2.5-flash");
    }

    #[test]
    fn bg_task_result_models_discovered_variant() {
        let result = BgTaskResult::ModelsDiscovered {
            role: AgentRole::Sound,
            is_single_model: false,
            result: Ok(vec![]),
        };
        match result {
            BgTaskResult::ModelsDiscovered { role, is_single_model, result } => {
                assert_eq!(role, AgentRole::Sound);
                assert!(!is_single_model);
                assert!(result.is_ok());
            }
            _ => panic!("expected ModelsDiscovered"),
        }
    }

    #[test]
    fn bg_task_result_chat_completed_variant() {
        let result = BgTaskResult::ChatCompleted {
            target_role: AgentRole::Designer,
            is_single_model: true,
            provider_label: "OpenRouter".to_string(),
            model_label: "gpt-4o".to_string(),
            result: Ok(("hello".to_string(), 10, 120, false)),
        };
        match result {
            BgTaskResult::ChatCompleted {
                target_role,
                is_single_model,
                provider_label,
                model_label,
                result,
            } => {
                assert_eq!(target_role, AgentRole::Designer);
                assert!(is_single_model);
                assert_eq!(provider_label, "OpenRouter");
                assert_eq!(model_label, "gpt-4o");
                let (content, tokens, ms, cached) = result.expect("ok");
                assert_eq!(content, "hello");
                assert_eq!(tokens, 10);
                assert_eq!(ms, 120);
                assert!(!cached);
            }
            _ => panic!("expected ChatCompleted"),
        }
    }
}
