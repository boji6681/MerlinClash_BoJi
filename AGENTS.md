# Repository operating rules

- Treat this directory as the standalone source snapshot for Merlin Clash BoJi V2.
- Keep runtime behavior aligned with `src/merlinclash/` and version `20260812`.
- Do not introduce references to unrelated branches, candidate packages, superseded releases, or development history.
- Preserve required upstream attribution and third-party licensing notices.
- Do not modify, rebuild, replace, upload, or publish an offline package unless the user explicitly requests packaging or publishing.
- Make source changes in a separate working copy and verify them locally before replacing this snapshot.
- Keep generated files, caches, credentials, subscription URLs, router passwords, cookies, and panel secrets out of the repository.
- Run `python tools/verify_source.py` after source changes.
- When an offline package is explicitly requested, build it from `src/merlinclash/` with `python tools/build_package.py --output <path>` and record its SHA-256.
