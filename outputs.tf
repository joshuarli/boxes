output "ipv6_address" {
  description = "Public IPv6 address (free)."
  value       = google_compute_instance.boxes.network_interface[0].ipv6_access_config[0].external_ipv6
}

output "ipv4_address" {
  description = "Paid public IPv4 address, if explicitly enabled."
  value       = try(google_compute_instance.boxes.network_interface[0].access_config[0].nat_ip, null)
}

output "ssh_command" {
  description = "Run from an IPv6-capable machine after provisioning."
  value       = "ssh -6 -i ${trimsuffix(pathexpand(var.ssh_public_key_file), ".pub")} ubuntu@${google_compute_instance.boxes.network_interface[0].ipv6_access_config[0].external_ipv6}"
}
