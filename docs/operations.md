# Production operations

## Firestore recovery and backups

- Enable Firestore point-in-time recovery for the production database from
  Google Cloud Console **Databases > (default) > Edit**. PITR retains document
  versions for up to seven days at minute granularity after it has been
  enabled. It is for recovery from recent accidental writes/deletes, not a
  long-term backup, and incurs storage charges.
- In **Databases**, use the production database row's **Scheduled backups >
  Edit settings** to enable daily (and, if required, weekly) backups and set
  retention. Retention can be up to 14 weeks. Confirm that completed backups
  appear in the backup list; backups are stored in the database's location.
  The equivalent CLI is
  `gcloud firestore backups schedules create --database='(default)' --recurrence=daily --retention=14w`.
  Restrict restore and backup administration to the smallest operator group.
- Record the project, database location, backup schedule, retention, and
  restore procedure in the incident runbook. Firestore database location is
  permanent; keep Functions in the same region.
- Perform a restore rehearsal in a separate staging project. Never restore
  over production during a rehearsal.
- A Firestore backup does not include Firebase Security Rules or TTL policies;
  keep rules and infrastructure configuration in version control and redeploy
  them after a restore.

## Budgets, quotas, and service alerts

- Create a Cloud Billing budget for each project. Configure alerts at 50%, 80%,
  and 100% of the monthly budget and route notifications to the operations
  email/on-call channel. A budget alert is a notification, not a spending cap.
- In Google Cloud Monitoring, review quotas for Cloud Functions/Cloud Run,
  Firestore, Authentication/Identity Toolkit, App Check, and outbound network
  use. Add quota dashboards and alerts before raising traffic. Alert before
  reaching service-specific quotas and monitor both usage and rejected
  requests.
- Add a Cloud Monitoring alert for sustained Functions/Cloud Run 5xx responses
  and elevated request latency. For the deployed second-generation functions,
  use the Cloud Run request-count metric filtered to 5xx response classes,
  grouped by service/function; alert on a sustained error ratio rather than a
  single failure. Also alert on function execution failures and timeout
  increases in the Functions/Cloud Run dashboards.
- Review notification delivery, scheduled-job execution, and Firebase Auth SMS
  delivery/quotas after every deployment.

## Payment and provider watch list

Check these on-call indicators during deployment and at least daily after
launch:

1. **`adminAlerts`**: inspect new and unresolved documents; assign an owner and
   record the resolution. Prioritize payment mismatch, provider balance, and
   environment-consistency alerts.
2. **Needs review**: track the count and age of `transactions` and
   `fundingIntents` with status `needs_review`. Reconcile each against provider
   records before taking a manual money action. Never manually credit based
   only on a client report.
3. **VTpass balance**: compare the provider balance monitor with
   `VTPASS_MIN_BALANCE_KOBO` and `VTPASS_HARD_FLOOR_KOBO`. Fund the provider
   wallet using the approved VTpass process before the hard floor is reached.
4. **Circuit breaker**: inspect `systemStatus/providers` for
   `purchasesEnabled`, `fundingEnabled`, and the recorded reason. Investigate
   the underlying provider/Paystack errors before an admin closes a circuit.
5. **Reconciliation and webhook health**: review pending processing/funding
   items, scheduled reconciliation logs, Paystack webhook 4xx/5xx rates, and
   repeated provider timeouts. Unknown provider outcomes remain pending; do
   not refund or retry a VTpass pay call until its status is known.

## Requesting capacity increases

- **Play Integrity**: in Play Console, open the app's **App integrity / Play
  Integrity API** page and review the current quota and usage. Request an
  increase through the quota/support action shown there before projected
  usage approaches the limit. Include the package name, project, current
  quota, requested quota, rollout schedule, and expected peak verification
  rate. Keep production on Play Integrity; debug tokens are staging-only.
- **SMS**: verify Firebase Authentication phone sign-in is enabled and review
  the Authentication/Identity Toolkit SMS limits and billing/region settings.
  If the project needs more capacity, open a Firebase Support or Google Cloud
  support request for the relevant Identity Toolkit quota. Include the
  project ID, countries/regions, expected daily and peak SMS volume, abuse
  controls, billing status, and launch date. Never request an increase to
  bypass Firebase anti-abuse limits.
