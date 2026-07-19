###############################################################################
# Identity
###############################################################################

variable "dashboard_name" {
 description = <<EOT
Name of the CloudWatch dashboard. REQUIRED. FORCE-NEW -- this IS the resource's
id/import key (aws_cloudwatch_dashboard has no separate generated identifier);
changing this value destroys and recreates the dashboard under the new name
rather than renaming it in place, orphaning the old one.

Verified against the live hashicorp/aws v6.53.0 schema and the underlying
CloudWatch PutDashboard API parameter reference: maximum length is 255
characters, and the only valid characters are A-Z, a-z, 0-9, "-" (hyphen), and
"_" (underscore) -- no spaces, no periods, and no other punctuation. (This
corrects a common assumption that dashboard names also allow ".", which the
authoritative PutDashboard DashboardName parameter description does not list.)
EOT
 type = string

 validation {
 condition = length(var.dashboard_name) > 0 && length(var.dashboard_name) <= 255
 error_message = "dashboard_name must be between 1 and 255 characters."
 }

 validation {
 condition = can(regex("^[A-Za-z0-9_-]+$", var.dashboard_name))
 error_message = "dashboard_name may contain only letters, numbers, hyphens (-), and underscores (_) -- no spaces or other punctuation."
 }
}

###############################################################################
# Required arguments
###############################################################################

variable "dashboard_body" {
 description = <<EOT
JSON document describing the dashboard's widgets and layout (the CloudWatch
"Dashboard Body Structure" -- see
https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Dashboard-Body-Structure.html).
REQUIRED. Supply jsonencode({...}) (preferred) or a raw JSON string. The
top-level document accepts an optional "start" / "end" / "periodOverride" /
"variables" and a required "widgets" array of 0-500 entries; each widget has
"type" (e.g. "metric", "text", "log", "alarm", "metrics-explorer"), "x", "y",
"width", "height", and a "properties" object whose shape varies completely by
widget type.

Modeling decision -- why a string, not a typed object(): a dashboard body is
an open-ended, deeply nested, highly variable JSON document. Metric widgets
alone support raw metric arrays, metric-math expressions, Metrics Insights
queries, and per-metric cross-account/cross-Region accountId+region
overrides, on top of dozens of per-view rendering options -- and AWS adds new
widget types and properties over time. Encoding that full union as a closed
object() schema would either (a) require modeling every widget type up front
and re-authoring this module every time AWS ships a new one, or (b) devolve
into type = any nested throughout, which defeats the purpose of a typed
schema in the first place. A validated JSON string gives callers immediate
access to the entire CloudWatch widget surface -- including future widget
types -- without this module lagging behind, while the validation block below
still catches the failure mode a schema would actually help with (malformed
JSON) at plan time. CloudWatch performs its own deeper semantic validation
(DashboardValidationMessages) at apply time; this module does not attempt to
replicate that.
EOT
 type = string

 validation {
 condition = can(jsondecode(var.dashboard_body))
 error_message = "dashboard_body must be well-formed JSON (e.g. produced by jsonencode({...}))."
 }
}

###############################################################################
# tags -- DELIBERATE EXCEPTION, not an oversight
#
# aws_cloudwatch_dashboard has NO tags argument and NO tags_all attribute in
# the hashicorp/aws provider schema. Confirmed against the live v6.53.0
# provider schema (provider_doc_id
# 12704365): the resource supports exactly three arguments -- region
# (provider-inherited, not exposed here per house rules), dashboard_name, and
# dashboard_body -- and exports exactly one additional attribute,
# dashboard_arn. This is true even though the underlying CloudWatch
# PutDashboard API itself accepts an optional "Tags" parameter at creation
# time (up to 50 tags) -- the Terraform provider simply does not surface that
# parameter on this resource.
#
# There is therefore deliberately NO `tags` variable in this file and NO
# `tags_all` output in outputs.tf, breaking the house-wide universal-tags
# rule for this module only. Do not add either without first re-verifying the
# live provider schema (`terraform providers schema
# -json`) -- if a future provider version adds tags support, wire it in then
# and delete this comment.
###############################################################################

###############################################################################
# timeouts -- DELIBERATE EXCEPTION, not an oversight
#
# aws_cloudwatch_dashboard declares no Timeouts configuration block anywhere
# in the provider schema (confirmed against v6.53.0 -- contrast with a
# same-provider sibling like aws_quicksight_dashboard, which DOES expose
# create/update/delete timeouts). There is therefore deliberately NO
# `timeouts` variable in this file. Do not add one "for consistency" with the
# rest of the library -- Terraform would accept it syntactically on the
# resource block but the provider would silently ignore it, which is worse
# than omitting it.
###############################################################################
