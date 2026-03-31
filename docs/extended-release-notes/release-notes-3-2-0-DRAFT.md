# Release Notes — Horizon SDV — Release 3.2.0 **(DRAFT)**

| | |
|-|-|
| __Status__ | **DRAFT** — not published; content subject to change |
| __Platform__ | Horizon SDV |
| __Target version__ | Release 3.2.0 |
| __Baseline__ | int/3.1.0 tip `4db713790392416dd402e468ce74511bd4930b1c` (2026-03-16, TAA-1484 R.3.1.0) |
| __Date__ | *TBD* |
| __Contributors__ | @David Smith @Lynn Sheehy @Swathi Rao|

---

## Summary

Horizon SDV 3.2.0 builds on **3.1.0** with a broad integration of **Agentic AI (Gemini)** across AAOS build and analysis pipelines, **Cuttlefish** operational hardening (including **Packer**-based image build and SSH key lifecycle), **CVD/CTS** pipeline improvements, **ABFS** server/uploader Terraform and reliability work, **GKE** enrollment in the **EXTENDED** release channel for extended support, repeated **Jenkins** platform updates, **Gerrit** “Ready for Build” and **`GERRIT_TOPIC`** support, **OpenBSW** pipeline updates, and a **security** fix for **Axios**.

Integration branch **`int/3.2.0`** is constructed from **`int/3.1.0`** via an ordered cherry-pick allowlist; see [Cherry-pick integration plan](../guides/int_3.2.0_cherry_pick_integration_plan.md) and [allowlist](../guides/int_3.2.0_cherry_pick_allowlist.txt).

---

## Tickets included

Tickets below are derived from commit subjects on **`int/3.1.0..int/3.2.0`** (one summary line per ticket). Merge commits without a ticket id are listed at the end.

| Ticket | Summary |
|--------|---------|
| TAA-483 | Gerrit **Ready for Build** label and related provisioning updates |
| TAA-1270 | Gemini 3 support tuning; **CTS** download URLs; utilities description; sequenced prompt naming |
| TAA-1272 | Gemini / AI Review: Vertex-first auth, settings and storage behavior, prompt cleanup, tray fix, `gemini_environment.sh` colours |
| TAA-1309 | Jenkins plugins for **Gemini AI Assistant** |
| TAA-1311 | **CVD** Jenkins library: additional custom stage |
| TAA-1312 | Simplify **Vertex AI** API/role support |
| TAA-1315 | **OpenBSW** Docker and build pipeline updates |
| TAA-1317 | Jenkins **file parameter** update |
| TAA-1318 | **Agentic AI:** install `gemini-cli`, **CTS** stages (noop/gemini), extra CTS logs for analysis |
| TAA-1321 | **Agentic AI:** Gemini Assistant prompt checks, **CTS** prompt refactor and refinement |
| TAA-1322 | **Agentic AI:** build failure review, OpenBSW reviews, build improvements, **ABFS** / workspace support, build-on-error handling |
| TAA-1325 | **Agentic AI:** build prompts refinement; copyright |
| TAA-1437 | Jenkins platform updates (incl. **HELM**, plugins, bug fixes) |
| TAA-1440 | **Cuttlefish** workarounds and reverts |
| TAA-1473 | **CF:** SSH key updates on existing instances |
| TAA-1474 | **CF:** reduce Jenkins log noise |
| TAA-1506 | **CF** instance template: harden SSH key sync and verify |
| TAA-1508 | Jenkins startup and **Gerrit** connectivity; trigger plugin connection on startup |
| TAA-1509 | Jenkins: **HELM** and plugin updates |
| TAA-1510 | Jenkins: **CF** image **v1.41.0**; copyright updates |
| TAA-1511 | Jenkins: disable **CSP** notification |
| TAA-1516 | Jenkins **HELM**/plugins; faster deployment tests; generic Git URL/branch in Gemini job; Android **CTS** version in Jenkins description |
| TAA-1518 | Make artifact summary stand out in logs |
| TAA-1519 | Relative **gemini-assist** paths; Jenkins node pool sizing and build retention; remove Gemini debug |
| TAA-1520 | Jenkins: phased **Gemini** analysis and remediation |
| TAA-1521 | **Gemini** model selection via `GEMINI_MODEL` and `GEMINI_COMMAND_LINE` |
| TAA-1522 | Docs: `gemini_analysis.sh` |
| TAA-1523 | Shorten `build_prompt_single.txt` (token use) |
| TAA-1526 | Skip storing/archiving **0-byte** artifacts |
| TAA-1530 | **AAOS Builder ABFS** aligned with shared scripts and **Gemini** analysis; copyright updates |
| TAA-1532 | **GCS** handling for wildcards in paths |
| TAA-1533 | **ABFS-only** Gerrit `git fetch` hardening (HTTP/TLS/retry) |
| TAA-1580 | **CF** instance-template pipeline: **Packer** migration; simpler key handling |
| TAA-1582 | **ABFS** server/uploader **Terraform** toward **v0.10.0**; improve uploaders |
| TAA-1600 | **Gemini CLI:** workspace **skills** vs **prompts** |
| TAA-1611 | **Security:** Dependabot — **Axios** DoS-class vulnerability |
| TAA-1620 | **Gemini:** keychain / **libsecret** in AAOS and utilities images; default `GEMINI_FORCE_FILE_STORAGE` for headless use |
| TAA-1644 | **CVD:** `CVD_COMMAND_LINE` replaces `CVD_ADDITIONAL_FLAGS` |
| TAA-1645 | **GKE** `release_channel` **EXTENDED**; align version variable and sample docs |
| TAA-1655 | Jenkins: **HELM** and plugin updates |
| TAA-1656 | **Gemini:** follow-up keychain / **libsecret** fix for AAOS and utilities images |

**Merge commits (no ticket in subject)**

| Reference | Summary |
|-----------|---------|
| PR #907 | Merge **TAA-1519** feature branch (relative gemini-assist paths) |
| — | Merge branch **`env/sbx`** into **`env/dev`** |
| — | Merge branch **`TAA-1600_gemini_skills`** into **`env/dev`** |

---

## Feature areas

### Agentic AI

- Gemini AI Assistant job; CTS and build pipeline stages; sequenced/phased analysis and remediation.
- Vertex AI–first auth; model selection (`GEMINI_MODEL` / command line); workspace skills vs prompts; CTS/build prompt refinements; OpenBSW-oriented review prompts; supporting Jenkins plugins.

### Cuttlefish (CF) improvements

- CF image pipeline migrated to **Packer** with simpler key handling; **SSH key sync/verify** on instance templates; **SSH key refresh** on existing instances.
- Less Jenkins noise from CF jobs; **CF version bump** (e.g. v1.41.0 on the integration line); Cuttlefish **workarounds** where needed.

### CVD / CTS improvements

- **CTS:** Updated download URLs; CTS-focused Agentic AI logging and prompt work.
- **CVD:** `CVD_COMMAND_LINE` replaces `CVD_ADDITIONAL_FLAGS`; extra **custom stage** support in the CVD Jenkins library.

### ABFS (server / uploader / builder)

- ABFS server and uploader **Terraform** upgraded toward **Terraform v0.10.0** stack for reliability.
- Uploader creation scripts and flows improved; **GCS** path handling hardened (e.g. wildcard metadata).
- **Gerrit git fetch** hardening for ABFS-only paths (HTTP/TLS/retry).
- **AAOS Builder ABFS** aligned with shared scripts and Gemini analysis flow.

### GKE / SDV cluster

- Cluster **`release_channel`** set to **`EXTENDED`** for Google extended support lifecycle.
- Node pools keep **`auto_upgrade = true`** (required with EXTENDED). CASFS / ABFS validation after upgrades remains via pinned pool **`version`** and operational checks; **deferring** disruptive node upgrades uses **maintenance windows** and **maintenance exclusions** (cluster-level), not pool-level `auto_upgrade = false`. See [docs/guides/gke_extended_channel_node_upgrades.md](../guides/gke_extended_channel_node_upgrades.md).

### Jenkins

- Repeated **HELM** and **plugin** updates; **startup** and **Gerrit connectivity** fixes (including trigger plugin).
- **Node pool** sizing and **build retention** tuned; **CSP** notification disabled; Jenkins asset **copyright** updates.

### Security

- **Dependabot**-driven fix for **Axios** (denial-of-service class vulnerability).

### OpenBSW

- Build and Docker pipeline updates; default checkout **`b9e994e4`** where defined in OpenBSW job templates.

### Gerrit

- **“Ready for Build”** label and submit requirement in Gerrit project config; Jenkins Gerrit trigger **verdict** alignment.
- **`GERRIT_TOPIC`** supported on AAOS / ABFS builder jobs (and docs) for **multi-change** builds by topic.

### Gemini / runtime hygiene

- **Keychain / libsecret** fixes in AAOS and utilities images; **`GEMINI_FORCE_FILE_STORAGE`** default for headless keychain/D-Bus where appropriate.

---

## Upgrade and integration notes

- **From 3.1.0:** Baseline parent SHA for the `int/3.2.0` integration line is recorded above; refresh if `int/3.1.0` moves before GA.
- **Cherry-pick reproduction:** `docs/guides/int_3.2.0_cherry_pick_allowlist.txt` (oldest-first `PICK` / `MERGE` with `-m 1`).
- **Formal upgrade guide:** *TBD — add or link `upgrade_guide_3_1_0_to_3_2_0.md` when published.*

---

## Document history

| Version | Date | Notes |
|---------|------|--------|
| 0.1 | 2026-03-31 | Initial DRAFT from int/3.1.0 → int/3.2.0 feature-area summary |
