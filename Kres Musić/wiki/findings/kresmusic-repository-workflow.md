---
type: finding
title: KresMusic Repository Structure and Security Workflow
tags: [workflow, repository, security, kresmusic]
related: [kresmusic]
created: 2026-12-24
updated: 2026-12-24
source: "[[agents]]"
confidence: high
replicated: true
sources: ["AGENTS.md"]
---

# KresMusic Repository Structure and Security Workflow

## Summary

The [[kresmusic]] project enforces strict separation between code and non-code assets across public and private GitHub repositories, alongside resource-conscious build procedures to accommodate local Mac storage constraints.

## Key Rules

1. **Repository Segregation**: Code resides in the public repository `PhxpL/KresMusic`, while non-code extra files are restricted to the private repository `PhxpL/KresMusic-private`.
2. **Branching Strategy**: Active development builds upon the `design/audit-2026-12-24` branch.
3. **Storage & Artifact Management**: Developers must commit and push all work immediately and avoid downloading large files or build outputs locally. CI builds (via `.github/workflows/mac-app.yml`) handle Mac app compilation, yielding the `KresMusic-app` artifact.
4. **Security Enforcement**: Committing secrets, cookies, or personal account data is strictly prohibited.