variable "project_id" {
  description = "Existing Google Cloud project with billing enabled."
  type        = string
  default     = "default-512823"
}

variable "region" {
  description = "Always Free region (us-west1, us-central1, or us-east1)."
  type        = string
  default     = "us-west1"

  validation {
    condition     = contains(["us-west1", "us-central1", "us-east1"], var.region)
    error_message = "Google's e2-micro Always Free tier is limited to us-west1, us-central1, and us-east1."
  }
}

variable "zone" {
  description = "Zone in the selected region."
  type        = string
  default     = "us-west1-b"
}

variable "instance_name" {
  description = "Name for the VM."
  type        = string
  default     = "boxes"
}

variable "ssh_public_key_file" {
  description = "Local SSH public key path. make creates it automatically."
  type        = string
  default     = "~/.ssh/boxes_gce_ed25519.pub"
}

variable "public_ipv4" {
  description = "Opt-in PAID public IPv4 address (disabled for Always Free)."
  type        = bool
  default     = false
}

variable "allow_public_ssh" {
  description = "Allow bootstrap SSH over public IPv6; disable after Tailscale enrollment."
  type        = bool
  default     = true
}

variable "ssh_source_ranges" {
  description = "CIDRs allowed to SSH to the VM. Tighten to your IPv6 /128 if possible."
  type        = list(string)
  default     = ["::/0"]
}
