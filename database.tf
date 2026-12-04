data "vkcs_compute_flavor" "db" { name = var.db_flavor }
resource "vkcs_db_instance" "mysql" {
  name                = "mysql-dubrovin"
  availability_zone   = "MS1"
  flavor_id           = data.vkcs_compute_flavor.db.id
  size                = 10
  volume_type         = "ceph-ssd"
  floating_ip_enabled = false
  datastore {
    type    = "mysql"
    version = "8.0"
  }
  network {
    uuid            = vkcs_networking_network.main.id
    subnet_id       = vkcs_networking_subnet.main.id
    security_groups = [vkcs_networking_secgroup.db.id]
  }
  depends_on = [vkcs_networking_router_interface.main]
}
resource "vkcs_db_database" "app" {
  dbms_id = vkcs_db_instance.mysql.id
  name    = "flaskapp"
  charset = "utf8mb4"
}
resource "vkcs_db_user" "app" {
  dbms_id   = vkcs_db_instance.mysql.id
  name      = "flaskapp"
  password  = var.db_password
  databases = [vkcs_db_database.app.name]
}
output "mysql_ip" { value = vkcs_db_instance.mysql.ip }
output "haproxy_public_ip" { value = vkcs_networking_floatingip.lb.address }
output "app_private_ips" { value = { for k, v in local.nodes : k => v.ip if k != "haproxy" } }
