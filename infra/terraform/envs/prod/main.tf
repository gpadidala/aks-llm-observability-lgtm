# prod env — copy infra/terraform/envs/dev/{main,variables,versions,backend}.tf
# here, set env="prod", enable HA on postgres, bump redis to Premium/Enterprise,
# pin admin_group_object_ids, use a dedicated remote-state key. Review ADR-0001
# before applying.
