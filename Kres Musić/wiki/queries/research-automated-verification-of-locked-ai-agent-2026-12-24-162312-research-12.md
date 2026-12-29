---
type: query
title: "Research: Automated Verification of Locked AI Agent Skills"
created: 2026-12-24
origin: deep-research
tags: [research]
---

# Research: Automated Verification of Locked AI Agent Skills

# Automated Verification of Locked AI Agent Skills

## Overview

As autonomous AI agents increasingly rely on Markdown instruction files, custom skill definitions, and local tool configs (such as `.cursor/skills` or `.claude/skills`), ensuring that these instruction sets remain untampered with has become a critical security and reproducibility challenge. Just as software dependencies are locked using tools like `package-lock.json`, AI agent skills can be secured using [[skill-locking]] via a [[skills-lock|skills-lock.json]] file [1, 2]. 

**Automated Verification of Locked AI Agent Skills** is the practice of utilizing cryptographic hashes (such as SHA-256), pre-run drift detection, and reference-existence checks to guarantee that the instructions executed by an AI agent precisely match those approved by human maintainers [1].

---

## Core Architecture and Mechanisms

The verification pattern relies on a zero-dependency CLI or workflow tool that performs two essential halves together: maintaining a human-approved lockfile and running pre-execution checks [1].

### 1. The Lockfile (`skills-lock.json`)
The lockfile acts as the immutable cryptographic record of approved agent instructions. It maps skill files and their respective dependencies to SHA-256 hashes. 
* **Human-Approved Baseline:** The lockfile must be committed to version control alongside the codebase. 
* **Analogy:** It functions identically to `package-lock.json` in Node ecosystem pipelines, ensuring that the environment's instructions cannot be silently altered without triggering a failure [2].

### 2. Pre-Run Drift Diff and Verification
When executing agent tasks or building pipelines, the verification engine compares the contents of the disk against the hashes recorded in the lockfile:
* **Clean State:** If the files match the lockfile, the check passes (typically exiting with code `0`) [1].
* **Drift / Ghost Reference:** If a file has been modified without a corresponding lockfile re-baselining, or if a referenced installation target is missing, the verification fails (exit code `1`) [1].
* **Configuration Errors:** Invalid CLI parameters or broken setups yield an exit code of `2` [1].

### 3. Reference-Existence Checks (`check-refs`)
Beyond checking whether the skill text itself has changed, automated verification tools scan the skill text for external references—such as packages, dependencies, or tools the skill instructs the agent to install or call [1].
* **Offline and Online Modes:** Checks can be executed offline or online to verify that external resource references exist [1].
* **Handling False Positives:** Registry lag, renamed packages, or proprietary internal tooling will flag a `MISSING` status. This is treated as a finding rather than an outright verdict of malice, and can be managed via an `--allowlist` configuration [1].

---

## Enforcement Strategy: Local Hooks vs. CI/CD Merge Gates

A fundamental insight in securing agent skills is recognizing the limitation of local developer hooks.

| Enforcement Layer | Mechanism | Vulnerability / Limitation | Role |
| :--- | :--- | :--- | :--- |
| **Local Hooks** | Pre-commit or pre-run Git hooks | Can be bypassed or skipped directly by the AI agent itself if it has write permissions or shell execution rights [1]. | Convenience workflow for developers [1]. |
| **CI/CD Merge Gates** | Required workflow checks (e.g., GitHub Actions) | Immutable by the agent; runs in a sandboxed environment where the agent has zero write/override rights [1]. | **The true enforcement layer** [1]. |

### Implementing a GitHub Actions Merge Gate

To ensure bulletproof enforcement, teams wire verification steps directly into CI pipelines as a required check on the branch containing agent skills [1]. A standard workflow executes checkout, tool installation, hash verification, and offline reference checks:

```yaml
- name: Verify agent skills match lockfile
  run: |
    skill-lock verify
    skill-lock check-refs --offline
```

If the `SKILL.md` files have drifted from the `skills-lock.json` baseline, the pipeline fails, blocking the merge [1, 2].

---

## Security Considerations and Best Practices

1. **A Hash is Not Safety:** Pinning a file via SHA-256 only proves that the file is the exact one approved by a human; it does *not* inherently guarantee that the instructions inside the file are safe or free of prompt injection. Code reviewers must thoroughly review every diff upon any re-baselining [1].
2. **Lockfile Mutability:** Anyone with write access to the repository can re-baseline the lockfile by updating it. Therefore, the security relies on strict PR reviews and required CI checks rather than assuming the lockfile cannot be edited [1].
3. **Handling Private Names:** Utilize allowlists (`--allowlist`) to accommodate internal tools, proprietary libraries, or private agent skills that would otherwise trigger `MISSING` warnings during reference checks [1].

---

## Gaps and Areas for Future Research

* **Standardization:** As multi-agent frameworks proliferate, establishing a unified schema across different agent platforms (such as [[wshobson-agents]] or custom tool integrations) remains fragmented.
* **Autonomous Drift Repair:** Research into safe mechanisms where an agent can propose a lockfile update via a restricted PR flow without compromising human-in-the-loop oversight.

## Additional Sources Worth Finding
* Upstream specifications and changelogs for `skill-lock` and `npx skills` packages.
* Case studies on prompt injection vulnerabilities mitigated by instruction locking in enterprise multi-agent deployments.

## References

1. [GitHub - techdevfun/skill-lock: Prove the instruction your agent is running is the instruction you approved — SHA-256 lockfile, pre-run drift diff, and reference-existence checks for AI agent skills. · GitHub](https://github.com/techdevfun/skill-lock) — github.com
2. [skills-lock.json: reproducible agent skills for your | explainx.ai Blog](https://www.explainx.ai/blog/skills-lock-json-reproducible-agent-skills-2026) — explainx.ai
