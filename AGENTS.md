# Agent notes

Portable dotfiles for macOS, WSL and Ubuntu, under `macos-dev/`. host-up deploys them on the managed hosts and pins a commit of this repository, so merge pull requests with a merge commit: a squash loses the pinned commit.

## Before every push

GitHub Actions is disabled for this repository. No check runs after a push, so run the full set yourself and push only when it passes:

```bash
bash macos-dev/scripts/run-checks.sh
```

- Say in the pull request what you ran and what it printed. Name every check you skipped.
- The runner tests the installed OpenCode. If you change `macos-dev/opencode/`, also test the 1.x runtime, which the installers use and which rejects configurations 2.x accepts: `bash macos-dev/scripts/test-opencode-runtime.sh <path to a 1.x opencode>`.
- If you change an installer or the Brewfile, run the matching install job from `.github/workflows/verify.yml` on a disposable machine. Never run `install-wsl.sh` or `install-macos.sh` on a host-up machine to test them: they change the real home directory. If you have no disposable machine or no macOS, say that it is untested.
