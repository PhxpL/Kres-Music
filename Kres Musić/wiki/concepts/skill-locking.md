---
type: concept
title: Skill Locking
tags: [lockfile, reproducibility, agent-skills, dependency-management]
related: [sources/skills-lock, swift-clean-code-architecture]
created: 2026-12-24
updated: 2026-12-24
sources: ["skills-lock.json"]
---

# Skill Locking

## Definition

Skill locking is the mechanism of pinning external GitHub repository commits, relative file paths, and cryptographic content hashes for AI agent skills to guarantee deterministic behavior and reproducible agent toolchains.

## Mechanism

Managed via a version 2 lockfile (`[[sources/skills-lock]]`), skill locking ensures that prompts, guidelines, and tool definitions retrieved from remote repositories like [[ehmo-platform-design-skills]] and [[levabond-ios-clean-code-skills]] remain immutable and verifiable across different execution environments and time periods.