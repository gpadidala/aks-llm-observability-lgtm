# stage env — copy infra/terraform/envs/dev/{main,variables,versions,backend}.tf
# here and override defaults in terraform.tfvars (larger SKUs, HA postgres,
# Premium redis, 3-AZ AKS, separate remote-state key).
#
# Left intentionally minimal: the dev env is the authoritative template.
