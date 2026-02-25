# Copyright (c) 2024-2026 Accenture, All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#         http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

data "google_project" "project" {}

resource "google_certificate_manager_certificate" "horizon_sdv_cert" {
  for_each = var.domains
  project  = data.google_project.project.project_id

  name  = "${var.name}-${each.key}"
  scope = "DEFAULT"

  managed {
    domains = [
      google_certificate_manager_dns_authorization.instance[each.key].domain,
      "*.${google_certificate_manager_dns_authorization.instance[each.key].domain}"
    ]
    dns_authorizations = [
      google_certificate_manager_dns_authorization.instance[each.key].id
    ]
  }
}

resource "google_certificate_manager_dns_authorization" "instance" {
  for_each = var.domains

  name   = "${var.name}-auth-${each.key}"
  domain = each.value
}

resource "google_certificate_manager_certificate_map" "horizon_sdv_map" {
  project     = data.google_project.project.project_id
  name        = "${var.name}-map"
  description = "Certificate Manager Map for Horizon SDV"
}

resource "google_certificate_manager_certificate_map_entry" "horizon_sdv_map_entry" {
  for_each = var.domains

  name         = "${var.name}-entry-${each.key}"
  map          = google_certificate_manager_certificate_map.horizon_sdv_map.name
  certificates = [google_certificate_manager_certificate.horizon_sdv_cert[each.key].id]
  hostname     = each.value
}
