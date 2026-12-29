---
type: source
title: "KresMusic README"
tags: [kresmusic, macos, swift, rust, youtube-music, client]
related: [kresmusic]
created: 2026-12-24
updated: 2026-12-24
authors: ["PhxpL"]
year: 2026
url: "https://github.com/PhxpL/KresMusic"
venue: "GitHub"
sources: ["README.md"]
---

# KresMusic README

This page summarizes the core repository documentation (`README.md`) for **[[kresmusic]]**, a native macOS client for YouTube Music built with SwiftUI and Rust.

## Overview

KresMusic provides a native desktop interface for YouTube Music on macOS (requiring macOS 26 or later on Apple silicon), featuring synchronized word-by-word lyrics, customizable audio playback, cross-platform playlist importing, and a zero-server privacy architecture.

## Key Features & Capabilities

- **Lyrics & Visuals**: Word-by-word timed synchronization, click-to-jump navigation, line translation, desktop floating lyrics, and a distraction-free Karaoke view. Users can also select up to 4 lyric lines to generate static image cards or short moving clips.
- **Audio & Sound**: Gapless playback, crossfade (up to 12 seconds), volume normalization, AirPlay, a sleep timer, a 10-band equalizer, bass boost, spatial presets, and variable playback speeds (0.5× to 2×).
- **Party Mode & Phone Remote**: Guests can scan a QR code to join a collaborative queue from their phones (Android, iOS, iPadOS) without installing an app, restricted strictly to searching and queueing songs.
- **Cross-Platform Playlist Import**: Paste Apple Music or Spotify links to automatically search and populate private YouTube Music playlists.
- **System Integration**: Mini player, menu bar controls, global keyboard shortcuts, Siri & Shortcuts actions, and a desktop widget.

## Keyboard Shortcuts

| Keys | Action |
| --- | --- |
| <kbd>Space</kbd> | Play or pause |
| <kbd>⌘</kbd> <kbd>→</kbd> / <kbd>⌘</kbd> <kbd>←</kbd> | Next or previous song |
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>→</kbd> / <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>←</kbd> | Skip 10 seconds |
| <kbd>⌘</kbd> <kbd>↑</kbd> / <kbd>⌘</kbd> <kbd>↓</kbd> | Volume |
| <kbd>⌘</kbd> <kbd>F</kbd> | Search |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>F</kbd> | Full-screen player |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>K</kbd> | Karaoke |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>D</kbd> | Desktop lyrics |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>M</kbd> | Mini player |
| <kbd>⌘</kbd> <kbd>E</kbd> | Audio Labs |

## Privacy Architecture

KresMusic is designed with a zero-server, local-storage approach:
- Google sign-in sessions remain locally stored within user-protected macOS storage.
- Listening history (Replay) and cache stay entirely on the local machine.
- Lyrics providers receive song metadata (title, artist, album, duration) unless toggled off in settings.
- Updates check GitHub once daily without transmitting telemetry.

## Current Limitations

- Offline song downloading is not supported.
- Local audio file playback is unimplemented.
- Skip Silence is incomplete.
- Quieter Vocals operates via center-channel attenuation rather than dedicated source separation.
