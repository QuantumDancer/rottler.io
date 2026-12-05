# ==============================================================================
# DNSSEC: zone signing and the DS at .io
# ==============================================================================
#
# Two halves of one chain of trust: Route 53 signs the zone with a KSK backed
# by a KMS key, and the DS record at .io vouches for that KSK. Signing alone
# is harmless (with no DS, validating resolvers treat the zone as insecure),
# so the zone can sign before anything delegates to it. The DS is what turns
# validation on, and it may only exist while every resolver reaches this zone:
# one still following a cached delegation to an unsigned zone would SERVFAIL.
#
# `prevent_destroy` on the key and the KSK: once the DS is published, losing
# either makes the whole domain fail validation (SERVFAIL for every validating
# resolver) until a new DS propagates.

resource "aws_kms_key" "dnssec" {
  description              = "Route 53 DNSSEC key-signing key for ${local.domain_name}"
  customer_master_key_spec = "ECC_NIST_P256"
  key_usage                = "SIGN_VERIFY"
  deletion_window_in_days  = 7

  # Route 53's DNSSEC service signs with the key on the zone's behalf. Scoped
  # to this account and this zone so no other zone can use it (confused
  # deputy). The account-root statement keeps the key manageable through IAM;
  # without it a key policy can lock everyone out.
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "EnableIamPolicies"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Sid       = "AllowRoute53DnssecSigning"
        Effect    = "Allow"
        Principal = { Service = "dnssec-route53.amazonaws.com" }
        Action    = ["kms:DescribeKey", "kms:GetPublicKey", "kms:Sign"]
        Resource  = "*"
        Condition = {
          StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
          ArnEquals    = { "aws:SourceArn" = "arn:aws:route53:::hostedzone/${module.dns.zone_id}" }
        }
      },
      {
        Sid       = "AllowRoute53DnssecGrant"
        Effect    = "Allow"
        Principal = { Service = "dnssec-route53.amazonaws.com" }
        Action    = "kms:CreateGrant"
        Resource  = "*"
        Condition = {
          Bool = { "kms:GrantIsForAWSResource" = "true" }
        }
      },
    ]
  })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_route53_key_signing_key" "rottler_io" {
  hosted_zone_id             = module.dns.zone_id
  key_management_service_arn = aws_kms_key.dnssec.arn
  name                       = "rottler_io"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_route53_hosted_zone_dnssec" "rottler_io" {
  # Referencing the KSK (not just the zone) orders signing after the KSK
  # exists, and on destroy, unsigning before the KSK goes.
  hosted_zone_id = aws_route53_key_signing_key.rottler_io.hosted_zone_id
}

# The DS record at .io, published through the registrar. The registration lives
# in this account, so the provider that holds the zone also holds the domain.
#
# The attributes come straight from the KSK, so the DS can't drift from the
# key it vouches for. A KSK rotation is still a hand-run procedure: the KSK's
# `prevent_destroy` refuses any plan that would replace it, and a rotation
# adds a second KSK whose DS must be published alongside this one before the
# old key goes.
#
# No `prevent_destroy`, unlike the key and the KSK: deleting the DS is the
# rollback. Once the DS TTL expires the domain is insecure rather than broken,
# provided the zone keeps signing until then.
resource "aws_route53domains_delegation_signer_record" "rottler_io" {
  domain_name = local.domain_name

  signing_attributes {
    algorithm  = aws_route53_key_signing_key.rottler_io.signing_algorithm_type
    flags      = aws_route53_key_signing_key.rottler_io.flag
    public_key = aws_route53_key_signing_key.rottler_io.public_key
  }

  # A DS for a zone that isn't signing makes every validating resolver
  # SERVFAIL. This orders the DS after signing is on when creating, and its
  # removal before signing is turned off when destroying.
  depends_on = [aws_route53_hosted_zone_dnssec.rottler_io]
}
