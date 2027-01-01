# Security

This repository is a learning build for a fictional ad-sales company. It uses sample and synthetic data only.

## Reporting a vulnerability

Open a GitHub issue on this repository and mark it as a security report. Do not include secrets, tokens, passwords, or personal data in the issue.

If a credential was committed, rotate it in the host system and remove it from git history only with the repository owner's approval.

## What this repo stores

- `.env` is gitignored. `.env.example` and `buyer-connector/.env.example` list variable names only.
- Named Credential and External Credential metadata are placeholders. No token is stored in Apex.
- Sample Salesforce user ids in committed CSVs and semantic-model snapshots are obvious placeholders.

## Guardrails

Floor price, discount escalation, buyer account scope, and persona tool lists run in code. A seller playbook can only be stricter than the company floor.
