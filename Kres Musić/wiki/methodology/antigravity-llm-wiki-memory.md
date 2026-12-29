---
type: methodology
title: "Antigravity LLM Wiki Memory Protocol"
created: 2026-12-28
updated: 2026-12-28
sources: ["AGENTS.md"]
tags: ["antigravity", "memory", "llm-wiki", "workflow"]
related: ["wiki/sources/AGENTS.md", "wiki/entities/kresmusic.md"]
---

# Antigravity LLM Wiki Memory Protocol

## Policy

1. **Single Source of Truth**: Antigravity uses the `llm-wiki` MCP server (`Kres Musić` project) as its primary persistent memory.
2. **Language**: All wiki entries, notes, findings, decisions, and logs must be written in **English only**.
3. **Security**: Never record secrets, tokens, cookies, or personal account credentials in the wiki.

## Read Workflow (Before Work)

- Search the wiki using `llm_wiki_search` for relevant concepts, entities, or prior findings before editing code or making architectural proposals.
- Read full context with `llm_wiki_read_file` when a search result matches the current task.

## Write Workflow (After Significant Work)

- Record architectural decisions, bug root causes, workflow changes, and new findings using `llm_wiki_write_page`.
- Place pages under the appropriate directory:
  - `wiki/concepts/` — patterns, architectures, technical concepts
  - `wiki/entities/` — repos, tools, modules, scripts, services
  - `wiki/findings/` — investigation results, audits, bug root causes
  - `wiki/methodology/` — repeatable processes, rules, workflows
- Always call `llm_wiki_embed_page` immediately after writing or updating a page to keep semantic search up to date.
