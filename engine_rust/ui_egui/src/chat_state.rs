use kestrel_core::AgentRole;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ChatTarget {
    AllPipeline,
    Single(AgentRole),
}

impl ChatTarget {
    pub fn all() -> &'static [ChatTarget] {
        &[
            ChatTarget::AllPipeline,
            ChatTarget::Single(AgentRole::Manager),
            ChatTarget::Single(AgentRole::Designer),
            ChatTarget::Single(AgentRole::Sound),
            ChatTarget::Single(AgentRole::Marketing),
        ]
    }

    pub fn display_name(&self) -> &'static str {
        match self {
            ChatTarget::AllPipeline => "All Enabled Team Members",
            ChatTarget::Single(role) => role.display_name(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ChatSender {
    User,
    SingleAssistant,
    Agent(AgentRole),
    System,
}

#[derive(Debug, Clone)]
pub struct UiChatMessage {
    pub sender: ChatSender,
    pub provider_badge: String,
    pub text: String,
    pub tokens_est: usize,
    pub latency_ms: Option<u64>,
    pub is_error: bool,
}

#[derive(Debug, Clone)]
pub struct ChatSession {
    pub target: ChatTarget,
    pub input_draft: String,
    pub messages: Vec<UiChatMessage>,
    pub awaiting_reply: bool,
}

impl Default for ChatSession {
    fn default() -> Self {
        Self {
            target: ChatTarget::Single(AgentRole::Designer),
            input_draft: String::new(),
            messages: vec![UiChatMessage {
                sender: ChatSender::System,
                provider_badge: "KADR".into(),
                text: "KADR Single Model mode is active — pick any provider & model freely. Toggle 'Team Mode' anytime for multi-agent editing.".into(),
                tokens_est: 30,
                latency_ms: None,
                is_error: false,
            }],
            awaiting_reply: false,
        }
    }
}

impl ChatSession {
    pub fn push_user(&mut self, text: String) {
        let tokens_est = text.len().div_ceil(4);
        self.messages.push(UiChatMessage {
            sender: ChatSender::User,
            provider_badge: "You".into(),
            text,
            tokens_est,
            latency_ms: None,
            is_error: false,
        });
    }

    pub fn push_single_assistant(
        &mut self,
        provider_badge: String,
        text: String,
        tokens_est: usize,
        latency_ms: Option<u64>,
    ) {
        self.messages.push(UiChatMessage {
            sender: ChatSender::SingleAssistant,
            provider_badge,
            text,
            tokens_est,
            latency_ms,
            is_error: false,
        });
    }

    pub fn push_single_error(&mut self, provider_badge: String, err_text: String) {
        self.messages.push(UiChatMessage {
            sender: ChatSender::SingleAssistant,
            provider_badge,
            text: err_text,
            tokens_est: 0,
            latency_ms: None,
            is_error: true,
        });
    }

    pub fn push_agent(
        &mut self,
        role: AgentRole,
        provider_badge: String,
        text: String,
        tokens_est: usize,
        latency_ms: Option<u64>,
    ) {
        self.messages.push(UiChatMessage {
            sender: ChatSender::Agent(role),
            provider_badge,
            text,
            tokens_est,
            latency_ms,
            is_error: false,
        });
    }

    pub fn push_error(&mut self, role: AgentRole, provider_badge: String, err_text: String) {
        self.messages.push(UiChatMessage {
            sender: ChatSender::Agent(role),
            provider_badge,
            text: err_text,
            tokens_est: 0,
            latency_ms: None,
            is_error: true,
        });
    }

    pub fn clear(&mut self) {
        self.messages.clear();
        self.awaiting_reply = false;
    }

    pub fn starter_prompts() -> &'static [(&'static str, &'static str)] {
        &[
            (
                "Plan 30s Reel",
                "Create a tight 30-second KADR reel plan with a 3s visual hook and 128 BPM pacing.",
            ),
            (
                "3D Spring Cut",
                "Add a 3D cyan metallic hero scene with Framer Motion spring entry (stiffness 240, damping 22).",
            ),
            (
                "Whoosh SFX",
                "Design an offline whoosh + cinematic riser synced to the 3s transition with -12dB compression.",
            ),
            (
                "3s Hook Audit",
                "Audit the first 3 seconds for retention, color contrast, and cut pacing.",
            ),
        ]
    }

    /// Deterministic offline preview reply used when no API key is configured for a cloud provider.
    pub fn local_preview_reply(role: AgentRole, prompt: &str) -> (String, usize) {
        let short_prompt: String = prompt.chars().take(90).collect();
        let reply = match role {
            AgentRole::Manager => format!(
                "[Local Preview] Plan drafted for \"{short_prompt}\": 0-3s Hook -> 3-18s 3D/Lottie Showcase -> 18-26s Offline SFX Punch -> 26-30s CTA. (Add API key or select Ollama Local in Providers tab for live LLM.)"
            ),
            AgentRole::Designer => format!(
                "[Local Preview] Visual Blackboard Patch queued for \"{short_prompt}\": spring(stiffness=240, damping=22), KADR Silver/Carbon palette (#141517 / #E11D48), 480p proxy scrub ready."
            ),
            AgentRole::Sound => format!(
                "[Local Preview] Offline DSP chain configured for \"{short_prompt}\": Whoosh + Riser @ 48 kHz, EQ (+1.5 dB Low), Comp 3:1 (-12 dB), Reverb 18%."
            ),
            AgentRole::Marketing => format!(
                "[Local Preview] Trend Brief for \"{short_prompt}\": 1.8s intro cut cadence, high-contrast cyan focal point, subtitle hook inside first 2.5s."
            ),
        };
        let tokens = reply.len().div_ceil(4);
        (reply, tokens)
    }

    /// Deterministic offline preview reply for Single Model mode.
    pub fn local_single_preview_reply(prompt: &str) -> (String, usize) {
        let short_prompt: String = prompt.chars().take(90).collect();
        let reply = format!(
            "[Local Preview · Single Model] Ready for \"{short_prompt}\": timeline + 3D spring + offline DSP preset queued. Add an API key or switch Provider to Ollama (Local) for live LLM responses."
        );
        let tokens = reply.len().div_ceil(4);
        (reply, tokens)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn chat_session_tracks_messages_and_clears() {
        let mut session = ChatSession::default();
        assert_eq!(session.messages.len(), 1);
        session.push_user("Build intro".into());
        session.push_single_assistant("OpenRouter · gpt-4o".into(), "Ready.".into(), 6, Some(90));
        session.push_agent(
            AgentRole::Designer,
            "OpenRouter · gpt-4o".into(),
            "Added 3D hero clip.".into(),
            12,
            Some(140),
        );
        assert_eq!(session.messages.len(), 4);
        session.clear();
        assert!(session.messages.is_empty());
    }

    #[test]
    fn local_preview_reply_respects_compact_token_budget() {
        let (single_reply, single_tok) = ChatSession::local_single_preview_reply("Edit intro");
        assert!(!single_reply.is_empty());
        assert!(single_tok < 1000);

        for role in [
            AgentRole::Manager,
            AgentRole::Designer,
            AgentRole::Sound,
            AgentRole::Marketing,
        ] {
            let (reply, tokens) =
                ChatSession::local_preview_reply(role, "Create a fast 1080p edit");
            assert!(!reply.is_empty());
            assert!(tokens < 1000, "token estimate {tokens} exceeded 1K cap");
        }
    }
}
