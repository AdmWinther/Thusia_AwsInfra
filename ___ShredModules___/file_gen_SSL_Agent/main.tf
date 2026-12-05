#!/bin/bash
# Run ON THE SERVER with sudo. Safe to re-run later for certificate renewal on a live
# server: it stops the container stack first to free port 80 for certbot, then brings it
# back up and re-trusts the renewed certificate inside the REST API container. On a
# bootstrap run (nothing running yet) the stop/start around certbot are harmless no-ops.

variable "package-installer" {}
variable "james_keystore_password" {}
variable "domain_name" {}
variable "home-directory" {}
variable "REST_API_CONTAINER_NAME" {}

variable "certificate_subdomains" {
  description = "Subdomain labels to include in the certificate alongside the apex. Every one must already resolve to this server — certbot validates each over HTTP-01 and one unresolvable name fails the whole request."
  type        = list(string)
}

locals {
  # The apex plus one -d flag per subdomain label.
  certbot_domain_flags = join(" ", concat(
    ["-d ${var.domain_name}"],
    [for s in var.certificate_subdomains : "-d ${s}.${var.domain_name}"],
  ))
}

resource "local_file" "SSL_Agent" {
  filename = "SSL_Agent.sh"
  # This script embeds the keystore password, so keep it owner-only.
  file_permission = "0700"
  content  = replace( <<EOF
#!/bin/bash
# Run ON THE SERVER with sudo, while nothing is holding port 80 — certbot --standalone
# binds it itself, so the container stack must be down
# (bootstrap_run = true keeps it down).
set -euo pipefail

echo "SSL agent is awake and up to the task now. Lean back and let me help you."
${var.package-installer} install certbot -y
echo "Certbot installation is done. Check containers and if they are running stopping them."

# Check if the containers are running, they should be stopped, and save status in WAS_RUNNING to remember starting them
# up again after.
COMPOSE_FILE="${var.home-directory}compose.yml"
WAS_RUNNING=""
if [ -n "$(docker-compose -f "$COMPOSE_FILE" ps -q 2>/dev/null)" ]; then
  WAS_RUNNING="true"
  echo "Container stack is running; stopping it to free port 80 for certbot."
  docker-compose -f "$COMPOSE_FILE" down
fi

echo "Now requesting certificates."
# --keep-until-expiring makes a re-run a no-op instead of a hard failure under
# set -e, and avoids spending a Let's Encrypt issuance (limit: 5 per week).
certbot certonly --standalone --agree-tos --noninteractive --keep-until-expiring ${local.certbot_domain_flags} -m admin@${var.domain_name}

LIVE=/etc/letsencrypt/live/${var.domain_name}

# -L dereferences the symlinks that point into ../../archive/.
for f in fullchain privkey cert chain; do
  cp -L "$LIVE/$f.pem" "${var.home-directory}$f.pem"
  chown ec2-user:ec2-user "${var.home-directory}$f.pem"
done

echo "Building the James PKCS12 keystore from the issued certificate."
openssl pkcs12 -export -in "$LIVE/fullchain.pem" -inkey "$LIVE/privkey.pem" -name james -out "${var.home-directory}keystore" -passout pass:${var.james_keystore_password}
chown ec2-user:ec2-user ${var.home-directory}keystore

# privkey.pem and the keystore both carry the private key: owner-only.
chmod 600 ${var.home-directory}privkey.pem ${var.home-directory}keystore
chmod 644 ${var.home-directory}fullchain.pem ${var.home-directory}cert.pem ${var.home-directory}chain.pem

echo "SSL certificate files are copied and the keystore is built."

if [ -n "$WAS_RUNNING" ]; then
  echo "Bringing the container stack back up."
  docker-compose -f "$COMPOSE_FILE" up -d
  sleep 15
  docker exec ${var.REST_API_CONTAINER_NAME} bash -c "keytool -delete -alias myserver -cacerts -storepass changeit
-noprompt || true; keytool -import -trustcacerts -alias myserver -file /certificates/fullchain.pem -cacerts
-storepass changeit -noprompt"
  docker restart ${var.REST_API_CONTAINER_NAME}
  echo "REST API container now trusts the renewed certificate."
fi
EOF
    , "\r", "")
}