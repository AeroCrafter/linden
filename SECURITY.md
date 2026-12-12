# Security Policy

Linden moves and renames your files, so its bugs can cause real damage. We
take reports seriously.

## Reporting a vulnerability

Please **do not open a public issue**. Use GitHub's private vulnerability
reporting ("Security" tab → "Report a vulnerability") on this repository.
Include steps to reproduce, the affected version, and the impact you expect.

We aim to acknowledge reports within 3 days and to ship a fix for confirmed
issues as fast as their severity requires.

## In scope

- Moving, renaming, or deleting files outside the folders the user chose
  (path traversal, symbolic-link tricks, race conditions).
- File contents or names that steer the on-device model into harmful actions
  (prompt injection) and get past Linden's validation.
- Data leaving the device without the user turning on a feature that needs it.
- Data loss: actions that can't be undone when Linden claimed they could.

See `docs/THREAT_MODEL.md` for the threats we design against.
