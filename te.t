# Build Prompt: "bobo-style" Platform-Engineering Assistant on the GitHub Copilot SDK (Enterprise rollout)

Claude Code is the BUILDER. The product's runtime is the GitHub Copilot SDK (spawns a bundled Copilot CLI), so it fits an enterprise already on GitHub Copilot Business/Enterprise.

Paste PART 0 + PART 1 into Claude Code first, then feed PART 2 phases one at a time. Building in phases gives far better results than one giant prompt.

---

## PART 0 — How to use

1. Create an empty repo, e.g. `platform-assistant/`, and open Claude Code in it.
2. Paste PART 1 (master brief) as the first message. Tell Claude: "Read this, write `CLAUDE.md` and `docs/SYSTEM_BLUEPRINT.md` from it, then wait."
3. Paste Phase 1, review, commit, then Phase 2, and so on.
4. After each phase: "Run tests, run ruff/black, show me the diff summary."
5. Before building, verify the GitHub Copilot SDK API against its current docs/README (pin the version, e.g. `github-copilot-sdk==1.0.28`, and check the exact names for `create_session`, `define_tool`, hooks, permission handler, MCP config, `SessionFsProvider`). Treat names below as a guide, not gospel.
6. Confirm enterprise prerequisites first (see PART 4): Copilot licences/premium-request quota, allowed models policy, GHE host, OAuth app approval, network egress for the CLI.

---

## PART 1 — Master brief (paste this first)

You are a senior platform engineer + staff software architect. We are building **"bobo-style"**: an internal **platform-engineering assistant** for a shared multi-tenant **GKE** cluster team. It is a web chat (FastAPI + WebSocket backend, React frontend) wrapped around the **GitHub Copilot SDK** (Python, spawning a bundled Copilot CLI). The agent is given **read-only** Kubernetes / GCP / Harness / Terraform Cloud / Jira / Confluence tools, MCP servers, skills and instructions. It also doubles as a **VS Code / Copilot CLI agent workspace** (`.github/agents`, `.github/instructions`, `.github/skills`, `.github/hooks`) and a **runbook skill library**.

### Hard rules
- **Read-only by default.** Write actions (Jira create/update, GitHub PR) are excluded from the default agent, given only to dedicated custom agents, and always need explicit owner approval with a preview.
- **Fail-closed** permission decisions. Deny by policy first, then ask the human.
- **Policy as data**: one `policy.json` + JSON-Schema drives both the in-process hooks and the shell hooks for Claude Code.
- **Secrets never logged.** Redact tokens/JWTs/keys in prompts, tool args and audit logs.
- **Two runtime modes:** `local` (single operator, no login, file state) and `hosted` (multi-user, GitHub OAuth + PKCE, Postgres state, per-user encrypted credentials, leader election, session leases).
- Do **not** reproduce any employer-proprietary content, internal registries, private packages or real hostnames. Use generic placeholders (`example.com`, `my-org`). Where the original needed a private UI kit, use plain React + Vite + a public component library.
- Mark every doc claim as CONFIRMED / INFERRED / UNKNOWN. Never invent facts.

### Tech stack
- **Backend:** Python 3.12+, FastAPI, uvicorn[standard], pydantic v2, websockets, psycopg[binary] + psycopg_pool, httpx, cryptography (Fernet), google-auth, prometheus-client, pdfplumber, openpyxl, chromadb, PyYAML, python-dotenv, pytest (+ pytest-asyncio), ruff, black.
- **Agent runtime:** `github-copilot-sdk` (Python, pinned), which spawns the bundled **Copilot CLI** as a subprocess. Use one client singleton + `client.create_session(...)` kwargs built in `session_kwargs()`: system prompt, tools (`ALL_TOOLS` from `@define_tool`), hooks, MCP servers, skill dirs, custom agents, permission handler (`PermissionDecisionApproveOnce | Reject | UserNotAvailable`), model + reasoning effort, `SessionFsProvider` for Postgres-backed session state, large-output config. Stream SDK events and translate them to WebSocket frames. Support model switching, auto model, compaction ("infinite sessions" with background threshold 0.8 / exhaustion 0.95), tool-search, and BYOK providers (openai/azure/anthropic) via a rewriting proxy. Wrap SDK differences in `sdk_compat.py` shims so SDK upgrades touch one file.
- **Frontend:** React 19 + TypeScript + Vite + styled-components, `@xyflow/react` (graphs), `marked` + `dompurify` + `highlight.js`, Jest + RTL + msw, Playwright for E2E.
- **Infra:** Docker (base / app / local / frontend), Helm charts (`bobo-webchat`, `bobo-frontend`), Istio (VirtualService, DestinationRule, PeerAuthentication, AuthorizationPolicy, Sidecar), NetworkPolicy, HPA, PDB, PVC, Secret Manager CSI `SecretProviderClass`, optional Cloud SQL proxy sidecar, nginx-unprivileged serving the SPA with `auth_request`.
- **CI/CD:** GitHub Actions (tests, frontend tests, linter, Checkov, semantic PR title, hooks smoke tests), Harness pipelines for image build, pre-commit (gitleaks, editorconfig-checker, check-jsonschema), Dependabot.
- **Observability:** JSON logging, Prometheus metrics on a separate port, Dynatrace/GMP dashboard YAML, audit logger.

### Repository layout (target)
```
.
├─ .github/
│  ├─ agents/gke-assistant.md            # the "bobo" agent definition
│  ├─ instructions/*.instructions.md     # policy instruction files (9)
│  ├─ skills/                            # runbook skills (SKILL.md + references/)
│  ├─ hooks/{hooks.json,data/policy.json,data/policy.schema.json,scripts/*}
│  └─ workflows/*.yml
├─ .claude/{agents,skills,settings.json} # Claude Code equivalents/mirrors
├─ .harness/{pipelines,input-sets}
├─ deploy/{Dockerfile*,frontend/*.conf,helm/*,sql/*,dynatrace/*}
├─ docs/
├─ scripts/{atlassian-cli,webchat-tools-cli,dev-postgres,mock-github-oauth,hosted-spike,*.sh}
├─ vendor/                               # vendored third-party skills at a pinned commit
└─ webchat/
   ├─ main.py  runtime_mode.py  preflight_service.py  session_config.py
   ├─ session_pool.py  turn_runner.py  ws_routes.py  api_routes.py  api_models.py
   ├─ auth*.py  github_oauth.py  google_identity.py  token_keyring.py
   ├─ integration_credentials.py  connections_routes.py  admin_*.py
   ├─ hosted_*.py  session_{ownership,leases,fs_store}.py  sidecar_store.py  message_rate.py
   ├─ chat_history.py  native_history.py  context_notes*.py  config_{loader,store}.py
   ├─ user_prefs.py  feedback_*.py  investigation_*.py  namespace_investigate.py
   ├─ clusters.py  attachments.py  permissions.py  hooks.py  metrics.py  log_format.py
   ├─ watch_{service,runtime,store,reports,summary}.py  hosted_watches.py
   ├─ byok.py byok_proxy.py  db.py  quota_service.py  branding.py  tool_labels.py
   ├─ config/{webchat.json,custom-agents.json,mcp-servers.json,slash-commands.json,
   │          quick-actions.json,playbooks.json,watches.json,terminal-shortcuts.json,
   │          system-prompt.md,k8s-diag-*.md,schemas/*.schema.json,hosted/*}
   ├─ tools/{_guards.py,plugin_loader.py,confluence.py,jira.py,github.py}
   ├─ plugins/*.py                       # ~36 read-only tool modules + _helpers
   ├─ tests/                             # ~1 test file per module
   └─ frontend/webchat/                  # React app
```

### Architecture (layers)
1. **Presentation:** React SPA, served by FastAPI (local) or nginx (hosted, `WEBCHAT_SERVE_FRONTEND=0`).
2. **Edge/API:** FastAPI routers + middleware (GZip → security headers → CSRF/origin check → AuthMiddleware) + one WebSocket endpoint `/ws/chat`.
3. **Agent runtime:** `session_pool` + `session_config` + `turn_runner` around the Copilot SDK client (CLI subprocess), hooks, permission broker.
4. **Tools:** in-process plugin tools + MCP servers (stdio/http) + skills/instructions.
5. **Persistence:** Postgres (hosted) or files (local); SDK session state in a state dir or Postgres virtual FS.
6. **Infra:** Docker, Helm, Istio, nginx, Cloud SQL proxy, Secret Manager CSI.

### Key behaviours to implement
- **Streaming chat** with per-user sessions, attachments (PDF/Excel), model switching, reasoning/subagent/tool-event rendering, permission prompts, context compaction, quotas/credits.
- **Frame protocol** (server→client): `session_start, delta, reasoning, tool_start, tool_end, skill_invoked, subagent_*, context_update, compaction_start/complete, compact_result, model_switched, usage, quota, message_end, session_expired, permission_request, error`. (client→server): `session_init, message, permission_response, model_switch, select_cluster, refresh_context, compact, cancel/steer`. Close codes: 4404 not owner, 4409 busy on another pod, 4429 session cap, 1013 DB down.
- **Plugin tool pattern:** `@define_tool("webchat_x", metadata={"label": ...})` + Pydantic params, read-only, optional `HEAVY=True`. Loader auto-discovers `plugins/*.py` (ignore `_*`), slims JSON-schema noise, wraps handlers with `run_plugin_call` (global semaphore, timeout 120 s (10–600), queue timeout, heavy-tool admission: concurrency 2, per-user 1, memory ratio), converts failures to `ToolResult(result_type="failure")`, instruments with Prometheus.
- **Guardrail policy engine:** `policy.json` keys: `webchat_auto_approve_kinds` (read, custom-tool, hook, mcp, url, memory; never shell), `terminal_tool_gate`, `webchat_write_tool_gate`, `mcp_servers`, `command_rules` (demo-deny, privilege-escalation, destructive-filesystem, system-destructive, download-execute, excel-via-bash, k8s-mutating, k8s-readonly, dtctl-*, atlassian-write, jira-cli-write, atlassian-readonly), `safe_shell_verbs`. Hooks: `on_session_start, on_pre_tool_use, on_post_tool_use, on_post_tool_use_failure, on_subagent_start/stop`. Redact GitHub tokens, Bearer, `--password/--token`, AWS keys, GCP SA JSON, JWTs, Slack tokens.
- **Watches:** scheduled re-runs of read-only tools with on-change LLM summarisation; leader-elected in hosted mode via Postgres advisory locks; delivery loop → WebSocket toast.
- **Namespace Explorer + AI Investigate:** streamed one-shot report saved per user.
- **Quick actions, slash commands, playbooks** (incident-triage, change-assurance), terminal shortcuts, bookmarks, context notes, answer feedback, admin pages.
- **Atlassian CLI + cache + ChromaDB vector search** for Confluence/Jira, reused by tools.
- **BYOK**: optional rewriting proxy to a configurable upstream LLM.

### Postgres schema (13 additive migrations, one transaction under advisory lock)
1 `auth_sessions, sessions, session_usage, session_tool_runs, session_leases, context_note_contexts, context_notes, user_config_items, user_message_rate` · 2–3 `user_credentials, token_keys` (+`rejected_at`) · 4 `user_watches, watch_runs, watch_events` · 5 `user_prefs, user_bookmarks` · 6 `session_fs_files, session_fs_chunks` (+`release_requested_at`) · 7 `users` · 8 `user_watches.params` · 9 `user_watches.settings, watch_runs.summary` · 10 `answer_feedback` · 11 `session_tool_runs.duration_ms` · 12 `namespace_investigations` · 13 `user_usage` (backfill from session_usage). No down-migrations.

### REST surface
Auth (`/healthz, /api/auth/check (204/401/403), /api/me, /auth/login|callback|logout|logged-out`), Core (`/api/health, models, quota, config, slash-commands, clusters, tools, tools/exec, namespace-explorer/investigate, system-prompt (admin), agent-content/{name}, debug/*`), CRUD (quick-actions, playbooks, terminal-shortcuts, watches + report/clear/settings/toggle/stop), Sessions, Context notes/ids, Connections (`/api/me/connections/{provider}/verify|start|callback`), Prefs, Bookmarks, Feedback, Explorer, Admin (`/api/admin/overview|users|users/{id}/sign-out|feedback/*`), BYOK proxy, SPA fallback. Status behaviours: read-only builtins 403, duplicate 409, bad settings 400, too many watches 409, DB down 503, foreign session 404.

### Error-handling & ops
`ConfigError` aborts startup; tools return failure ToolResults; fail-closed permissions; lease TTL 90 s for dead pods; idle sweeper 60 s; cleanup 300 s; orphan dirs after 3600 s; WS reconnect except on 4429; Helm `preStopSleepSeconds` + `terminationGracePeriodSeconds`; JSON logs, Prometheus metrics.

### Definition of done for the whole project
`make check` (ruff + black + pytest + hosted DB tests) green; frontend `typecheck + jest + build` green; Playwright smoke green; both Helm charts `helm lint` + `helm template` clean; Checkov clean; hooks smoke test passes; docs complete.

---

## PART 2 — Phased prompts

### Phase 1 — Skeleton, config, docs
"Create the repo skeleton from the layout above. Add `.gitignore, .editorconfig, CODEOWNERS, .pre-commit-config.yaml, Makefile` (targets: help, install-python-requirements, run-server, restart-server, python-test, python-test-hosted, dev-db-start/stop, python-ruff, python-black[-fix], frontend-lint/format/typecheck/test/build, check, check-all, build, lint). Implement `runtime_mode.py` (Settings dataclass, `load_settings`, `is_hosted`, origin check, env validation incl. WEBCHAT_AUTH_MODE, GitHub OAuth vars, DATABASE_URL, TOKEN_ENC_KEY or KMS_KEY), `config_loader.py`, JSON config files with JSON-Schemas, and `tests/test_config_contracts.py`. Write `CLAUDE.md` and `docs/SYSTEM_BLUEPRINT.md` skeleton with the evidence legend."

### Phase 2 — Agent runtime on the GitHub Copilot SDK
"Implement `session_config.py`, `session_pool.py`, `turn_runner.py`, `permissions.py`, `hooks.py`, `sdk_compat.py`, `hosted_copilot.py` and `policy.json` + schema.
- `session_pool`: Copilot client singleton, frontend-id → SDK-session pool, `_SESSION_TTL`, idle timeout, max saved chats, CLI recycle by memory (`cli_recycle_mb`) with min-age and retire grace, client health-check TTL 30 s, handoff poll/wait, prompt size ≤100 KB, ≥0.5 s message spacing, model context tiers and token prices.
- `session_config.session_kwargs()` returns kwargs for `client.create_session`: system prompt with `{diag_rules}` / `{confluence_source_mapping}` placeholders, tools, hooks, MCP servers toggled by `*_MCP_ENABLED`, skills, custom agents, permission handler.
- `hosted_copilot.py`: `CopilotIdentity` per user (their own GitHub token, so Copilot usage and policy apply per user), `list_models_for(user)`, `install_credentials`, hosted MCP servers, `apply_hosted_session_policy`.
- `turn_runner`: `TurnAccumulator` + `translate_event(event, acc) -> (frames, done)` mapping SDK messages/stream events to the frame types above.
- `PermissionBroker`: auto-approve kinds from policy, never shell, fail-closed, hosted writes always ask the owner with a preview.
Write unit tests with a fake SDK client."

### Phase 3 — Tools & plugins
"Implement `tools/_guards.py`, `plugin_loader.py`, `jira.py`, `confluence.py`, `github.py` (propose-PR as **draft** using the user's credential) and these read-only plugin modules: kubectl_readonly, gcloud_readonly, gcloud_cli (validator), harness_readonly, tfc_readonly, monitoring (PromQL via GMP), cost_attribution, drift_detector, netpol_visualiser, psa_gatekeeper_audit, namespace_overview, cert_expiry_scanner, cluster_snapshot, audit_log_search, hpa_autoscaling, ip_headroom, istio_egress_check, istio_routing_health, log_search, node_pressure, gcp_network_path, quota_headroom, rbac_analyser, service_graph, storage_health, upgrade_readiness, file_reader_pdf, spreadsheet reader, watch_authoring. Include helper modules (`_kube_context`, `_gmp_client`, `_gcp_context`, `_annotations`, `_cancel`, `_chart`, `_containers`, `_kube_paging`). Every tool: Pydantic params, read-only, label metadata, tests with mocked clients."

### Phase 4 — Backend API, auth, state
"Implement FastAPI `main.py` (lifespan via `preflight_service`, middleware order, routers), `auth*.py`, `github_oauth.py` (auth-code + PKCE, `safe_next`), `auth_store.py` (Fernet + Postgres/in-memory stores), `token_keyring.py` (Cloud KMS envelope encryption), `google_identity.py`, `integration_credentials.py` (per-user provider creds via contextvars), `db.py` (pool, migrate under advisory lock, AdvisoryLock), all 13 migrations, `api_routes.py`, `api_models.py`, `ws_routes.py`, stores (config, context notes, watch, ownership, leases, fs_store, sidecar), `message_rate.py`, `quota_service.py`, `metrics.py`, `log_format.py`. Include a mock GitHub OAuth server in `scripts/` and `run_hosted_e2e.sh`."

### Phase 5 — Watches, investigate, Atlassian CLI
"Implement `watch_*`, `hosted_watches.py` (leader election + delivery loop), `namespace_investigate.py`, `investigation_*`, and `scripts/atlassian-cli` (argparse CLI, markdown cache with TTL, ChromaDB vector search, retries). Add `scripts/webchat-tools-cli` (list/describe/invoke)."

### Phase 6 — Frontend
"Scaffold React 19 + TS + Vite. Build: `services/api.ts` + auth/admin/connections/feedback/drafts services; hooks (`useWebSocket` with reconnect rules, `useSessions`, `useBookmarks`, `useAnswerFeedback`, `usePlaybookRunner`, `useDraftIds` …); components: ChatPage/ChatView/ChatInput/MarkdownRenderer/ToolPills/ToolRunCard/PermissionModal/ModelSelector/SessionList/ClusterPicker/FeedbackPanel/ConnectionsModal/AdminModal/ServiceGraphBlock/ChartBlock/ArtifactDiff/AttachmentBar/FileDropZone/QuotaDisplay/ContextUsageBar/WatchNotifications/SetupChecklist; panels (QuickActions, Playbooks, Watches, Tools, TerminalShortcuts, PinnedContext, Add/Edit/Create modals, SchemaForm); namespace-explorer (Overview/Resources/Checks/Graph tabs, InvestigatePanel, LogViewer, DetailDrawer). Sanitise all markdown with DOMPurify. Add Jest + msw tests and Playwright specs (chat, modals, rail, renderers, smoke)."

### Phase 7 — Skills, instructions, agent files
"Write `.github/agents/gke-assistant.md`, 9 instruction files (acm-source-mapping, cli-tooling, commit-pr-standards, confluence-retrieval, dynatrace, google-skills, istio-debugging, jira, k8s-troubleshooting, multitenancy), and ~16 runbook skills (`SKILL.md` + `references/`): dt-* (dashboards, notebooks, dql, migration, obs-*), dtctl, gke-* (acm-source-mapping, cert-manager-health-check, confluence-runbook-retrieval, dt-queries, egress-connectivity-debug, istio-routing-debug, jira, namespace-vending-guidance, node-risk-diagnosis, runtime-triage, webchat-tools-cli). Mirror to `.claude/skills` and `.claude/agents`. Add shell hooks (`log-prompt`, `pre-tool-policy` in `.sh` and `.ps1`) driven by `policy.json`, plus `scripts/test-hooks.sh`."

### Phase 8 — Containers, Helm, CI/CD
"Write Dockerfiles (base: multi-stage MCP tools + gcloud-sdk + python slim, non-root uid; app; local self-contained; frontend: nginx-unprivileged with CSP nonce injection and `auth_request`). Helm charts `bobo-webchat` (deployment, service, HPA, PDB, PVC, NetworkPolicy, Istio VS/DR/PeerAuth/AuthzPolicy/Sidecar, SecretProviderClass, 5 ConfigMaps, optional Cloud SQL proxy) and `bobo-frontend`. GitHub workflows + Harness pipelines (build_and_push with runtime inputs) + Dependabot + Checkov config. Dynatrace dashboard YAML."

### Phase 9 — Hardening & review
"Act as a security reviewer: threat-model the app (OAuth, CSRF/WS origin, session ownership, token storage, prompt injection from tool output, SSRF in BYOK proxy, tenant isolation). Fix findings, add tests, finish `SYSTEM_BLUEPRINT.md` (sections 1–12 + appendices), and produce a reconstruction checklist."

---

## PART 3 — Prompt tips for Claude Code
- Start each phase with: "Plan first, list files you'll create, then implement. Ask me only if blocked."
- Keep `CLAUDE.md` updated with decisions, so context survives `/clear`.
- Use plan mode for Phases 2 and 4, and subagents for tests and review.
- Never paste real tokens, hostnames or internal registry URLs.

---

## PART 4 — Enterprise rollout checklist (add to the prompts above)

Tell Claude Code: "Add these as requirements, with tests/docs, and list anything I must arrange outside the repo."

### Licensing & policy
- Copilot Business/Enterprise seats for every user; confirm Copilot CLI/SDK usage is allowed by org policy.
- Premium-request quota: show per-user quota/credits in UI (`quota_service`, `get_premium_quota`), per-turn cost counters, org-level budgets.
- Model allow-list: only expose models the org policy permits (`list_models_for`).
- BYOK optional and off by default; if on, route via the rewriting proxy with header stripping and egress allow-list.

### Identity & access
- GitHub OAuth app (or GitHub App) registered for the enterprise host; support **GHE hosts** (`GITHUB_OAUTH_EXTRA_HOSTS`, per-host client secrets), PKCE, `WEBCHAT_ALLOWED_ORGS` allow-list, `WEBCHAT_ADMIN_LOGINS`.
- Per-user credentials for Jira/Confluence, Harness, TFC, Google; encrypted with Cloud KMS envelope keys, idle expiry (90 days), rejected-credential handling.
- Per-user Google OAuth so GKE tools run with the caller's own IAM (no shared super-service-account). Enforce least privilege and read-only roles.
- Session ownership + leases so one chat is only active on one pod (4404/4409/4429 codes).

### Security & compliance
- Policy-as-data guardrails, fail-closed, secret redaction, full audit log to a central sink (`webchat.audit` logger → your SIEM).
- Threat model (prompt injection via tool output, SSRF, CSRF/WS origin, tenant isolation). Pen-test before wider rollout.
- Corporate proxy + root CA bundles in images (`REQUESTS_CA_BUNDLE`, `SSL_CERT_FILE`, build-arg proxies); internal base image registry; pinned and scanned dependencies (Wiz/Nexus IQ, Dependabot, Checkov, gitleaks).
- Data handling: retention policy for chat history, tool output and attachments; DPIA/records of processing if applicable; no secrets in prompts.

### Reliability & operations
- 3 replicas, HPA, PDB, topology spread, priority class, graceful shutdown (preStop sleep + termination grace), readiness/liveness on `/healthz`.
- Cloud SQL (private IP, proxy sidecar), backups, migrations additive only, advisory-lock leader election for watches.
- Metrics on separate port → Dynatrace/GMP dashboard + alerts (error rate, tool timeouts, quota exhaustion, CLI recycle, DB down).
- Runbook + on-call doc; SLOs; load test with concurrent sessions and heavy tools.

### Rollout plan
1. **Local pilot** (single operator, `local` mode) with the platform team.
2. **Hosted nonprod** on the nonprod cluster, 10–20 friendly users, feedback panel on.
3. **Preprod/prod** via Config Sync or Helm through Harness; feature flags for MCP servers and write agents.
4. **Wider rollout** by org/team allow-list, with quotas and an admin dashboard.
5. **Governance:** CODEOWNERS, change process, SDK-version upgrade playbook (pin, test via `sdk_compat`, canary).
