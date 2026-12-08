---
name: validate
description: Runs the syntax check for all shell scripts and reports one line per script. Use before finishing any change and when the user wants checks run.
---

Run in the repository root (Git Bash):

```bash
for f in $(git ls-files '*.sh'); do bash -n "$f" && echo "ok      $f" || echo "FAILED  $f"; done
```

- No scripts yet: report "no scripts, nothing to check".
- `bash -n` only checks syntax. Whether a script really works can only be tested on Ubuntu (VM or laptop); say so in the report.
- Report per script: passed / failed. Failures not caused by the current change: report, don't fix.
