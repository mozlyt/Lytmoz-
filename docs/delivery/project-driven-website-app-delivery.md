# Project-driven Website and App Delivery

Status: implementation contract and first HQ handoff. This document does not claim that GitHub repository creation, Cloudflare Pages deployment, or Supabase project provisioning is already implemented. The current implementation does not create repositories, write source files, create Pages projects, deploy builds or provision Supabase backends.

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


## Builder entry and client-approved execution gate

Website Builder remains one HQ application and one dashboard entry. It is not split into a new App Builder application. The entry presents a dropdown for the kind of work to start, including:
- Build a new website for a project.
- Build a new application for a project.
- Other build types only when their workflow and permissions are defined.

The Builder entry is shown on the dashboard of authorised IT personnel/programmers. A project-driven launch preselects the assigned project and resolves its client from the project record. The programmer must not have to create a second client identity or re-enter trusted project identity.

### Per-client foundation and connected accounts

Each new client build receives an independently scoped, scalable technical foundation. At minimum, the build record links to that client's own:
- GitHub account/organisation and project repository.
- Cloudflare account and Pages project.
- Supabase account/project when backend services are required.

The setup experience should let the authorised operator add/connect these three providers in one guided sequence. A single Google identity may be used as the sign-in identity where each provider supports Google sign-in, but GitHub, Cloudflare and Supabase remain separate provider authorisations with separate account IDs, scopes, permissions and connection checks. Do not assume one Google login automatically creates or grants access to all three provider accounts. Never reuse another client's repository, Pages project, backend or secrets. Support later scaling by allowing the client foundation to add resources/environments without changing the client's identity or mixing tenants.

### Consultation, artifact, client review, then execution

The normal build lifecycle has two distinct phases:

**Phase A — consultation and proposal (before infrastructure execution)**
1. The programmer opens the project and chooses the build type from the Builder dropdown.
2. Programmer and AI consult against the project brief, client requirements, constraints, brand materials and follow-up answers.
3. AI turns that consultation into a complete, versioned build artifact: clear scope, sitemap/screens, features, data model and integrations where relevant, design direction, technical architecture, assumptions, exclusions, acceptance criteria and an interactive prototype/preview.
4. The programmer reviews and corrects the artifact. It is sent to the client for review.
5. The client can accept or request changes. Revisions create new versions; the approval must identify the exact artifact version.

**Phase B — execution (only after client confirmation)**
1. A recorded client acceptance unlocks execution for that approved artifact version.
2. The system provisions or links the client's isolated GitHub, Cloudflare and (when required) Supabase resources, or verifies that the guided setup is complete.
3. AI generates the actual project source files and related tests/configuration in the client's repository, on a feature branch or pull request.
4. Run the appropriate checks and deploy a preview to the client's Cloudflare Pages project. Provision backend changes in staging first.
5. Programmer/internal review checks the exact commit and preview. Production release remains a separate authorised action.
6. Record client approval, artifact version, repository/commit, provider resource IDs, preview/deployment IDs, backend migration version, release actor and rollback target in the project audit history.

Client confirmation of the proposal is not itself production deployment approval. If the approved artifact changes materially during execution, create a new version and obtain renewed client approval before proceeding with the changed scope. AI consultation/prototype generation must not silently create live infrastructure, modify an existing client site, deploy production code or run destructive migrations.

## Separate public Website registration from eCommerce registration

These are distinct HQ business-connection jobs and must not be collapsed into the Website Builder:

- **Website registration (public/service website):** registers a company's already-built public corporate/service website. Example: the public MOZLYT website at `mozlyt.com`. Its purpose is company identity, public pages, services, contact details and other non-commerce public information. Registration verifies ownership and records the public website; it does not mean the site is being rebuilt.
- **eCommerce registration (commerce/shop source):** independently registers the company's commerce website or shop as a product/service catalogue source. Example: the MOZLYT shop/catalogue at `mozlyt.com` if that same domain also hosts commerce. This connection is owned by App 23 and is used for product/service catalogue discovery and sync.
- **Website Builder (App 22 creation workflow):** creates a new website for a client from an assigned project, or manages a separately authorised build. It is not the generic registration form for every existing website.
- A single company may have both a public Website registration and an eCommerce registration for the same domain. They are separate connection records with separate permissions, verification/sync status, source purpose and audit history. A domain appearing in one area must not automatically create or imply a record in the other.
- App 23 must not require a public Website registration in order to register a shop. Conversely, registering a public Website must not automatically import its catalogue into eCommerce. An explicit authorised link may be offered when the same verified domain is used, but the two records remain distinct.
- App 22's existing-site connection flow currently serves as the public Website registration foundation. App 23 currently discovers Shopify/WooCommerce shops by selecting a verified App 22 website record (`site_platform_id`). That is the existing coupling to remove: App 23 needs its own shop/domain registration and verification/sync lifecycle, while retaining connected-business catalogue sources and manual listings.
- Preserve the public website and commerce source as separate business assets even when their hostname is identical. Never treat the public corporate pages as a product catalogue merely because the domain has a shop plugin.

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
- The HQ catalogue currently has App 22 Website Builder and App 23 eCommerce; it does not yet expose a separately named Website Registry app. The public Website registration responsibility must remain distinct from the builder workflow in the app architecture, and its catalogue placement should be resolved without reusing the eCommerce registration record.
- App 23's current shop-source model depends on an App 22 verified website record through `market_sources.site_platform_id`. This must be replaced with an independently verified commerce-source record so the same company/domain can be registered separately in both areas.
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
