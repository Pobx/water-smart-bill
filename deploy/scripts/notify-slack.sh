#!/usr/bin/env bash
# =============================================================================
# Water Smart Bill — Slack Block Kit Deployment Notifier (Success & Failed)
#
# Supports 4 targets x 2 statuses (success / failed):
#   --type backend|web|mobile|smoke
#   --status success|failed
#
# Environment variables (all optional except SLACK_WEBHOOK_URL unless --dry-run):
#   SLACK_WEBHOOK_URL        Primary Slack Incoming Webhook URL
#   SLACK_ALERT_WEBHOOK_URL  Optional secondary webhook for FAILED alerts
#   SERVICE_NAME             Service / Project / App name
#   ENVIRONMENT              e.g. PRODUCTION / STAGING
#   IMAGE_TAG                Backend image tag (e.g. sha-61a4f2b)
#   TARGET_HOST              Backend host / cluster (e.g. Hostinger VPS / api.wsbill.tech)
#   BRANCH                   Git branch (default: main)
#   COMMIT_SHA               Full or short commit SHA
#   COMMIT_MSG               Commit subject / release notes
#   REPO_URL                 e.g. https://github.com/Pobx/water-smart-bill
#   RUN_URL                  GitHub Actions run URL
#   LIVE_URL                 Live site / health URL / Firebase App Distribution URL
#   TRIGGERED_BY             GitHub actor
#   DURATION                 Formatted duration (e.g. 1m 42s)
#   FAILED_STAGE             Stage/step that failed
#   ROLLBACK_STATUS          Backend rollback note (default: Manual check required)
#   ERROR_SUMMARY            Error snippet (auto-truncated to 500 chars & JSON-escaped)
#   PLATFORM                 Mobile platform (e.g. Android / iOS & Android)
#   APP_VERSION              Mobile SemVer (e.g. v1.1.0)
#   BUILD_NUMBER             Mobile build number (e.g. 7)
#   RELEASE_TRACK            Distribution track (e.g. Firebase App Distribution (qa))
#
# Security (evidence-hygiene): Never prints SLACK_WEBHOOK_URL or secrets.
# =============================================================================
set -euo pipefail

TYPE=""
STATUS=""
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --type) TYPE="${2:-}"; shift 2 ;;
    --status) STATUS="${2:-}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    *) echo "[ERR] Unknown argument: $1" >&2; exit 1 ;;
  esac
done

if [[ "$TYPE" != "backend" && "$TYPE" != "web" && "$TYPE" != "mobile" && "$TYPE" != "smoke" ]]; then
  echo "[ERR] --type must be backend, web, mobile, or smoke (got: '$TYPE')" >&2
  exit 1
fi

if [[ "$STATUS" != "success" && "$STATUS" != "failed" ]]; then
  echo "[ERR] --status must be success or failed (got: '$STATUS')" >&2
  exit 1
fi

ENV_NAME="${ENVIRONMENT:-PRODUCTION}"
BRANCH_NAME="${BRANCH:-main}"
SHORT_SHA="${COMMIT_SHA:-unknown}"
SHORT_SHA="${SHORT_SHA:0:7}"
REPO="${REPO_URL:-https://github.com/Pobx/water-smart-bill}"
COMMIT_URL="${REPO}/commit/${COMMIT_SHA:-main}"
PIPELINE_URL="${RUN_URL:-${REPO}/actions}"
ACTOR="${TRIGGERED_BY:-ci-bot}"
DUR="${DURATION:-N/A}"
RAW_MSG="${COMMIT_MSG:-Deployment triggered via GitHub Actions}"
MSG_CLEAN="$(printf '%s' "$RAW_MSG" | head -n 1 | head -c 300)"
RAW_ERR="${ERROR_SUMMARY:-Check GitHub Actions workflow logs for full details.}"
ERR_SNIPPET="$(printf '%s' "$RAW_ERR" | tail -n 10 | head -c 500)"

# Format a pipe/comma-separated smoke summary into readable Slack mrkdwn bullets.
# Splits on '|' and ',' only at parenthesis depth 0 so items like
# 'jwt-claims (sub, jti, org_id, aud)' remain intact on a single bullet line.
format_checks_summary_bullets() {
  local raw="$1"
  printf '%s' "$raw" | awk '
    function trim(s) {
      gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", s)
      return s
    }
    function split_depth0(str, sep, out,    i, n, ch, depth, cur, count) {
      count = 0
      cur = ""
      depth = 0
      n = length(str)
      for (i = 1; i <= n; i++) {
        ch = substr(str, i, 1)
        if (ch == "(") depth++
        else if (ch == ")" && depth > 0) depth--
        if (ch == sep && depth == 0) {
          count++
          out[count] = trim(cur)
          cur = ""
        } else {
          cur = cur ch
        }
      }
      if (trim(cur) != "") {
        count++
        out[count] = trim(cur)
      }
      return count
    }
    function emit_segment(seg,    open_pos, prefix, inner, items, m, j) {
      seg = trim(seg)
      if (seg == "") return
      # Check if segment ends with "(item1, item2, ...)" at outer level
      if (substr(seg, length(seg), 1) == ")") {
        open_pos = index(seg, " (")
        if (open_pos > 0) {
          prefix = trim(substr(seg, 1, open_pos - 1))
          inner = substr(seg, open_pos + 2, length(seg) - open_pos - 2)
          m = split_depth0(inner, ",", items)
          if (m > 1) {
            printf "• *%s*\n", prefix
            for (j = 1; j <= m; j++) {
              if (items[j] != "") {
                printf "  ◦ `%s`\n", items[j]
              }
            }
            return
          }
        }
      }
      printf "• %s\n", seg
    }
    {
      nseg = split_depth0($0, "|", segs)
      for (k = 1; k <= nseg; k++) {
        emit_segment(segs[k])
      }
    }
  ' | sed '$ s/[[:space:]]*$//'
}

build_payload() {
  case "${TYPE}:${STATUS}" in
    backend:success)
      local svc="${SERVICE_NAME:-water-smart-bill-backend}"
      local tag="${IMAGE_TAG:-latest}"
      local host="${TARGET_HOST:-Hostinger VPS / api.wsbill.tech}"
      local live="${LIVE_URL:-https://api.wsbill.tech/healthz}"
      jq -n \
        --arg text "[SUCCESS] Backend Service: ${svc} (${tag}) deployed to ${ENV_NAME}" \
        --arg svc "$svc" \
        --arg env "$ENV_NAME" \
        --arg tag "$tag" \
        --arg host "$host" \
        --arg actor "@${ACTOR}" \
        --arg dur "$DUR" \
        --arg commit_ctx "Commit: <${COMMIT_URL}|${SHORT_SHA}> — ${MSG_CLEAN}" \
        --arg pipeline "$PIPELINE_URL" \
        --arg live "$live" \
        '{
          text: $text,
          attachments: [{
            color: "#2EB67D",
            blocks: [
              { type: "header", text: { type: "plain_text", text: "✅ Backend Deployment Succeeded", emoji: true } },
              { type: "section", fields: [
                { type: "mrkdwn", text: ("*Service:*\n`" + $svc + "`") },
                { type: "mrkdwn", text: ("*Environment:*\n`" + $env + "`") },
                { type: "mrkdwn", text: ("*Image Tag:*\n`" + $tag + "`") },
                { type: "mrkdwn", text: ("*Cluster / Host:*\n`" + $host + "`") },
                { type: "mrkdwn", text: ("*Triggered By:*\n" + $actor) },
                { type: "mrkdwn", text: ("*Duration:*\n" + $dur) }
              ]},
              { type: "context", elements: [{ type: "mrkdwn", text: $commit_ctx }] },
              { type: "actions", elements: [
                { type: "button", text: { type: "plain_text", text: "View Pipeline" }, url: $pipeline },
                { type: "button", text: { type: "plain_text", text: "Health Check" }, url: $live }
              ]}
            ]
          }]
        }'
      ;;

    backend:failed)
      local svc="${SERVICE_NAME:-water-smart-bill-backend}"
      local tag="${IMAGE_TAG:-latest}"
      local stage="${FAILED_STAGE:-Build / VPS Deployment}"
      local rollback="${ROLLBACK_STATUS:-Previous container remains active (verify VPS)}"
      jq -n \
        --arg text "[FAILED] Backend Service: ${svc} (${tag}) failed on ${ENV_NAME}" \
        --arg svc "$svc" \
        --arg env "$ENV_NAME" \
        --arg stage "$stage" \
        --arg rollback "$rollback" \
        --arg actor "@${ACTOR}" \
        --arg commit "<${COMMIT_URL}|${SHORT_SHA}>" \
        --arg err "$ERR_SNIPPET" \
        --arg pipeline "$PIPELINE_URL" \
        '{
          text: $text,
          attachments: [{
            color: "#E01E5A",
            blocks: [
              { type: "header", text: { type: "plain_text", text: "🚨 Backend Deployment Failed", emoji: true } },
              { type: "section", fields: [
                { type: "mrkdwn", text: ("*Service:*\n`" + $svc + "`") },
                { type: "mrkdwn", text: ("*Environment:*\n`" + $env + "`") },
                { type: "mrkdwn", text: ("*Failed Stage:*\n`" + $stage + "`") },
                { type: "mrkdwn", text: ("*Auto-Rollback:*\n" + $rollback) },
                { type: "mrkdwn", text: ("*Triggered By:*\n" + $actor) },
                { type: "mrkdwn", text: ("*Commit:*\n" + $commit) }
              ]},
              { type: "section", text: { type: "mrkdwn", text: ("*Error Summary:*\n```" + $err + "```") } },
              { type: "actions", elements: [
                { type: "button", style: "danger", text: { type: "plain_text", text: "Inspect Error Logs" }, url: $pipeline }
              ]}
            ]
          }]
        }'
      ;;

    web:success)
      local proj="${SERVICE_NAME:-water-smart-bill-web}"
      local live="${LIVE_URL:-https://app.wsbill.tech}"
      jq -n \
        --arg text "[SUCCESS] Website: ${proj} deployed to ${ENV_NAME}" \
        --arg proj "$proj" \
        --arg env "$ENV_NAME" \
        --arg ref "\`${BRANCH_NAME}\` (\`${SHORT_SHA}\`)" \
        --arg actor "@${ACTOR}" \
        --arg dur "$DUR" \
        --arg live "$live" \
        --arg pipeline "$PIPELINE_URL" \
        '{
          text: $text,
          attachments: [{
            color: "#2EB67D",
            blocks: [
              { type: "header", text: { type: "plain_text", text: "🌐 Website Deployment Succeeded", emoji: true } },
              { type: "section", fields: [
                { type: "mrkdwn", text: ("*Project:*\n`" + $proj + "`") },
                { type: "mrkdwn", text: ("*Environment:*\n`" + $env + "`") },
                { type: "mrkdwn", text: ("*Branch / Commit:*\n" + $ref) },
                { type: "mrkdwn", text: "*CDN Cache:*\nFirebase Hosting Updated (`/*`)" },
                { type: "mrkdwn", text: ("*Triggered By:*\n" + $actor) },
                { type: "mrkdwn", text: ("*Build Time:*\n" + $dur) }
              ]},
              { type: "actions", elements: [
                { type: "button", style: "primary", text: { type: "plain_text", text: "Open Live Site" }, url: $live },
                { type: "button", text: { type: "plain_text", text: "Build Logs" }, url: $pipeline }
              ]}
            ]
          }]
        }'
      ;;

    web:failed)
      local proj="${SERVICE_NAME:-water-smart-bill-web}"
      local stage="${FAILED_STAGE:-vite build / Firebase Deploy}"
      jq -n \
        --arg text "[FAILED] Website: ${proj} deployment failed on ${ENV_NAME}" \
        --arg proj "$proj" \
        --arg env "$ENV_NAME" \
        --arg stage "$stage" \
        --arg ref "\`${BRANCH_NAME}\` (\`${SHORT_SHA}\`)" \
        --arg actor "@${ACTOR}" \
        --arg dur "$DUR" \
        --arg err "$ERR_SNIPPET" \
        --arg pipeline "$PIPELINE_URL" \
        '{
          text: $text,
          attachments: [{
            color: "#E01E5A",
            blocks: [
              { type: "header", text: { type: "plain_text", text: "❌ Website Deployment Failed", emoji: true } },
              { type: "section", fields: [
                { type: "mrkdwn", text: ("*Project:*\n`" + $proj + "`") },
                { type: "mrkdwn", text: ("*Environment:*\n`" + $env + "`") },
                { type: "mrkdwn", text: ("*Failed Step:*\n`" + $stage + "`") },
                { type: "mrkdwn", text: ("*Branch / Commit:*\n" + $ref) },
                { type: "mrkdwn", text: ("*Triggered By:*\n" + $actor) },
                { type: "mrkdwn", text: ("*Duration:*\n" + $dur) }
              ]},
              { type: "section", text: { type: "mrkdwn", text: ("*Error Log:*\n```" + $err + "```") } },
              { type: "actions", elements: [
                { type: "button", style: "danger", text: { type: "plain_text", text: "View Build Logs" }, url: $pipeline }
              ]}
            ]
          }]
        }'
      ;;

    mobile:success)
      local app="${SERVICE_NAME:-Water Smart Bill}"
      local plat="${PLATFORM:-Android}"
      local ver="${APP_VERSION:-v1.1.0}"
      local bld="${BUILD_NUMBER:-1}"
      local track="${RELEASE_TRACK:-Firebase App Distribution (qa)}"
      local live="${LIVE_URL:-https://console.firebase.google.com/project/water-smart-bill/appdistribution}"
      jq -n \
        --arg text "[SUCCESS] Mobile App: ${app} ${ver} (${bld}) uploaded to ${track}" \
        --arg app "$app" \
        --arg plat "$plat" \
        --arg ver_bld "${ver} (${bld})" \
        --arg track "$track" \
        --arg actor "@${ACTOR}" \
        --arg dur "$DUR" \
        --arg notes "*Release Notes:* ${MSG_CLEAN}" \
        --arg live "$live" \
        --arg pipeline "$PIPELINE_URL" \
        '{
          text: $text,
          attachments: [{
            color: "#2EB67D",
            blocks: [
              { type: "header", text: { type: "plain_text", text: "📱 Mobile App Release Succeeded", emoji: true } },
              { type: "section", fields: [
                { type: "mrkdwn", text: ("*App Name:*\n`" + $app + "`") },
                { type: "mrkdwn", text: ("*Platform:*\n`" + $plat + "`") },
                { type: "mrkdwn", text: ("*Version (Build):*\n`" + $ver_bld + "`") },
                { type: "mrkdwn", text: ("*Release Track:*\n`" + $track + "`") },
                { type: "mrkdwn", text: ("*Triggered By:*\n" + $actor) },
                { type: "mrkdwn", text: ("*Duration:*\n" + $dur) }
              ]},
              { type: "context", elements: [{ type: "mrkdwn", text: $notes }] },
              { type: "actions", elements: [
                { type: "button", style: "primary", text: { type: "plain_text", text: "Firebase App Distribution" }, url: $live },
                { type: "button", text: { type: "plain_text", text: "View Pipeline" }, url: $pipeline }
              ]}
            ]
          }]
        }'
      ;;

    mobile:failed)
      local app="${SERVICE_NAME:-Water Smart Bill}"
      local plat="${PLATFORM:-Android}"
      local ver="${APP_VERSION:-v1.1.0}"
      local bld="${BUILD_NUMBER:-1}"
      local stage="${FAILED_STAGE:-Flutter Build / Firebase App Distribution Upload}"
      local track="${RELEASE_TRACK:-Firebase App Distribution (qa)}"
      jq -n \
        --arg text "[FAILED] Mobile App: ${app} ${plat} ${ver} (${bld}) build/upload failed" \
        --arg app "$app" \
        --arg plat "$plat" \
        --arg ver_bld "${ver} (${bld})" \
        --arg stage "$stage" \
        --arg track "$track" \
        --arg actor "@${ACTOR}" \
        --arg err "$ERR_SNIPPET" \
        --arg pipeline "$PIPELINE_URL" \
        '{
          text: $text,
          attachments: [{
            color: "#E01E5A",
            blocks: [
              { type: "header", text: { type: "plain_text", text: "🚨 Mobile App Release Failed", emoji: true } },
              { type: "section", fields: [
                { type: "mrkdwn", text: ("*App Name:*\n`" + $app + "`") },
                { type: "mrkdwn", text: ("*Platform:*\n`" + $plat + "`") },
                { type: "mrkdwn", text: ("*Version (Build):*\n`" + $ver_bld + "`") },
                { type: "mrkdwn", text: ("*Failed Stage:*\n`" + $stage + "`") },
                { type: "mrkdwn", text: ("*Target Track:*\n`" + $track + "`") },
                { type: "mrkdwn", text: ("*Triggered By:*\n" + $actor) }
              ]},
              { type: "section", text: { type: "mrkdwn", text: ("*Error Details:*\n```" + $err + "```") } },
              { type: "actions", elements: [
                { type: "button", style: "danger", text: { type: "plain_text", text: "View Build & Signing Logs" }, url: $pipeline }
              ]}
            ]
          }]
        }'
      ;;
    smoke:success)
      local svc="${SERVICE_NAME:-water-smart-bill-staging}"
      local live="${LIVE_URL:-https://staging.api.wsbill.tech/healthz}"
      local summary_raw="${SMOKE_SUMMARY:-All staging post-deploy smoke checks passed}"
      local summary
      summary="$(format_checks_summary_bullets "$summary_raw")"
      local art_note="${ARTIFACTS_NOTE:-Artifacts attached in GitHub Actions run}"
      local artifact_url="${ARTIFACT_URL:-${PIPELINE_URL}#artifacts}"
      jq -n \
        --arg text "[SUCCESS] Staging Post-Deploy Smoke Test Passed: ${svc} (${ENV_NAME})" \
        --arg svc "$svc" \
        --arg env "$ENV_NAME" \
        --arg summary "$summary" \
        --arg dur "$DUR" \
        --arg actor "@${ACTOR}" \
        --arg art_note "$art_note" \
        --arg commit_ctx "Commit: <${COMMIT_URL}|${SHORT_SHA}> — ${MSG_CLEAN}" \
        --arg pipeline "$PIPELINE_URL" \
        --arg artifact_url "$artifact_url" \
        --arg live "$live" \
        '{
          text: $text,
          attachments: [{
            color: "#2EB67D",
            blocks: [
              { type: "header", text: { type: "plain_text", text: "✅ Staging Post-Deploy Smoke Test Passed", emoji: true } },
              { type: "section", fields: [
                { type: "mrkdwn", text: ("*Service:*\n`" + $svc + "`") },
                { type: "mrkdwn", text: ("*Environment:*\n`" + $env + "`") },
                { type: "mrkdwn", text: ("*Duration:*\n" + $dur) },
                { type: "mrkdwn", text: ("*Triggered By:*\n" + $actor) }
              ]},
              { type: "section", text: { type: "mrkdwn", text: ("*Checks Summary:*\n" + $summary + "\n\n*Evidence:* " + $art_note) } },
              { type: "context", elements: [{ type: "mrkdwn", text: $commit_ctx }] },
              { type: "actions", elements: [
                { type: "button", style: "primary", text: { type: "plain_text", text: "View Evidence Artifacts" }, url: $artifact_url },
                { type: "button", text: { type: "plain_text", text: "View Pipeline" }, url: $pipeline },
                { type: "button", text: { type: "plain_text", text: "Live Endpoint" }, url: $live }
              ]}
            ]
          }]
        }'
      ;;

    smoke:failed)
      local svc="${SERVICE_NAME:-water-smart-bill-staging}"
      local stage="${FAILED_STAGE:-Post-Deploy Smoke / Playwright E2E}"
      local art_note="${ARTIFACTS_NOTE:-Check GitHub Actions artifacts for screenshots/videos}"
      local artifact_url="${ARTIFACT_URL:-${PIPELINE_URL}#artifacts}"
      local summary_bullets=""
      if [[ -n "${SMOKE_SUMMARY:-}" ]]; then
        summary_bullets="$(format_checks_summary_bullets "$SMOKE_SUMMARY")"
      fi
      jq -n \
        --arg text "[FAILED] Staging Post-Deploy Smoke Test Failed: ${svc} (${ENV_NAME})" \
        --arg svc "$svc" \
        --arg env "$ENV_NAME" \
        --arg stage "$stage" \
        --arg dur "$DUR" \
        --arg actor "@${ACTOR}" \
        --arg art_note "$art_note" \
        --arg summary_bullets "$summary_bullets" \
        --arg err "$ERR_SNIPPET" \
        --arg commit_ctx "Commit: <${COMMIT_URL}|${SHORT_SHA}> — ${MSG_CLEAN}" \
        --arg pipeline "$PIPELINE_URL" \
        --arg artifact_url "$artifact_url" \
        '{
          text: $text,
          attachments: [{
            color: "#E01E5A",
            blocks: ([
              { type: "header", text: { type: "plain_text", text: "🚨 Staging Post-Deploy Smoke Test Failed", emoji: true } },
              { type: "section", fields: [
                { type: "mrkdwn", text: ("*Service:*\n`" + $svc + "`") },
                { type: "mrkdwn", text: ("*Environment:*\n`" + $env + "`") },
                { type: "mrkdwn", text: ("*Failed Stage:*\n`" + $stage + "`") },
                { type: "mrkdwn", text: ("*Duration:*\n" + $dur) },
                { type: "mrkdwn", text: ("*Triggered By:*\n" + $actor) },
                { type: "mrkdwn", text: ("*Evidence:*\n" + $art_note) }
              ]}
            ] + (if $summary_bullets != "" then [
              { type: "section", text: { type: "mrkdwn", text: ("*Checks Summary:*\n" + $summary_bullets) } }
            ] else [] end) + [
              { type: "section", text: { type: "mrkdwn", text: ("*Error Details:*\n```" + $err + "```") } },
              { type: "context", elements: [{ type: "mrkdwn", text: $commit_ctx }] },
              { type: "actions", elements: [
                { type: "button", style: "danger", text: { type: "plain_text", text: "View Evidence Artifacts" }, url: $artifact_url },
                { type: "button", text: { type: "plain_text", text: "View Logs" }, url: $pipeline }
              ]}
            ])
          }]
        }'
      ;;
  esac
}

PAYLOAD="$(build_payload)"

if [[ "$DRY_RUN" -eq 1 ]]; then
  printf '%s\n' "$PAYLOAD"
  exit 0
fi

post_webhook() {
  local url="$1"
  local label="$2"
  local http_code
  http_code=$(curl -sS -o /dev/null -w "%{http_code}" \
    -X POST -H 'Content-type: application/json' \
    --data "$PAYLOAD" \
    "$url")
  if [[ "$http_code" -ge 200 && "$http_code" -lt 300 ]]; then
    echo "[OK] Slack notification sent (${TYPE}/${STATUS} -> ${label})"
  else
    echo "[WARN] Slack webhook (${label}) returned HTTP ${http_code}" >&2
  fi
}

if [[ -z "${SLACK_WEBHOOK_URL:-}" ]]; then
  echo "[INFO] SLACK_WEBHOOK_URL is not configured — skipping Slack notification."
  exit 0
fi

post_webhook "$SLACK_WEBHOOK_URL" "primary"

if [[ "$STATUS" == "failed" && -n "${SLACK_ALERT_WEBHOOK_URL:-}" ]]; then
  post_webhook "$SLACK_ALERT_WEBHOOK_URL" "prod-alerts"
fi
