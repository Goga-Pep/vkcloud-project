resource "vkcs_networking_secgroup" "lb" { name = "dubrovin-haproxy" }
resource "vkcs_networking_secgroup" "app" { name = "dubrovin-app" }
resource "vkcs_networking_secgroup" "db" { name = "dubrovin-db" }
resource "vkcs_networking_secgroup_rule" "web" {
  for_each          = toset(["80", "443"])
  security_group_id = vkcs_networking_secgroup.lb.id
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = tonumber(each.key)
  port_range_max    = tonumber(each.key)
  remote_ip_prefix  = "0.0.0.0/0"
}
resource "vkcs_networking_secgroup_rule" "ssh" {
  security_group_id = vkcs_networking_secgroup.lb.id
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = 22
  port_range_max    = 22
  remote_ip_prefix  = var.admin_cidr
}
resource "vkcs_networking_secgroup_rule" "app" {
  for_each          = toset(["22", "80"])
  security_group_id = vkcs_networking_secgroup.app.id
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = tonumber(each.key)
  port_range_max    = tonumber(each.key)
  remote_ip_prefix  = "10.44.20.10/32"
}
resource "vkcs_networking_secgroup_rule" "mysql" {
  for_each          = toset(["10.44.20.11/32", "10.44.20.12/32"])
  security_group_id = vkcs_networking_secgroup.db.id
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = 3306
  port_range_max    = 3306
  remote_ip_prefix  = each.key
}


resource "vkcs_networking_secgroup_rule" "controller_ssh" {
  count             = var.controller_cidr == null ? 0 : 1
  security_group_id = vkcs_networking_secgroup.lb.id
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = 22
  port_range_max    = 22
  remote_ip_prefix  = var.controller_cidr
}
