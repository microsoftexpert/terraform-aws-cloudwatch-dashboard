###############################################################################
# CloudWatch Dashboard (single resource)
#
# A thin renderer: aws_cloudwatch_dashboard exposes only dashboard_name and
# dashboard_body (plus the provider-inherited region, which this module does
# not surface -- see variables.tf). No tags, no timeouts, no child resources.
###############################################################################

resource "aws_cloudwatch_dashboard" "this" {
 dashboard_name = var.dashboard_name
 dashboard_body = var.dashboard_body
}
