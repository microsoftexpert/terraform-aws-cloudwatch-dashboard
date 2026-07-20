# terraform-aws-cloudwatch-dashboard — SCOPE

Single-resource module for a **CloudWatch dashboard** — a JSON-defined
visualization surface (metric graphs, text, log-insights queries, alarm
status) rendered from a single `dashboard_body` document. A thin,
unopinionated wrapper: the module validates that `dashboard_body` is
well-formed JSON and passes both arguments straight through to the resource.
It manages no sub-resources and consumes no sibling module directly — the
`dashboard_body` a caller supplies typically *references* metrics/logs/alarms
produced by other modules, but that reference is a plain string inside JSON,
not a Terraform dependency edge.

- **Module type:** Single-resource
- **Managed resource:** `aws_cloudwatch_dashboard.this`
- **Terminal/leaf module** — consumes nothing structurally; other modules'
  outputs are woven into `dashboard_body` by the caller, not wired as module
  inputs.

## Managed resource

The module manages exactly one resource, and nothing else:

- `aws_cloudwatch_dashboard` — `dashboard_name` (required, force-new) and
  `dashboard_body` (required, validated JSON string). The resource also
  accepts a provider-inherited `region` argument, which this module does not
  surface as a variable (house rule — no `region` variable outside DR/
  replication modules). There are **no other resources in scope** — this is
  not a composite module.

Out of scope (consumed by reference / not managed here):
- The AWS resources whose metrics/logs a dashboard visualizes (EC2 instances,
  RDS databases, Lambda functions, load balancers, etc.) — referenced only as
  literal strings/dimension values inside the `dashboard_body` JSON, never as
  a Terraform resource reference.
- CloudWatch alarms shown in `"type": "alarm"` widgets — referenced by ARN
  string inside `dashboard_body`; created by `terraform-aws-cloudwatch-alarm`
  (Phase 4) if/when authored.
- Log groups queried by `"type": "log"` widgets — referenced by name inside
  the Logs Insights `query` string; created by `terraform-aws-cloudwatch-log-group`.

## Required IAM permissions

Least-privilege actions the executing Terraform identity needs, verified
against the [AWS service authorization reference for Amazon CloudWatch](https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazoncloudwatch.html):

| Action | Required for | Notes |
|---|---|---|
| `cloudwatch:PutDashboard` | Create/update (resource-level: `dashboard*`) | API-level `Tags` param exists but the provider never sends it — see gotchas |
| `cloudwatch:GetDashboard` | Read/refresh (resource-level: `dashboard*`) | — |
| `cloudwatch:ListDashboards` | Discovery / `import` / drift checks | **No resource-level scoping** — must be granted on `Resource: "*"` |
| `cloudwatch:DeleteDashboards` | Destroy (resource-level: `dashboard*`) | — |

- **No service-linked role** is created or required.
- **No `iam:PassRole`** is needed — a dashboard is not a role-assuming
  principal.

## AWS Prerequisites

- **No service-linked role** required for `aws_cloudwatch_dashboard`.
- **Dashboard count is not capped.** Per [Creating a customized CloudWatch dashboard](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/create_dashboard.html):
  *"You aren't limited to the number of dashboards that you can have in your
  AWS account."* The [CloudWatch service quotas](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/cloudwatch_limits.html)
  page does not list a dashboard-count quota; the only dashboard-adjacent
  quota published there is the `DeleteDashboards` **request rate**
  (10/second per account/Region, adjustable, quota code `L-E1508405`).
- **Widget count per dashboard: 0–500**, per [Dashboard Body Structure and Syntax](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Dashboard-Body-Structure.html) —
  enforced by the API at apply time, not by this module.
- **No documented byte-size cap on `DashboardBody`** was found in AWS's
  `PutDashboard` API reference or the Dashboard Body Structure page — do not
  assume a specific KB ceiling; an oversized/malformed body surfaces as an
  `InvalidParameterInput` error at apply.
- **`dashboard_name`:** unique within the account; max 255 chars; charset
  `A-Z a-z 0-9 - _` only (confirmed against the live `PutDashboard` parameter
  reference — no periods, unlike a common assumption).
- **Region:** No `us-east-1` constraint. Unlike CloudFront/WAFv2/ACM, this
  resource's ARN carries **no region segment at all** — "all dashboards in
  your account are global." The module still inherits a provider region for
  API routing purposes only.

## Emits

| Output | Description | Typically consumed by |
|---|---|---|
| `id` | Dashboard id — identical to `dashboard_name` (no separate generated identifier) | references / CLI |
| `arn` | Dashboard ARN: `arn:aws:cloudwatch::<account-id>:dashboard/<dashboard_name>` (empty region segment) — cross-resource reference type | governance/audit inventories of dashboard ARNs; IAM `Resource` elements |
| `dashboard_name` | Dashboard name (same value as `id`) | callers building a console deep-link themselves; semantic lookups |

> Primary outputs: **`id` + `arn`.** There is no `tags_all` output (the
> resource has no `tags_all` attribute) and no `dashboard_url` output
> (deliberately omitted — see gotchas and README Outputs section).

## Provider gotchas (from authoring)

- **No `tags` / `tags_all` on this resource — verified, not an oversight.**
  `aws_cloudwatch_dashboard` has no `tags` argument and no `tags_all`
  attribute in the `hashicorp/aws` v6.53.0 provider schema. This is a
  deliberate, documented exception to the house-wide universal-tags rule,
  stated as plainly as the `aws_autoscaling_group` tag-*block* exception is
  stated elsewhere in this library. Notably, the underlying CloudWatch
  `PutDashboard` **API** does accept an optional `Tags` parameter (up to 50
  tags) at creation time — the Terraform provider simply never surfaces it.
  IAM does define an `aws:ResourceTag/${TagKey}` condition key against the
  `dashboard` resource type at the policy-language level, but since this
  module's dashboards are always created with zero tags, such a condition
  will never match them. Do not add a `tags` variable without first
  re-verifying the live provider schema — it would currently fail
  `terraform validate` with `Unsupported argument`.
- **No `timeouts` block — verified, not an oversight.** `aws_cloudwatch_dashboard`
  declares no `Timeouts` configuration anywhere in the provider schema
  (contrast with `aws_quicksight_dashboard`, a same-provider sibling that
  *does* expose create/update/delete timeouts). Do not add one "for
  consistency" — Terraform would accept it syntactically but the provider
  would silently ignore it.
- **`dashboard_name` is FORCE-NEW.** It is also the resource's `id` and
  import key — there is no separate generated identifier. Changing it
  destroys the dashboard under the old name and creates a new one under the
  new name; this is a destroy/recreate, not an in-place rename, and any
  external console link to the old name breaks.
- **JSON validation is syntax-only.** `dashboard_body`'s `can(jsondecode(...))`
  validation block catches malformed JSON at plan time but cannot validate
  CloudWatch's deeper widget schema (widget `type` values, per-widget
  required `properties`, metric-math syntax, layout bounds). Semantic errors
  in an otherwise-valid JSON document surface only at `apply` as an
  `InvalidParameterInput` error.
- **ARN has an empty region segment.** `arn:${Partition}:cloudwatch::${Account}:dashboard/${DashboardName}`
  (two colons before the account id) — verified against the AWS service
  authorization reference. This is unusual in this library; nearly every
  other module's ARN carries a region between the service and account id.
- **`ListDashboards` cannot be resource-scoped.** Its IAM action has no
  resource-level permission at all — a policy must grant it on `Resource: "*"`,
  which cannot be narrowed to one dashboard ARN like the other three actions.
- **No destroy-ordering dependency.** A dashboard has no ENIs, attachments,
  or live Terraform dependency edge to the resources it visualizes (those are
  referenced as plain strings inside JSON). Destroying either side never
  blocks the other; a dashboard just renders a stale/empty widget if its
  referenced resource disappears.
- **Eventual consistency: not documented.** No AWS doc calls out a
  read-after-write consistency window for `GetDashboard` following
  `PutDashboard` (unlike IAM). Treated as immediately consistent absent
  evidence otherwise.

## Secure-by-default decisions

| Posture | Default | Opt-out |
|---|---|---|
| Encryption at rest | N/A — no data-at-rest surface exists on this resource | n/a |
| Public access | N/A — no network-exposure surface exists on this resource | n/a |
| Logging | N/A — no access-log toggle exists on this resource | n/a |
| Access control | Entirely the caller's IAM design (`cloudwatch:GetDashboard`/`PutDashboard`/`ListDashboards`/`DeleteDashboards`) | n/a — nothing for this module to bake in |
| JSON validity | Validated at plan time (`can(jsondecode(...))`) | n/a |

There is no encryption/public-access/logging posture for this module to
secure by default — a dashboard is account-internal visualization
configuration, not a data store. The only "secure default" this module
enforces is failing fast on malformed `dashboard_body` JSON before any API
call is made.

## Design decisions

- One resource, named `this`, per the single-resource standard.
- `dashboard_body` is modeled as a validated `string`, not a typed
  `object()` — the widget surface is open-ended and AWS adds new widget
  types/properties over time; a closed schema would force either constant
  re-authoring or a devolution to `type = any` throughout, defeating the
  point of a typed schema.
- The module is a faithful, unopinionated wrapper — it does not attempt to
  replicate CloudWatch's deeper `DashboardValidationMessages` semantic
  checks, does not fake tag support, and does not build a `dashboard_url`
  convenience output that would require an implicit `data "aws_region"`
  read for one cosmetic value.
