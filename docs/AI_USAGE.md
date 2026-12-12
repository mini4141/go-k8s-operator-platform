# AI usage

Claude Code (an AI coding agent) wrote the code, charts, Terraform and scripts in this repository from `SPECS.md`, working through the phases in `CLAUDE.md`.

How the output was checked:

- Every layer runs from scripts, not by hand: `scripts/test-all.sh` (Go unit tests, envtest against a real API server, Helm lint, a tenant lifecycle test on kind, the scripted MCP agent) and the same checks in GitHub Actions and Jenkins.
- The proof in `proof/` comes from the running system (`scripts/capture-proof.sh`), so every claim in the README can be reproduced.
- Version choices, swaps and workarounds are recorded in `docs/DECISIONS.md`.
