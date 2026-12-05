# ==============================================================================
# Delegated public hosted zone
# ==============================================================================
#
# `envs/shared-services` calls this to hold the consolidated `rottler.io` zone;
# the cert/static-site modules take its `zone_id` as an input. The zone is
# load-bearing: recreating it mints a fresh set of nameservers, which silently
# breaks the delegation at the registrar until it is updated by hand. Any plan
# that shows this resource being replaced is a stop condition.

resource "aws_route53_zone" "website" {
  name = var.domain_name
}
