provider "vkcs" {
  project_id       = var.project_id
  auth_url         = "https://infra.mail.ru:35357/v3/"
  region           = "RegionOne"
  user_domain_name = "service-users"
}
