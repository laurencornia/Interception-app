# Prod: load balancer + auto scaling (1-2 instances).
environment      = "prod"
region           = "us-east-2"
instance_type    = "t3.small"
environment_type = "LoadBalanced"
max_instances    = 2
