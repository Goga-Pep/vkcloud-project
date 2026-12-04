locals {
  nodes = {
    haproxy = { az = "MS1", ip = "10.44.20.10", sg = vkcs_networking_secgroup.lb.id }
    app1    = { az = "GZ1", ip = "10.44.20.11", sg = vkcs_networking_secgroup.app.id }
    app2    = { az = "ME1", ip = "10.44.20.12", sg = vkcs_networking_secgroup.app.id }
  }
}
data "vkcs_compute_flavor" "vm" { name = var.vm_flavor }
resource "vkcs_compute_keypair" "main" {
  name       = "dubrovin-converged-key"
  public_key = var.ssh_public_key
}
resource "vkcs_networking_port" "node" {
  for_each           = local.nodes
  name               = "dubrovin-${each.key}"
  network_id         = vkcs_networking_network.main.id
  security_group_ids = [each.value.sg]
  fixed_ip {
    subnet_id  = vkcs_networking_subnet.main.id
    ip_address = each.value.ip
  }
}
resource "vkcs_compute_instance" "node" {
  for_each          = local.nodes
  name              = "Ubuntu-${each.key}-Dubrovin"
  availability_zone = each.value.az
  flavor_id         = data.vkcs_compute_flavor.vm.id
  key_pair          = vkcs_compute_keypair.main.name
  config_drive      = true
  block_device {
    uuid                  = var.image_id
    source_type           = "image"
    destination_type      = "volume"
    volume_size           = 20
    volume_type           = "ceph-ssd"
    boot_index            = 0
    delete_on_termination = true
  }
  network { port = vkcs_networking_port.node[each.key].id }
  depends_on = [vkcs_networking_router_interface.main]
}
resource "vkcs_networking_floatingip" "lb" {
  pool       = var.external_network
  port_id    = vkcs_networking_port.node["haproxy"].id
  depends_on = [vkcs_networking_router_interface.main]
}
