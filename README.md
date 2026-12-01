# GCP-CICD-SDLC-demo

This is the repo from the live CI/CD demo in the **Git, GitHub & CI/CD** lecture.

In class we started **from zero**: the code was on GitHub, but nothing was running on Google Cloud.
We changed **one line of code** in VS Code, and through a Pull Request, CI tests and a merge, the new version
went live on **dev** automatically, then on **prod** after a person clicked **Approve**, without anyone logging in to a server.
This README explains what happened at each step and which file made it happen.

The app is a **Cloud Run function**: a single Python function in `main.py`. You don't write a server or a Dockerfile:
Google Cloud takes `main.py` + `requirements.txt`, builds it, and gives it a URL. In the GCP console you can even open the
deployed function and read its source code.

## The pipeline in one picture

```
 You (VS Code)                       GitHub                                   Google Cloud
 ─────────────                       ──────                                   ────────────
 change main.py on a branch
 git push ───────────────> Pull Request
                            ci.yml: run the tests  (red = don't merge)
                            merge into main
                              │
                              └──> deploy.yml (runs on every push to main)
                                     test  ->  deploy-dev ─────────────────────────> sales-api-dev
                                     (only if the tests pass)                         (automatic)
                                               │
                                               └─> deploy-prod: WAITS for Approve
                                                   same commit ────────────────────> sales-api-prod
```

- **CI (Continuous Integration):** every Pull Request is tested automatically, so broken code is caught before it reaches main.
- **CD (Continuous Delivery):** every merge to main is tested and deployed to **dev** automatically. **Prod** gets the same commit only after a person approves the release.

## What is in this repo

| File | What it does |
|---|---|
| `main.py` | **The whole app.** One function, `sales_api`, that returns a JSON message. **`MESSAGE` is the line we changed in class.** |
| `requirements.txt` | Python packages the function needs (`functions-framework`, Google's small library that turns a function into a web endpoint). |
| `requirements-dev.txt` | The same, plus `pytest` for running the tests. |
| `tests/test_main.py` | The tests CI runs. One test is a team rule: the message must start with `"Sales API"`. |
| `.gcloudignore` | Which files are **not** uploaded to Google Cloud (tests, workflows, docs). Only `main.py` and `requirements.txt` are needed. |
| `.github/workflows/ci.yml` | **CI.** Runs the tests on every Pull Request into main. |
| `.github/workflows/deploy.yml` | **CD.** Runs on every push to main: test, deploy `main.py` as `sales-api-dev`, then wait for an approval and deploy the same commit as `sales-api-prod`. |
| `.github/workflows/rollback.yml` | **Rollback.** Started by hand (**Run workflow**) with an older commit SHA from main; puts that version back on prod (also needs an approval). |
| `.github/pull_request_template.md` | The description template every new PR starts with. |
| `scripts/` | One-time Google Cloud setup and cleanup, run by the instructor. You don't need them to read the demo. |

## Run it on your laptop

```bash
# Create a virtual environment and install the packages
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements-dev.txt

# Run the same tests CI runs
python -m pytest -q

# Start the function on your laptop, then open http://localhost:8080
functions-framework --target sales_api --debug
```

You should see:
```json
{"commit": "local", "env": "local", "message": "Sales API v1: hello from Cloud Run functions"}
```

`env` and `commit` say `local` on your laptop. On Google Cloud, the deploy sets them to `dev` or `prod` and to the commit SHA,
so you can always tell **which environment** you are looking at and **exactly which version of the code** is running.

## What happened in the demo

1. **Start from zero.** The code is on GitHub, and Cloud Run has no functions. The first commit on main has `[skip ci]` in its message:
   GitHub runs no workflow for that push, so nothing was deployed.
2. **Run locally, branch, test.** `functions-framework --target sales_api` shows v1 on localhost. Then `git switch -c feature/v2-message`,
   change `MESSAGE` in `main.py` to `"Sales API v2: via Actions"`, and `python -m pytest -q`: 3 tests pass.
3. **Push and open a PR.** `git commit -am "feat: v2 message"`, `git push -u origin feature/v2-message`, then open a Pull Request on GitHub.
4. **CI runs.** `ci.yml` runs the tests on a fresh machine on GitHub. Green means safe to merge. A PR only tests: nothing is deployed yet.
   - Try it yourself: set `MESSAGE = "hello"` and run the tests. `test_message_follows_naming_rule` fails, which is exactly what turns a PR red.
   - A red PR can't be merged: the repo has a **ruleset** on main that requires a Pull Request whose `test` check passed.
5. **Merge.** The merge is a push to main, so `deploy.yml` starts by itself:
   - `test`: run the tests again on the merged code.
   - `deploy-dev`: only starts if `test` passed (`needs: test`). It uploads `main.py` + `requirements.txt`, Google builds them,
     and the function `sales-api-dev` appears (created the first time). Then it calls `/health` as a smoke test.
6. **Check dev.** The dev URL now says v2, and `commit` matches the merge commit on main. In the GCP console, open
   `sales-api-dev` -> **Source**: it's our `main.py`, with v2 in it.
7. **Approve the release.** The same `deploy` run stops at `deploy-prod` ("Waiting"). A reviewer clicks **Review deployments** ->
   **Approve and deploy**, and the **same commit** dev is running goes to prod. `sales-api-prod` appears.
8. **Dev moves, prod waits.** Merge another change (v3): dev updates by itself, and `deploy-prod` waits again. Click **Reject**,
   and prod stays on v2. **Rollback**: run `rollback` with an older commit SHA from main, approve it, and prod goes back to that version.

## How GitHub is allowed to deploy to Google Cloud

The workflows log in to Google Cloud with a **service-account key** stored as an encrypted **GitHub Secret** (`GCP_SA_KEY`).
The key is never written in the code: the workflow files only say `${{ secrets.GCP_SA_KEY }}`.
The project ID and region are GitHub **Variables** (`GCP_PROJECT_ID`, `GCP_REGION`), because they are not secret.

A key is a long-lived password, so in this demo it is deleted after class. Many companies use
**Workload Identity Federation** instead: GitHub proves who it is to Google Cloud for each run, and no key is stored at all.

## The two safety rules on GitHub

- **Ruleset on main** (Settings -> Rules): changes reach main only through a Pull Request, and only when the `test` check is green.
  Nobody can push broken code straight to main.
- **Environment `prod`** (Settings -> Environments): it has a **Required reviewer**. Any job that deploys to prod pauses
  until a reviewer approves it, and GitHub records who approved and when. Dev has no rule, so it updates on every merge.

So the pipeline is fully automatic up to dev, and a person decides when prod changes.

## Function or container?

Cloud Run can run either. A **function** (this repo) is just code: Google builds and runs it for you, which is great for small APIs
and event handlers. A **container** (a `Dockerfile`) gives you full control over the operating system and packages, which bigger
services need. The CI/CD pipeline is the same idea for both: test on every PR, deploy to dev on merge, approve before prod.
