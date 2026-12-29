---
type: source
title: "skills-lock.json: AI Agent Skills Lockfile"
tags: [agent-skills, dependencies, lockfile, configuration]
related: [kresmusic, rust-swift-integration, liquid-glass-ui-pattern]
created: 2026-12-24
updated: 2026-12-24
authors: []
year: 2026
url: ""
venue: ""
sources: ["skills-lock.json"]
---

# skills-lock.json: AI Agent Skills Lockfile

## Overview

`skills-lock.json` is version 2 lockfile governing external AI agent capabilities, design guidelines, code quality rulesets, and performance optimization skills used within project workflows. It pins exact GitHub repository commits, computed cryptographic content hashes, and specific skill file paths to guarantee deterministic behavior across agent toolchains.

## Lockfile Schema & Data

The lockfile defines a version `2` schema containing a dictionary of managed skills under the `skills` key. Each entry records:
- `source`: The GitHub repository identifier (`owner/repo`)
- `sourceType`: The repository hosting type (e.g., `"github"`)
- `commit`: The exact git commit SHA pinned for reproducibility
- `computedHash`: The cryptographic content hash verifying the skill payload
- `skillPath`: The relative path to the `SKILL.md` definition inside the target repository

### Full Lockfile Inventory

```json
{
  "version": 2,
  "skills": {
    "android-design-guidelines": {
      "commit": "571fd52e2d9705253a73b8f919a424ff95ad5bbe",
      "computedHash": "b10041d988cacb70117240ab6493617cc77674fe13e005d9b3ffa111fa2216f4",
      "skillPath": "skills/android/SKILL.md",
      "source": "ehmo/platform-design-skills",
      "sourceType": "github"
    },
    "awesome-code-cleanup": {
      "commit": "f9017069c71faf8eff1b78a71a541becbe854166",
      "computedHash": "2534da1b5af8b728cfa3956d524a507e12cd7e0039905aaea00c01c4ec00079d",
      "skillPath": "skills/awesome-code-cleanup/SKILL.md",
      "source": "khasky/awesome-agent-skills",
      "sourceType": "github"
    },
    "ios-design-guidelines": {
      "commit": "571fd52e2d9705253a73b8f919a424ff95ad5bbe",
      "computedHash": "6f8ed00c6660a4030a9c2602142524764d147249ce7da96f0a1403e460dfffb1",
      "skillPath": "skills/ios/SKILL.md",
      "source": "ehmo/platform-design-skills",
      "sourceType": "github"
    },
    "ipados-design-guidelines": {
      "commit": "571fd52e2d9705253a73b8f919a424ff95ad5bbe",
      "computedHash": "d65eeabf0bf79f4dd6900df479ef2aea0aed5fb23650f4f4b8c98f3f2abc5b99",
      "skillPath": "skills/ipados/SKILL.md",
      "source": "ehmo/platform-design-skills",
      "sourceType": "github"
    },
    "m10-performance": {
      "commit": "5c40d3ad785193231b7d0dbfb8e1eb447e5edd94",
      "computedHash": "d936b9cbe295fb83726654a3882cf3d46fee6a0966ed672489863847cdeb51d7",
      "skillPath": "skills/m10-performance/SKILL.md",
      "source": "actionbook/rust-skills",
      "sourceType": "github"
    },
    "macos-design-guidelines": {
      "commit": "571fd52e2d9705253a73b8f919a424ff95ad5bbe",
      "computedHash": "d5ad3e4541b2810e3ce01c85ed442bcb9458d585c46293b273fd03d616c91abc",
      "skillPath": "skills/macos/SKILL.md",
      "source": "ehmo/platform-design-skills",
      "sourceType": "github"
    },
    "mobile-ios-design": {
      "commit": "a8f1fd32948f9e3e395a6e7278efdf2ec2ae0c76",
      "computedHash": "5570323b61733522a95d857151be5114391694884c50ede155bdad620e018f20",
      "skillPath": "plugins/ui-design/skills/mobile-ios-design/SKILL.md",
      "source": "wshobson/agents",
      "sourceType": "github"
    },
    "react-native-design": {
      "commit": "a8f1fd32948f9e3e395a6e7278efdf2ec2ae0c76",
      "computedHash": "b2fd6aef0d35018c5d7eba1e5c5a3c538f762d5b0f3e8c84eb16e9b4c8c3a06f",
      "skillPath": "plugins/ui-design/skills/react-native-design/SKILL.md",
      "source": "wshobson/agents",
      "sourceType": "github"
    },
    "rust-performance": {
      "commit": "3c5d19079456a3ef89098bb4ba8cc4a0cb6e67e0",
      "computedHash": "f68291918522a23ae845ccecea82b9c95811387ee32d8461aea22bb28f3abfce",
      "skillPath": "skills/rust-performance/SKILL.md",
      "source": "po4yka/rust-skills",
      "sourceType": "github"
    },
    "rust-skills": {
      "commit": "0e94a9e517cb2539bfd30694f5d785f610c27374",
      "computedHash": "eb4cf75480d31d48bd1ff4f4ac7d9eabe19b50e294d3166fc558b9d8adf526c4",
      "skillPath": "SKILL.md",
      "source": "leonardomso/rust-skills",
      "sourceType": "github"
    },
    "swift-clean-advisor": {
      "commit": "4b870245c5656018769d09b90ffe198425d8fe78",
      "computedHash": "7b089f2a78d38ff8e74c52b3e2352b259c76d64117a691deacff90b8fa2807ec",
      "skillPath": "swift-clean-advisor/SKILL.md",
      "source": "levabond/iOS-clean-code-skills",
      "sourceType": "github"
    },
    "swift-clean-errors": {
      "commit": "4b870245c5656018769d09b90ffe198425d8fe78",
      "computedHash": "9af74cd3245abab282828f51f88966abedc8f65ab729025f7b5775c6e6e531a2",
      "skillPath": "swift-clean-errors/SKILL.md",
      "source": "levabond/iOS-clean-code-skills",
      "sourceType": "github"
    },
    "swift-clean-functions": {
      "commit": "4b870245c5656018769d09b90ffe198425d8fe78",
      "computedHash": "2a9647c278ce0cabdab922f549221c416aa1feaf0f3ccf718ba036516907145f",
      "skillPath": "swift-clean-functions/SKILL.md",
      "source": "levabond/iOS-clean-code-skills",
      "sourceType": "github"
    },
    "swift-clean-names": {
      "commit": "4b870245c5656018769d09b90ffe198425d8fe78",
      "computedHash": "10259e1604ea76ee67a2f50a8c351d1eac370f117f366e1eeaaff8587c0ed7a1",
      "skillPath": "swift-clean-names/SKILL.md",
      "source": "levabond/iOS-clean-code-skills",
      "sourceType": "github"
    },
    "swift-clean-review": {
      "commit": "4b870245c5656018769d09b90ffe198425d8fe78",
      "computedHash": "f937832a48ca3cd9348f0c46bb42b13594f12a2229376844607247421f0ead16",
      "skillPath": "swift-clean-review/SKILL.md",
      "source": "levabond/iOS-clean-code-skills",
      "sourceType": "github"
    },
    "swift-clean-tests": {
      "commit": "4b870245c5656018769d09b90ffe198425d8fe78",
      "computedHash": "28f5480057b29942a4f1e488216c5d5318e91780c3670b1074e50765b6ad8cf5",
      "skillPath": "swift-clean-tests/SKILL.md",
      "source": "levabond/iOS-clean-code-skills",
      "sourceType": "github"
    },
    "swift-clean-types": {
      "commit": "4b870245c5656018769d09b90ffe198425d8fe78",
      "computedHash": "37d8b309f931c24696ea838a301a5dbef3f2d3819b571ba2dbd1957396d38398",
      "skillPath": "swift-clean-types/SKILL.md",
      "source": "levabond/iOS-clean-code-skills",
      "sourceType": "github"
    },
    "swift-cognitive-complexity": {
      "commit": "4b870245c5656018769d09b90ffe198425d8fe78",
      "computedHash": "6c553379468cc3048dad71fb87e7d0414307aae74cd404fabc8f06dee48be824",
      "skillPath": "swift-cognitive-complexity/SKILL.md",
      "source": "levabond/iOS-clean-code-skills",
      "sourceType": "github"
    },
    "swift-performance-optimization-skill": {
      "commit": "362add54726a75c4fbb807c94cbda024f1064ed1",
      "computedHash": "7d1cf8970386328727efe4bc99465d2388a8b4c407ebab752fd8ef0f54d7fc22",
      "skillPath": "skills/swift-performance-optimization-skill/SKILL.md",
      "source": "fal3/swift-apple-skills",
      "sourceType": "github"
    },
    "swift-refactor": {
      "commit": "cf93c57cac89d6fc3e4194686000411567f5caf3",
      "computedHash": "ffdbd6162001c17c49e7c040dab2501c3ff01abc424b66de2247724074214bd9",
      "skillPath": "skills/.experimental/swift-refactor/SKILL.md",
      "source": "pproenca/dot-skills",
      "sourceType": "github"
    },
    "tvos-design-guidelines": {
      "commit": "571fd52e2d9705253a73b8f919a424ff95ad5bbe",
      "computedHash": "678a8da539378fefa08578781138888fa38db8a257880d851fb9c9ec048e385c",
      "skillPath": "skills/tvos/SKILL.md",
      "source": "ehmo/platform-design-skills",
      "sourceType": "github"
    },
    "visionos-design-guidelines": {
      "commit": "571fd52e2d9705253a73b8f919a424ff95ad5bbe",
      "computedHash": "5e0fa14ee9b21fc7e89e8845cc0b72045b17fe969bc6214904161668c4da08dd",
      "skillPath": "skills/visionos/SKILL.md",
      "source": "ehmo/platform-design-skills",
      "sourceType": "github"
    },
    "watchos-design-guidelines": {
      "commit": "571fd52e2d9705253a73b8f919a424ff95ad5bbe",
      "computedHash": "c73d45c13661fd88ff4e037d2e24f6e1195c6cc5f72fedb5e5c230ec29a29403",
      "skillPath": "skills/watchos/SKILL.md",
      "source": "ehmo/platform-design-skills",
      "sourceType": "github"
    },
    "web-design-guidelines": {
      "commit": "571fd52e2d9705253a73b8f919a424ff95ad5bbe",
      "computedHash": "1d19701872a2f097ad136aa4928f02c5bbdf1d959a2d60e2c3f55b7b59905818",
      "skillPath": "skills/web/SKILL.md",
      "source": "ehmo/platform-design-skills",
      "sourceType": "github"
    }
  }
}
```

## Skill Categories

1. **Platform Design Guidelines**: Sourced from `ehmo/platform-design-skills` covering Android, iOS, iPadOS, macOS, tvOS, visionOS, watchOS, and Web.
2. **Swift Clean Code Rules**: Sourced from `levabond/iOS-clean-code-skills` covering advisors, errors, functions, naming, reviews, tests, types, and cognitive complexity.
3. **Performance Optimization**: Sourced from `fal3/swift-apple-skills`, `actionbook/rust-skills`, and `po4yka/rust-skills`.
4. **Agentic Refactoring & Cleanup**: Sourced from `wshobson/agents`, `pproenca/dot-skills`, and `khasky/awesome-agent-skills`.