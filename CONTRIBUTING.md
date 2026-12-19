# Contributing

Keep changes focused and preserve the script's existing style. Use a separate
branch for each fix or feature:

```bash
git switch main
git pull --ff-only
git switch -c fix/short-description
```

Install Bash and ShellCheck, then run the same checks used by GitHub Actions:

```bash
sudo apt-get install shellcheck
bash scripts/check.sh
```

This checks Bash syntax and ShellCheck for every shell script and runs all
`tests/test_*.sh` tests. These tests source the updater and use temporary files
and mocked operations; they do not run its interactive installation workflow.
Changes to system operations also need testing on a disposable DietPi host.

Commit and push your branch, then open a pull request targeting `main`:

```bash
git add <changed-files>
git commit -m "Describe the change"
git push -u origin HEAD
```

Use a draft pull request while work is in progress. Review the diff and wait for
**Bash syntax, ShellCheck, and tests** to pass before merging. Squash merge is a
simple default for keeping one commit per change; delete the branch afterward.
Actions runs on branch pushes and pull requests, and can also be started from
the Actions tab. Dependabot opens monthly pull requests for Actions updates.

## Maintainer settings

In GitHub **Settings → Rules → Rulesets**, create an active branch ruleset for
`main`. Require a pull request and the **Bash syntax, ShellCheck, and tests**
status check, require conversations to be resolved, and block force pushes and
branch deletion. For a solo maintainer, use zero required approvals so you can
merge your own pull requests after checks pass. The status check becomes
selectable after the first workflow run.

Enable automatic deletion of merged branches in **Settings → General**.
Repository settings are separate from these version-controlled files; adding
this guide does not enforce branch protection.
