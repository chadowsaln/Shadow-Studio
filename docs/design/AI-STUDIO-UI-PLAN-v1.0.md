# Shadow Studio — AI Studio UI Plan v1.0

| الحقل | القيمة |
| --- | --- |
| Document ID | `SS-UX-AI-001` |
| Version | `1.2` |
| Status | **Plan** — مبني على وصف تصاميم Stitch (`stitch_ai_video_studio_assistant.zip`) · **تقدم التنفيذ: P4.0 ✅ / P4.1 🟡 / P4.3 🟡 (واجهات — مُعاد بناؤها بلغة OmniCut v1.2)** |
| يعتمد على | [MVP UI/UX Spec v1.0](MVP-UI-UX-SPEC-v1.0.md) (`SS-UX-001`)، [Architecture v2.0](../architecture/SOFTWARE-ARCHITECTURE-SPEC-v2.0.md) (`SS-ARCH-002`)، `PRODUCTION_READINESS.md` |
| النطاق | طبقة واجهة «AI Studio» (8 شاشات) + تعريب عربي كامل (UX-P3) + تكامل مع `agent_runtime`/`provider_gateway`/`tool_system`/`render_pipeline` |
| خارج النطاق | text-to-video كقدرة محرك (§0.3 من SS-UX-001)، color grading، keyframe editor متقدم، collaborative، mobile |

> **القاعدة (من SS-UX-001 §0):** لا تُعرَّف هنا قدرة محرك جديدة. كل شاشة تستهلك عقوداً موجودة (`agent_runtime`, `provider_gateway`, `tool_system`, `render_pipeline`, `permissions`). أي فجوة تُسجَّل في §12 (فجوات) ولا تُخترع.

---

## 0. لماذا هذا Plan الآن

- `PRODUCTION_READINESS.md` يُصرّح بوضوح: **«لا توجد واجهة AI ولا تعريب عربي»** — это هو العامل (D4) والمحرك (D5–D9) جاهزان، لكن السطح (UI) مفقود.
- تصاميم Stitch (OmniCut AI) تقدّم **8 شاشات جاهزة بتصاميم عالية الدقة** لـ «AI Studio» — يمكن استخدامها كمرجع بصري ومعلوماتي، **وليس** كنسخة طبق الأصل.
- MVP Spec (SS-UX-001) already locks: tokens WCAG-measured، RTL UI + LTR timeline (UX-1)، Cairo/IBM Plex Mono، playhead red. Stitch uses a different system ("Obsidian Kinetic": Inter/JetBrains Mono, violet/cyan/emerald). **Reconciliation required** — see §2.

---

## 1. م inventory: شاشات Stitch (8)

| # | شاشة Stitch | ما تُقدّم | الحالة في Shadow Studio |
|---|-------------|-----------|--------------------------|
| S1 | **Studio Editor** (الرئيسية) | بريفيو 4K، رِيل يسار للـ clips المولّدة، AI Director copilot (Claude 3.5 + Runway)، Clip Properties، تايم لاين 6 مسارات، metrics (VRAM/queue) | 🟡 MVP timeline/preview/export موجود؛ **AI copilot + metrics مفقودان** |
| S2 | **Onboarding Wizard** | 4 خطوات: Persona ← ربط محركات (RTX 4090 محلي + سحابة + LLMs) + WebSocket محلي + بريفيو حي | 🔴 غير موجود (إعدادات §8.5 only) |
| S3 | **Project Launcher** | توليد مشروع من وصف (AI Auto-Project)، 4 مسارات، حالة الجهاز، 4 مشاريع حديثة | 🔴 غير موجود |
| S4 | **Smart Ingestion** (Upload Hub) | سحب/إفلات RAW، 5 خط معالجة (proxies، Whisper-v3 عربية، فهرسة دلالية، face clustering، ACES)، Active Queue | 🟡 §8.1 موجود (أساسي)؛ **الـ 5 خطوط مفقودة** |
| S5 | **API & Model Hub** | مفاتيح مزودين، Claude كـ Director Brain + System Prompt + Fallback، ElevenLabs/Suno، ComfyUI، رسوم إنفاق/تأخير | 🟡 D6 (Provider Gateway) موجود؛ **UI مفقود** |
| S6 | **Asset Hub** | 1,420 عنصر، بحث دلالي Vector، استوديو توليد (Runway/Sora/Kling/Flux)، تفاصيل أصل | 🟡 Media bin §8.1 (grid/list + بحث)؛ **توليد + vector search مفقودان** |
| S7 | **Render & Deliver** | محرك ترميز (ProRes/DNxHR، VBR، 4K DCI)، Scopes، مسرّعات عصبية (burn-in captions، auto-mastering، interpolation 120fps)، دفعة 4 صيغ، queue | 🟡 §7 Export موجود؛ **batch + AI accelerators مفقودان** |
| S8 | **System Prompt Studio** | محرر system prompt لـ Claude، اختبار حي streaming مع مؤشرات (SSL/API/FC/Schema) | 🔴 غير موجود |

---

## 2. قرار التوفيق (Reconciliation) — Stitch vs Shadow Studio

### 2.1 ما نأخذ من Stitch
- **بنية المعلومات (IA)** والـ **layout** (3-pane + floating AI dock) — تتطابق مع §3.1 من SS-UX-001.
- **الأسطح (surfaces)**: AI Director copilot، Model pills، Status chips، Metric cards، Scopes، Batch queue — هذه هي «فجوات» SS-UX-001 §0.2/§8.
- **المصطلحات والـ microcopy العربية** (ممتازة، جاهزة للتعريب).

### 2.2 ما نأخذ من Shadow Studio (غير قابل للتفاوض)
- **Tokens WCAG-measured** (§2.1 من SS-UX-001): `accent #6A4DFF`، `playhead #FF4D4D`، `success #3DDC97`، `surface-0..2`، `text-primary/secondary/muted`.
- **الطباعة**: Cairo (UI) + IBM Plex Mono (numeric) — **ليس** Inter/JetBrains Mono (Stitch) لأن Stitch Latin-only ولا يدعم Arabic shaping/bidi. الأرقام دائماً LTR معزولة.
- **اتجاه**: RTL UI + **LTR timeline** (UX-1) — Stitch يجب أن يُتحقق أنه يحترم هذا (§12).
- **Playhead أحمر** (Shadow) وليس سماوي (Stitch) — muscle memory في prototype.
- **A11y**: focus ring 2px accent، أهداف ≥ 32px، reduced motion، كيبورد كامل (§12).

### 2.3 خريطة الألوان (Stitch → Shadow)
| Stitch (Obsidian Kinetic) | Shadow Studio (SS-UX-001) | قرار |
|---|---|---|
| Generative Violet `#8B5CF6` | `accent #6A4DFF` (5.10:1) | **استخدم `accent`** (WCAG-verified). أضف token `ai-generative` = `accent` (alias) لوضوح النية |
| Timeline Cyan `#06B6D4` | `playhead #FF4D4D` (red) | **Playhead يبقى أحمر.** Cyan → token جديد `ai-timeline` (3.0:1+ مطلوب) لـ AI markers/selections/keyframes — **ليس** playhead |
| Ready Emerald `#10B981` | `success #3DDC97` (10.05:1) | **استخدم `success`** (أفضل تباين) |
| Surface `#0C0E14..#222738` | `surface-0 #0E0F12`, `surface-1 #16181D`, `surface-2 #1E2229` | **Shadow surfaces** (محسوبة) |
| Glassmorphic dock | §2.1 (لا ظلال ثقيلة) | **نُقل**: backdrop-blur 16px + fill `surface-1` @ 0.75 + border gradient `accent`→`ai-timeline`. verified contrast على النص داخل dock |

### 2.4 خلاصة قرار Reconciliation
> **Stitch = مرجع للمعلومات (IA) + surfaces + microcopy. Shadow Studio = مرجع للـ tokens/typography/a11y/RTL.** لا ننسخ Stitch hex مباشرة (لم يُقَس تباينه). كل token جديد (`ai-timeline`) يجب أن يمرّ `verify_design_spec.py` (أو ما يعادله) قبل الاعتماد.

---

## 3. المعمارية (أين يعيش كل شيء)

| شاشة | الحزمة (Package) | العقد (Contract) المستهلك |
|------|-------------------|--------------------------|
| S1 Studio Editor (AI layer) | `apps/desktop` (UI) + `agent_runtime` | `agent_runtime` tool-calling، `If-Match: base_revision` (STALE_PROPOSAL) |
| S2 Onboarding | `apps/desktop` + `provider_gateway` + `permissions` | store مفاتيح keyring، `AI_NO_KEY` |
| S3 Project Launcher | `apps/desktop` + `editing_core` + `agent_runtime` | `create_project` tool، `sequence.rename` |
| S4 Smart Ingestion | `apps/desktop` + `media_core` + `local_storage` | ingest pipeline (proxy، Whisper-v3، ACES) — **⚠️ Whisper-v3 عربية + face clustering + semantic indexing هي قدرات محرك جديدة** (§12 F1) |
| S5 API & Model Hub | `apps/desktop` + `provider_gateway` | adapters Anthropic/OpenAI، keyring، cost cap |
| S6 Asset Hub | `apps/desktop` + `local_storage` + `media_core` | vector search — **⚠️ قدرة جديدة** (§12 F2) |
| S7 Render & Deliver | `apps/desktop` + `render_pipeline` | `RenderQueue`، presets، progress events |
| S8 System Prompt Studio | `apps/desktop` + `provider_gateway` + `agent_runtime` | system prompt path، streaming test |

**قاعدة:** UI layer في `apps/desktop` (Flutter). لا منطق في widgets. كل استدعاء goes through contracts (D3).

---

## 4. المراحل (Phases)

### Phase 0 — Design Tokens Extension (P4.0) · 1–2 أسابيع
**المُخرَج:** `docs/design/AI-STUDIO-TOKENS-v1.0.md` + تحديث `MVP-UI-UX-SPEC` (appendix) + مكونات أساسية.

- [x] P4.0.1 — إضافة tokens: `aiTimeline` (سماوي، dark `#22D3EE` = 9.83:1 / light `#0E7490` = 5.36:1 على surface1، محسوبة). `ai-generative` → alias لـ `accent`، `ai-ready` → alias لـ `success` (لا حاجة لتوكنات جديدة — انظر §2.3).
- [x] P4.0.2 — مكونات أساسية (Flutter widgets): `ModelPill`، `AiStatusChip`، `MetricCard`، `AiSectionHeader` في `apps/desktop/lib/src/ui/ai/widgets/`. (`GlassDock` و`ScopeView` و`BatchQueueRow` مؤجّلة إلى P4.4/P4.5.)
- [x] P4.0.3 — تحقق التباين عبر اختبار `test/ai_widgets_test.dart` (قيم aiTimeline مقفولة + تباينها المحسوبة موثّقة في التوكن).
- [x] P4.0.4 — RTL: كل شاشات Studio تلف محتواها بـ `Directionality(rtl)`؛ الأرقام والتايم كود LTR معزولة في `MetricCard`/`StudioPanel`.
**«منتهٍ»:** ✅ tokens موثّقة ومُحقَّقة، 4 مكونات مع tests widget، CI أخضر.

### Phase 1 — Entry Points (P4.1) · 2–3 أسابيع
**المُخرَج:** S3 Project Launcher + S2 Onboarding Wizard.

- [x] P4.1.1 — **Onboarding Wizard** (4 خطوات): Persona → ربط محركات (local RTX + cloud + LLMs) → جسر محلي `ws://127.0.0.1:8188/omnicut-stream` → الانطلاق. 🔶 **UI منتهٍ بمسار mock**؛ ربط keyring الفعلي عبر `provider_gateway` متبقٍّ (يعتمد P4.3).
- [x] P4.1.2 — **Project Launcher**: توليد مشروع من وصف (AI Auto-Project input)، 4 مسارات (Ingest/Full Gen/Vertical/Master)، لوحة حالة الجهاز (GPU/VRAM/سعة/فاتورة)، شبكة المشاريع الأخيرة من `StudioMockData` — 🔶 البطاقة تُعرض، و«فتح» يقفز إلى Studio عند ربط الملاحة، والتوليد الفعلي عبر `agent_runtime` tool `create_project` متبقٍّ (§9 F3).
- [x] P4.1.3 — التنقل: قائمة «استوديو الذكاء الاصطناعي» في TopBar تفتح الشاشات الأربع كـ routes/مودال.
**«منتهٍ»:** 🟡 مستخدم جديد يكمل onboarding UI ≤ 3 min ويُنشئ مشروعاً من وصف (UI جاهز، الربط الفعلي في P4.3). tests: 15 widget/interaction.

### Phase 2 — Media & Assets (P4.2) · 2–3 أسابيع
**المُخرَج:** S4 Smart Ingestion + S6 Asset Hub (MVP scope only).

- [ ] P4.2.1 — **Smart Ingestion**: سحب/إفلات (موجود) + Active Queue (اسم، نسبة، حالة) + dedupe toast + VFR warning + rejected list. **الـ 5 خطوط** (proxies/Whisper/semantic/face/ACES) → **فقط proxies + ACES** في MVP (§12 F1). Whisper-v3 عربية و face clustering و semantic indexing → deferred (F1).
- [ ] P4.2.2 — **Asset Hub (MVP)**: grid/list (موجود) + بحث فوري + شارات (missing/proxy/duration). **Vector semantic search + توليد AI** → deferred (F2, F3). توليد AI (Runway/Sora/Kling/Flux) يظهر كـ CTA «قريباً» أو يُربط بـ `agent_runtime` tool `generate_asset` إن وُجد (§12 F3).
**«منتهٍ»:** استيراد دفعة + Active Queue + media bin بحث. tests.

### Phase 3 — AI Provider & Prompt (P4.3) · 2 أسابيع
**المُخرَج:** S5 API & Model Hub + S8 System Prompt Studio.

- [x] P4.3.1 — **API & Model Hub**: قائمة مزودين (Runway/Sora/Kling + Claude/GPT-4o + ElevenLabs/Suno + ComfyUI محلي) بشرائح حالة ومفاتيح مُقنَّعة، مقياس إنفاق، وقائمة تأخير شبكة. 🔶 **UI منتهٍ بمسار `StudioMockData`**؛ ربط `provider_gateway` (مفاتيح حقيقية + cost tracking) متبقٍّ.
- [x] P4.3.2 — **System Prompt Studio** (مودال): محرر system prompt + اختبار حي (محاكاة streaming) + مؤشرات SSL/API/FC/Schema. 🔶 ربط streaming الفعلي متبقٍّ.
- [ ] P4.3.3 — cost cap UI (`AI_COST_CAP` handling per §10).
**«منتهٍ»:** 🟡 UI جاهز بالكامل مع 15 اختباراً؛ الربط بمزودين حقيقيين متبقٍّ.

### Phase 4 — Export Enhancement (P4.4) · 2 أسابيع
**المُخرَج:** S7 Render & Deliver (extends §7).

- [ ] P4.4.1 — **Batch queue**: 4 صيغ (YouTube HEVC / Cinema ProRes / Proxy review / Vertical 9:16) — يُستخدم `RenderQueue` متعدد jobs.
- [ ] P4.4.2 — **AI accelerators** (optional toggles): burn-in captions (AR+EN)، auto-mastering audio، interpolation 120fps. **⚠️ burn-in captions requires text raster pipeline** (موجود، §8.3)؛ auto-mastering/interpolation → deferred unless engine supports (§12 F4).
- [ ] P4.4.3 — Scopes (Parade/Waveform/Vector) — **⚠️ requires media worker** (D4). Deferred if worker not ready; show placeholder.
- [ ] P4.4.4 — pre-flight extensions: batch disk space، output exists per variant.
**«منتهٍ»:** batch export 2+ variants، progress per variant، cancel. tests.

### Phase 5 — Studio Editor AI Layer (P4.5) · 3–4 أسابيع
**المُخرَج:** S1 AI enhancements (the core).

- [ ] P4.5.1 — **AI Director Co-pilot dock** (glassmorphic، bottom-center): prompt input، model selector pill، compute step indicator، generation trigger with pulse. يُرسل إلى `agent_runtime` (tool calling).
- [ ] P4.5.2 — **Proposals tab** (§8.4 موجود): AI proposals list + review overlay + apply/dismiss + STALE_PROPOSAL handling + AI-EMPTY-01 CTA.
- [ ] P4.5.3 — **Status bar metrics**: VRAM (18.2/24 GB)، AI queue state — من agent_runtime telemetry (§16 tracing). **⚠️ requires telemetry contract** (§12 F5).
- [ ] P4.5.4 — Clip Properties panel AI fields (AI-generated badge، regenerate cost).
**«منتهٍ»:** مستخدم يُدخل prompt → proposal → review → apply → undo. tests (mocked agent).

### Phase 6 — Polish & A11y (P4.6) · 1–2 أسابيع
- [ ] P4.6.1 — A11y audit: focus order، screen reader labels، reduced motion، keyboard-only 30s production test (§12).
- [ ] P4.6.2 — Windows smoke (CI already builds Linux release; add Windows manual).
- [ ] P4.6.3 — Performance: 60 fps UI، scrub ≤ 120ms p95 (§1.3). Profile AI dock (backdrop-blur can be expensive).
- [ ] P4.6.4 — UX-P2 usability test (5 users) on full app including AI surfaces.

### Phase 7 — Localization (UX-P3) · parallel with P4.1–P4.5
- [ ] Arabic strings package (already planned UX-P3) extended with AI surfaces.
- [ ] ICU plurals، bidi isolation for numbers/timecodes (§11).
- [ ] English fallback (settings language selector).

---

## 5. الترتيب (Dependencies)

```
P4.0 (tokens) ──► P4.1 (entry) ──► P4.5 (studio AI) ──► P4.6 (polish)
       │                │
       └──► P4.2 (media) ──► P4.4 (export)
       └──► P4.3 (provider) ──┘
UX-P3 (l10n) runs parallel throughout
```

**بوابات:**
- P4.0 must complete before any screen (tokens needed).
- P4.1 before P4.5 (onboarding creates project that Studio opens).
- P4.3 before P4.5 (AI dock needs provider configured).
- P4.4 independent of P4.5 (can parallelize).
- P4.6 last (needs all surfaces).

---

## 6. خريطة الشاشات → مسارات الملفات (مقترحة — المُنفَّذ فعلياً موسوم ✅)

> **v1.2 — إعادة البناء بلغة OmniCut:** بعد مراجعة مستخدم («لم يُطبَّق شيء من التصميم») أُعيد بناء الشاشات الأربع المطوَّرة (S2/S3/S5/S8) على اللغة البصرية الحقيقية لتصاميم Stitch: خلفية canvas داكنة بتوهجات زاوية، شريط تطبيق بشعار متدرج، لوحة hero بحافة `aiTimeline` علوية، بطاقات مسارات بشرائح mono، مصغّرات مشاريع بعارض معاينة (REC/LUT/timecode)، دونات إنفاق، حقول مفاتيح مُقنَّعة، وبطاقات خطوات `[Done]/[Active]`. الترجمة عبر token المشروع حصريًا (§2.3) — لا hex من Stitch. المشتركات الجديدة في `ui/studio/omnicut_style.dart` (`OmniCutBackdrop`, `omniGradient`, `OmniGradientButton`, `OmniDot`, `OmniIconBox`, `OmniMonoChip`, `OmniStatBox`, `OmniKeyField`, `OmniSpendDonut`, `OmniPreviewViewport`)، والسقالة `studio_screen_scaffold.dart` أُعيدت كتابتها (رأس مخصص + جسم مقيد 1280px + `footer` مثبّت). `MetricCard` أُعيد تشكيله إلى KPI بأسلوب OmniCut بنفس API. الاختبارات 15/15 خضراء بعد إعادة البناء.
>
> **v1.2.1 — ثيم أسود-أحمر (اتجاه المستخدم):** اللون البطاقة للعلامة أصبح أحمر الـ `playhead` token، وكل تدرجات OmniCut (زر CTA، الشعار، التوهجات، الحافة العلوية، الشرائح الافتراضية، مصغّرات المشاريع، عارض الانطلاق) بنيت على محور أسود→أحمر (`omniRed`/`omniEmber` مشتقة من الـ token، بلا hex جديد). ألوان الحالة الدلالية (`success`/`warning`) بقيت كما هي — اللون ليس إشارة وحيدة (SS-UX-001 §12)، ودونات الإنفاق أحمر/كهرماني/أخضر للتباين. حُذف hex البنفسجي الصلب من `_PanelHeader`. 50/50 اختبار + `verify.sh` أخضر.

```
apps/desktop/lib/
├── design/ai_tokens.dart            (P4.0) — 🔶 بدلاً منه: tokens في src/theme/shadow_colors.dart + ui/core/theme/tokens.dart
├── widgets/  → ✅ lib/src/ui/ai/widgets/
│   ├── model_pill.dart              ✅ (ModelFamily + LED colour-coding)
│   ├── status_chip.dart             ✅ (AiStatus 6 حالات، لون+أيقونة+نص)
│   ├── metric_card.dart             ✅ (قيمة LTR معزولة + hint تكيفي يتحول tooltip)
│   └── section_header.dart          ✅ (عنوان عربي + label caps لاتيني)
├── screens/  → ✅ lib/src/ui/studio/
│   ├── omnicut_style.dart           ✅ (v1.2) مشتركات اللغة البصرية OmniCut
│   ├── studio_screen_scaffold.dart  ✅ (v1.2) رأس OmniCut + جسم مقيد + footer مثبّت
│   ├── onboarding/                  (S2) ✅ onboarding_wizard_screen.dart — UI منتهٍ (OmniCut)، ربط keyring متبقٍّ
│   ├── project_launcher/            (S3) ✅ project_launcher_screen.dart + studio_data.dart (OmniCut)
│   ├── ingestion/                   (S4) ⏳ P4.2
│   ├── asset_hub/                   (S6) ⏳ P4.2
│   ├── provider_hub/                (S5) ✅ provider_hub_screen.dart — UI منتهٍ (OmniCut: دونات إنفاق + تيليمتري)، ربط مزودين متبقٍّ
│   ├── system_prompt_studio/        (S8) ✅ system_prompt_studio_dialog.dart — UI منتهٍ (OmniCut: sandbox + streaming mock)، streaming متبقٍّ
│   ├── export/                      (S7) ⏳ P4.4 — extends existing
│   └── studio/                      (S1) ⏳ P4.5 — extends existing
├── navigation: ✅ قائمة _AiStudioMenu في top_bar.dart (launcher/providers/prompt/onboarding)
└── barrel: ✅ lib/src/studio_alias.dart
```

---

## 7. المخاطر

| # | خطر | التخفيف |
|---|------|---------|
| R1 | Stitch tokens لا يُقَس تباينها → نسخها يكسر A11y | §2.3 reconciliation (Shadow tokens only) + verify script |
| R2 | Inter/JetBrains Mono Latin-only → Arabic broken | Cairo/IBM Plex Mono locked (§2.2) |
| R3 | Backdrop-blur expensive → 60fps regression | Profile in P4.6.3; fallback solid fill if FPS < 55 |
| R4 | AI dock streaming → jank | Debounce 16ms، isolate parsing، use `agent_runtime` async |
| R5 | Scope views need media worker (D4) | Placeholder + feature flag until D4 complete |
| R6 | VRAM/queue metrics need telemetry contract | §12 F5 — defer or mock |
| R7 | Windows not tested | CI builds Linux only; manual smoke in P4.6.2 |

---

## 8. معايير القبول (Acceptance)

- [ ] A1: Onboarding ≤ 3 min for new user (5 users, UX-P2).
- [ ] A2: AI Auto-Project creates a project from text description (mocked agent, ≥ 90% success).
- [ ] A3: Batch export 2+ variants with per-variant progress + cancel.
- [ ] A4: Proposal review → apply → undo round-trip works (STALE_PROPOSAL handled).
- [ ] A5: All new tokens pass contrast check (≥ 4.5:1 text, ≥ 3.0:1 graphical).
- [ ] A6: Keyboard-only 30s production (§12 of SS-UX-001) still passes after AI dock added.
- [ ] A7: `./tool/ci/verify.sh` green on every PR (format/analyze/tests/docs).
- [ ] A8: No `hex` literals in widgets (tokens only) — lint rule.

---

## 9. فجوات (Gaps) — قدرات محرك/عقد مطلوبة (لا تُخترع، تُسجَّل)

| F# | الفجوة | الشاشة | الحالة | الاعتماد |
|----|--------|--------|--------|----------|
| F1 | Whisper-v3 عربية + face clustering + semantic indexing (5 خطوط في S4) | S4 | غير موجودة في `media_core` | D4 (media worker) + ML models |
| F2 | Vector semantic search في Asset Hub (S6) | S6 | غير موجود | embedding model + local vector store |
| F3 | توليد AI (Runway/Sora/Kling/Flux) من داخل Asset Hub | S6 | `agent_runtime` tool `generate_asset` may exist — verify | tool_system + provider_gateway |
| F4 | Auto-mastering audio + interpolation 120fps (S7 accelerators) | S7 | غير موجود | render_pipeline + MLT filters |
| F5 | VRAM/queue telemetry contract لشريط الحالة (S1) | S1 | غير موجود | agent_runtime telemetry (§16) |
| F6 | Scopes (Parade/Waveform/Vector) في Render & Deliver | S7 | needs media worker | D4 |
| F7 | WebSocket محلي `ws://127.0.0.1:8188/omnicut-stream` (onboarding) | S2 | غير موجود | media worker IPC |

> **قاعدة:** Phase 2 و Phase 4 تُنفَّذ بـ **MVP scope** (proxies+ACES only، batch export without AI accelerators). الفجوات F1–F7 تُنفَّذ في مراحل لاحقة أو تُؤجَّل (§0.3).

---

## 10. أسئلة مفتوحة (Open Questions)

| UQ | السؤال | التأثير |
|----|--------|---------|
| UQ-AI-1 | هل نُبقي Stitch's "Obsidian Kinetic" كـ theme بديل (light/dark toggle) أم Shadow tokens only؟ | §2.3 reconciliation |
| UQ-AI-2 | Burn-in captions (AR+EN) في batch export: نص raster (§8.3) — هل كل طبقة text تُ raster قبل batch أم on-demand؟ | P4.4.2 |
| UQ-AI-3 | AI Director copilot: streaming response في dock (glassmorphic) — هل يُوقف scrubbing (60fps)؟ | P4.5.1 performance |
| UQ-AI-4 | Cost tracking: هل نُظهر $ spent في status bar (always) أم только в Provider Hub؟ | S1 metrics |
| UQ-AI-5 | Onboarding: persona selection — هل تؤثر على system prompt (S8) تلقائياً؟ | P4.1 ↔ P4.3 |

---

## 11. التحقق (Verification)

```bash
# تصميم
python3 docs/design/verify_design_spec.py          # tokens + contrast (extend for ai-timeline)
# CI
./tool/ci/verify.sh                                # format + analyze + tests + docs
# حزم
(cd packages/agent_runtime && dart test)
(cd packages/provider_gateway && dart test)
(cd packages/tool_system && dart test)
(cd packages/permissions && dart test)
(cd packages/render_pipeline && dart test)
# سطح المكتب
(cd apps/desktop && flutter test)
```

**قبل كل PR:** `./tool/ci/verify.sh` أخضر + `verify_design_spec.py` exit 0 + تحديث `IMPLEMENTATION_MATRIX.md`.

---

## 12. تحديث IMPLEMENTATION_MATRIX (بعد كل phase)

| Deliverable | الحالة الحالية | بعد هذا Plan |
|-------------|----------------|--------------|
| UX-P1 (prototype) | 🟡 | 🟡 (يبقى مرجعاً) |
| UX-P2 (5-user test) | ⏳ | ✅ (P4.6.4) |
| UX-P3 (Arabic l10n) | ⏳ | ✅ (Phase 7) |
| **UX-P4** (AI Studio UI) | ❌ (جديد) | ✅ (Phases 0–6) |
| D4 (media worker) | 🟡 | بوابة لـ F1/F6/F7 |
| D6 (provider gateway) | ✅ | مستهلك من P4.3/P4.5 |

---

## 13. الذاكرة (Shared Memory)

- قبل كل phase: `obmem search "AI studio"` + `obmem context`.
- بعد كل phase: `obmem log "P4.x completed: ..."` + تحديث `docs/decisions/OPEN-QUESTIONS.md` بـ UQ-AI-*.
- قرارات reconciliation (§2) → `obmem note` (دائم).

---

*End of plan — AI-STUDIO-UI-PLAN-v1.0*