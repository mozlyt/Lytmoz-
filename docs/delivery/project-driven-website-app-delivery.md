# Project-driven Website and App Delivery

Status: implementation contract and first HQ handoff. This document does not claim that GitHub repository creation, Cloudflare Pages deployment, or Supabase project provisioning is already implemented.

## Product intent

A programmer should be able to open an assigned project in HQ and start a website or application build from that project. The project remains the work record; the Website/App Builder is the production workspace. The programmer describes the required outcome in plain language, and the connected AI provider(s) help plan, generate, revise and review the implementation.

The workflow must be usable by a programmer without making them manually coordinate unrelated infrastructure screens.

## Delivery sequence

1. **Project handoff**
   - Project detail exposes a builder entry point.
   - Opening it passes the existing project ID into the builder.
   - The builder resolves the project and its client on the server; it must not trust a client ID supplied by the browser.
   - Builder permission is checked independently by the database. Seeing a project does not grant deployment rights.

2. **Project setup**
   - Select Website or App.
   - Create or attach a dedicated GitHub repository for the project, with a clear owner, repository name, default branch and project link.
   - Connect a Cloudflare Pages project to that repository and confirm the correct account, build command, output directory, branch and domain.
   - Connect the intended Supabase backend. Record the project reference and environment mapping; do not expose service-role keys or provider secrets to the browser.
   - Run connection and permission checks before allowing generation or deployment.

3. **AI-assisted production**
   - Convert the project description and approved requirements into a versioned build brief and acceptance checklist.
   - Use the configured AI provider: OpenAI or Anthropic. A dual-provider mode may let one provider draft and the other review, but must be explicitly configured, cost-limited and auditable. Do not silently call both providers.
   - Generate source files in the project repository, not only a single HTML prototype stored in an AI build row.
   - Keep generated changes in a feature branch or pull request. Never push generated work straight to the production branch.
   - Keep project assets, source code, backend migrations, edge functions, tests and deployment configuration versioned together or linked by an explicit repository manifest.

4. **Checks and preview**
   - Run lint, build, unit, database migration and security checks appropriate to the project type.
   - Deploy a preview to Cloudflare Pages and link it to the project.
   - Provision or update backend resources only in the selected non-production environment first.
   - Show failures, warnings, commit SHA, preview URL, backend target and AI usage/cost in the builder.

5. **Review and release**
   - Programmer submits the preview for internal review.
   - Client approval is recorded against the exact commit/build being approved.
   - Production deployment is a separate, authorised action after checks and approval.
   - Record the final commit, Pages deployment ID/URL, backend migration version and release actor in project history.
   - Rollback must point to a known previous deployment/commit. Never overwrite a connected client-owned website silently.

## Website and App modes

### Website
- Frontend source is held in the project's GitHub repository.
- Cloudflare Pages builds and serves the website.
- Supabase is used only when the approved site requires backend features such as authentication, database, storage or Edge Functions.
- Existing client-owned websites remain read-only connections unless the client explicitly authorises a migration or managed rebuild.

### App
- Uses the same project handoff, repository, AI, review and deployment lifecycle.
- In addition to the frontend, the app may require database schema/migrations, Edge Functions, authentication policies, storage rules and environment configuration.
- Backend migrations must be versioned, reviewed and tested against a disposable or staging database before production.
- The App Builder must not treat a Pages deployment as proof that backend provisioning or app functionality is complete.

## Security and governance rules

- GitHub, Cloudflare, OpenAI/Anthropic and Supabase credentials remain server-side in the existing integration/Vault mechanism.
- Use least-privilege credentials scoped to the intended organisation/account/repository/project.
- Never place secrets in generated source, repository commits, browser payloads, build logs or AI prompts.
- Validate repository, Pages project, Supabase project and domain ownership before linking them.
- A client project must not gain access to another client's repository, Pages project, backend or secrets.
- Separate preview/staging and production targets.
- Production publish, domain changes, destructive migrations and secret rotation require explicit authorised approval.
- Every infrastructure operation must be idempotent, logged and attributable to a user and project.

## Current implementation evidence and gaps

- App 22 already supports a structured website brief, AI prototype generation through the existing `ai-build` Edge Function, checks, client approval and a Lytmoz-hosted prototype URL.
- The AI function can test the configured OpenAI, Anthropic, GitHub, Supabase and Cloudflare connections. Those tests only establish that credentials respond; they do not create repositories, write source files, create Pages projects, deploy builds or provision Supabase backends.
- The current `ai-build` generate/revise path calls one configured AI provider per build and stores the resulting HTML in `ai_builds`. It does not orchestrate two providers.
- The current App 22 database model supports `website` and `marketplace`, not a distinct `app` build kind.
- The current website publish function serves approved HTML through `lytmoz.com/site/?p=...`; it is not a GitHub-to-Cloudflare Pages deployment.
- The project-to-builder handoff is being added in this change. The builder still needs its GitHub/Cloudflare/Supabase project-setup and deployment lifecycle, plus the distinct App mode.

## Acceptance criteria for the complete workflow

- A programmer opens a project and starts the correct Website or App build without re-entering the project/client identity.
- The system verifies access and infrastructure ownership before creating or linking resources.
- A plain-language brief becomes a versioned implementation plan and acceptance checklist.
- AI output is committed to a project-specific GitHub branch; no production-branch push occurs automatically.
- Cloudflare Pages preview URL is attached to the project and represents the exact commit.
- Required backend migrations/functions are deployed to staging and tested before production.
- Client approval is tied to the exact build/commit.
- Production release is a separate authorised step with a complete audit trail and rollback target.
- The same workflow is covered by automated source, database, edge-function and browser tests for both Website and App modes.
