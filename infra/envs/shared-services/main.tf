# ==============================================================================
# shared-services: the consolidated rottler.io zone
# ==============================================================================
#
# The main root of the shared-services account. Holds the one public zone for
# rottler.io, the records that aren't the website's, the zone's DNSSEC signing
# and its DS at .io (dnssec.tf) and the account's alerting (alerts.tf). Applied locally; the
# identities other accounts assume live in `shared-services-bootstrap`
# (docs/adr/0003-each-account-has-a-locally-applied-bootstrap-root.md).
#
# Deliberately absent:
# - apex/www aliases and ACM validation records: the website root writes those
#   through the `website-dns` role.
# - the `dev.` and `prod.` delegations: dev.rottler.io was retired at the
#   cutover's NS switch and prod.rottler.io was dropped.

terraform {
  # 1.10 is the floor for S3 native locking (`use_lockfile`).
  required_version = "~> 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

# us-east-1 is required, not chosen: DNSSEC KSKs only accept KMS keys there,
# Route 53 publishes its CloudWatch metrics only there, and the Route 53
# Domains API (the DS record) is served only there.
provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      managed-by = "terraform"
      repository = "rottler.io"
      stack      = "shared-services"
    }
  }
}

data "aws_caller_identity" "current" {}

locals {
  domain_name = "rottler.io"
}

module "dns" {
  source = "../../modules/dns"

  domain_name = local.domain_name
}

# Route 53 creates the apex NS record itself, at TTL 172800, and that default
# is kept: a short TTL only pays off while moving the domain to other name
# servers is a live option, and with the DS at .io vouching for this zone such
# a move is a planned DNSSEC procedure, not a quick rollback. The record is
# managed at all so the TTL is pinned; `allow_overwrite` adopts the existing
# record instead of failing on it.
resource "aws_route53_record" "apex_ns" {
  zone_id         = module.dns.zone_id
  name            = local.domain_name
  type            = "NS"
  ttl             = 172800
  records         = module.dns.name_servers
  allow_overwrite = true
}
