data "vkcs_networking_network" "external" {
  name     = var.external_network
  external = true
}
resource "vkcs_networking_network" "main" {
  name = "dubrovin-converged"
}
resource "vkcs_networking_subnet" "main" {
  name            = "dubrovin-converged-subnet"
  network_id      = vkcs_networking_network.main.id
  cidr            = "10.44.20.0/24"
  dns_nameservers = ["8.8.8.8", "1.1.1.1"]
  enable_dhcp     = true
}
resource "vkcs_networking_router" "main" {
  name                = "dubrovin-converged-router"
  external_network_id = data.vkcs_networking_network.external.id
}
resource "vkcs_networking_router_interface" "main" {
  router_id = vkcs_networking_router.main.id
  subnet_id = vkcs_networking_subnet.main.id
}
