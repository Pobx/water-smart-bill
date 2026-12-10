# OpenUI Integration Implementation Plan (`water-smart-bill`)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Integrate the `thesysdev/openui` workflow, modular rule, multi-surface mapping, and ADR 0018 into `water-smart-bill`.

**Architecture:**
- Add `.agents/rules/openui.md` aligned with `Superpowers` and `Claude-BugHunter`.
- Update `AGENTS.md` (with `GEMINI.md` symlink) with OpenUI lifecycle trigger, Skills Matrix entry, and `water-smart-bill` surface mapping.
- Record ADR 0018 in `docs/adr/` and update `docs/adr/README.md`.

**Tech Stack:** Go 1.24+, React 18, TypeScript, Tailwind CSS, Flutter, OpenUI (`@openuidev/cli`, `openui` skill).

---

### Task 1: Apply OpenUI Workflow & ADR to `water-smart-bill`

- [x] **Step 1: Create `.agents/rules/openui.md`**
- [x] **Step 2: Update `AGENTS.md` with OpenUI skill and multi-surface mapping**
- [x] **Step 3: Create ADR 0018 and update `docs/adr/README.md`**
- [x] **Step 4: Run backend & frontend verification suites, commit explicitly (preserving pre-existing untracked files), push, merge `--no-ff` to `main`, and push**
