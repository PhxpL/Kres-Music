---
type: entity
title: AppNetwork
tags: [networking, security, swift, proxy]
related: [kresmusic]
sources: ["CONTRIBUTING.md"]
created: 2026-12-24
updated: 2026-12-24
---

# AppNetwork

`AppNetwork` is a centralized networking component and Swift module in [[kresmusic]] that ensures all network traffic originating from Swift code routes properly through the user's configured proxy settings, preventing proxy bypass.

## Overview
As mandated by project development rules, any network requests in Swift must pass through `AppNetwork` to preserve user proxy integrity and maintain centralized network traffic inspection and policy enforcement.