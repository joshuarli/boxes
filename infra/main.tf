locals {
  name = var.instance_name
}

resource "google_compute_network" "boxes" {
  name                    = "${local.name}-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "boxes" {
  name                     = "${local.name}-subnet"
  network                  = google_compute_network.boxes.id
  region                   = var.region
  ip_cidr_range            = "10.42.0.0/24"
  stack_type               = "IPV4_IPV6"
  ipv6_access_type         = "EXTERNAL"
  private_ip_google_access = true
}

resource "google_compute_firewall" "ssh" {
  count   = var.allow_public_ssh ? 1 : 0
  name    = "${local.name}-ssh"
  network = google_compute_network.boxes.name

  direction     = "INGRESS"
  source_ranges = var.ssh_source_ranges
  target_tags   = ["boxes-ssh"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

# Deliberately give the VM its own identity with no IAM role grants.
resource "google_service_account" "boxes" {
  account_id   = "boxes-compute"
  display_name = "Unprivileged boxes VM"
}

resource "google_compute_instance" "boxes" {
  name         = local.name
  machine_type = "e2-micro"
  zone         = var.zone
  tags         = ["boxes-ssh"]

  labels = {
    managed-by = "opentofu"
  }

  boot_disk {
    auto_delete = true

    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2604-lts-amd64"
      size  = 30
      type  = "pd-standard"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.boxes.id
    stack_type = "IPV4_IPV6"

    # External IPv6 is free. There is intentionally no public IPv4
    # access_config unless public_ipv4 is explicitly enabled.
    ipv6_access_config {
      network_tier = "PREMIUM"
    }

    dynamic "access_config" {
      for_each = var.public_ipv4 ? [1] : []
      content {}
    }
  }

  metadata = {
    "user-data"              = file("${path.module}/cloud-init.yaml")
    "ssh-keys"               = "ubuntu:${trimspace(file("${path.module}/boxes.pub"))}"
    "block-project-ssh-keys" = "TRUE"
    "enable-oslogin"         = "FALSE"
  }

  service_account {
    email  = google_service_account.boxes.email
    scopes = ["https://www.googleapis.com/auth/cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  scheduling {
    preemptible         = false
    automatic_restart   = true
    on_host_maintenance = "MIGRATE"
  }

  # Replacing the instance deletes its boot disk.
  lifecycle {
    prevent_destroy = true
  }
}
