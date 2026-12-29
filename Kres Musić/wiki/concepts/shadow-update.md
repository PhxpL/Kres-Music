---
type: concept
title: "Shadow Update"
created: 2026-12-24
updated: 2026-12-24
tags: [github, deployment, release, hotfix]
related: [kresmusic]
sources: ["PushGithub.md"]
---

# Shadow Update

A shadow update is a deployment technique where release assets (such as a compiled `.dmg` installer) are replaced on a remote distribution platform like GitHub Releases using force-overwrite flags (`--clobber`) without altering the underlying release tag or user-facing release notes. This enables rapid hotfixing of build artifacts for active beta releases.