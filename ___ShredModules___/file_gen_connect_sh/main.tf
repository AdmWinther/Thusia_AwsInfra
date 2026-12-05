variable "domain_name" {}
variable "ssh_private_key_file" {}
variable "local_ssh_keygen_storage" {}

resource "local_file" "connect_sh" {
  #This module generate script connect.sh, a file that can be used to SSH tunnel to the server.
  filename = "connect.sh"
  content  = <<EOF
ssh-keygen -f ${var.local_ssh_keygen_storage} -R ${var.domain_name}
ssh -i ${var.ssh_private_key_file} ec2-user@${var.domain_name}
EOF
}
