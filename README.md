# sf-case-sla-manager

Service Cloud case SLAs for a device support desk. Aliaksandr Manko.

I do L2/L3 application support on a medical device line, and the cases we live in never answered a simple question: how long is left. This project is the small setup I wanted on the desk. Priority picks the due time, critical and overdue cases move to an escalation queue with an internal comment, and an hourly job catches anything that slipped past its SLA without an edit. A Lightning component puts the countdown on the case and the team counts on one page.

## Features

- Custom fields on Case: `SLA_Due__c`, `First_Response_Due__c`, `SLA_Status__c` (On Track, At Risk, Breached, Met), `SLA_Breached__c`, `Escalation_Level__c` (0 to 3), `Last_Escalated_At__c`, `Customer_Impact__c` (Low, Medium, High, Critical).
- Record-triggered before-save flow **Case Set SLA Due Date**. It fills the due dates when `SLA Due` is blank, and again when Priority changes on a case that already exists. A due date you put on a new case stays put. Changing Priority later starts the clock over.

    | Priority      | First response | Resolution |
    | ------------- | -------------- | ---------- |
    | High          | 1 hour         | 4 hours    |
    | Medium        | 4 hours        | 24 hours   |
    | Low, or blank | 8 hours        | 72 hours   |

    These are clock hours, not business hours.

- One Case trigger, one handler (`CaseTriggerHandler`). An open case is escalated when it is overdue (`SLA Due` is in the past), when Customer Impact is Critical, or when Status is Escalated. The handler bumps the level (it stops at 3), sets status to Breached if the case is overdue, assigns the **Case Escalation** queue, and writes an internal Case Comment. A case already on that queue is left alone, so saving it again does not stack comments.
- `SlaBreachScheduler` runs `SlaBreachBatch`. The batch ticks `SLA Breached` on open cases past their due time. That checkbox is the watermark, so the next run skips them. Saving those rows also lets the trigger move anything that was not already on the queue.
- `slaDashboard` Lightning web component. On a Case record it shows the countdown. On an app page (no record) it shows open, breached, at risk, and escalated counts. At risk means due inside the next 2 hours and not breached yet.
- Permission set **Case SLA Manager**, sample hospital accounts and cases under `data/`, and Apex tests with assertions for the trigger, the batch, the scheduler, and the counts.

High priority on its own does not escalate. A high case still has its 4 hours. Critical means the device issue is hitting patient care, or someone has already set Status to Escalated.

## Screenshots

The component only renders inside Lightning, and this repo is not wired to an org, so there is no running page to capture here. This is the path a case takes:

```mermaid
flowchart TD
  A[Case saved] --> B{Due date blank or priority changed?}
  B -->|Yes| C[Flow stamps due dates from priority]
  B -->|No| D[Keep the due date already on the case]
  C --> E[Case trigger]
  D --> E
  E --> F{Open, not on the queue, and overdue or critical?}
  F -->|Yes| G[Raise the level, assign the queue, add an internal comment]
  F -->|No| H[Leave the owner]
  S[Hourly scheduler] --> T[Breach batch]
  T --> U[Flag open cases past due that are not flagged yet]
  U --> E
  R[Case record page] --> W[slaDashboard countdown]
  P[SLA Command Center] --> X[slaDashboard team counts]
  X --> Y[SlaDashboardController]
```

After you deploy, the countdown is the first thing in the main column of a case, and the team counts are the SLA Command Center tab.

## Tech stack

- Salesforce API 62.0, source format (`sfdx-project.json`, `force-app/`)
- Flow, Apex trigger, batch, schedulable
- Lightning Web Components
- Jest via `@salesforce/sfdx-lwc-jest`, ESLint via `@salesforce/eslint-config-lwc`, Prettier with the Apex and XML plugins
- Salesforce CLI (`sf`) for deploy. Not required to run the Jest suite.

## Architecture

| Piece                                | What it owns                                                                                                           |
| ------------------------------------ | ---------------------------------------------------------------------------------------------------------------------- |
| `Case_Set_SLA_Due_Date` flow         | Due dates and a fresh On Track / not-breached stamp when it recalculates                                               |
| `CaseTrigger` / `CaseTriggerHandler` | Queue move, escalation level, internal comment, Breached status when a save happens on an overdue case                 |
| `SlaBreachBatch`                     | `SLA Breached` checkbox for cases that went overdue without a useful edit, or that the trigger has not watermarked yet |
| `SlaDashboardController`             | Four counts, `with sharing`, `WITH USER_MODE`                                                                          |
| `slaDashboard`                       | Record page vs app page, based on whether `recordId` is set                                                            |
| `Case_Escalation` queue              | Where escalated cases land. Developer name is `Case_Escalation`                                                        |
| `Case_SLA_Manager` permission set    | Field access, view-all cases, the app, the tab, the controller                                                         |

The handler and the batch are `without sharing`. The handler has to transfer cases the current user does not own, and the job has to see every open case no matter who scheduled it. The controller stays `with sharing` so a user without the permission set only counts cases they can already see.

I did not ship a Case page layout. A layout file would replace the one in the org. Add the fields yourself after deploy (step 6 below).

## How to run locally

You need Node 18 or newer. No Salesforce org.

```bash
cd sf-case-sla-manager
npm install
npm test
npm run lint
npm run format:check
```

`npm run format` rewrites formatting. `npm run test:coverage` prints Jest coverage for the component.

## How to run tests

**LWC (no org).** `npm test` runs `sfdx-lwc-jest` on `force-app/main/default/lwc/slaDashboard/__tests__`.

**Apex (after deploy).** From the project root, against the alias you logged in:

```bash
sf apex run test \
  --tests CaseTriggerHandlerTest \
  --tests SlaBreachBatchTest \
  --tests SlaDashboardControllerTest \
  --code-coverage \
  --result-format human \
  --wait 10 \
  --target-org sla-dev
```

The Apex tests need the `Case_Escalation` queue from this project. They set `SLA Due` themselves so the flow does not overwrite the times they are asserting on.

CI (`.github/workflows/ci.yml`) runs Prettier, ESLint, and LWC Jest. It does not deploy, and it does not run Apex.

## Environment variables

Copy the example and fill the aliases. There are no passwords or tokens in it. The CLI does not load `.env` on its own; the file is just so the names stay in one place. `.env` is gitignored.

```bash
cp .env.example .env
```

| Name            | Meaning                                                                                              |
| --------------- | ---------------------------------------------------------------------------------------------------- |
| `SF_TARGET_ORG` | Alias for `--target-org` after you log in. Example: `sla-dev`.                                       |
| `SF_LOGIN_URL`  | `https://login.salesforce.com` for a Developer Edition. `https://test.salesforce.com` for a sandbox. |
| `SF_DEV_HUB`    | Dev Hub alias. Only for scratch orgs.                                                                |

## Deployment

You can deploy this to a free [Developer Edition](https://developer.salesforce.com/signup) or to a scratch org. Install the [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) first. API 62.0 metadata deploys to a current org.

I have not deployed this from here. There is no org connected to this project. The steps below are what I run locally once I have a login.

### Developer Edition

1. Sign up at the link above and confirm the email. You land in Lightning.
2. Log in from the CLI. Use the alias in `.env.example`, or any alias you like. The rest of this README uses `sla-dev`.

    ```bash
    sf org login web --alias sla-dev --instance-url https://login.salesforce.com
    ```

3. Deploy the source.

    ```bash
    sf project deploy start --source-dir force-app --target-org sla-dev --wait 20
    ```

4. Assign the permission set to yourself (and to the rest of the desk).

    ```bash
    sf org assign permset --name Case_SLA_Manager --target-org sla-dev
    ```

5. Add yourself to the queue so you can take a case back out of it. Setup → Queues → **Case Escalation** → edit → add your user under Queue Members.
6. Put the new fields on the Case layout. Setup → Object Manager → Case → Case Layouts → Case Layout. Drag **SLA Due**, **First Response Due**, **SLA Status**, **SLA Breached**, **Escalation Level**, **Last Escalated At**, and **Customer Impact** onto the case information section. Save.
7. Open the **Case SLA Manager** app from the App Launcher. The permission set makes the app and the **SLA Command Center** tab visible. Cases you open in this app use **Case SLA Record Page**, so the countdown is on the record. If you live in a different app, activate that page yourself: Setup → Lightning App Builder → Case SLA Record Page → Activation.
8. Load the sample accounts and cases. Import runs the flow and the trigger, so the critical ventilator case and the already-overdue infusion case should land on the queue.

    ```bash
    sf data import tree --plan data/sample-data-plan.json --target-org sla-dev
    ```

9. Tick the breach checkbox on anything already overdue.

    ```bash
    sf apex run --file scripts/apex/run-sla-batch-once.apex --target-org sla-dev
    ```

10. Schedule the hourly job. Do this as an admin. Running the file twice does not stack jobs; it notices the existing cron name.

    ```bash
    sf apex run --file scripts/apex/schedule-sla-sweep.apex --target-org sla-dev
    ```

    The cron is `0 0 * * * ?` (every hour, on the hour). To stop it: Setup → Scheduled Jobs → **SLA Breach Sweep** → Delete.

11. Run the Apex tests from [How to run tests](#how-to-run-tests). Coverage should clear 85% on the classes in this project. Then open a case and the SLA Command Center tab and check the countdown and the four numbers.

### Scratch org

Turn on Dev Hub in your Developer Edition (Setup → Dev Hub → Enable). Then, from this folder:

```bash
sf org login web --alias devhub --instance-url https://login.salesforce.com
sf org create scratch \
  --definition-file config/project-scratch-def.json \
  --alias sla-scratch \
  --target-dev-hub devhub \
  --duration-days 7 \
  --set-default
sf project deploy start --source-dir force-app --wait 20
sf org assign permset --name Case_SLA_Manager
sf data import tree --plan data/sample-data-plan.json
sf apex run --file scripts/apex/run-sla-batch-once.apex
sf apex run --file scripts/apex/schedule-sla-sweep.apex
sf org open
```

`config/project-scratch-def.json` asks for the `ServiceCloud` feature. Case itself works without it. If scratch creation rejects the feature, delete that line and run the create command again.

The same layout edit (step 6) applies. Scratch orgs start from a clean layout.

### If deploy complains

- **Queue missing, cases not moving.** The handler still writes the comment and the level, but it cannot set `OwnerId`. Deploy `force-app` as a whole so `Case_Escalation` arrives with the Apex.
- **Restricted picklist.** `Customer_Impact__c` only allows Low, Medium, High, Critical. `SLA_Status__c` only allows On Track, At Risk, Breached, Met.
- **Sample import fails on the closed case.** Some orgs block Status = Closed from the API. Delete the `ClosedInstall` record from `data/cases.json` and import again. The Apex tests cover the closed-case path.
- **Flow overwrote a due date.** It does that when Priority changes, on purpose. Clear Priority back only if you meant to restart the clock.

## What I'd improve next

- Business hours, or Entitlements and Milestones, once the desk agrees the clock should stop at night. Critical device cases should probably stay on a 24 hour clock anyway.
- Custom metadata for the hour matrix, so an admin can change it without editing the flow.
- A real ping to the queue (email or a custom notification). A case comment is easy to miss.
- A validation rule so agents cannot untick `SLA Breached` themselves. The rule has to let the batch through, which means a custom permission, and I did not want that extra piece yet.
- Have the same job stamp At Risk a couple of hours out, instead of only calculating it on the dashboard.
- A Service Console app. This one is standard navigation so the metadata stays small.
