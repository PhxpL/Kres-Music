---
type: concept
title: Rust-Swift Integration
tags: [rust, swift, interoperability, build-system]
related: [kresmusic]
sources: ["CONTRIBUTING.md"]
created: 2026-12-24
updated: 2026-12-24
---

# Rust-Swift Integration

Rust-Swift Integration is the interoperability pattern used in [[kresmusic]] where a Rust framework is built first for the target architecture (`aarch64-apple-darwin`) via bundling scripts before standard Swift build and test commands are executed.

## Mechanics
- Execution of `./Scripts/bundle-app.sh` compiles the Rust framework.
- Subsequent `swift build` and `swift test` commands link against the compiled Rust library.
- Ensures native performance and shared core logic between the Rust backend components and the Swift application layer on Apple Silicon.