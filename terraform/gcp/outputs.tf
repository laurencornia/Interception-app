output "app_url" {
  description = "App Engine serves HTTPS on *.appspot.com automatically."
  value       = "https://${google_app_engine_application.app.default_hostname}"
}

output "version_id" {
  value = google_app_engine_standard_app_version.current.version_id
}

output "app_bucket" {
  value = google_storage_bucket.app.name
}
