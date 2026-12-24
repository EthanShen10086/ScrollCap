# Security Policy

## Reporting a vulnerability

**Do not** open public GitHub issues for security vulnerabilities.

Report privately via **[GitHub Private Vulnerability Reporting](https://docs.github.com/en/code-security/security-advisories/working-with-repository-security-advisories/configuring-private-vulnerability-reporting-for-a-repository)**:

1. Open this repository on GitHub
2. Go to **Security** → **Report a vulnerability**

Repository maintainers should enable private vulnerability reporting in **Settings → Security → Private vulnerability reporting**.

## What to include

- Affected version or commit SHA
- Steps to reproduce
- Impact assessment (data exposure, auth bypass, RCE, etc.)

## Response SLA

| Stage | Target |
|-------|--------|
| Acknowledgment | 72 hours |
| Initial triage | 7 days |
| Fix or mitigation plan | 30 days (severity-dependent) |

## Supported versions

| Version | Supported |
|---------|-----------|
| Latest release tag | Yes |
| `main` / `master` | Yes |
| Older tags | Best effort |

## Scope

In scope: this repository and its official release artifacts.

Out of scope: third-party dependencies (report to upstream); social engineering.

## Secret handling

- Do not commit `.env` files, signing certificates, App Store Connect `.p8` keys, or payment provider secrets.
- CI runs [gitleaks](https://github.com/gitleaks/gitleaks) against git history on every push and pull request.
- Local secret files are ignored by `.gitignore`.

## Payment configuration

ScrollCap uses two separate payment paths:

1. **StoreKit 2 (App Store IAP)** — `StoreManager` talks to Apple. Product IDs are public identifiers, not secrets. StoreKit Testing uses `Products.storekit`.
2. **Backend-mediated payments** — Stripe, Apple Pay token processing, WeChat Pay, Alipay, and PayPal call the HTTPS origin in `PaymentConfig.serverBaseURL`.

`PaymentConfig` reads an optional Info.plist key `PaymentServerURL`. DEBUG builds fall back to `https://localhost:8443`; Release builds fall back to `https://api.scrollcap.app`. Those hosts are public API origins. Stripe secret keys, webhook secrets, and merchant private keys must stay on the server and must never be hardcoded in the client.
