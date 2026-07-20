# 📊 AWS **CloudWatch Dashboard** Terraform Module

> **A thin, secure-by-construction wrapper around `aws_cloudwatch_dashboard`** — plan-time JSON validation, force-new `dashboard_name` semantics documented, and two deliberate, verified deviations from house convention (no `tags`, no `timeouts`) called out plainly rather than silently omitted. Built for the AWS provider **v6.x**.

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12-7B42BC)
![aws](https://img.shields.io/badge/aws-6.x-FF9900)
![module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)
![type](https://img.shields.io/badge/type-standalone-8957E5)
![resources](https://img.shields.io/badge/resources-1-2E7D32)

---

## 🧩 Overview

- 📊 Creates a single **`aws_cloudwatch_dashboard`** — a JSON-defined visualization surface for CloudWatch metrics, logs, and alarms.
- 🧵 **Thin renderer.** Exactly two arguments reach the resource — `dashboard_name` and `dashboard_body` — no sub-resources, no child collections, no `for_each` inside the module.
- ✅ **Validates JSON syntax at plan time** via `can(jsondecode(var.dashboard_body))` — malformed JSON fails fast before any API call. CloudWatch's deeper widget-schema validation (widget types, metric-math syntax) still only happens at `apply`.
- 🚫 **No `tags` / `tags_all`, no `timeouts` block.** This is a **deliberate, verified exception** to the house-wide universal-tags rule — `aws_cloudwatch_dashboard` has neither in the `hashicorp/aws` v6.53.0 provider schema. See Architecture Notes.
- 🌐 **Global resource.** Per AWS's own `PutDashboard` documentation: *"All dashboards in your account are global, not region-specific."* The ARN carries no region segment, even though the module still inherits a provider region for routing the API call.
- 🔒 **No encryption / public-access / logging surface to secure by default.** A dashboard is account-internal visualization configuration, not a data store — access is governed entirely by the viewer's IAM grant on `cloudwatch:GetDashboard` / `cloudwatch:PutDashboard`, not by anything this module can bake in.

> 💡 **Why it matters:** Every module in this library that emits metrics — RDS, Lambda, EC2, the LB — becomes visible through a dashboard built here. Keeping the module a faithful, unopinionated wrapper around `dashboard_body` means callers get the entire CloudWatch widget surface (including widget types AWS ships after this module was written) without waiting on a schema update.

---

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

---

## 🗺️ Where this fits in the family

`terraform-aws-cloudwatch-dashboard` is a **terminal/leaf observability module** — per `SCOPE.md` it consumes nothing structurally (sibling modules' identifiers are woven into `dashboard_body` as plain JSON strings, not Terraform dependency edges), and its own outputs exist mainly for governance/audit inventories.

```mermaid
flowchart LR
 rds["terraform-aws-rds<br/>(id, as a JSON string)"]
 ec2["terraform-aws-ec2-instance<br/>(id, as a JSON string)"]
 lb["terraform-aws-lb<br/>(arn, as a JSON string)"]
 dash["terraform-aws-cloudwatch-dashboard<br/>(THIS MODULE)"]
 audit["governance/audit inventory"]

 rds -.->|"woven into dashboard_body"| dash
 ec2 -.->|"woven into dashboard_body"| dash
 lb -.->|"woven into dashboard_body"| dash
 dash -->|"arn"| audit

 style dash fill:#FF9900,color:#fff,stroke:#cc7a00,stroke-width:2px
```

This module **consumes** no Terraform-level module outputs (sibling modules' ids/ARNs are only interpolated into the `dashboard_body` JSON string); it **emits** `id`, `arn`, and `dashboard_name` — see [Typical wiring](#-typical-wiring).

---

## 🧬 What this module builds

A single, thin resource — no sub-resources, no `for_each`, no dynamic blocks.

```mermaid
flowchart TD
 subgraph mod["terraform-aws-cloudwatch-dashboard"]
 THIS["aws_cloudwatch_dashboard.this<br/>(keystone)<br/>dashboard_name + validated dashboard_body JSON"]
 end

 style THIS fill:#FF9900,color:#fff,stroke:#cc7a00,stroke-width:2px
```

| Resource | Count | Created when |
|---|---|---|
| `aws_cloudwatch_dashboard.this` | 1 | always (keystone; only resource in scope) |

---

## 📁 Module Structure

```text
terraform-aws-cloudwatch-dashboard/
├── providers.tf # required_providers (aws >= 6.0, < 7.0); no provider block
├── variables.tf # dashboard_name, dashboard_body — no tags, no timeouts (see comments)
├── main.tf # aws_cloudwatch_dashboard.this
├── outputs.tf # id, arn, dashboard_name — no tags_all, no dashboard_url (documented decisions)
├── README.md # this file
└── SCOPE.md # resource scope, IAM permissions, prerequisites, gotchas
```

---

## ⚙️ Quick Start

```hcl
module "dashboard" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"

  dashboard_name = "casey-ec2-cpu"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          metrics = [
            ["AWS/EC2", "CPUUtilization", "InstanceId", "i-0123456789abcdef0"]
          ]
          period = 300
          stat   = "Average"
          region = "us-east-1"
          title  = "EC2 Instance CPU"
        }
      }
    ]
  })
}
```

> ⚠️ Always pin the module with `?ref=v1.0.0` — never a branch. Prefer `jsonencode({...})` over a hand-typed JSON string so Terraform catches HCL-level mistakes before the plan-time `jsondecode` validation even runs.

---

## 🔑 Required IAM Permissions

Least-privilege actions the Terraform identity (profile / SSO / OIDC role) needs, verified against the [AWS service authorization reference for Amazon CloudWatch](https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazoncloudwatch.html):

| Action | Required for | Notes |
|---|---|---|
| `cloudwatch:PutDashboard` | Create or update the dashboard | Resource-level: `dashboard*`. The underlying API *also* accepts `aws:RequestTag`/`aws:TagKeys` request conditions — because `PutDashboard` itself supports an optional `Tags` parameter at the API level — but this is moot for Terraform-managed dashboards: the provider never sends `Tags`, so a condition of this shape will never match a dashboard this module creates. |
| `cloudwatch:GetDashboard` | Read the dashboard body/ARN on refresh | Resource-level: `dashboard*` |
| `cloudwatch:ListDashboards` | Account-wide discovery during `terraform import` / drift checks | **No resource-level scoping exists for this action** — it must be granted on `Resource: "*"`, it cannot be pinned to one dashboard ARN |
| `cloudwatch:DeleteDashboards` | Destroy | Resource-level: `dashboard*` |

> ℹ️ **No service-linked role** is created or required for `aws_cloudwatch_dashboard`. **No `iam:PassRole`** is needed — a dashboard is a passive visualization object, not a role-assuming principal.
>
> 🔒 **Tag-based IAM conditions do not apply to dashboards created by this module.** AWS IAM does define an `aws:ResourceTag/${TagKey}` condition key against the `dashboard` resource type (because `PutDashboard`'s `Tags` parameter exists at the API level, up to 50 tags per dashboard). But since the Terraform `aws_cloudwatch_dashboard` resource does not expose that parameter (see Architecture Notes), every dashboard this module creates has **zero** tags — a tag-scoped policy statement targeting this module's dashboards will never match. If tag-scoped dashboard access control is a hard requirement, tags would have to be applied out-of-band via the AWS CLI/SDK `TagResource` action after `apply` — outside this module's remit and outside Terraform's management of the resource.

---

## 📋 AWS Prerequisites

- **No service-linked role** required for `aws_cloudwatch_dashboard`.
- **Dashboard count is not capped.** Current AWS documentation states plainly: *"You aren't limited to the number of dashboards that you can have in your AWS account"* ([Creating a customized CloudWatch dashboard](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/create_dashboard.html)). This corrects a commonly repeated but outdated "500 dashboards per account" figure — the live [CloudWatch service quotas](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/cloudwatch_limits.html) page lists no dashboard-count quota at all; the only dashboard-adjacent quota it publishes is the **`DeleteDashboards` request rate** (10 requests/second per account per Region, adjustable, quota code `L-E1508405`).
- **Widget count per dashboard: 0–500.** Per [Dashboard Body Structure and Syntax](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Dashboard-Body-Structure.html): *"It can include an array of between 0 and 500 widget objects."* This is enforced by the CloudWatch API at apply time, not by this module's plan-time validation (see Architecture Notes).
- **No documented byte-size cap on `DashboardBody` itself.** AWS's `PutDashboard` API reference and the Dashboard Body Structure page do not publish an explicit byte/character ceiling for the JSON document as a whole (only the 0–500 widget-count constraint above). Do not assume a specific KB limit — if one exists it is enforced server-side and will surface as an `InvalidParameterInput` error at `apply`, not as a documented quota.
- **`dashboard_name` uniqueness and charset.** Unique within the account; max 255 characters; only `A-Z`, `a-z`, `0-9`, `-`, and `_` (no periods, no spaces) — enforced by this module's `validation` blocks and confirmed against the live `PutDashboard` API parameter reference.
- **No `us-east-1` constraint.** Unlike CloudFront / WAFv2 (`scope = "CLOUDFRONT"`) / CloudFront-consumed ACM certificates elsewhere in this library, CloudWatch dashboards carry **no region in their ARN at all** — they are account-global, not a "must live in us-east-1" global service. The module still inherits whatever provider region is configured (for API routing), and that inherited region has no bearing on where the dashboard "lives."

---

## 🔌 Typical wiring

This module is a **terminal/leaf consumer** of other modules' outputs, not a module other infrastructure wires *into*. Its `dashboard_body` typically interpolates metric namespaces and dimensions (instance ids, function names, table names, load-balancer identifiers) sourced from sibling modules — `terraform-aws-rds`, `terraform-aws-ec2-instance`, `terraform-aws-lb`, and (Phase 7) `terraform-aws-lambda`. Its own `id`/`arn`/`dashboard_name` outputs exist mainly for organizational and reference purposes — e.g. a parent composition module collecting the ARNs of every dashboard it created for an audit inventory.

Derived from the SCOPE.md Emits table:

| This module output | Feeds into |
|---|---|
| `id` | References / CLI lookups; identical in value to `dashboard_name` |
| `arn` | A parent/composition module's list of dashboard ARNs for governance/audit; IAM policy `Resource` elements scoped to `dashboard*` |
| `dashboard_name` | Callers building a console deep-link (`.../cloudwatch/home?region=<region>#dashboards:name=<dashboard_name>`) themselves — see Outputs |

---

## 🧠 Architecture Notes

- **ARN and id formats.** Verified against the [AWS service authorization reference for Amazon CloudWatch](https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazoncloudwatch.html), the `dashboard` resource type ARN pattern is:

 ```text
 arn:${Partition}:cloudwatch::${Account}:dashboard/${DashboardName}
 ```

 i.e. `arn:aws:cloudwatch::<account-id>:dashboard/<dashboard_name>` — note the **empty region segment** (two colons before the account id). This is unusual in this library: nearly every other `terraform-aws-*` module's ARN carries a region between the service and the account id; CloudWatch dashboards do not, because "all dashboards in your account are global, not region-specific" per AWS's own docs. `id` and `dashboard_name` are identical — `dashboard_name` *is* the resource's id and import key; there is no separately generated identifier.
- **Force-new / immutable field.** `dashboard_name` is the only argument besides `dashboard_body`, and it is **force-new**: changing it destroys the dashboard under the old name and creates a new one under the new name. This is not an in-place rename — the old dashboard (and any of its viewing history/favorites) is gone, and any external system that linked to the old console URL by name breaks.
- **`tags` / `tags_all` do NOT apply to this resource — deliberate deviation, not an oversight.** `aws_cloudwatch_dashboard` has no `tags` argument and no `tags_all` attribute in the `hashicorp/aws` v6.53.0 provider schema, confirmed against the live provider docs. This is stated as plainly here as the `aws_autoscaling_group` tag-*block* exception is stated elsewhere in this library, specifically so a reviewer does not mistake the absence for an authoring gap. Note the layered irony: the underlying CloudWatch `PutDashboard` **API** itself does accept an optional `Tags` parameter (up to 50 tags) at creation time — the Terraform provider simply never surfaces it on this resource. If a future provider version adds `tags` support, wire it in then; do not add a `tags` variable pre-emptively (it would fail `terraform validate` with an `Unsupported argument` error against the current schema).
- **No `timeouts` block — same treatment.** `aws_cloudwatch_dashboard` declares no `Timeouts` configuration in the provider schema at all (contrast with a same-provider sibling like `aws_quicksight_dashboard`, which does expose create/update/delete timeouts). `variables.tf` deliberately has no `timeouts` variable; adding one would be accepted syntactically by Terraform but silently ignored by the provider — worse than omitting it.
- **JSON validation is syntax-only, not schema-deep.** The `can(jsondecode(var.dashboard_body))` validation block catches malformed JSON (missing braces, trailing commas, unquoted keys) at `plan` time. It **cannot** catch CloudWatch-specific semantic errors — an unknown widget `type`, a malformed metric-math expression, an out-of-range `x`/`y`/`width`/`height`, or a widget missing a required `properties` field for its type. Those surface only at `apply` time as an `InvalidParameterInput` error (or, for partial issues, as `DashboardValidationMessages` warnings returned by the API but not currently surfaced by this module). Plan for a possible apply-time failure even after a clean plan.
- **Eventual consistency: not documented.** Neither the `PutDashboard` API reference nor the CloudWatch dashboards user guide calls out an eventual-consistency window for dashboard reads-after-writes (unlike, for example, IAM). Treat `GetDashboard` immediately after `PutDashboard` as consistent unless you observe otherwise in practice.
- **No destroy-ordering dependency.** A dashboard has no ENIs, no NAT attachments, no cross-resource teardown ordering concerns — it references other resources' metrics by name/ARN string inside `dashboard_body`, which is not a live Terraform dependency edge. Deleting the underlying EC2 instance/RDS database/Lambda function referenced in a dashboard does not block the dashboard's destroy, and does not block the referenced resource's destroy either — the dashboard just renders an empty/stale widget until updated.

---

## 📚 Example Library (copy-paste)

> ℹ️ **This library deliberately omits a `tags` example and a customer-managed-KMS example.** `aws_cloudwatch_dashboard` supports neither — there is no `tags` argument to demonstrate and no encryption surface to hand a CMK to (see Architecture Notes and Design Principles). Fabricating either example just to match the usual checklist would document behavior the resource does not have. There is likewise no "secure-by-default opt-out" example: nothing is enabled by default on this resource (no encryption, no public-access block, no logging toggle) for a caller to opt out of.

<details>
<summary><strong>1 · Minimal — single metric widget</strong></summary>

```hcl
module "dashboard" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"

  dashboard_name = "casey-ec2-cpu"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          metrics = [["AWS/EC2", "CPUUtilization", "InstanceId", "i-0123456789abcdef0"]]
          period  = 300
          stat    = "Average"
          region  = "us-east-1"
          title   = "EC2 Instance CPU"
        }
      }
    ]
  })
}
```
</details>

<details>
<summary><strong>2 · Multi-widget — metric + text + Logs Insights widgets in one body</strong></summary>

```hcl
module "dashboard" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"

  dashboard_name = "casey-app-overview"

  dashboard_body = jsonencode({
    start = "-PT6H"
    widgets = [
      {
        type = "text", x = 0, y = 0, width = 24, height = 2
        properties = {
          markdown = "# App Overview\nManaged by Terraform (terraform-aws-cloudwatch-dashboard) — do not edit widgets directly in the console."
        }
      },
      {
        type = "metric", x = 0, y = 2, width = 12, height = 6
        properties = {
          metrics = [["AWS/ApplicationELB", "RequestCount", "LoadBalancer", "app/casey-app/50dc6c495c0c9188"]]
          period  = 60
          stat    = "Sum"
          region  = "us-east-1"
          title   = "Requests"
        }
      },
      {
        type = "log", x = 12, y = 2, width = 12, height = 6
        properties = {
          query  = "SOURCE '/casey/app' | fields @timestamp, @message | filter @message like /ERROR/ | sort @timestamp desc | limit 20"
          region = "us-east-1"
          title  = "Recent errors"
          view   = "table"
        }
      }
    ]
  })
}
```
</details>

<details>
<summary><strong>3 · Alarm status widget</strong></summary>

```hcl
module "dashboard" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"

  dashboard_name = "casey-alarm-board"

  dashboard_body = jsonencode({
    widgets = [
      {
        type = "alarm", x = 0, y = 0, width = 12, height = 6
        properties = {
          title = "Critical alarms"
          alarms = [
            "arn:aws:cloudwatch:us-east-1:123456789012:alarm:casey-app-5xx-high",
            "arn:aws:cloudwatch:us-east-1:123456789012:alarm:casey-db-cpu-high",
          ]
        }
      }
    ]
  })
}
```

> Wire real alarm ARNs from `terraform-aws-cloudwatch-alarm` (Phase 4) once authored.
</details>

<details>
<summary><strong>4 · Dashboard variables — one widget, switchable resource</strong></summary>

```hcl
module "dashboard" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"

  dashboard_name = "casey-lambda-switchable"

  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6
        properties = {
          metrics = [["AWS/Lambda", "Duration", "FunctionName", "my-function-name"]]
          region  = "us-east-1"
          view    = "timeSeries"
        }
      }
    ]
    variables = [
      {
        type         = "property"
        property     = "FunctionName"
        inputType    = "select"
        id           = "LambdaFunction_Variable"
        label        = "Function"
        visible      = true
        search       = "{AWS/Lambda,FunctionName} MetricName=\"Duration\""
        populateFrom = "FunctionName"
      }
    ]
  })
}
```
</details>

<details>
<summary><strong>5 · RDS instance metrics wired from <code>terraform-aws-rds</code></strong></summary>

```hcl
module "app_db" {
  source     = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"
  identifier = "casey-app-db"
  #... engine, instance_class, subnet_ids, kms_key_id, etc.
}

module "db_dashboard" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"

  dashboard_name = "casey-app-db"

  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6
        properties = {
          metrics = [
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", module.app_db.id],
            ["AWS/RDS", "FreeStorageSpace", "DBInstanceIdentifier", module.app_db.id],
          ]
          period = 300
          stat   = "Average"
          region = "us-east-1"
          title  = "RDS: ${module.app_db.id}"
        }
      }
    ]
  })
}
```
</details>

<details>
<summary><strong>6 · Lambda function metrics wired from a compute module (Phase 7 <code>terraform-aws-lambda</code>)</strong></summary>

```hcl
module "app_function" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-lambda?ref=v1.0.0"
  name   = "casey-app-worker"
  #...
}

module "lambda_dashboard" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"

  dashboard_name = "casey-app-worker"

  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6
        properties = {
          metrics = [
            ["AWS/Lambda", "Invocations", "FunctionName", module.app_function.name],
            ["AWS/Lambda", "Errors", "FunctionName", module.app_function.name],
            ["AWS/Lambda", "Duration", "FunctionName", module.app_function.name],
          ]
          period = 60
          stat   = "Sum"
          region = "us-east-1"
          title  = "casey-app-worker"
        }
      }
    ]
  })
}
```
</details>

<details>
<summary><strong>7 · Composed from reusable widget fragments merged with <code>merge</code></strong></summary>

```hcl
locals {
  cpu_widget = {
    type = "metric", x = 0, y = 0, width = 12, height = 6
    properties = {
      metrics = [["AWS/EC2", "CPUUtilization", "InstanceId", module.web.id]]
      period  = 300, stat = "Average", region = "us-east-1", title = "CPU"
    }
  }
  mem_widget = {
    type = "metric", x = 12, y = 0, width = 12, height = 6
    properties = {
      metrics = [["CWAgent", "mem_used_percent", "InstanceId", module.web.id]]
      period  = 300, stat = "Average", region = "us-east-1", title = "Memory"
    }
  }
}

module "web_dashboard" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"

  dashboard_name = "casey-web-fragments"
  dashboard_body = jsonencode({
    widgets = [local.cpu_widget, local.mem_widget]
  })
}
```

> Fragment-based composition keeps a large operational dashboard's widget definitions reviewable in code review — each fragment is a small, independently testable `local`.
</details>

<details>
<summary><strong>8 · <code>for_each</code> — one dashboard per team/environment</strong></summary>

```hcl
locals {
  team_dashboards = {
    payments = { title = "Payments" }
    lending  = { title = "Lending" }
  }
}

module "team_dashboard" {
  source   = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"
  for_each = local.team_dashboards

  dashboard_name = "casey-${each.key}-overview"

  dashboard_body = jsonencode({
    widgets = [
      {
        type       = "text", x = 0, y = 0, width = 24, height = 2
        properties = { markdown = "# ${each.value.title} team dashboard" }
      }
    ]
  })
}

# module.team_dashboard["payments"].arn
# module.team_dashboard["lending"].arn
```
</details>

<details>
<summary><strong>9 · Operational playbook text widget (AWS's own recommended pattern)</strong></summary>

```hcl
module "dashboard" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"

  dashboard_name = "casey-incident-runbook"

  dashboard_body = jsonencode({
    widgets = [
      {
        type = "text", x = 0, y = 0, width = 24, height = 3
        properties = {
          markdown = <<-MD
 ## ⚠️ Managed by Terraform
 This dashboard is generated by `terraform-aws-cloudwatch-dashboard`.
 Do not edit widgets in the console — changes will be reverted on the next `apply`.
 Runbook: https://runbooks.financialpartners.internal/casey-app
 MD
        }
      }
    ]
  })
}
```

> AWS's own `PutDashboard` documentation recommends exactly this pattern: *"a good practice is to add a text widget at the top of the dashboard with a message that the dashboard was created by script and should not be changed in the console."*
</details>

<details>
<summary><strong>10 · Service-health composition — EC2 + ALB in one dashboard</strong></summary>

```hcl
module "web" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-ec2-instance?ref=v1.0.0"
  #...
}

module "alb" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-lb?ref=v1.0.0"
  #...
}

module "service_health" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"

  dashboard_name = "casey-app-service-health"

  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6
        properties = {
          metrics = [["AWS/EC2", "CPUUtilization", "InstanceId", module.web.id]]
          period  = 300, stat = "Average", region = "us-east-1", title = "Web tier CPU"
        }
      },
      {
        type = "metric", x = 12, y = 0, width = 12, height = 6
        properties = {
          # LoadBalancer dimension expects the ALB's arn_suffix — substitute your
          # terraform-aws-lb module's actual arn_suffix output once authored.
          metrics = [["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", module.alb.arn]]
          period  = 60, stat = "Average", region = "us-east-1", title = "ALB latency"
        }
      }
    ]
  })
}
```
</details>

<details>
<summary><strong>11 · <code>import</code> block — adopt an existing hand-created dashboard</strong></summary>

```hcl
import {
  to = module.dashboard.aws_cloudwatch_dashboard.this
  id = "casey-ec2-cpu" # dashboard_name IS the import key
}

module "dashboard" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"

  dashboard_name = "casey-ec2-cpu"

  # dashboard_body must reproduce the live dashboard's JSON exactly (use
  # GetDashboard / the console's "View/edit source" command to copy it),
  # or the very next plan will show a diff and overwrite the live widgets.
  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6
        properties = {
          metrics = [["AWS/EC2", "CPUUtilization", "InstanceId", "i-0123456789abcdef0"]]
          period  = 300, stat = "Average", region = "us-east-1", title = "EC2 Instance CPU"
        }
      }
    ]
  })
}
```
</details>

<details>
<summary><strong>12 · End-to-end composition — dashboard wiring two sibling modules (finale)</strong></summary>

```hcl
module "app_db" {
  source     = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"
  identifier = "casey-app-db"
  #...
}

module "app_function" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-lambda?ref=v1.0.0"
  name   = "casey-app-worker"
  #...
}

module "ops_dashboard" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cloudwatch-dashboard?ref=v1.0.0"

  dashboard_name = "casey-app-ops"

  dashboard_body = jsonencode({
    start = "-PT3H"
    widgets = [
      {
        type = "text", x = 0, y = 0, width = 24, height = 2
        properties = {
          markdown = "# casey-app operations — created by Terraform, do not hand-edit"
        }
      },
      {
        type = "metric", x = 0, y = 2, width = 12, height = 6
        properties = {
          metrics = [["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", module.app_db.id]]
          period  = 300, stat = "Average", region = "us-east-1", title = "DB CPU"
        }
      },
      {
        type = "metric", x = 12, y = 2, width = 12, height = 6
        properties = {
          metrics = [["AWS/Lambda", "Errors", "FunctionName", module.app_function.name]]
          period  = 60, stat = "Sum", region = "us-east-1", title = "Worker errors"
        }
      }
    ]
  })
}

output "ops_dashboard_arn" {
  value = module.ops_dashboard.arn
}
```
</details>

---

## 📥 Inputs (high-level)

- **Identity (required, force-new):** `dashboard_name` — max 255 chars; charset `A-Z a-z 0-9 - _` only (no periods, no spaces).
- **Required arguments:** `dashboard_body` — JSON string (use `jsonencode({...})`); validated for well-formed JSON at plan time via `can(jsondecode(...))`.
- **Tagging:** *none.* `aws_cloudwatch_dashboard` has no `tags` argument — see Architecture Notes.
- **Timeouts:** *none.* `aws_cloudwatch_dashboard` declares no `Timeouts` configuration in the provider schema.

---

## 🧾 Outputs

- **`id`** — the dashboard's id, identical in value to `dashboard_name` (no separate generated identifier exists for this resource).
- **`arn`** — the dashboard ARN, from the `dashboard_arn` attribute. Format `arn:aws:cloudwatch::<account-id>:dashboard/<dashboard_name>` — note the empty region segment.
- **`dashboard_name`** — the dashboard's name, surfaced as its own output because callers wiring this module typically look for the semantically-named attribute rather than the generic `id`.
- **`tags_all`** — **not emitted.** `aws_cloudwatch_dashboard` has no `tags_all` attribute (see Architecture Notes); do not expect this output to exist.
- **`dashboard_url`** — **deliberately omitted.** A convenience "open in console" URL cannot be built deterministically from `dashboard_name` alone — it also needs the caller's Region, which this module does not hold (no `region` variable, per house rules, and the dashboard resource itself has no region of its own to report). Building it here would mean adding a `data "aws_region" "current"` source purely to decorate one cosmetic output — a pattern no other single-resource module in this library uses. Callers construct it themselves:
 ```text
 https://<region>.console.aws.amazon.com/cloudwatch/home?region=<region>#dashboards:name=<module.dashboard.dashboard_name>
 ```

> ℹ️ No outputs are `sensitive` — a dashboard body is visualization configuration, not secret material. There are no conditional (`try(..., null)`) outputs in this single-resource module.

---

## 🧱 Design Principles

- **Fail fast on malformed JSON, but no further.** `dashboard_body` is validated with `can(jsondecode(...))` at plan time — invalid JSON never reaches the API. This module makes **no attempt** to replicate CloudWatch's own deeper `DashboardValidationMessages` semantic checks (widget types, per-widget required properties, metric-math syntax); doing so would mean re-authoring this module every time AWS ships a new widget type. That tradeoff is explicit, not accidental.
- **No encryption / public-access / logging posture to secure by default.** A dashboard has no data-at-rest to encrypt, no network exposure to block, and no access log of its own — the metrics/logs it visualizes already carry their own access controls at the source service. The only access-control lever for a dashboard is the viewer's IAM grant (`cloudwatch:GetDashboard` / `ListDashboards` / `PutDashboard` / `DeleteDashboards`), which is entirely the caller's IAM design and outside this module's construction.
- **No `tags` support is a schema fact, not a missing feature.** The module does not attempt to fake tag support (e.g. by encoding tags into a text widget) — that would create governance tooling that silently lies about what's actually tagged in AWS. Tag-based governance for dashboards, if required, has to happen out-of-band via `TagResource`/`UntagResource` against the live resource.
- **Force-new `dashboard_name` is left as-is, not worked around.** A caller could theoretically avoid the destroy/recreate by never renaming, but the module does not attempt any create-before-destroy or import-assisted rename trick — the semantics are AWS's, and hiding them would be more surprising than documenting them plainly (see Architecture Notes and Troubleshooting).

---

## 🚀 Runbook

```bash
terraform init -backend=false
terraform validate
terraform fmt -check
terraform plan # requires valid AWS credentials (profile / SSO / OIDC) + a region
terraform apply
terraform output arn
```

> ⚠️ `plan` / `apply` require valid AWS credentials (profile / SSO / OIDC) and a configured provider region — even though the dashboard resource itself is account-global, the provider still needs *a* region to route the API call through. Always pin the module source with `?ref=v1.0.0`, never a branch.

---

## 🔍 Troubleshooting

- **`InvalidParameterInput` at `apply` despite a clean `plan`:** Expected in some cases — this module's plan-time check only validates that `dashboard_body` is well-formed JSON, not that it is a *valid CloudWatch dashboard*. An unknown widget `type`, a widget missing a required `properties` field, or an out-of-range layout value will pass `jsondecode` but fail at the API. Copy a known-good body via the console's "View/edit source" command or `GetDashboard` as a template.
- **`ConflictException` on create:** A dashboard with that `dashboard_name` already exists outside Terraform's state. Either choose a different name or adopt the existing one with an `import` block (Example 11) instead of creating a duplicate.
- **`AccessDenied` calling `ListDashboards`:** This action has **no resource-level permission** — a policy statement scoped to a specific `dashboard*` ARN will not satisfy it. Grant it on `Resource: "*"` (see Required IAM Permissions).
- **`AccessDenied` calling `PutDashboard` / `GetDashboard` / `DeleteDashboards`:** The executing identity is missing the corresponding action from the Required IAM Permissions table, scoped to `arn:aws:cloudwatch::<account-id>:dashboard/<dashboard_name>`.
- **Dashboard "disappeared" after a `dashboard_name` change:** Expected — `dashboard_name` is force-new. Changing it does not rename the dashboard in place; it destroys the old one and creates a new one under the new name. Any external link to the old console URL now 404s.
- **Adding a `tags` block fails `terraform validate` with `Unsupported argument`:** Expected — `aws_cloudwatch_dashboard` has no `tags` argument in the provider schema. This is not a bug in the module; do not add one (see Architecture Notes).
- **Credential-chain failures (`NoCredentialProviders` / `ExpiredToken`):** No valid credentials resolved. Refresh SSO (`aws sso login`) or confirm the OIDC role assumption in CI. The module never takes credentials as variables.
- **Confusion about "which region does this dashboard live in":** None — dashboards are account-global. The provider's configured region only affects where the `PutDashboard`/`GetDashboard` API calls are routed, not where the dashboard "lives" or what its ARN contains (the ARN has no region segment at all).
- **Tag-scoped IAM policy never matches this module's dashboards:** Expected — see the tag-based-IAM-conditions callout in Required IAM Permissions. This module's dashboards carry no tags, so `aws:ResourceTag/*` conditions never evaluate true against them.

---

## 🔗 Related Docs

- Terraform Registry — `hashicorp/aws` provider: `aws_cloudwatch_dashboard` resource
- AWS — *PutDashboard* (Amazon CloudWatch API Reference) — argument reference, ARN-adjacent behavior, and the "dashboards are global" statement
- AWS — *Dashboard Body Structure and Syntax* (widgets array 0–500, metric/text/log/alarm widget properties)
- AWS — *Creating a customized CloudWatch dashboard* (unlimited dashboard count, script-authored-dashboard best practice)
- AWS — *CloudWatch dashboard permissions update* (the four dashboard IAM actions)
- AWS — *CloudWatch service quotas* (`DeleteDashboards` request-rate quota; no dashboard-count quota)
- AWS — *Actions, resources, and condition keys for Amazon CloudWatch* (Service Authorization Reference — exact `dashboard` resource ARN pattern and condition keys)
- module library — `terraform-aws-rds`, `terraform-aws-ec2-instance`, `terraform-aws-lb`, `terraform-aws-lambda` (Phase 7), `terraform-aws-cloudwatch-alarm` (Phase 4), `terraform-aws-cloudwatch-log-group` (sibling modules typically visualized by this one)

---

> 🧡 *"Infrastructure as Code should be standardized, consistent, and secure."*
