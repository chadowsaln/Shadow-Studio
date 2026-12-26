---
name: "Kestrel Rust Studio"
description: "Precision dark-mode immediate-mode UI (egui aesthetic) for an AI-assisted Rust video editor with 1 MB core telemetry and multi-agent timeline workflows."
---

## Overview

**Kestrel Rust Studio** is a high-performance, zero-bloat desktop video, 2D/Lottie, 3D, and procedural DSP audio editor built on a ~1 MB Rust core and an immediate-mode (`egui`) interface. The design language prioritizes surgical information density, instant legibility, and deterministic spatial alignment on an 8px grid. Every pixel serves a live engineering or creative signal—free of glassmorphism, heavy drop shadows, or decorative card clutter.

## Colors

The palette anchors on deep obsidian studio surfaces (`#0B0F17` base, `#131A26` panels, `#1E293B` interactive hover states) separated by crisp 1px `#2A3547` structural hairlines. Cyan-blue (`#0284C7`) marks active playheads, focused controls, and primary actions, while telemetry green (`#10B981`) is reserved strictly for live Rust core health, active model links, and resume-ready status.

```yaml
colors:
  surface-base: "#0B0F17"
  surface-panel: "#131A26"
  surface-hover: "#1E293B"
  border-crisp: "#2A3547"
  primary: "#0284C7"
  on-primary: "#131313"
  primary-container: "#003351"
  on-primary-container: "#93CCFF"
  telemetry-green: "#10B981"
  telemetry-container: "#003824"
  on-telemetry-container: "#4EDEA3"
  on-surface: "#EEF0FC"
  on-surface-muted: "#8D909B"
  on-surface-dim: "#737781"
  warning: "#F09637"
  error: "#FF5449"
```

## Typography

Two precision typefaces power the interface: **Inter** for crisp UI labels, mode tabs, and agent controls, and **JetBrains Mono** with tabular numerals (`tnum`) for timecodes, FPS badges, RAM telemetry, token counters, and DSP dB readouts.

```yaml
typography:
  title-sm:
    fontFamily: "Inter"
    fontSize: 14px
    fontWeight: 600
    lineHeight: 20px
    letterSpacing: -0.1px
  label-lg:
    fontFamily: "Inter"
    fontSize: 13px
    fontWeight: 500
    lineHeight: 18px
    letterSpacing: 0px
  label-md:
    fontFamily: "Inter"
    fontSize: 12px
    fontWeight: 500
    lineHeight: 16px
    letterSpacing: 0.1px
  label-sm:
    fontFamily: "Inter"
    fontSize: 11px
    fontWeight: 600
    lineHeight: 14px
    letterSpacing: 0.3px
  body-sm:
    fontFamily: "Inter"
    fontSize: 12px
    fontWeight: 400
    lineHeight: 18px
    letterSpacing: 0px
  mono-lg:
    fontFamily: "JetBrains Mono"
    fontSize: 13px
    fontWeight: 600
    lineHeight: 18px
    letterSpacing: 0px
    fontFeature: '"tnum" 1'
  mono-sm:
    fontFamily: "JetBrains Mono"
    fontSize: 11px
    fontWeight: 500
    lineHeight: 14px
    letterSpacing: 0px
    fontFeature: '"tnum" 1'
  mono-xs:
    fontFamily: "JetBrains Mono"
    fontSize: 10px
    fontWeight: 500
    lineHeight: 12px
    letterSpacing: 0.2px
    fontFeature: '"tnum" 1'
```

## Layout & Spacing

The workspace uses a strict **8px grid system** (with a 4px half-step for dense immediate-mode controls) across five fixed-frame studio zones: a `44px` top telemetry & mode bar, a `300px` left multi-agent command hub, a fluid center 16:9 viewport, a `280px` right inspector & offline DSP mixer, and a `240px` bottom multi-track timeline.

```yaml
spacing:
  unit-xs: 4px
  unit-sm: 8px
  unit-md: 12px
  unit-lg: 16px
  unit-xl: 24px
  unit-2xl: 32px
```

## Elevation & Depth

Zero drop shadows, zero glassmorphism, and zero backdrop blur. Hierarchy is established exclusively through stepped dark surfaces (`#0B0F17` canvas → `#131A26` panels → `#1E293B` hover/active states) and 1px `#2A3547` crisp structural borders.

## Shapes

Sharp, utilitarian immediate-mode geometry (`egui` aesthetic). Containers, agent cards, timeline clips, and fader tracks use `2px` (`sm`) or `4px` (`DEFAULT`) radii—never soft rounded cards.

```yaml
rounded:
  none: 0px
  sm: 2px
  DEFAULT: 4px
  full: 9999px
```

## Motion & Micro-interaction

Interactions snap immediately (`75ms` linear/ease-out) to match native Rust immediate-mode responsiveness. Playhead scrubbing, fader drags, and tab switches have zero artificial inertia.

```yaml
motion:
  snap:
    duration: 75ms
    delay: 0ms
    timingFunction: ease-out
  panel-switch:
    duration: 120ms
    delay: 0ms
    timingFunction: ease-out
```

## Voice & Content Strategy

Copy is terse, technical, and telemetry-first. Labels use exact engineering units (`1.0 MB`, `412 MB / 1 GB`, `480p Proxy`, `00:01:24:12`, `60 FPS`, `~320 tokens | Resume Ready`). Actions use direct verb phrases (`Export MP4`, `Run Delta`, `Step Frame`).

## Components

Component implementations live as individual HTML sticker sheet files in
`components/`. Each file contains the canonical, styled HTML components with
`<!-- COMPONENT: name -->` comment markers. Read each file before use.

- **Agent Card** → `@components/agent-card.html` — `agent-card-default`
- **Button** → `@components/button.html` — `button-primary`, `button-icon`, `button-with-icon`
- **Mixer Fader** → `@components/mixer-fader.html` — `mixer-fader-default`
- **Tabs** → `@components/tabs.html` — `tabs-horizontal`, `tabs-with-icon`
- **Telemetry Pill** → `@components/telemetry-pill.html` — `telemetry-pill-default`
- **Timeline Clip** → `@components/timeline-clip.html` — `timeline-clip-default`
- **Typography** → `@components/typography.html` — `typography-display`, `typography-body`, `typography-label`
