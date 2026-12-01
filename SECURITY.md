# Security Policy

## Reporting a Vulnerability

Use the repository host's private vulnerability reporting for
`poryatlas/azalea.nvim`. Open the repository's **Security** or
**Security and quality** tab and select **Report a vulnerability**. Share
vulnerability details in the private report.

Include enough information for maintainers to reproduce and assess the report.

- The affected azalea.nvim version or commit, Neovim version, and platform.
- Clear reproduction steps, prerequisites, and minimal sanitized inputs.
- The expected behavior, observed behavior, and potential impact.
- The affected trust boundary, such as `install.sh` backup and restore,
  `lazy-lock.json` revision and loadability verification, monorepo `subdir`
  path traversal, toolchain or subprocess execution, or credential isolation
  for an external Neovim frontend.

## Sensitive Data in Issues and Diagnostics

Redact API and CLI tokens, private keys, and machine-local paths. Sanitize
`local.lua`, private hostnames and repository locations, and captured terminal
or frontend logs. Use placeholders for credentials in public diagnostics and
private reports.
