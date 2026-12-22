module "repo" {
  source = "git::https://github.com/chaotic-ground/terraform-github-chaotic-repository?ref=v1.0.0"

  name        = "tofux"
  description = "Run OpenTofu on Termux with the providers your lock file already names"
  topics      = ["opentofu", "termux", "android"]
  required_checks = [
    "ablint",
    "actionlint",
    "build",
    "no-long-comments",
    "repository-only",
    "rumdl",
    "semantic-pull-request",
    "taplo",
    "typos",
    "yamllint",
    "zizmor",
  ]
  github_actions = var.github_actions
}

import {
  id = "tofux"
  to = module.repo.github_repository.this
}
import {
  id = "tofux:30120878"
  to = module.repo.github_repository_ruleset.default
}
import {
  for_each = var.github_actions ? {} : { alerts = 0 }
  id       = "tofux"
  to       = module.repo.github_repository_vulnerability_alerts.this[each.value]
}
