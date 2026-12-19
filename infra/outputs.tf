output "ipv6_address" {
  description = "Public IPv6 address (free)."
  value       = google_compute_instance.boxes.network_interface[0].ipv6_access_config[0].external_ipv6
}

output "ipv4_address" {
  description = "Paid public IPv4 address, if explicitly enabled."
  value       = try(google_compute_instance.boxes.network_interface[0].access_config[0].nat_ip, null)
}
