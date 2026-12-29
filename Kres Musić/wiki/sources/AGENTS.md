---
type: source
title: "Source: AGENTS.md"
created: 2026-12-24
updated: 2026-12-24
sources: ["AGENTS.md"]
tags: []
related: []
---

# Source: AGENTS.md

## Key Entities
- `KresMusic`, Entity (Organization/Project), The primary music project being developed and migrated to GitHub, Page-worthy: yes (central project subject).
- `PhxpL/KresMusic`, Entity (Tool/Repository), The public GitHub repository for code and project collaboration, Page-worthy: yes (core infrastructure).
- `PhxpL/KresMusic-private`, Entity (Tool/Repository), The private GitHub repository for non-code extra files, Page-worthy: yes (core infrastructure).

## Key Concepts
- `repository migration`, Concept, The process of moving code and assets from local storage to remote GitHub repositories due to storage constraints, Exists in wiki: no.
- `branch workflow`, Concept, Development practice utilizing specific branches (`design/audit-2026-12-24`) and CI/CD workflows for builds, Exists in wiki: no.
- `secret management`, Concept, Security practice forbidding the commit of secrets, cookies, or personal account data, Exists in wiki: no.

## Main Arguments & Findings
- The KresMusic project codebase is hosted publicly at `https://github.com/PhxpL/KresMusic`. (Evidence: explicit repository URL provided in source; confidence: high; entity: `KresMusic`).
- Newest development work is located on the branch `design/audit-2026-12-24`, and new branches should be branched from it. (Evidence: explicit workflow instruction; confidence: high; entity: `KresMusic`).
- Non-code extra files must be stored exclusively in the private repository `PhxpL/KresMusic-private` and never copied into the public repository. (Evidence: explicit data separation rule; confidence: high; entity: `PhxpL/KresMusic-private`).
- Mac app builds are handled via GitHub Actions using the workflow at `.github/workflows/mac-app.yml`, yielding the `KresMusic-app` artifact. (Evidence: explicit CI/CD instruction; confidence: high; entity: `KresMusic`).
- Local storage constraints on the owner's Mac necessitate remote building, pushing all work, and avoiding large file/build output downloads. (Evidence: explicit project constraint; confidence: high; entity: `KresMusic`).

## Connections to Existing Wiki
- Connects to general project infrastructure and development methodology.
- Extends the wiki by introducing the foundational repository setup for `KresMusic`.

## Contradictions & Tensions
- None present in the source.

## Recommendations
- Create an entity page for `KresMusic` under `wiki/entities/kresmusic.md`.
- Create a finding page or methodology page regarding project repository structure and security rules (`wiki/findings/kresmusic-repository-workflow.md`).
- Emphasize adherence to security guidelines (no secrets in public repo) and local storage management rules.
- Open question: What are the specific functional components and architecture of the KresMusic app?
