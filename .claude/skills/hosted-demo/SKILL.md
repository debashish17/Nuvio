---
name: hosted-demo
description: Check, pause or bring back the hosted Nuvio Remit demo on AWS App Runner. Use when the user wants the live demo up (for an interview, a recruiter, a showcase), wants it down to save money, asks whether it is running, or needs its URL or access code.
---

# Hosted demo (AWS App Runner)

The hosted copy is the App Runner service `nuvio-remit` in `us-east-1`, created by
`infra/nuvio-remit.yaml`. It is normally **paused** (no compute charges) and is resumed on demand.
Everything goes through `scripts/hosted.sh`; run it with the Bash tool from the repo root.

## Before anything

1. Check credentials: `bash scripts/hosted.sh status`. If it fails with `NoCredentials` or an
   expired token, ask the user to run `! aws login` (or `! aws configure`) themselves; do not try to
   log in for them. On a shell opened before the CLI install, `aws` may be missing from PATH; the
   script finds the Windows install on its own.

## Bring the demo up

1. `bash scripts/hosted.sh resume` (waits until RUNNING and checks `/health`; usually 2-5 minutes,
   run with a 600000 ms timeout).
2. Give the user the URL. Each resume starts from the demo seed, so the data is fresh.
3. If the user wants the access code: `bash scripts/hosted.sh codes`. It prints the simulator access
   code and the dev-controls code (for `/?dev=1`). Never fetch or print the MCP Bearer token.
4. Remind the user to pause it again when done; Bedrock and Polly calls cost money while it is up
   (capped at 300 assistant calls and 40,000 voice characters a day).

## Take the demo down

`bash scripts/hosted.sh pause`. Pausing only stops compute; ECR images and three Secrets Manager
secrets (about USD 1.20 a month) remain. Deleting the stack removes everything, but that is
irreversible and needs the user's explicit go-ahead.

## Notes

- While the service is paused, the Deploy workflow still pushes images on merges to `main` but skips
  the App Runner deployment. After a resume, the service runs the image it had; to roll out the
  latest `main`, run the Deploy workflow by hand (`gh workflow run Deploy`).
- If App Runner behaves unexpectedly, log it in `FRICTION_LOG.md` (CLAUDE.md rule 10).
