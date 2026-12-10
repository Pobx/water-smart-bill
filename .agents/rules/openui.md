# OpenUI Generative UI & Channels Rule (`thesysdev/openui`)

Ref: [thesysdev/openui](https://github.com/thesysdev/openui) · [thesysdev/skills](https://github.com/thesysdev/skills/tree/main/skills/openui)

## 1. Mandatory OpenUI Skill Activation
- Whenever designing, implementing, modifying, or debugging **Generative UI**, **AI-generated dashboards**, **chat/copilot assistants**, **OpenUI Lang** streams, or **interactive chat-platform messages** (LINE, Telegram, Slack, Discord, Microsoft Teams, WhatsApp), the agent **MUST** read and follow the installed `openui` skill (`~/.gemini/config/skills/openui/SKILL.md`) alongside **Superpowers** and **Claude-BugHunter**.

## 2. Core OpenUI Standards for `water-smart-bill`
1. **OpenUI Lang First:** Prefer compact streaming **OpenUI Lang** (`@openuidev/lang-core`, `@openuidev/react-lang`, `@openuidev/react-ui`) over raw JSON UI payloads for LLM-generated UI.
2. **Typed Component Contracts & Tailwind Theme:** Define allowed React/Tailwind components via `defineComponent`, `createLibrary`, and `ThemeProvider` (`references/component-library.md`, `references/theming.md`) so generated UI matches the shadcn/v0 aesthetic and mobile responsiveness.
3. **Interactive Channels (`@openuidev/channels`):** Compile OpenUI Lang into native interactive messages for resident notifications or operator alerts (`references/channels.md`).
4. **Gateway, Multi-Tenant & Secret Hygiene:** Keep `THESYS_API_KEY` (`sk-th-*`) strictly on `backend-go/`, never in `frontend-react/` or `mobile-flutter/` bundles/logs; enforce `org_id` tenant isolation (`hunt-idor`) on any AI/dashboard data query tool.
5. **CLI Sync:** Run `openui setup-agent frontend-react` or `npx @openuidev/cli@latest` when adding or refreshing OpenUI packages/prompts.
