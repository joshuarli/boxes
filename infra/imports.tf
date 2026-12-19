# The live resources, so that a lost or empty state file is rebuilt instead of creating duplicates.
# Importing a resource that is already in the state does nothing.

import {
  to = google_compute_network.boxes
  id = "projects/${var.project_id}/global/networks/${local.name}-vpc"
}

import {
  to = google_compute_subnetwork.boxes
  id = "projects/${var.project_id}/regions/${var.region}/subnetworks/${local.name}-subnet"
}

import {
  for_each = var.allow_public_ssh ? toset(["ssh"]) : toset([])
  to       = google_compute_firewall.ssh[0]
  id       = "projects/${var.project_id}/global/firewalls/${local.name}-ssh"
}

import {
  to = google_service_account.boxes
  id = "projects/${var.project_id}/serviceAccounts/boxes-compute@${var.project_id}.iam.gserviceaccount.com"
}

import {
  to = google_compute_instance.boxes
  id = "projects/${var.project_id}/zones/${var.zone}/instances/${local.name}"
}
