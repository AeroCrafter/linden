# Linden — Objectives and Guardrails

This file is the yardstick for every change, including code taken from other
projects. If a change conflicts with anything below, the change loses.

## Objectives

1. **Free, completely.** No paid tier, license keys, trials, quotas, usage
   counters, upgrade prompts, or "Pro" code paths. Every feature is available
   to everyone.
2. **Private by default.** All file reading, matching, OCR, and AI inference
   happen on the Mac. Linden makes no network connection unless the user
   turns on a feature that needs one (for example, update checks), and it
   never sends file contents or file names off the device.
3. **A full application.** A real main window (folders, rules, activity,
   AI suggestions) is the primary interface. The menu bar item and the
   `linden` command-line tool are conveniences on top of it.
4. **AI that suggests, rules that decide.** Deterministic user rules run
   first. The on-device model handles only what rules don't cover, and by
   default its proposals wait for the user's approval.
5. **Never lose a file.** Plan before acting, preview everything (Dry Run),
   record every action, offer safe Undo, prefer Trash over deletion, and
   never touch a file that is still being written.
6. **Secure and test-driven from the first commit.** Tests are written before
   the code they cover. Hostile input (paths, file contents, model output) is
   tested like any other input.

## Security rules

- Treat file contents, file names, and model output as **untrusted**. Model
  output is a *proposal*; it is validated (`FolderName`, `PathConfinement`)
  before it can affect the file system.
- Every destination must resolve inside a folder the user chose. Do not
  follow symbolic links when deciding where a file goes.
- Request the smallest set of entitlements and permissions; justify each new
  one in the pull request.
- Pin dependency versions. Add a dependency only when the gain clearly beats
  the added attack surface.
- Never log file contents. Log file paths only at debug level.

## Reusing code from Forel (or any GPL project)

Linden is GPL-3.0-or-later, which lets us reuse code from
[Forel](https://github.com/lab421/forel) (GPL-3.0-or-later). When we do:

1. **Strip everything that contradicts the objectives.** Forel's licensing
   and quota code is not to be ported: `License/`, `FreePlan`,
   `MonthlyFileUsage`, `ForelLicenseManager`, `ForelKeychainLicenseStore`,
   `BuildFlavor`, the `Lab421Licensing` dependency, upgrade views, and every
   `isPro` / `setProAccess` parameter or branch. Remove the gate and keep
   the feature.
2. **Don't import their defaults blindly.** For example, Forel's
   `network.client` entitlement exists for its update check; Linden does not
   take it unless a user-enabled feature needs it.
3. **Tests come with it, or are written first.** Ported code lands with
   tests in `Tests/`, and those tests must fail without the ported code.
4. **Keep the legal notices.** Keep the original copyright line, add ours,
   and state the change, as GPLv3 section 5(a) requires:

   ```swift
   // Linden — open-source file organizer for macOS
   // Copyright (C) 2026 Linden contributors
   // Portions copyright (C) 2026 Lab421 (Forel), from <file path> at <commit>.
   // Modified for Linden on <YYYY-MM-DD>: <what changed, e.g. removed Pro gating>.
   // SPDX-License-Identifier: GPL-3.0-or-later
   ```

   Also add an entry to `docs/THIRD_PARTY.md`.
5. **No Forel branding.** Forel's name, logo, icon, and look and feel are
   trademarks of lab421 and are not covered by the GPL (see their
   `TRADEMARKS.md`). Factual credit ("portions based on Forel") is fine.
6. **Review checklist for any ported change:** no paywall/quota remnants,
   no new network access, no new entitlements, notices present, tests pass.
