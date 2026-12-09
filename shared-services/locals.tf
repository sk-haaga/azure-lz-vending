locals {
  region_short = {
    polandcentral    = "plc"
    francecentral    = "frc"
    italynorth       = "itn"
    spaincentral     = "spc"
    switzerlandnorth = "chn"
    swedencentral    = "sdc"
  }
  loc = lookup(local.region_short, var.location, var.location)

  tags = merge({
    workload           = "lz-vending"
    environment        = "platform"
    owner              = "platform-team"
    costCenter         = "CC-0001"
    dataClassification = "internal"
    managedBy          = "terraform-shared-services"
  }, var.tags)

  # Registry names are global and letters and digits only. A short hash of the
  # subscription keeps the name stable and unlikely to be taken.
  registry_name = "acr${var.prefix}${substr(sha1(var.subscription_id), 0, 8)}"
}
