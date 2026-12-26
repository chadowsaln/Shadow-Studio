mod app;
mod brand;
mod chat_state;
mod command_palette;
mod logs;
mod provider_config;
mod settings;
mod team_browser;
mod theme;

use app::KestrelStudioApp;
use eframe::egui;

fn main() -> eframe::Result<()> {
    let options = eframe::NativeOptions {
        viewport: egui::ViewportBuilder::default()
            .with_title("KADR — AI Video Engine")
            .with_inner_size([1440.0, 900.0])
            .with_min_inner_size([1024.0, 640.0]),
        ..Default::default()
    };

    eframe::run_native(
        "KADR — AI Video Engine",
        options,
        Box::new(|_cc| Ok(Box::new(KestrelStudioApp::default()))),
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use kestrel_ai_gateway::ProviderKind;
    use provider_config::OrchestrationMode;

    #[test]
    fn kestrel_studio_app_defaults_to_single_model_with_optional_team_and_logs() {
        let mut app = KestrelStudioApp::default();
        assert_eq!(app.orchestration_mode, OrchestrationMode::SingleModel);
        assert_eq!(app.agents.len(), 4);
        assert!(!app.logs.is_empty());
        assert_eq!(app.engine.timeline.tracks.len(), 3);
        assert!(app.engine.telemetry.within_budget());
        assert_eq!(app.plugins.list_manifests().len(), 1);

        // Single model switches providers freely without needing team mode.
        app.single_model.set_provider(ProviderKind::OllamaLocal);
        assert_eq!(app.single_model.provider, ProviderKind::OllamaLocal);
        assert!(app.single_model.can_call_live());

        // Switching to optional Multi-Agent Team mode works seamlessly.
        app.orchestration_mode = OrchestrationMode::MultiAgentTeam;
        app.agents[0].set_provider(ProviderKind::Anthropic);
        assert_eq!(app.agents[0].provider, ProviderKind::Anthropic);
        app.logs.info("team", "Enabled multi-agent team mode");
        assert!(app.logs.len() >= 2);
    }
}
