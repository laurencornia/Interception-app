output "app_url" {
  description = "Public URL of the Beanstalk environment."
  value       = "http://${aws_elastic_beanstalk_environment.env.cname}"
}

output "beanstalk_environment" {
  value = aws_elastic_beanstalk_environment.env.name
}

output "app_bucket" {
  value = aws_s3_bucket.app.id
}

output "platform" {
  description = "The Node.js 22 platform Beanstalk picked."
  value       = data.aws_elastic_beanstalk_solution_stack.node22.name
}
