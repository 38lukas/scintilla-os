---
name: validate
description: Runs the syntax check for all shell scripts and reports one line per script. Use before finishing any change and when the user wants checks run.
---

Run in the repository root:

```bash
for f in $(git ls-files '*.sh' 'bin/*'); do bash -n "$f" && echo "ok      $f" || echo "FAILED  $f"; done
```

If shellcheck is installed, also run it on the same files; otherwise report "shellcheck not installed":

```bash
if command -v shellcheck >/dev/null; then git ls-files '*.sh' 'bin/*' | xargs shellcheck -x; else echo "shellcheck not installed"; fi
```

- No scripts yet: report "no scripts, nothing to check".
- `bash -n` only checks syntax. Whether a script really works only shows when Lukas runs it on the laptop; say so in the report.
- Report per script: passed / failed. Failures not caused by the current change: report, don't fix.
