###############################################################################
# Primary outputs (id + arn)
###############################################################################

output "id" {
 description = <<EOT
The id of the dashboard. For aws_cloudwatch_dashboard, id and dashboard_name
are identical -- the dashboard name IS the resource's id and import key; there
is no separate generated identifier.
EOT
 value = aws_cloudwatch_dashboard.this.id
}

output "arn" {
 description = <<EOT
ARN of the dashboard (from the dashboard_arn attribute) -- the cross-resource
reference type. Format: arn:aws:cloudwatch::<account-id>:dashboard/<dashboard_name>.
Note the EMPTY region segment -- per AWS's own PutDashboard documentation,
"All dashboards in your account are global, not region-specific" -- even
though the aws_cloudwatch_dashboard resource itself accepts a
provider-inherited region argument for where the API call is routed.
EOT
 value = aws_cloudwatch_dashboard.this.dashboard_arn
}

output "dashboard_name" {
 description = <<EOT
Name of the dashboard (identical in value to id, surfaced separately because
callers wiring this module typically look for the semantically-named
attribute rather than the generic id).
EOT
 value = aws_cloudwatch_dashboard.this.dashboard_name
}

###############################################################################
# dashboard_url -- deliberately OMITTED (documented decision)
#
# A convenience "open in console" URL
# (https://<region>.console.aws.amazon.com/cloudwatch/home?region=<region>#dashboards:name=<dashboard_name>)
# cannot be built deterministically from dashboard_name alone -- it needs the
# caller's Region, which this module does not hold as a variable (no `region`
# variable per house rules; CloudWatch dashboards are themselves an
# account-global resource with no region of their own). Constructing it here
# would require this module to own a `data "aws_region" "current"` data
# source purely to decorate one cosmetic output -- a pattern no other
# single-resource module in this library uses, and one that adds an implicit
# provider read this module otherwise has no need for. Callers that want the
# console link can build it themselves, one string interpolation, from this
# module's `dashboard_name` output plus whatever region their own root
# module/provider is configured with:
#
# "https://${region}.console.aws.amazon.com/cloudwatch/home?region=${region}#dashboards:name=${module.dashboard.dashboard_name}"
###############################################################################

###############################################################################
# tags_all -- NOT EMITTED (documented decision)
#
# aws_cloudwatch_dashboard has no tags_all attribute -- see the "tags --
# DELIBERATE EXCEPTION" comment in variables.tf for the verified schema
# finding. Do not add this output.
###############################################################################
