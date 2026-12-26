# KADR v2 Design System — Silver Room

A tactile daylight-studio aesthetic inspired by **Braun hardware**, **Jitter**, **Rive**, and cinema grading suites: calm anodized silver workspace chrome, pure-white elevated tool rails, a true neutral matte-carbon screening well for color-accurate footage, and one disciplined **Tally Red** focal signal.

## 1. Three-Layer Token Architecture

| Layer | Token | Value | Purpose |
| :--- | :--- | :--- | :--- |
| Primitive | `silver-100` | `#ECEEF0` | Anodized desk backdrop |
| Primitive | `white` | `#FFFFFF` | Tool rail & card surface |
| Primitive | `silver-200` | `#E3E6EA` | Recessed tracks & wells |
| Primitive | `silver-300` | `#D2D6DC` | Hairline structural border |
| Primitive | `carbon-950` | `#141517` | Screening well & primary ink |
| Primitive | `carbon-700` | `#525866` | Secondary readable copy |
| Primitive | `carbon-500` | `#858B98` | Quiet metadata |
| Primitive | `tally-600` | `#E11D48` | Camera tally dot, live indicator, playhead |
| Semantic | `video-clip` | `#2563EB` / `#EFF6FF` | Video timeline lane |
| Semantic | `audio-clip` | `#059669` / `#ECFDF5` | Audio waveform lane |
| Semantic | `motion-clip` | `#7C3AED` / `#F5F3FF` | Motion / 3D / Lottie lane |
| Semantic | `warn` | `#D97706` | Pending / preview notice |

## 2. Hierarchy & Restraint Rules

- **One bold focal element:** The deep matte-carbon screening well (`#141517`) sitting inside a calm silver daylight frame (`#ECEEF0`) with a single tally-red playhead.
- **No decorative chrome:** Zero neon glow, zero ALL-CAPS eyebrow spam, zero middle-dot metadata strings in the top bar.
- **Sentence case, user language:** `Motion`, `Pixel`, `3D`, `Audio`, `Export`, `Auto-reframe`, `Shorts score`, `Brand kit`, `Review notes`.
- **Shape hierarchy:** `12px` screening well, `8px` panels/cards, `6px` inputs, `999px` segmented pills & floating transport capsule.
- **Zero-shadow flat discipline:** Layer contrast comes from luminance shifts (`#ECEEF0` → `#FFFFFF` → `#141517`) and `1px` crisp borders (`#D2D6DC`).
