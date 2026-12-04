variable "project_id" { type = string }
variable "admin_cidr" { type = string }
variable "image_id" { type = string }
variable "external_network" { type = string }
variable "vm_flavor" {
  type    = string
  default = "STD3-2-2"
}
variable "db_flavor" {
  type    = string
  default = "STD3-2-8"
}
variable "db_password" {
  type      = string
  sensitive = true
}
variable "ssh_public_key" { type = string }



variable "controller_cidr" {
  description = "Private IPv4 /32 of the Linux controller allowed to SSH to HAProxy."
  type        = string
  default     = null

  validation {
    condition     = var.controller_cidr == null ? true : can(cidrnetmask(var.controller_cidr)) && endswith(var.controller_cidr, "/32")
    error_message = "Use an IPv4 CIDR with a /32 prefix for the controller."
  }
}
