# ---------------------------------------------------------------------------
# Pipeline identities: user-assigned managed identities with GitHub OIDC
# federated credentials. No client secrets exist anywhere (ADR-0014).
# ---------------------------------------------------------------------------

locals {
  # GitHub issues immutable OIDC subjects for repositories created after
  # 15 July 2026: repo:<owner>@<owner_id>/<repo>@<repo_id>:<context>.
  # The numeric IDs stop a deleted-and-recreated repo or owner name from
  # inheriting this trust. Older repositories keep repo:<owner>/<repo> unless
  # they opt in, so the IDs are optional.
  repo = (
    var.github_repo_id == null
    ? "${var.github_owner}/${var.github_repo}"
    : "${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}"
  )

  # Each identity trusts only the GitHub token subjects listed here.
  identities = {
    plan = {
      description = "Read-only: validation, terraform plan, drift detection"
      subjects = {
        pull-request = "repo:${local.repo}:pull_request"
        main         = "repo:${local.repo}:ref:refs/heads/main"
      }
    }
    apply = {
      description = "Writes landing zones; only from the protected production environment"
      subjects = {
        production = "repo:${local.repo}:environment:production"
      }
    }
    platform = {
      description = "Writes the platform layer; only from the protected platform environment"
      subjects = {
        platform = "repo:${local.repo}:environment:platform"
      }
    }
  }

  federated_credentials = merge([
    for id, cfg in local.identities : {
      for name, subject in cfg.subjects :
      "${id}-${name}" => { identity = id, subject = subject }
    }
  ]...)
}

resource "azurerm_resource_group" "identities" {
  name     = "rg-${var.prefix}-identities-${local.loc}"
  location = var.location
  tags     = local.tags
}

resource "azurerm_user_assigned_identity" "github" {
  for_each = local.identities

  name                = "id-${var.prefix}-gh-${each.key}"
  resource_group_name = azurerm_resource_group.identities.name
  location            = azurerm_resource_group.identities.location
  tags                = merge(local.tags, { purpose = each.value.description })
}

# Azure rejects parallel writes of federated credentials on the same
# identity; run the bootstrap apply with -parallelism=1.
resource "azurerm_federated_identity_credential" "github" {
  for_each = local.federated_credentials

  name                      = "github-${each.key}"
  user_assigned_identity_id = azurerm_user_assigned_identity.github[each.value.identity].id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = "https://token.actions.githubusercontent.com"
  subject                   = each.value.subject
}
