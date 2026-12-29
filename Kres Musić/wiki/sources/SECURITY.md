---
type: source
title: "KresMusic Security Policy"
created: 2026-12-24
updated: 2026-12-24
tags: [security, vulnerabilities, reporting, policy]
related: [kresmusic, private-vulnerability-reporting, supported-versions-policy]
sources: ["SECURITY.md"]
authors: [PhxpL]
year: 2026
url: ""
venue: "KresMusic GitHub Repository"
---

# KresMusic Security Policy

This source document (`SECURITY.md`) outlines the security reporting procedures, supported version windows, and critical security priorities for [[kresmusic]].

## Report a Problem

Please do not open a public issue for a security problem. On GitHub, open the **Security** tab of this repository and choose **Report a vulnerability**. Only the maintainers can read what you write.

Helpful to include: the KresMusic version (**Settings › General**), your macOS version, the steps to reproduce, and what someone could do with the problem. Never include cookies, passwords or tokens.

KresMusic is a small project run in spare time. Reports are read as soon as possible, and you will be told when a fix is released.

## Supported Versions

Only the [latest release](https://github.com/PhxpL/KresMusic/releases/latest) gets fixes.

## What Matters Most

- Anything that could leak a signed-in session. It is stored in files only your user account can read, under `~/Library/Application Support/KresMusic/`.
- Anything that lets a device control the Web Remote without being paired.
- Traffic that goes around the proxy set in Settings.