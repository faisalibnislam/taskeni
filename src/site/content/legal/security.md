---
title: How Taskeni protects your account and data
description: How Taskeni protects your account and your team's data, which certifications it doesn't hold, and how to report a security issue to us.
date: 2026-11-27
---

What Taskeni does today to protect accounts and data, and how to tell us about a security problem.

# Accounts and access

## Signing in

- Passwords need at least 8 characters, with a letter and a number. We store only a salted hash.
- With Google or Apple sign-in, we never see that password. It joins an existing account only through an email address Google or Apple has confirmed, and its one-time values expire after 15 minutes.
- Two-step verification uses a 6-digit code from an authenticator app. You get 10 single-use backup codes, stored as hashes, and can make a new set at any time.
- After repeated wrong passwords, further attempts on that account are blocked for a while.
- Password reset sends an 8-digit code that expires after 15 minutes. Email verification links expire after 3 days.

## Sessions

- Sessions end after 30 days.
- Changing your password signs out your other devices.
- Sign out everywhere, in Settings → Security, ends your sessions on other devices at once.

## Who can see what

- Workspaces have owners, admins, members and guests. Only owners and admins can change workspace settings and roles.
- Only the people added to a private board can see it. Guests see only the boards shared with them.
- Invite links expire after 7 days, and you can revoke them.
- Every change, from the app, the API, an AI assistant, Slack or email, is checked on our server against the person's membership, role and board access before it's saved.

# Integrations and Keni AI

## API tokens and assistants

- API tokens are shown once, then stored only as a hash. Each is limited to one workspace and to read or write access, can be revoked at any time, and is rate-limited.
- AI assistants connect over MCP through a consent screen that can't be embedded in other sites, or with an API token. They can read and make changes. They can't delete anything.

## Webhooks and incoming mail

- Every webhook delivery is signed with HMAC-SHA256 and a timestamp. Webhook URLs must use HTTPS.
- Requests from Slack, GitHub and our email provider are checked against their signatures before we act on them.
- Email-to-task accepts mail only from a workspace member who can see the board, and only when it passes DMARC (or both SPF and DKIM). Board addresses are rate-limited, and turning one off and on again creates a new address.
- Public request forms have spam checks and rate limits, and accept one file of up to 10 MB.
- Your private calendar feed address is stored only as a hash. You can replace it or turn it off at any time.

## Keni AI

- Keni AI is off until a workspace owner or admin turns it on. While it's off, nothing from your workspace is sent to the model provider.
- When it's on, each request sends only the data it needs to the provider listed on our [subprocessors](/legal/subprocessors) page. Workspace text is passed to the model only as material to analyze.
- You review each suggestion and choose what to apply. Nothing is applied automatically.

# Your data

## Encryption and hosting

- Connections to Taskeni use TLS, and our hosting providers encrypt data at rest.
- Two-step verification secrets and integration credentials are stored apart from your profile and are never sent to the browser.
- Taskeni runs on Convex (database, files and server functions, in the United States), Vercel (web hosting) and Resend (email). See our [subprocessors](/legal/subprocessors).

## Export and deletion

- Export a whole workspace as JSON from Settings → Data & Trash, or download your personal data from Settings → Your account, at any time.
- Delete your account from Settings → Your account.
- Deleted tasks stay in Trash for 30 days so you can restore them, then they're permanently deleted.

## Certifications

Taskeni doesn't hold SOC 2, ISO 27001, HIPAA or any other security certification. If your organization requires a certified vendor, Taskeni isn't one today. Please don't store health records or other regulated data in Taskeni.

# Report a security issue

Email support@taskeni.app with "Security" in the subject. Tell us what you found, how to reproduce it, the URLs or features involved and what an attacker could do with it. We'll confirm we got your report, keep you updated and tell you when it's fixed.

## While you research

- Only use accounts and workspaces you own or have permission to test.
- Don't access, change or delete other people's data. If you come across it by accident, stop and tell us.
- Don't run denial-of-service tests, send spam, or try social engineering or physical attacks.
- Give us reasonable time to fix the issue before you share it publicly.

## Safe harbor

We won't take legal action against good-faith research that follows these guidelines. We don't run a paid bug bounty at the moment.

## Who runs Taskeni

Taskeni is operated by [Space Cherries LLC](https://www.spacecherries.com), 5242 Elbetee Lane, Alexandria, VA 22312, USA. For other questions, email support@taskeni.app or use the [contact form](/contact).
