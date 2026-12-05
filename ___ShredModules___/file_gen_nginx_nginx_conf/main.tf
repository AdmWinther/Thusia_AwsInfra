
variable "domain_name" {}
variable "crm_exposed_port_of_container_for_web" {}
variable "crm_container_name" {}
variable "joomla-container-name" {}
variable "rest_api_port_on_host" {}
variable "REST_API_CONTAINER_NAME" {}


resource "local_file" "nginx_conf" {
  filename = "nginx.conf"
  content  = <<EOF
events{}
http{
  proxy_buffer_size   128k;
  proxy_buffers   4 256k;
  proxy_busy_buffers_size   256k;


  # Redirect HTTP to HTTPS
  server {
    listen 80;
    server_name crm.${var.domain_name};

    return 301 https://$host$request_uri; # Redirect HTTP to HTTPS
  }


  # CRM server configuration
  #Refirect HTTPS://crm.awin.dk to https://crm.awin.dk:8443
  server {
      listen 443 ssl;
      server_name crm.${var.domain_name};

      ssl_certificate /etc/nginx/fullchain.pem;
      ssl_certificate_key /etc/nginx/privkey.pem;
      ssl_trusted_certificate /etc/nginx/chain.pem;

      location / {
          proxy_pass http://${var.crm_container_name}:${var.crm_exposed_port_of_container_for_web}; # Use the host computer's IP address
          proxy_set_header Host $host;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto $scheme;
      }
  }


  # Joomla server configuration
  #To redirect http://awin.dk to https://www.awin.dk.
  server {
      listen 80;
      server_name ${var.domain_name};

      return 301 https://www.$host$request_uri; # Redirect HTTP to HTTPS
  }

  #To redirect https://awin.dk to https://www.awin.dk.
  server {
      listen 443;
      server_name ${var.domain_name};

      return 301 https://www.$host$request_uri; # Redirect HTTP to HTTPS
  }

  #To redirect http://www.awin.dk to https://www.awin.dk.
  server {
      listen 80;
      server_name www.${var.domain_name};

      return 301 https://$host$request_uri; # Redirect HTTP to HTTPS
  }

  #To redirect https://www.awin.dk to joomla container port 80.
  server {
      listen 443;
      server_name www.${var.domain_name};

      ssl_certificate /etc/nginx/fullchain.pem;
      ssl_certificate_key /etc/nginx/privkey.pem;


      # The following line allow the uploading of large files in Joomla.
      client_max_body_size 100M;

      location / {
          proxy_pass http://${var.joomla-container-name}:80; # Use Wordpress container name and port
          proxy_set_header Host $host;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto $scheme;
      }
  }

  #To redirect https://api.awin.dk to Rest API container port 8080.
  server {
      listen 443;
      server_name api.${var.domain_name};

      # ssl_certificate /etc/nginx/api_https_ssl_fullchain.crt;
      # ssl_certificate_key /etc/nginx/api_https_ssl_private_key.key;

      ssl_certificate /etc/nginx/fullchain.pem;
      ssl_certificate_key /etc/nginx/privkey.pem;

      location / {
          proxy_pass http://${var.REST_API_CONTAINER_NAME}:8080; # Use Wordpress container name and port
          proxy_set_header Host $host;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto $scheme;
      }
  }
}
EOF
}
