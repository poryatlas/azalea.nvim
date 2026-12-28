# Security Policy

## Reporting a Vulnerability

Reports about the [current release](docs/V0.2_RELEASE.md) or `main` are most
useful. If you found the issue on an older release, include its exact version
in the private report.

If the repository's **Security** or **Security and quality** tab offers
**Report a vulnerability**, use that private form. Otherwise,
[open a public issue](https://github.com/poryatlas/azalea.nvim/issues/new)
only to ask the maintainers for a private contact method. Share no details
about the issue until the maintainers confirm a private channel.

Share the following details only through the confirmed private channel.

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
